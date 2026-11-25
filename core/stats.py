"""
Stats, Weekly Recap, Play style, and the Weekly Checkup (sections 4l and 4p).

Every number is computed from raw tables (matches, ledger, weeks).
Weekly stats are never stored as the source of truth.
"""

import json
import sqlite3
from collections import Counter, defaultdict
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any, Dict, List, Optional

from core.clock import now_local, now_utc, parse_local
from core.database import init_db
from core.events import append_event, create_event, new_id, rebuild_database
from core.guards import is_in_prime_hours
from core.schedule import ScheduleHistory, plan_day, prefs_from
from core.ledger import History
from core.scoring import load_rules
from core.seasons_calc import season_bounds
from core.streaks import to_logical_day, to_logical_week_start, week_start_of


def determine_play_style(
    weeks_active: int,
    weeks_goal_met: int,
    balanced_weeks: int,
    early_matches: int,
    late_matches: int,
    total_matches: int,
    champion_hours: Dict[str, float],
) -> str:
    """Section 4l: the first matching rule in the table wins."""
    if weeks_active > 0 and weeks_goal_met / weeks_active >= 0.80:
        return "The Marathoner"
    if weeks_active > 0 and balanced_weeks / weeks_active >= 0.60:
        return "The Balanced Monk"
    if total_matches > 0 and early_matches / total_matches >= 0.50:
        return "The Early Riser"
    if total_matches > 0 and late_matches / total_matches >= 0.50:
        return "The Night Owl"
    total_hrs = sum(champion_hours.values())
    if total_hrs > 0:
        if any(h / total_hrs >= 0.60 for h in champion_hours.values()):
            return "The Specialist"
        if sum(1 for h in champion_hours.values() if h / total_hrs >= 0.10) >= 4:
            return "The Explorer"
    return "The Sprinter"


def is_checkup_open(now: Optional[datetime] = None) -> bool:
    """The Checkup opens Sunday 16:00 and stays open until Monday 23:59 (local time)."""
    if now is None:
        now = now_local()
    cfg = load_rules().get("checkup", {})
    wd, h, m = now.weekday(), now.hour, now.minute
    if wd == cfg.get("open_weekday", 6):
        return h >= cfg.get("open_hour", 16)
    if wd == cfg.get("close_weekday", 0):
        c_h, c_m = cfg.get("close_hour", 23), cfg.get("close_minute", 59)
        return h < c_h or (h == c_h and m <= c_m)
    return False


def review_week_for(today: date, now: Optional[datetime] = None) -> date:
    """
    Which week the Checkup reviews: on Sunday the current week (up to now),
    on Monday and later in the week the week before.
    """
    week = week_start_of(today)
    if today.weekday() == 6:
        return week
    return week - timedelta(days=7)


# ---------------------------------------------------------------- helpers

def _match_rows(conn: sqlite3.Connection, champion_id: Optional[str] = None) -> List[Dict[str, Any]]:
    q = "SELECT m.*, c.name AS champion_name, c.color AS champion_color FROM matches m JOIN champions c ON c.id = m.champion_id"
    params: List[Any] = []
    if champion_id:
        q += " WHERE m.champion_id = ?"
        params.append(champion_id)
    rows = []
    dsh = load_rules().get("day_start_hour", 4)
    for r in conn.execute(q + " ORDER BY m.start_time ASC", params):
        d = dict(r)
        st = parse_local(d["start_time"])
        if st is None:
            continue
        d["_local"] = st
        d["_day"] = (st - timedelta(hours=dsh)).date()
        d["_week"] = week_start_of(d["_day"])
        rows.append(d)
    return rows


def _settings_history(conn: sqlite3.Connection) -> History:
    h = History()
    for r in conn.execute("SELECT key, value, effective_at FROM settings_history ORDER BY id"):
        at = parse_local(r["effective_at"])
        if at:
            h.add(r["key"], at, r["value"])
    h.finish()
    h.schedule = ScheduleHistory(conn)  # prime hours come from each day's schedule
    return h


