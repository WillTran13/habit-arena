"""
Live state for the app (Home, cards, header, iPhone summary).

All points come from the LP ledger (core/ledger.py). This module only
reads and shapes them for the screens.
"""

import json
import sqlite3
from collections import defaultdict
from datetime import date, datetime, timedelta
from typing import Any, Dict, List, Optional

from core.horizon import horizon_info
from core.clock import now_local, now_utc, parse_local
from core.database import init_db, rank_recalibration
from core.deadlines import get_active_clash_info, get_deadlines_summary, recovery_info
from core.events import rebuild_database
from core.guards import is_champion_inactive_10d, is_in_prime_hours, is_in_sleep_window
from core.schedule import DAY_TYPES, WORK_TYPES, load_entries, plan_day, plan_days, prefs_from
from core.proof import season_rank
from core.scoring import calculate_mastery, load_rules, rank_progress
from core.seasons_calc import season_bounds, season_key, season_number, season_week_number
from core.streaks import (compute_daily_streaks, compute_weekly_streaks, to_logical_day, week_start_of)
from core.vitality import check_overload_condition

VITALITY_ID = "vitality"


def _settings(conn: sqlite3.Connection) -> Dict[str, str]:
    return {r["key"]: r["value"] for r in conn.execute("SELECT key, value FROM settings")}


def _int_or(value: Any, default: int) -> int:
    """A whole number from a setting, or the default when it is not one (as the Swift engine)."""
    if value is None:
        return int(default)
    try:
        return int(value)
    except (TypeError, ValueError):
        return int(default)


def _bool(v: Any) -> bool:
    return str(v).strip().lower() in ("1", "true", "yes")


def weekly_records(conn: sqlite3.Connection, champion_id: str) -> List[Dict[str, Any]]:
    rows = conn.execute(
        "SELECT * FROM weeks WHERE champion_id = ? ORDER BY week_start ASC", (champion_id,)).fetchall()
    return [{
        "week_start": date.fromisoformat(r["week_start"]),
        "goal": r["goal"], "wins": r["wins"],
        "goal_met": bool(r["goal_met"]), "is_frozen": bool(r["frozen"]),
        "in_progress": bool(r["in_progress"]),
    } for r in rows]


def account_weekly_records(conn: sqlite3.Connection) -> List[Dict[str, Any]]:
    """A week counts when at least one Champion (not Vitality) met its goal."""
    by_week: Dict[str, Dict[str, Any]] = {}
    for r in conn.execute("""
        SELECT w.* FROM weeks w JOIN champions c ON c.id = w.champion_id
        WHERE c.is_vitality = 0 ORDER BY w.week_start ASC"""):
        rec = by_week.setdefault(r["week_start"], {"week_start": date.fromisoformat(r["week_start"]),
                                                   "goal_met": False, "is_frozen": True})
        if not r["frozen"]:
            rec["is_frozen"] = False
            if r["goal_met"]:
                rec["goal_met"] = True
    return [by_week[k] for k in sorted(by_week)]


def retired_on(conn: sqlite3.Connection, champion_id: str, dsh: int, today: date):
    """
    When a retired Champion retired: the last time its is_retired turned on (its logical day,
    and the local time to sort by). No such change (an old record): today.
    """
    best = None
    for r in conn.execute("SELECT value, effective_at FROM champion_history WHERE champion_id = ? "
                          "AND key = 'is_retired' ORDER BY id", (champion_id,)):
        if str(r["value"]).strip().lower() not in ("1", "true", "yes"):
            continue
        at = parse_local(r["effective_at"])
        if at is not None and (best is None or at >= best):
            best = at
    if best is None:
        return today, None
    return min((best - timedelta(hours=dsh)).date(), today), best


def season_points(conn: sqlite3.Connection, champion_id: str, skey: str) -> int:
    row = conn.execute("SELECT COALESCE(SUM(points), 0) AS p FROM lp_ledger WHERE champion_id = ? AND season_key = ?",
                       (champion_id, skey)).fetchone()
    return int(row["p"] or 0)