def _prime_hit(m: Dict[str, Any], hist: History, settings: Dict[str, str]) -> bool:
    """Did the match start inside the prime hours of its day (schedule and settings as they were)?"""
    at = m["_local"]
    prefs = prefs_from(lambda k: hist.value_at(k, at, None, before_first="default"))
    plan = plan_day(m["_day"], hist.schedule.entries_around(m["_day"], at), prefs)
    prime = plan["prime"]
    return bool(prime) and is_in_prime_hours(at, window=(prime["start"], prime["end"]))


def _period_start(period: str, today: date) -> Optional[date]:
    if period == "week":
        return week_start_of(today)
    if period == "month":
        return today - timedelta(days=29)
    if period == "season":
        return season_bounds(today)[0]
    if period == "year":
        return date(today.year, 1, 1)
    return None


def _ledger_by_day(conn: sqlite3.Connection, start: Optional[date], end: date,
                   champion_id: Optional[str] = None) -> List[sqlite3.Row]:
    q = "SELECT * FROM lp_ledger WHERE local_day <= ?"
    params: List[Any] = [end.isoformat()]
    if start:
        q += " AND local_day >= ?"
        params.append(start.isoformat())
    if champion_id:
        q += " AND champion_id = ?"
        params.append(champion_id)
    return conn.execute(q + " ORDER BY local_day ASC", params).fetchall()


def _week_rows(conn: sqlite3.Connection) -> List[sqlite3.Row]:
    return conn.execute("""SELECT w.*, c.is_vitality FROM weeks w JOIN champions c ON c.id = w.champion_id
                           ORDER BY w.week_start""").fetchall()


def play_style_for_range(conn: sqlite3.Connection, start: Optional[date], end: date,
                         champion_id: Optional[str] = None) -> Dict[str, Any]:
    """Play style label for a date range, from stored data only."""
    matches = [m for m in _match_rows(conn, champion_id) if m["is_win"] and (start is None or m["_day"] >= start)
               and m["_day"] <= end]
    early = sum(1 for m in matches if m["_local"].hour < 10)
    late = sum(1 for m in matches if m["_local"].hour >= 20)
    hours: Dict[str, float] = defaultdict(float)
    for m in matches:
        hours[m["champion_id"]] += m["duration_minutes"] / 60.0
    end_week = week_start_of(end)
    goal_weeks = goal_met = 0
    balanced = 0
    calendar_weeks = set()
    for w in _week_rows(conn):
        ws = date.fromisoformat(w["week_start"])
        if (start and ws < week_start_of(start)) or ws > end_week or w["in_progress"]:
            continue
        if champion_id and w["champion_id"] != champion_id and not w["is_vitality"]:
            continue
        if w["is_vitality"]:
            calendar_weeks.add(ws)
            balanced += w["goal_met"]
        elif not w["frozen"]:
            calendar_weeks.add(ws)
            goal_weeks += 1
            goal_met += w["goal_met"]
    # One denominator for both week rules: calendar weeks in the range.
    n_weeks = len(calendar_weeks)
    met_equiv = round(n_weeks * goal_met / goal_weeks) if goal_weeks else 0
    label = determine_play_style(n_weeks, met_equiv, balanced, early, late, len(matches), dict(hours))
    return {"label": label, "weeks": n_weeks, "weeks_met": met_equiv, "balanced_weeks": balanced,
            "early_share": round(early / len(matches), 2) if matches else 0.0,
            "late_share": round(late / len(matches), 2) if matches else 0.0}


# ------------------------------------------------------------- Stats page

def compute_stats_summary(period: str = "season", champion_id: Optional[str] = None,
                          db_path: Optional[str] = None) -> Dict[str, Any]:
    """Level 1 Stats page. Periods: week, month, season, year, all_time."""
    if db_path is None:
        rebuild_database()
    conn = init_db(db_path)
    rules = load_rules()
    today = to_logical_day(now_utc())
    start = _period_start(period, today)
    settings = {r["key"]: r["value"] for r in conn.execute("SELECT key, value FROM settings")}
    hist = _settings_history(conn)

    all_matches = _match_rows(conn, champion_id)
    matches = [m for m in all_matches if (start is None or m["_day"] >= start)]
    wins = [m for m in matches if m["is_win"]]

    minutes = sum(m["duration_minutes"] for m in wins)
    shipped = sum(1 for m in wins if m["outcome"] == "shipped")
    stuck = sum(1 for m in wins if m["outcome"] == "stuck")
    progress = sum(1 for m in wins if m["outcome"] == "progress")
    prime_hits = sum(1 for m in wins if _prime_hit(m, hist, settings))

    ledger = _ledger_by_day(conn, start, today)
    total_lp = sum(r["points"] for r in ledger if r["champion_id"] != "vitality" and r["source"] != "season_carry"
                   and (champion_id is None or r["champion_id"] == champion_id))
    # The CP share uses reward points (today's values), so the 70/30 rule keeps its meaning (rank revamp).
    balance_lp = sum(r["reward_points"] for r in ledger if r["champion_id"] != "vitality"
                     and r["source"] != "season_carry" and (champion_id is None or r["champion_id"] == champion_id))
    total_cp = sum(r["points"] for r in ledger if r["champion_id"] == "vitality")

    # Bars: focus hours for the last 12 weeks.
    cur_week = week_start_of(today)
    week_minutes: Dict[date, int] = defaultdict(int)
    for m in all_matches:
        if m["is_win"]:
            week_minutes[m["_week"]] += m["duration_minutes"]
    weekly_bars = []
    for i in range(11, -1, -1):
        wk = cur_week - timedelta(days=7 * i)
        weekly_bars.append({"week_start": wk.isoformat(), "label": f"{wk.strftime('%b')} {wk.day}",
                            "hours": round(week_minutes.get(wk, 0) / 60.0, 1)})

    # Heatmap: minutes per day, for the period (at least the last 12 weeks, at most 53).
    hm_start = start if start else today - timedelta(days=7 * 52 + today.weekday())
    hm_start = min(hm_start, cur_week - timedelta(days=7 * 11))
    hm_start = max(hm_start, cur_week - timedelta(days=7 * 52))
    hm_start = week_start_of(hm_start)
    day_minutes: Dict[date, int] = defaultdict(int)
    for m in all_matches:
        if m["is_win"]:
            day_minutes[m["_day"]] += m["duration_minutes"]
    heatmap = []
    d = hm_start
    while d <= today:
        heatmap.append({"date": d.isoformat(), "minutes": day_minutes.get(d, 0)})
        d += timedelta(days=1)

    # Time of day: focus minutes by start hour.
    tod = [0] * 24
    for m in wins:
        tod[m["_local"].hour] += m["duration_minutes"]

    # LP earned per Champion, cumulative by day over the period.
    champs = {r["id"]: dict(r) for r in conn.execute("SELECT id, name, color, is_vitality FROM champions WHERE is_retired = 0")}
    series: Dict[str, Dict[date, int]] = defaultdict(lambda: defaultdict(int))
    for r in ledger:
        if r["champion_id"] in champs and not champs[r["champion_id"]]["is_vitality"] and r["source"] != "season_carry":
            if champion_id is None or r["champion_id"] == champion_id:
                series[r["champion_id"]][date.fromisoformat(r["local_day"])] += r["points"]
    line_start = start or (min((min(v.keys()) for v in series.values() if v), default=today))
    lp_lines = []
    for cid, by_day in series.items():
        total = 0
        pts = []
        d = line_start
        while d <= today:
            total += by_day.get(d, 0)
            pts.append({"date": d.isoformat(), "lp": total})
            d += timedelta(days=1)
        lp_lines.append({"champion_id": cid, "name": champs[cid]["name"], "color": champs[cid]["color"],
                         "points": pts})
    lp_lines.sort(key=lambda s: -s["points"][-1]["lp"] if s["points"] else 0)

    # Balance line: CP share per week for the last 12 weeks.
    week_lp: Dict[date, int] = defaultdict(int)
    week_cp: Dict[date, int] = defaultdict(int)
    for r in _ledger_by_day(conn, cur_week - timedelta(days=7 * 11), today):
        wk = week_start_of(date.fromisoformat(r["local_day"]))
        if r["champion_id"] == "vitality":
            week_cp[wk] += r["points"]
        elif r["source"] not in ("season_carry", "balanced_week"):
            week_lp[wk] += r["reward_points"]
    balance_line = []
    for i in range(11, -1, -1):
        wk = cur_week - timedelta(days=7 * i)
        tot = week_lp[wk] + week_cp[wk]
        balance_line.append({"week_start": wk.isoformat(),
                             "cp_percent": round(week_cp[wk] * 100.0 / tot, 1) if tot else None})

    blockers = [m["blocker_note"].strip() for m in wins if m["outcome"] == "stuck" and (m["blocker_note"] or "").strip()]
    champ_hours: Dict[str, float] = defaultdict(float)
    for m in wins:
        champ_hours[m["champion_id"]] += m["duration_minutes"] / 60.0

    style = play_style_for_range(conn, start, today, champion_id)
    weekday_minutes = [0] * 7
    for m in wins:
        weekday_minutes[m["_day"].weekday()] += m["duration_minutes"]

    total_pts = balance_lp + total_cp
    conn.close()
    return {
        "period": period,
        "champion_id": champion_id,
        "start": start.isoformat() if start else None,
        "total_focus_hours": round(minutes / 60.0, 1),
        "total_matches": len(wins),
        "wins_count": len(wins),
        "abandoned_count": sum(1 for m in matches if not m["is_win"]),
        "shipped_count": shipped,
        "progress_count": progress,
        "stuck_count": stuck,
        "ship_rate": round(shipped * 100.0 / len(wins), 1) if wins else 0.0,
        "prime_time_hit_rate": round(prime_hits * 100.0 / len(wins), 1) if wins else 0.0,
        "total_lp": total_lp,
        "total_cp": total_cp,
        "cp_percent": round(total_cp * 100.0 / total_pts, 1) if total_pts else 0.0,
        "is_balanced_week": total_pts > 0 and total_cp * 100.0 / total_pts >= rules["balance"]["balanced_week_min_cp_percent"],
        "top_blockers": [b for b, _ in Counter(blockers).most_common(5)],
        "calendar_heatmap": heatmap,
        "weekly_bars": weekly_bars,
        "time_of_day": tod,
        "weekday_minutes": weekday_minutes,
        "lp_lines": lp_lines,
        "balance_line": balance_line,
        "play_style": style["label"],
        "play_style_detail": style,
        "champion_hours": {cid: round(h, 1) for cid, h in champ_hours.items()},
    }