def best_rank_ever(conn: sqlite3.Connection, champion_id: str, current_lp: int, current_streak: int,
                   skey: Optional[str] = None, today: Optional[date] = None) -> Dict[str, Any]:
    best_lp, best_streak, best_key = current_lp, current_streak, None
    for r in conn.execute("SELECT season_key, final_lp, end_streak FROM season_results WHERE champion_id = ?",
                          (champion_id,)):
        if r["final_lp"] > best_lp:
            best_lp, best_streak, best_key = r["final_lp"], r["end_streak"] or 0, r["season_key"]
    rules = load_rules()
    if today is None:
        today = to_logical_day(now_utc())
    rp = season_rank(conn, champion_id, best_lp, best_streak, best_key or skey or season_key(today, rules), today, rules)
    return {"display_name": rp["display_name"], "tier": rp["crest_tier"], "lp": best_lp, "season_key": best_key}


def _embers_brief(conn, rules) -> Dict[str, Any]:
    """Rewards (Revision 5): the Ember balance and how many wishes you can claim now."""
    from core.shop import wishlist
    w = wishlist(conn, rules)
    return {"balance": w["embers"]["balance"], "claimable": sum(1 for x in w["wishes"] if x["can_claim"])}


def _backup_reminder(conn, settings, today, rules) -> Dict[str, Any]:
    """The Time Machine reminder (Revision 6, D3): off until you turn it on."""
    from datetime import date as _date
    from core.timemachine import reminder
    day = today if isinstance(today, _date) else _date.fromisoformat(str(today))
    return reminder(conn, settings, day, rules)


def _campaign_brief(today):
    """The current season of Vael and any teaser, in a few fields (full data: /api/campaign)."""
    try:
        from core.content import campaign, campaign_today
        c = campaign(campaign_today())
    except Exception:  # content is optional; the app works without it
        return None
    if not c.get("available"):
        return None
    cur, tz = c.get("current"), c.get("teaser")
    return {
        "current": {"key": cur["key"], "name": cur["name"], "saga": cur["saga"], "kind": cur["kind"],
                    "theme": cur["theme"], "week": cur["week"], "tagline": cur["tagline"],
                    "whisper": cur.get("whisper"),
                    "chapters": [{"n": ch["n"], "title": ch["title"], "unlock_week": ch["unlock_week"]} for ch in cur["chapters"]],
                    "chapters_locked": cur["chapters_locked"]} if cur else None,
        "ended": ({"key": c["past"][-1]["key"], "name": c["past"][-1]["name"]} if c.get("past") else None),
        "teaser": {k: tz.get(k) for k in ("key", "name", "tagline", "hook", "kind", "days_left", "starts", "theme")} if tz else None,
        "saga": c.get("saga"),
    }


def get_current_app_state(db_path: Optional[str] = None, events_dir: Optional[str] = None) -> Dict[str, Any]:
    """Compute the full live state for the screens."""
    rebuild_database(events_dir=events_dir, db_path=db_path)
    rules = load_rules()
    conn = init_db(db_path)
    try:
        return _build_state(conn, rules, db_path)
    finally:
        conn.close()


def _day_brief(p: Dict[str, Any]) -> Dict[str, Any]:
    keys = ("date", "type", "is_set", "start", "end", "custom", "bedtime", "sleep_after", "short_after",
            "turnaround_after", "prime")
    return {k: p[k] for k in keys}


def _schedule_settings(prefs: Dict[str, Any]) -> Dict[str, Any]:
    """Settings screen values: shift times, sleep, and prime hours by day type."""
    out = {"get_ready_minutes": prefs["get_ready"], "wind_down_minutes": prefs["wind_down"],
           "travel_minutes": prefs["travel"],
           "regular_bedtime": prefs["regular_bedtime"], "sleep_target_hours": prefs["sleep_target"]}
    for t in WORK_TYPES:
        out[f"day_{t}_start"] = prefs["types"][t]["start"]
        out[f"day_{t}_end"] = prefs["types"][t]["end"]
    for t in DAY_TYPES:
        w = prefs["prime"].get(t)
        out[f"prime_{t}_start"] = w[0] if w else ""
        out[f"prime_{t}_end"] = w[1] if w else ""
    return out