# ----------------------------------------------------------- Weekly Recap

def _week_metrics(conn: sqlite3.Connection, week: date, matches: List[Dict[str, Any]], hist: History,
                  settings: Dict[str, str]) -> Dict[str, Any]:
    wins = [m for m in matches if m["is_win"] and m["_week"] == week]
    minutes = sum(m["duration_minutes"] for m in wins)
    shipped = sum(1 for m in wins if m["outcome"] == "shipped")
    week_end = week + timedelta(days=6)
    lp = cp = bal = 0
    for r in conn.execute("SELECT champion_id, source, points, reward_points FROM lp_ledger "
                          "WHERE local_day >= ? AND local_day <= ?", (week.isoformat(), week_end.isoformat())):
        if r["champion_id"] == "vitality":
            cp += r["points"]
        elif r["source"] not in ("season_carry", "balanced_week"):
            lp += r["points"]
            bal += r["reward_points"]
    goals = conn.execute("""SELECT w.goal_met, w.frozen FROM weeks w JOIN champions c ON c.id = w.champion_id
                            WHERE w.week_start = ? AND c.is_vitality = 0 AND c.is_retired = 0""",
                         (week.isoformat(),)).fetchall()
    active_goals = [g for g in goals if not g["frozen"]]
    met = sum(1 for g in active_goals if g["goal_met"])
    day_minutes: Dict[date, int] = defaultdict(int)
    for m in wins:
        day_minutes[m["_day"]] += m["duration_minutes"]
    best_day = max(day_minutes.items(), key=lambda x: x[1])[0] if day_minutes else None
    quests_done = 0
    for r in conn.execute("SELECT done_at FROM tasks WHERE is_done = 1 AND done_at IS NOT NULL"):
        at = parse_local(r["done_at"])
        if at and to_logical_week_start(at) == week:
            quests_done += 1
    blockers = [m["blocker_note"].strip() for m in wins if m["outcome"] == "stuck" and (m["blocker_note"] or "").strip()]
    tot = bal + cp
    return {
        "focus_minutes": minutes,
        "focus_hours": round(minutes / 60.0, 1),
        "matches_won": len(wins),
        "shipped_count": shipped,
        "ship_rate": round(shipped * 100.0 / len(wins), 1) if wins else 0.0,
        "goals_met": met,
        "goals_total": len(active_goals),
        "lp": lp,
        "cp": cp,
        "cp_percent": round(cp * 100.0 / tot, 1) if tot else 0.0,
        "is_balanced": tot > 0 and cp * 100.0 / tot >= load_rules()["balance"]["balanced_week_min_cp_percent"],
        "best_day": best_day.strftime("%A") if best_day else None,
        "prime_rate": round(sum(1 for m in wins if _prime_hit(m, hist, settings)) * 100.0 / len(wins), 1) if wins else 0.0,
        "quests_done": quests_done,
        "top_blocker": Counter(blockers).most_common(1)[0][0] if blockers else None,
    }


def _trend(value: float, history: List[float]) -> str:
    avg = sum(history) / len(history) if history else 0.0
    if avg == 0:
        return "up" if value > 0 else "steady"
    if value > avg * 1.10:
        return "up"
    if value < avg * 0.90:
        return "down"
    return "steady"


def compute_weekly_recap(target_week: Optional[date] = None, db_path: Optional[str] = None) -> Dict[str, Any]:
    """Level 2 Weekly Recap (step 1 of the Checkup): last week, plus the 4 weeks before it."""
    conn = init_db(db_path)
    today = to_logical_day(now_utc())
    if target_week is None:
        target_week = review_week_for(today)
    settings = {r["key"]: r["value"] for r in conn.execute("SELECT key, value FROM settings")}
    hist = _settings_history(conn)
    matches = _match_rows(conn)

    cur = _week_metrics(conn, target_week, matches, hist, settings)
    past = [_week_metrics(conn, target_week - timedelta(days=7 * i), matches, hist, settings) for i in range(1, 5)]
    trend_keys = ["focus_hours", "matches_won", "ship_rate", "cp_percent", "prime_rate", "quests_done"]
    trends = {k: _trend(cur[k], [p[k] for p in past]) for k in trend_keys}
    goals_ratio = cur["goals_met"] / cur["goals_total"] if cur["goals_total"] else 0
    trends["goals"] = _trend(goals_ratio, [p["goals_met"] / p["goals_total"] if p["goals_total"] else 0 for p in past])

    bars = []
    for i in range(4, -1, -1):
        wk = target_week - timedelta(days=7 * i)
        mins = sum(m["duration_minutes"] for m in matches if m["is_win"] and m["_week"] == wk)
        bars.append({"week_start": wk.isoformat(), "week": wk.strftime("%b %d"), "hours": round(mins / 60.0, 1),
                     "is_target": wk == target_week})

    hints = checkup_hints(conn, target_week, matches)
    conn.close()

    return {
        "week_start": target_week.isoformat(),
        "week_end": (target_week + timedelta(days=6)).isoformat(),
        "focus_hours": cur["focus_hours"],
        "matches_won": cur["matches_won"],
        "shipped_count": cur["shipped_count"],
        "ship_rate": cur["ship_rate"],
        "weekly_goals_met": f"{cur['goals_met']}/{cur['goals_total']}",
        "goals_met": cur["goals_met"],
        "goals_total": cur["goals_total"],
        "balance_cp_percent": cur["cp_percent"],
        "is_balanced_week": cur["is_balanced"],
        "best_day": cur["best_day"] or "None",
        "prime_time_hit_rate": cur["prime_rate"],
        "quests_done": cur["quests_done"],
        "top_blocker": cur["top_blocker"] or "No blockers reported",
        "has_blocker": bool(cur["top_blocker"]),
        "trend": trends["focus_hours"],
        "trends": trends,
        "four_week_bars": bars,
        "hints": hints,
    }