def _today_actions(conn: sqlite3.Connection, today) -> List[Dict[str, Any]]:
    from core.undo import today_actions
    return today_actions(conn, today.isoformat())


def _build_state(conn: sqlite3.Connection, rules: Dict[str, Any], db_path: Optional[str]) -> Dict[str, Any]:
    dsh = rules.get("day_start_hour", 4)
    local_now = now_local()
    today = to_logical_day(now_utc())
    week = week_start_of(today)
    skey = season_key(today, rules)
    s_start, s_end = season_bounds(today, rules)
    settings = _settings(conn)

    # ------------------------------------------------------------- schedule
    prefs = prefs_from(settings.get, rules)
    sched_entries = load_entries(conn, week - timedelta(days=1), week + timedelta(days=15))
    today_plan = plan_day(today, sched_entries, prefs)
    prime = today_plan["prime"]
    bedtime = today_plan["bedtime"]
    schedule_state = {
        "today": today_plan,
        "tomorrow": plan_day(today + timedelta(days=1), sched_entries, prefs),
        "this_week": [_day_brief(p) for p in plan_days((week + timedelta(days=i) for i in range(7)), sched_entries, prefs)],
        "next_week_set": sum(1 for i in range(7, 14) if (week + timedelta(days=i)) in sched_entries),
        "this_week_set": sum(1 for i in range(7) if (week + timedelta(days=i)) in sched_entries),
    }
    # Healthy-week check for this week and next week (S2): enough sleep, one rest day.
    from core.health import check_weeks
    this_health, next_health = check_weeks(conn, [week, week + timedelta(days=7)], sched_entries, prefs, today)
    schedule_state["health"] = {"this_week": this_health, "next_week": next_health}
    schedule_state["today_rest"] = any(r["date"] == today.isoformat() and (r["reason"] or "").lower() == "rest"
                                       for r in conn.execute("SELECT date, reason FROM busy_days WHERE date = ?",
                                                             (today.isoformat(),)))
    # The CP today's rest day gave (it counts by itself; 0 after a match today). Swift: State.swift.
    _alias = rules.get("care_aliases", {})
    schedule_state["today_rest_cp"] = sum(
        int(r["cp_earned"] or 0) for r in conn.execute("SELECT action_type, cp_earned, created_at FROM care_actions")
        if _alias.get(r["action_type"], r["action_type"]) == "planned_rest_day"
        and parse_local(r["created_at"]) is not None
        and to_logical_day(parse_local(r["created_at"])) == today)

    # ---------------------------------------------------------------- matches
    matches = [dict(r) for r in conn.execute("SELECT * FROM matches ORDER BY start_time DESC")]
    win_days = set()
    focus_today = 0
    today_wins_by_champ: Dict[str, int] = defaultdict(int)
    last_match_by_champ: Dict[str, datetime] = {}
    minutes_by_champ: Dict[str, int] = defaultdict(int)
    today_matches = []
    for m in matches:
        st = parse_local(m["start_time"])
        if st is None:
            continue
        d = (st - timedelta(hours=dsh)).date()
        m["_local"] = st
        m["_day"] = d
        if m["champion_id"] not in last_match_by_champ:
            last_match_by_champ[m["champion_id"]] = st
        if m["is_win"]:
            win_days.add(d)
            minutes_by_champ[m["champion_id"]] += int(m["duration_minutes"] or 0)
            if d == today:
                focus_today += int(m["duration_minutes"] or 0)
                today_wins_by_champ[m["champion_id"]] += 1
                today_matches.append(m)

    busy = set()
    busy_rows = conn.execute("SELECT date, reason FROM busy_days ORDER BY date").fetchall()
    for r in busy_rows:
        try:
            busy.add(date.fromisoformat(r["date"]))
        except ValueError:
            pass
    shield_days = []
    for r in conn.execute("SELECT granted_at FROM shield_grants"):
        at = parse_local(r["granted_at"])
        if at:
            shield_days.append((at - timedelta(hours=dsh)).date())
    daily = compute_daily_streaks(win_days, busy, today, bonus_shield_dates=shield_days)

    acc_weeks = account_weekly_records(conn)
    acc_streak = compute_weekly_streaks(acc_weeks, current_week_start=week)

    # Matches in a row today (long break suggestion after 3, section 4b).
    in_row = 0
    gap_limit = rules["match"].get("in_row_gap_minutes", 45)
    prev_end = None
    for m in sorted(today_matches, key=lambda x: x["_local"]):
        end = parse_local(m["end_time"]) or m["_local"]
        if prev_end is not None and (m["_local"] - prev_end).total_seconds() / 60 <= gap_limit:
            in_row += 1
        else:
            in_row = 1
        prev_end = end
    if prev_end is not None and (local_now - prev_end).total_seconds() / 60 > gap_limit:
        in_row = 0

    # ---------------------------------------------------------------- balance
    week_end = week + timedelta(days=6)
    lp_week = cp_week = cp_today = 0
    for r in conn.execute("""
        SELECT l.champion_id, l.source, l.reward_points AS points, l.local_day FROM lp_ledger l
        WHERE l.local_day >= ? AND l.local_day <= ?""", (week.isoformat(), week_end.isoformat())):
        # The Balance meter uses reward points (today's values), so the 70/30 rule keeps its meaning.
        if r["champion_id"] == VITALITY_ID:
            cp_week += r["points"]
            if r["local_day"] == today.isoformat():
                cp_today += r["points"]
        elif r["source"] not in ("season_carry", "balanced_week"):
            lp_week += r["points"]
    total = lp_week + cp_week
    cp_percent = (cp_week * 100.0 / total) if total else 0.0
    is_balanced = total > 0 and cp_percent >= rules["balance"]["balanced_week_min_cp_percent"]

    past = []
    for i in (2, 1):
        w0 = week - timedelta(days=7 * i)
        w1 = w0 + timedelta(days=6)
        lp = cp = 0
        for r in conn.execute("SELECT champion_id, source, reward_points AS points FROM lp_ledger "
                              "WHERE local_day >= ? AND local_day <= ?", (w0.isoformat(), w1.isoformat())):
            if r["champion_id"] == VITALITY_ID:
                cp += r["points"]
            elif r["source"] not in ("season_carry", "balanced_week"):
                lp += r["points"]
        past.append({"lp": lp, "cp": cp})
    overload = check_overload_condition(past) and today not in busy
    if settings.get("overload_dismissed_week") == week.isoformat():
        overload = False

    # ------------------------------------------------------------ Clash state
    clash = get_active_clash_info(db_path=db_path)
    recovery = recovery_info(db_path=db_path)
    limit_h = rules["limits"]["daily_focus_hours_limit_clash"] if clash else rules["limits"]["daily_focus_hours_limit"]

    # -------------------------------------------------------------- champions
    weeks_by_champ: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    for r in conn.execute("SELECT * FROM weeks ORDER BY week_start ASC"):
        weeks_by_champ[r["champion_id"]].append({
            "week_start": date.fromisoformat(r["week_start"]), "goal": r["goal"], "wins": r["wins"],
            "goal_met": bool(r["goal_met"]), "is_frozen": bool(r["frozen"]), "in_progress": bool(r["in_progress"]),
        })
    season_lp = {r["champion_id"]: int(r["p"] or 0) for r in conn.execute(
        "SELECT champion_id, SUM(points) AS p FROM lp_ledger WHERE season_key = ? GROUP BY champion_id", (skey,))}
    placements = {r["champion_id"]: r["placements_left"] for r in conn.execute(
        "SELECT champion_id, placements_left FROM season_results WHERE season_key = ?", (skey,))}
    carry = {r["champion_id"]: r["carry_lp"] for r in conn.execute(
        "SELECT champion_id, carry_lp FROM season_results WHERE season_key = ?", (skey,))}
    # Rank revamp: LP lost to decay this season and not yet won back (the rested pool).
    rested_pool = {r["champion_id"]: max(0, -int(r["d"] or 0) - int(r["b"] or 0)) for r in conn.execute(
        "SELECT champion_id, SUM(CASE WHEN source = 'decay' THEN points ELSE 0 END) AS d, "
        "SUM(CASE WHEN source = 'rested' THEN points ELSE 0 END) AS b FROM lp_ledger WHERE season_key = ? "
        "GROUP BY champion_id", (skey,))}
    lifetime_points = conn.execute(
        "SELECT COALESCE(SUM(reward_points),0) AS p FROM lp_ledger WHERE source != 'season_carry'").fetchone()["p"] or 0

    nodes_by_champ: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    for n in conn.execute("SELECT * FROM tree_nodes ORDER BY branch_name, order_index ASC, created_at ASC"):
        nodes_by_champ[n["champion_id"]].append(dict(n))

    open_tasks = [dict(t) for t in conn.execute("""
        SELECT t.*, c.name AS champion_name, c.color AS champion_color, c.icon AS champion_icon
        FROM tasks t JOIN champions c ON c.id = t.champion_id
        WHERE t.is_done = 0 AND t.is_archived = 0
        ORDER BY t.is_main_quest DESC, CASE WHEN t.due_date IS NULL OR t.due_date = '' THEN 1 ELSE 0 END,
                 t.due_date ASC, t.priority DESC, t.created_at ASC""")]
    tasks_by_champ: Dict[str, int] = defaultdict(int)
    for t in open_tasks:
        tasks_by_champ[t["champion_id"]] += 1

    active_count = 0
    champions_data = []
    for c in conn.execute("SELECT * FROM champions WHERE is_retired = 0 ORDER BY is_vitality DESC, is_benched ASC, created_at ASC"):
        cid = c["id"]
        is_vit = bool(c["is_vitality"])
        benched = bool(c["is_benched"])
        if not is_vit and not benched:
            active_count += 1
        recs = weeks_by_champ.get(cid, [])
        streak = compute_weekly_streaks(recs, current_week_start=week)
        cur = next((r for r in recs if r["week_start"] == week), None)
        lp = season_lp.get(cid, 0)
        rp = season_rank(conn, cid, lp, streak.current_streak, skey, today, rules)
        minutes = minutes_by_champ.get(cid, 0)
        mastery = calculate_mastery(minutes)
        next_mastery = next((m["hours"] for m in rules["mastery_levels"] if m["level"] == mastery + 1), None)
        last = last_match_by_champ.get(cid)
        nodes = nodes_by_champ.get(cid, [])
        branches: Dict[str, List[Dict[str, Any]]] = {}
        for n in nodes:
            branches.setdefault(n["branch_name"], []).append(n)
        is_clash = bool(clash and clash["champion_id"] == cid)
        champions_data.append({
            "id": cid,
            "name": c["name"],
            "role": c["role"],
            "mode": c["mode"],
            "icon": c["icon"],
            "color": c["color"],
            "banked_section": c["banked_section"],
            "default_duration": c["default_duration"],
            "weekly_goal": c["weekly_goal"],
            "is_vitality": is_vit,
            "is_benched": benched,
            "is_clash": is_clash,
            "is_frozen": bool(cur and cur["is_frozen"] and not is_vit),
            "is_inactive_10d": is_champion_inactive_10d(last, local_now) if not is_vit else False,
            "created_at": c["created_at"],
            "season_lp": lp,
            "carry_lp": carry.get(cid, 0),
            "placements_left": placements.get(cid, 0),
            "rank": rp,
            "rank_preset": c["rank_preset"],
            "parallel_branches": bool(c["parallel_branches"]),
            "end_date": c["end_date"] or None,
            "horizon": None if is_vit else horizon_info(c["created_at"], c["end_date"], today, rules.get("day_start_hour", 4)),
            "rested_lp": rested_pool.get(cid, 0),
            "best_rank": best_rank_ever(conn, cid, lp, streak.current_streak, skey, today),
            "weekly": {
                "goal": cur["goal"] if cur else 0,
                "wins": cur["wins"] if cur else 0,
                "met": bool(cur and cur["goal_met"]),
                "frozen": bool(cur and cur["is_frozen"]),
            },
            "effective_weekly_goal": cur["goal"] if cur else c["weekly_goal"],
            "wins_this_week": cur["wins"] if cur else 0,
            "weekly_streak": {"current": streak.current_streak, "best": streak.best_streak,
                              "status_message": streak.status_message},
            "today_wins": today_wins_by_champ.get(cid, 0),
            "lp_wins_left_today": max(0, rules["limits"]["max_daily_lp_wins_per_champion"] - today_wins_by_champ.get(cid, 0)),
            "total_hours": round(minutes / 60.0, 1),
            "mastery_level": mastery,
            "mastery_next_hours": next_mastery,
            "last_match_at": last.isoformat() if last else None,
            "open_quests": tasks_by_champ.get(cid, 0),
            "nodes_total": len(nodes),
            "nodes_done": sum(1 for n in nodes if n["state"] == "done"),
            "branches": branches,
            "tree_nodes": nodes,
        })

    if clash:
        # The Clash Champion comes first (section 4q).
        champions_data.sort(key=lambda ch: (0 if ch["is_clash"] else 1 if ch["is_vitality"] else 2 if not ch["is_benched"] else 3))

    vit = next((ch for ch in champions_data if ch["is_vitality"]), None)
    care_days = set()
    for r in conn.execute("SELECT local_day FROM lp_ledger WHERE champion_id = 'vitality' AND source = 'care' AND points >= 0"):
        care_days.add(date.fromisoformat(r["local_day"]))
    vit_daily = compute_daily_streaks(care_days, busy, today)
    if vit:
        vit["daily_streak"] = {"current": vit_daily.current_streak, "best": vit_daily.best_streak,
                               "active_today": vit_daily.is_streak_active_today}
        vit["today_cp"] = cp_today

    # -------------------------------------------------------- retired champions
    # Read only (November 30, 2026): each keeps the rank it had on the day it retired (the LP of
    # that day's season, the streak of that week), its hours, Mastery, tree and dates. Newest first.
    retired_data = []
    retired_sort = {}
    for c in conn.execute("SELECT * FROM champions WHERE is_retired = 1 AND is_vitality = 0"):
        cid = c["id"]
        day, at = retired_on(conn, cid, dsh, today)
        r_key = season_key(day, rules)
        r_week = week_start_of(day)
        streak = compute_weekly_streaks([r for r in weeks_by_champ.get(cid, []) if r["week_start"] <= r_week],
                                        current_week_start=r_week)
        lp = season_points(conn, cid, r_key)
        minutes = minutes_by_champ.get(cid, 0)
        nodes = nodes_by_champ.get(cid, [])
        branches = {}
        for n in nodes:
            branches.setdefault(n["branch_name"], []).append(n)
        retired_sort[cid] = (at or datetime.min, c["created_at"] or "", cid)
        retired_data.append({
            "id": cid,
            "name": c["name"],
            "role": c["role"],
            "icon": c["icon"],
            "color": c["color"],
            "is_retired": True,
            "is_vitality": False,
            "created_at": c["created_at"],
            "retired_on": day.isoformat(),
            "season_key": r_key,
            "end_date": c["end_date"] or None,
            "horizon": horizon_info(c["created_at"], c["end_date"], day, dsh),
            "rank_preset": c["rank_preset"],
            "final_lp": lp,
            "rank": season_rank(conn, cid, lp, streak.current_streak, r_key, day, rules),
            "best_rank": best_rank_ever(conn, cid, lp, streak.current_streak, r_key, day),
            "weekly_streak": {"current": streak.current_streak, "best": streak.best_streak},
            "total_hours": round(minutes / 60.0, 1),
            "mastery_level": calculate_mastery(minutes),
            "nodes_total": len(nodes),
            "nodes_done": sum(1 for n in nodes if n["state"] == "done"),
            "branches": branches,
            "tree_nodes": nodes,
        })
    retired_data.sort(key=lambda r: retired_sort[r["id"]], reverse=True)

    # ----------------------------------------------------------------- quests
    main = next((t for t in open_tasks if t["is_main_quest"]), None)
    others = [t for t in open_tasks if not t["is_main_quest"]]
    low_decision = _bool(settings.get("low_decision_mode", "false"))
    if low_decision:
        visible = [main] if main else others[:1]
        others_visible = [] if main else others[:1]
    else:
        visible = ([main] if main else []) + others[:3]
        others_visible = others[:3]

    # ---------------------------------------------------------- active match
    active = None
    row = conn.execute("""
        SELECT a.*, c.name AS champion_name, c.color AS champion_color, c.icon AS champion_icon,
               t.title AS task_title, t.physical_action AS task_action, d.title AS deadline_title,
               d.next_action AS deadline_action
        FROM active_matches a
        JOIN champions c ON c.id = a.champion_id
        LEFT JOIN tasks t ON t.id = a.task_id
        LEFT JOIN deadlines d ON d.id = a.deadline_id
        ORDER BY a.start_time DESC LIMIT 1""").fetchone()
    if row:
        st = parse_local(row["start_time"])
        elapsed = int((local_now - st).total_seconds()) if st else 0
        active = {
            "id": row["id"], "champion_id": row["champion_id"], "champion_name": row["champion_name"],
            "champion_color": row["champion_color"], "champion_icon": row["champion_icon"],
            "task_id": row["task_id"], "task_title": row["task_title"],
            "deadline_id": row["deadline_id"], "deadline_title": row["deadline_title"],
            "next_action": row["task_action"] or row["deadline_action"] or settings.get("last_shutdown_note", ""),
            "start_time": row["start_time"], "planned_minutes": row["planned_minutes"],
            "elapsed_seconds": max(0, elapsed), "is_warmup": bool(row["is_warmup"]), "device": row["device"],
            "stretch": bool(row["stretch"]), "stretch_goal": row["stretch_goal"],
        }

    # ---------------------------------------------------------------- checkup
    from core.stats import checkup_status
    checkup = checkup_status(conn, today, week)

    recent = []
    names = {ch["id"]: ch for ch in champions_data}
    for m in matches[:20]:
        ch = names.get(m["champion_id"])
        recent.append({
            "id": m["id"], "champion_id": m["champion_id"],
            "champion_name": ch["name"] if ch else "Champion", "champion_color": ch["color"] if ch else "#C8AA6E",
            "start_time": m["start_time"], "end_time": m["end_time"], "duration_minutes": m["duration_minutes"],
            "outcome": m["outcome"], "lp_earned": m["lp_earned"], "is_win": bool(m["is_win"]),
            "guard": m["guard"], "note": m["note"] or "", "blocker_note": m["blocker_note"] or "",
        })

    last_note_at = parse_local(settings.get("last_shutdown_at")) if settings.get("last_shutdown_at") else None
    shutdown_today = bool(last_note_at and (last_note_at - timedelta(hours=dsh)).date() == today)

    deadlines = get_deadlines_summary(db_path=db_path)
    level_points = int(lifetime_points)
    season_week = season_week_number(today, rules)
    total_weeks = (s_end - s_start).days // 7 + 1

    return {
        "now": {
            "local": local_now.isoformat(timespec="seconds"),
            "logical_day": today.isoformat(),
            "week_start": week.isoformat(),
            "weekday": today.strftime("%A"),
        },
        "account_level": level_points // 100 + 1,
        "account_points": level_points,
        "account_level_progress": (level_points % 100) / 100.0,
        "is_prime_hours": bool(prime) and is_in_prime_hours(local_now, window=(prime["start"], prime["end"])),
        "prime": prime,
        "shift": today_plan["type"],
        "bedtime": bedtime,
        "in_sleep_window": is_in_sleep_window(local_now, bedtime),
        "schedule": schedule_state,
        "low_decision_mode": low_decision,
        "settings": {
            "capacity": _int_or(settings.get("capacity"), rules.get("capacity", {}).get("default_weekly_matches", 10)),
            "obsidian_vault": settings.get("obsidian_vault", ""),
            "icloud_folder": settings.get("icloud_folder", ""),
            "trello_configured": bool(settings.get("trello_list_id")),
            "focus_mode": _bool(settings.get("focus_mode", "false")),
            "sound": _bool(settings.get("sound", "false")),
            **_schedule_settings(prefs),
            "year_goal": settings.get("year_goal", ""),
        },
        "last_shutdown_note": settings.get("last_shutdown_note", ""),
        "last_shutdown_at": settings.get("last_shutdown_at"),
        "pending_recap": settings.get("pending_recap") or None,
        "reduce_motion": _bool(settings.get("reduce_motion", "false")),
        "shutdown_done_today": shutdown_today,
        "pinned_checkup": checkup.get("pinned"),
        "rank_recalibration": rank_recalibration(conn),
        "is_checkup_ready": checkup["is_open"] and not checkup["done"],
        "checkup": checkup,
        "clash": clash,
        "is_recovery_week": recovery["active"],
        "recovery": recovery,
        "deadlines": deadlines,
        "busy_days": [r["date"] for r in busy_rows],
        "busy_days_detail": [{"date": r["date"], "reason": r["reason"] or ""} for r in busy_rows],
        "today_is_busy": today in busy,
        "campaign": _campaign_brief(today),
        "embers": _embers_brief(conn, rules),
        "backup_reminder": _backup_reminder(conn, settings, today, rules),
        "season": {
            "key": skey,
            "number": season_number(today, rules),
            "year": today.year,
            "theme": next((s["theme"] for s in rules["seasons"] if int(s["season"]) == season_number(today, rules)), ""),
            "accent": next((s["accent"] for s in rules["seasons"] if int(s["season"]) == season_number(today, rules)), ""),
            "start_date": s_start.isoformat(),
            "end_date": s_end.isoformat(),
            "week_number": season_week,
            "total_weeks": total_weeks,
            "days_left": (s_end - today).days,
            "is_finals": season_week >= 15,
        },
        "daily_streak": {
            "current": daily.current_streak, "best": daily.best_streak, "total_wins": daily.total_wins,
            "shields_available": daily.shields_available, "shields_used": daily.shields_used_total,
            "is_active_today": daily.is_streak_active_today, "status_message": daily.status_message,
        },
        "weekly_streak": {"current": acc_streak.current_streak, "best": acc_streak.best_streak,
                          "status_message": acc_streak.status_message},
        "weekly_history": [{"week_start": w["week_start"].isoformat(), "met": w["goal_met"], "frozen": w["is_frozen"],
                            "open": w["week_start"] == week} for w in acc_weeks[-8:]],
        "balance": {
            "weekly_lp": lp_week, "weekly_cp": cp_week, "cp_percent": round(cp_percent, 1),
            "target_cp_percent": rules["balance"]["target_cp_percent"],
            "balanced_min_percent": rules["balance"]["balanced_week_min_cp_percent"],
            "is_balanced_week": is_balanced, "today_cp": cp_today,
            "daily_cp_cap": rules["limits"]["max_daily_cp"], "overload_warning": overload,
        },
        "focus": {"today_minutes": focus_today, "daily_limit_hours": limit_h,
                  "daily_limit_minutes": int(limit_h * 60),
                  "limit_reached": focus_today >= int(limit_h * 60)},
        "matches_in_row": in_row,
        "active_match": active,
        "active_champions_count": active_count,
        "max_active_champions": rules["limits"]["max_active_champions"],
        "champions": champions_data,
        "retired_champions": retired_data,
        "main_quest": main,
        "today_quests": visible,
        "other_quests": others_visible,
        "open_tasks": open_tasks,
        "recent_matches": recent,
        "today_actions": _today_actions(conn, today),
    }