def checkup_hints(conn: sqlite3.Connection, week: date, matches: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """At most 2 data-based suggestions. The user accepts or ignores each with one tap."""
    hints: List[Dict[str, Any]] = []
    champs = conn.execute("SELECT id, name, weekly_goal FROM champions WHERE is_vitality = 0 AND is_retired = 0 AND is_benched = 0").fetchall()
    for c in champs:
        rows = conn.execute("SELECT goal_met, frozen FROM weeks WHERE champion_id = ? AND week_start <= ? "
                            "ORDER BY week_start DESC LIMIT 3", (c["id"], week.isoformat())).fetchall()
        if len(rows) == 3 and all(not r["goal_met"] and not r["frozen"] for r in rows) and c["weekly_goal"] > 1:
            new_goal = max(1, c["weekly_goal"] - 1)
            hints.append({"kind": "lower_goal", "champion_id": c["id"], "value": new_goal,
                          "text": f"{c['name']} missed its goal 3 weeks in a row. Lower the goal to {new_goal}?"})
            break
    recent = [m for m in matches if m["is_win"] and m["_week"] >= week - timedelta(days=21) and m["_week"] <= week]
    shipped = [m for m in recent if m["outcome"] == "shipped"]
    if len(shipped) >= 3:
        early = sum(1 for m in shipped if m["_local"].hour < 12)
        if early * 2 > len(shipped):
            hints.append({"kind": "info", "text": "Most Shipped matches started before 12:00."})
        elif (len(shipped) - early) * 2 > len(shipped):
            hints.append({"kind": "info", "text": "Most Shipped matches started after 12:00."})
    return hints[:2]


def checkup_status(conn: sqlite3.Connection, today: date, week: date) -> Dict[str, Any]:
    """Is the Checkup open, is it done for the review week, and the pinned plan card."""
    review = review_week_for(today)
    done = conn.execute("SELECT id FROM checkups WHERE week_start = ?", (review.isoformat(),)).fetchone() is not None
    pinned = None
    prev_change = None
    rows = conn.execute("SELECT * FROM checkups ORDER BY created_at DESC LIMIT 2").fetchall()
    if rows:
        latest = rows[0]
        try:
            latest_week = date.fromisoformat(latest["week_start"])
        except (TypeError, ValueError):
            latest_week = None  # a week that cannot be read pins nothing (as Swift)
        if latest_week is not None:
            plan_week = latest_week + timedelta(days=7)
            if plan_week >= week:
                plans = json.loads(latest["plan_json"] or "[]")
                if not isinstance(plans, list):
                    plans = []  # a hand-edited line: no goals (as Swift)
                plans = [p if isinstance(p, dict) else {} for p in plans]
                names = {r["id"]: r["name"] for r in conn.execute("SELECT id, name FROM champions")}
                mq = latest["main_quest_title"] or None
                if latest["main_quest_id"]:
                    t = conn.execute("SELECT title FROM tasks WHERE id = ?", (latest["main_quest_id"],)).fetchone()
                    mq = t["title"] if t else mq
                pinned = {
                    "plan_week": plan_week.isoformat(),
                    "is_next_week": plan_week > week,
                    "change_note": latest["change_note"] or "",
                    "main_quest_title": mq,
                    "goals": [{"champion_id": p.get("champion_id"),
                               "name": names.get(p.get("champion_id"), "") if isinstance(p.get("champion_id"), str) else "",
                               "weekly_goal": p.get("weekly_goal"), "mode": p.get("mode", "ranked")} for p in plans],
                }
        # "Did last week's change help?" asks about the checkup before this one.
        source = latest if not done else (rows[1] if len(rows) > 1 else None)
        if source is not None and (source["change_note"] or "").strip():
            prev_change = {"text": source["change_note"], "week_start": source["week_start"]}
    return {"is_open": is_checkup_open(), "done": done, "review_week": review.isoformat(),
            "pinned": pinned, "prev_change": prev_change}


def submit_checkup(data: Dict[str, Any], events_dir: Optional[str] = None,
                   db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Save the 4-step Weekly Checkup (section 4p):
    the answers, +10 CP (outside the daily cap), next week's goals and modes,
    the Main Quest, and an optional Markdown note for Obsidian.
    """
    rules = load_rules()
    reward_cp = rules.get("checkup", {}).get("reward_cp", 10)
    today = to_logical_day(now_utc())
    week_start = data.get("week_start") or review_week_for(today).isoformat()
    checkup_id = new_id("checkup")

    def add(ev_type: str, payload: Dict[str, Any]):
        append_event(create_event(ev_type, payload), events_dir=events_dir)

    plans = data.get("champion_plans", []) or []
    # Read everything before the first line is written: a request that fails must save nothing
    # (no half-saved Checkup with its +10 CP). Each check fails exactly where the writes below would.
    date.fromisoformat(str(week_start))
    if not isinstance(plans, list) or not all(isinstance(p, dict) for p in plans):
        raise ValueError("champion_plans must be a list of plans")
    for plan in plans:
        if plan.get("champion_id") and plan.get("champion_id") != "vitality":
            int(plan.get("weekly_goal", 4))
    if data.get("capacity"):
        int(data["capacity"])
    add("checkup_completed", {
        "id": checkup_id, "week_start": week_start,
        "worked_note": data.get("worked_note", ""), "blocked_note": data.get("blocked_note", ""),
        "change_note": data.get("change_note", ""), "prev_change_helped": data.get("prev_change_helped", ""),
        "main_quest_id": data.get("main_quest_id"), "main_quest_title": data.get("main_quest_title", ""),
        "champion_plans": plans,
    })
    add("care_action_logged", {"id": f"care_checkup_{checkup_id}", "action_type": "weekly_checkup"})
    for plan in plans:
        cid = plan.get("champion_id")
        if not cid or cid == "vitality":
            continue
        mode = plan.get("mode", "ranked")
        update = {"id": cid, "weekly_goal": int(plan.get("weekly_goal", 4))}
        if mode == "bench":
            update["is_benched"] = True
        else:
            update["mode"] = mode if mode in ("ranked", "normal") else "ranked"
            update["is_benched"] = False
        add("champion_updated", update)
    if data.get("main_quest_id"):
        add("main_quest_set", {"id": data["main_quest_id"]})
    pinned = {"week_start": week_start, "change_note": data.get("change_note", ""),
              "main_quest_title": data.get("main_quest_title", ""), "champion_plans": plans,
              "committed_at": now_utc().isoformat()}
    add("settings_updated", {"pinned_checkup": json.dumps(pinned)})
    if data.get("capacity"):
        add("settings_updated", {"capacity": str(int(data["capacity"]))})
    rebuild_database(events_dir=events_dir, db_path=db_path)

    note_path = None
    try:
        conn = init_db(db_path)
        vault = conn.execute("SELECT value FROM settings WHERE key = 'obsidian_vault'").fetchone()
        conn.close()
        if vault and vault["value"] and events_dir is None:
            folder = Path(vault["value"]).expanduser() / "Habit Arena"
            folder.mkdir(parents=True, exist_ok=True)
            note_path = folder / f"Checkup {week_start}.md"
            lines = [f"# Weekly Checkup — week of {week_start}", "",
                     f"- What worked: {data.get('worked_note', '')}",
                     f"- What blocked me: {data.get('blocked_note', '')}",
                     f"- One change next week: {data.get('change_note', '')}"]
            if data.get("prev_change_helped"):
                lines.append(f"- Last week's change helped: {data['prev_change_helped']}")
            note_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    except Exception:
        note_path = None

    return {"success": True, "checkup_id": checkup_id, "cp_awarded": reward_cp,
            "pinned_card": {"week_start": week_start, "change_note": data.get("change_note", ""),
                            "main_quest_title": data.get("main_quest_title", ""), "champion_plans": plans},
            "note_path": str(note_path) if note_path else None}
