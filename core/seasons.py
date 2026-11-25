"""
Seasons, recaps, and unlocks (sections 4f, 4l, 4o).

Season math lives in core/seasons_calc.py. Carry-over LP and placements
are applied by the LP ledger. This module builds the Season Recap and the
Year Wrapped from real data, saves frozen snapshots at each season change,
and reports the unlock schedule.
"""

import json
from collections import Counter, defaultdict
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from core.clock import now_utc, parse_local
from core.database import init_db
from core.events import append_event, create_event, rebuild_database
from core.paths import PROJECT_ROOT
from core.proof import season_rank
from core.scoring import calculate_rank, load_rules, rank_progress, RankInfo
from core.seasons_calc import (SeasonResetResult, calculate_season_reset, parse_season_key, season_bounds,
                               season_key, season_number, season_week_number)
from core.streaks import compute_daily_streaks, compute_weekly_streaks, to_logical_day, week_start_of

__all__ = ["SeasonInfo", "get_season_for_date", "calculate_season_reset", "SeasonResetResult", "simulate_season",
           "generate_season_recap", "generate_year_wrapped", "check_and_apply_season_transition",
           "get_unlocks_status"]


@dataclass
class SeasonInfo:
    season_number: int
    year: int
    theme: str
    accent: str
    start_date: date
    end_date: date


def get_season_for_date(d: date) -> SeasonInfo:
    """Season 1: Jan 1-Apr 30, Season 2: May 1-Aug 31, Season 3: Sep 1-Dec 31 (rules.json)."""
    rules = load_rules()
    num = season_number(d, rules)
    cfg = next(s for s in rules["seasons"] if int(s["season"]) == num)
    start, end = season_bounds(d, rules)
    return SeasonInfo(num, d.year, cfg["theme"], cfg["accent"], start, end)


def simulate_season(wins_per_week: int, weeks_in_season: int = 17, avg_lp_per_win: float = 20.0,
                    weekly_goal_bonus: int = 30, first_win_bonus: int = 5) -> Tuple[int, RankInfo]:
    """Simple pace model kept from the first build (base LP, first win, weekly goal)."""
    total_lp = 0
    weekly_streak = 0
    for _ in range(weeks_in_season):
        total_lp += int(wins_per_week * avg_lp_per_win)
        total_lp += min(wins_per_week, 7) * first_win_bonus
        if wins_per_week >= 2:
            total_lp += weekly_goal_bonus
            weekly_streak += 1
        else:
            weekly_streak = 0
    return total_lp, calculate_rank(total_lp, current_weekly_streak=weekly_streak)


def _texts() -> Dict[str, Any]:
    try:
        with open(PROJECT_ROOT / "locales" / "en.json", "r", encoding="utf-8") as f:
            return json.load(f).get("recaps", {})
    except Exception:
        return {}


def _t(texts: Dict[str, Any], key: str, default: str, **kw) -> str:
    template = texts.get(key, default)
    try:
        return template.format(**kw)
    except Exception:
        return template


def _range_data(conn, start: date, end: date) -> Dict[str, Any]:
    """Facts for one date range (logical days, inclusive)."""
    rules = load_rules()
    dsh = rules.get("day_start_hour", 4)
    champs = {r["id"]: dict(r) for r in conn.execute("SELECT * FROM champions")}
    matches = []
    for r in conn.execute("SELECT * FROM matches WHERE is_win = 1"):
        st = parse_local(r["start_time"])
        if not st:
            continue
        d = (st - timedelta(hours=dsh)).date()
        if start <= d <= end and r["champion_id"] in champs and not champs[r["champion_id"]]["is_vitality"]:
            m = dict(r)
            m["_local"], m["_day"] = st, d
            matches.append(m)
    ledger = conn.execute("SELECT * FROM lp_ledger WHERE local_day >= ? AND local_day <= ?",
                          (start.isoformat(), end.isoformat())).fetchall()
    care = [r for r in ledger if r["champion_id"] == "vitality" and r["source"] == "care"]
    nodes = 0
    for r in conn.execute("SELECT done_at FROM tree_nodes WHERE state = 'done' AND done_at IS NOT NULL"):
        at = parse_local(r["done_at"])
        if at and start <= (at - timedelta(hours=dsh)).date() <= end:
            nodes += 1
    quests = 0
    for r in conn.execute("SELECT done_at FROM tasks WHERE is_done = 1 AND done_at IS NOT NULL"):
        at = parse_local(r["done_at"])
        if at and start <= (at - timedelta(hours=dsh)).date() <= end:
            quests += 1
    weeks = conn.execute("SELECT w.*, c.is_vitality FROM weeks w JOIN champions c ON c.id = w.champion_id "
                         "WHERE w.week_start >= ? AND w.week_start <= ?",
                         (week_start_of(start).isoformat(), end.isoformat())).fetchall()
    return {"champs": champs, "matches": matches, "ledger": ledger, "care": care, "nodes": nodes,
            "quests": quests, "weeks": weeks}


def _hours(minutes: float) -> float:
    return round(minutes / 60.0, 1)


def _best_hours(matches: List[Dict[str, Any]]) -> Tuple[Optional[int], List[int]]:
    tod = [0] * 24
    for m in matches:
        tod[m["_local"].hour] += m["duration_minutes"]
    if not any(tod):
        return None, tod
    best = max(range(24), key=lambda h: tod[h] + tod[(h + 1) % 24])
    return best, tod


def _longest_weekly_streak(weeks_rows, champ_ids: List[str]) -> int:
    best = 0
    for cid in champ_ids:
        recs = [{"week_start": date.fromisoformat(w["week_start"]), "goal_met": bool(w["goal_met"]),
                 "is_frozen": bool(w["frozen"])} for w in sorted(weeks_rows, key=lambda x: x["week_start"])
                if w["champion_id"] == cid and not w["in_progress"]]
        best = max(best, compute_weekly_streaks(recs).best_streak)
    return best


def generate_season_recap(season_num: int, year: int, db_path: Optional[str] = None) -> Dict[str, Any]:
    """Level 3 Season Recap: 8 story cards with real numbers (section 4l)."""
    rules = load_rules()
    texts = _texts()
    cfg = next((s for s in rules["seasons"] if int(s["season"]) == season_num), rules["seasons"][0])
    start = date(year, cfg["start_month"], cfg["start_day"])
    end = date(year, cfg["end_month"], cfg["end_day"])
    skey = f"{year}-S{season_num}"
    conn = init_db(db_path)
    data = _range_data(conn, start, end)
    matches = data["matches"]
    champs = data["champs"]

    total_min = sum(m["duration_minutes"] for m in matches)
    by_champ: Dict[str, int] = defaultdict(int)
    for m in matches:
        by_champ[m["champion_id"]] += m["duration_minutes"]
    top = max(by_champ.items(), key=lambda x: x[1]) if by_champ else None

    ranks = []
    for r in conn.execute("SELECT * FROM season_results WHERE season_key = ?", (skey,)):
        c = champs.get(r["champion_id"])
        if not c or c["is_vitality"]:
            continue
        rp = season_rank(conn, c["id"], r["final_lp"], r["end_streak"], skey)
        ranks.append({"champion_id": c["id"], "name": c["name"], "color": c["color"], "rank": rp["display_name"],
                      "tier": rp["crest_tier"], "lp": r["final_lp"]})
    ranks.sort(key=lambda x: -x["lp"])

    week_min: Dict[date, int] = defaultdict(int)
    for m in matches:
        week_min[week_start_of(m["_day"])] += m["duration_minutes"]
    best_week = max(week_min.items(), key=lambda x: x[1]) if week_min else None
    longest = _longest_weekly_streak(data["weeks"], [cid for cid, c in champs.items() if not c["is_vitality"]])

    cp = sum(r["points"] for r in data["care"])
    balanced = sum(1 for w in data["weeks"] if w["is_vitality"] and w["goal_met"] and not w["in_progress"])
    rest_days = sum(1 for r in data["care"] if r["note"] == "planned_rest_day")
    best_h, tod = _best_hours(matches)

    from core.stats import play_style_for_range
    style = play_style_for_range(conn, start, min(end, to_logical_day(now_utc())))["label"]
    conn.close()

    theme = cfg["theme"]
    cards = [
        {"card_number": 1, "title": _t(texts, "season_1_title", "Season Summary"),
         "stat": f"{_hours(total_min)}h",
         "subtitle": _t(texts, "season_1_sub", "{matches} matches won in Season {n}: {theme}",
                        matches=len(matches), n=season_num, theme=theme), "visual": "trophy"},
        {"card_number": 2, "title": _t(texts, "season_2_title", "Top Champion"),
         "stat": champs[top[0]]["name"] if top else "None",
         "subtitle": _t(texts, "season_2_sub", "{hours} hours on {name}", hours=_hours(top[1]) if top else 0,
                        name=champs[top[0]]["name"] if top else "no Champion"), "visual": "champion",
         "color": champs[top[0]]["color"] if top else None},
        {"card_number": 3, "title": _t(texts, "season_3_title", "Final Ranks"),
         "stat": ranks[0]["rank"] if ranks else "Iron IV",
         "subtitle": _t(texts, "season_3_sub", "Your final rank for each Champion"), "visual": "crest",
         "ranks": ranks, "tier": ranks[0]["tier"] if ranks else "Iron"},
        {"card_number": 4, "title": _t(texts, "season_4_title", "Best Week & Streak"),
         "stat": f"{_hours(best_week[1]) if best_week else 0}h",
         "subtitle": _t(texts, "season_4_sub", "Best week: {week}. Longest weekly streak: {streak} weeks.",
                        week=best_week[0].strftime("%b %d") if best_week else "none", streak=longest),
         "visual": "flame"},
        {"card_number": 5, "title": _t(texts, "season_5_title", "Skill Tree Progress"),
         "stat": f"{data['nodes']} nodes",
         "subtitle": _t(texts, "season_5_sub", "{quests} quests done", quests=data["quests"]), "visual": "tree"},
        {"card_number": 6, "title": _t(texts, "season_6_title", "Vitality & Self-Care"), "stat": f"{cp} CP",
         "subtitle": _t(texts, "season_6_sub", "{balanced} Balanced Weeks, {rest} rest days",
                        balanced=balanced, rest=rest_days), "visual": "vitality"},
        {"card_number": 7, "title": _t(texts, "season_7_title", "Best Working Hours"),
         "stat": f"{best_h:02d}:00–{(best_h + 2) % 24:02d}:00" if best_h is not None else "—",
         "subtitle": _t(texts, "season_7_sub", "Your most focused 2 hours"), "visual": "clock",
         "time_of_day": tod},
        {"card_number": 8, "title": _t(texts, "season_8_title", "Play Style & Roster Plan"), "stat": style,
         "subtitle": _t(texts, "season_8_sub", "Keep, bench, or retire each Champion for next season?"),
         "visual": "summary"},
    ]
    return {"season_number": season_num, "year": year, "season_key": skey, "theme": theme,
            "start_date": start.isoformat(), "end_date": end.isoformat(), "cards": cards}


def generate_year_wrapped(year: int, db_path: Optional[str] = None) -> Dict[str, Any]:
    """Level 4 Year Wrapped: 12 story cards that join all 3 seasons (section 4l)."""
    rules = load_rules()
    texts = _texts()
    start, end = date(year, 1, 1), date(year, 12, 31)
    conn = init_db(db_path)
    data = _range_data(conn, start, end)
    matches = data["matches"]
    champs = data["champs"]
    total_min = sum(m["duration_minutes"] for m in matches)
    hours = _hours(total_min)
    books = max(0, round(hours / 6.0))

    weeks_active = len({week_start_of(m["_day"]) for m in matches})
    by_champ: Dict[str, int] = defaultdict(int)
    for m in matches:
        by_champ[m["champion_id"]] += m["duration_minutes"]
    top3 = sorted(by_champ.items(), key=lambda x: -x[1])[:3]

    journey = []
    peak = None
    for cid, c in champs.items():
        if c["is_vitality"]:
            continue
        steps = []
        for n in (1, 2, 3):
            r = conn.execute("SELECT final_lp, end_streak FROM season_results WHERE champion_id = ? AND season_key = ?",
                             (cid, f"{year}-S{n}")).fetchone()
            if r:
                rp = season_rank(conn, cid, r["final_lp"], r["end_streak"], f"{year}-S{n}")
                steps.append({"season": n, "rank": rp["display_name"], "tier": rp["crest_tier"]})
                if peak is None or r["final_lp"] > peak["lp"]:
                    peak = {"name": c["name"], "rank": rp["display_name"], "tier": rp["crest_tier"],
                            "lp": r["final_lp"], "season": n}
            else:
                steps.append({"season": n, "rank": None, "tier": None})
        if any(s["rank"] for s in steps):
            journey.append({"champion_id": cid, "name": c["name"], "color": c["color"], "steps": steps})

    win_days = {m["_day"] for m in matches}
    busy = set()
    for r in conn.execute("SELECT date FROM busy_days"):
        try:
            busy.add(date.fromisoformat(r["date"]))
        except ValueError:
            pass
    longest_daily = compute_daily_streaks(win_days, busy, min(end, to_logical_day(now_utc()))).best_streak if win_days else 0
    longest_weekly = _longest_weekly_streak(data["weeks"], [cid for cid, c in champs.items() if not c["is_vitality"]])

    month_min: Dict[int, int] = defaultdict(int)
    for m in matches:
        month_min[m["_day"].month] += m["duration_minutes"]
    months_with_data = {mo: v for mo, v in month_min.items()}
    busiest = max(months_with_data.items(), key=lambda x: x[1])[0] if months_with_data else None
    last_month = min(12, to_logical_day(now_utc()).month) if year == to_logical_day(now_utc()).year else 12
    quiet_candidates = {mo: month_min.get(mo, 0) for mo in range(1, last_month + 1)}
    quietest = min(quiet_candidates.items(), key=lambda x: x[1])[0] if quiet_candidates else None

    best_h, tod = _best_hours(matches)
    weekday_min = [0] * 7
    for m in matches:
        weekday_min[m["_day"].weekday()] += m["duration_minutes"]
    best_weekday = max(range(7), key=lambda i: weekday_min[i]) if any(weekday_min) else None

    cp = sum(r["points"] for r in data["care"])
    runs = sum(1 for r in data["care"] if r["note"] == "workout_or_run")
    rest_days = sum(1 for r in data["care"] if r["note"] == "planned_rest_day")
    balanced = sum(1 for w in data["weeks"] if w["is_vitality"] and w["goal_met"] and not w["in_progress"])

    banked = Counter()
    for m in matches:
        if m["outcome"] == "shipped":
            banked[champs[m["champion_id"]]["banked_section"]] += 1

    from core.stats import play_style_for_range
    style = play_style_for_range(conn, start, min(end, to_logical_day(now_utc())))["label"]
    goal_row = conn.execute("SELECT value FROM settings WHERE key = 'year_goal'").fetchone()
    conn.close()

    month_name = lambda mo: date(year, mo, 1).strftime("%B") if mo else "none"
    weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    cards = [
        {"card_number": 1, "title": _t(texts, "year_1_title", "A Year of Focus"), "stat": f"{hours}h",
         "subtitle": _t(texts, "year_1_sub", "= {books} books' worth of reading time", books=books), "visual": "books"},
        {"card_number": 2, "title": _t(texts, "year_2_title", "Weeks Active"), "stat": f"{weeks_active}/52",
         "subtitle": _t(texts, "year_2_sub", "Weeks with at least one win"), "visual": "calendar"},
        {"card_number": 3, "title": _t(texts, "year_3_title", "Top Champions"),
         "stat": champs[top3[0][0]]["name"] if top3 else "None",
         "subtitle": ", ".join(f"{champs[c]['name']} {_hours(mn)}h" for c, mn in top3) or _t(texts, "none", "No matches yet"),
         "visual": "champion", "top": [{"name": champs[c]["name"], "color": champs[c]["color"], "hours": _hours(mn)}
                                      for c, mn in top3]},
        {"card_number": 4, "title": _t(texts, "year_4_title", "Rank Journey"), "stat": f"{len(journey)} Champions",
         "subtitle": _t(texts, "year_4_sub", "Final rank in Seasons 1, 2, and 3"), "visual": "journey",
         "journey": journey},
        {"card_number": 5, "title": _t(texts, "year_5_title", "Peak Moment"),
         "stat": peak["rank"] if peak else "Iron IV",
         "subtitle": _t(texts, "year_5_sub", "{name}, Season {season}", name=peak["name"], season=peak["season"])
         if peak else _t(texts, "none", "No matches yet"), "visual": "apex", "tier": peak["tier"] if peak else "Iron"},
        {"card_number": 6, "title": _t(texts, "year_6_title", "Longest Streaks"), "stat": f"{longest_weekly} weeks",
         "subtitle": _t(texts, "year_6_sub", "Longest daily streak: {days} days", days=longest_daily),
         "visual": "flame"},
        {"card_number": 7, "title": _t(texts, "year_7_title", "Busiest & Quietest Months"),
         "stat": month_name(busiest),
         "subtitle": _t(texts, "year_7_sub", "Quietest month: {month}", month=month_name(quietest)),
         "visual": "seasons"},
        {"card_number": 8, "title": _t(texts, "year_8_title", "Best Time"),
         "stat": f"{best_h:02d}:00–{(best_h + 2) % 24:02d}:00" if best_h is not None else "—",
         "subtitle": _t(texts, "year_8_sub", "Best weekday: {day}",
                        day=weekdays[best_weekday] if best_weekday is not None else "none"),
         "visual": "clock", "time_of_day": tod},
        {"card_number": 9, "title": _t(texts, "year_9_title", "Vitality Year"), "stat": f"{cp} CP",
         "subtitle": _t(texts, "year_9_sub", "{runs} runs, {rest} rest days, {balanced} Balanced Weeks",
                        runs=runs, rest=rest_days, balanced=balanced), "visual": "vitality"},
        {"card_number": 10, "title": _t(texts, "year_10_title", "Banked in Obsidian"),
         "stat": f"{sum(banked.values())} lines",
         "subtitle": " · ".join(f"{k} {v}" for k, v in sorted(banked.items())) or _t(texts, "none", "No lines yet"),
         "visual": "banked"},
        {"card_number": 11, "title": _t(texts, "year_11_title", "Year Play Style"), "stat": style,
         "subtitle": _t(texts, "year_11_sub", "Your play style this year"), "visual": "style"},
        {"card_number": 12, "title": _t(texts, "year_12_title", "One Goal for Next Year"),
         "stat": (goal_row["value"] if goal_row and goal_row["value"] else _t(texts, "year_12_stat", "Your goal")),
         "subtitle": _t(texts, "year_12_sub", "Write one line. It shows on Home all January."), "visual": "goal",
         "input": "year_goal"},
    ]
    return {"year": year, "total_focus_hours": hours, "cards": cards}


def check_and_apply_season_transition(current_date: Optional[date] = None, events_dir: Optional[str] = None,
                                      db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    At the first launch in a new season: save a frozen Season Recap (and the
    Year Wrapped on January 1) before anything else, then mark the season as
    processed. Running it again in the same season does nothing (idempotent).
    The ledger applies the carry-over LP and placements by itself.
    """
    if current_date is None:
        current_date = to_logical_day(now_utc())
    rules = load_rules()
    conn = init_db(db_path)
    key = season_key(current_date, rules)
    row = conn.execute("SELECT value FROM settings WHERE key = 'last_processed_season'").fetchone()
    last = row["value"] if row else None
    if last == key:
        conn.close()
        return {"transition_occurred": False, "season": key}

    cur_num = season_number(current_date, rules)
    start, _ = season_bounds(current_date, rules)
    prior_day = start - timedelta(days=1)
    prior_num, prior_year = season_number(prior_day, rules), prior_day.year
    conn.close()

    first_run = last is None
    snapshot_id = f"snap_s{prior_num}_{prior_year}"
    recap = generate_season_recap(prior_num, prior_year, db_path=db_path)
    conn = init_db(db_path)
    with conn:
        conn.execute("""INSERT OR REPLACE INTO season_snapshots (id, season_number, year, theme, snapshot_data, created_at)
                        VALUES (?, ?, ?, ?, ?, ?)""",
                     (snapshot_id, prior_num, prior_year, recap["theme"], json.dumps(recap), now_utc().isoformat()))
    conn.close()
    if cur_num == 1:
        wrapped = generate_year_wrapped(prior_year, db_path=db_path)
        conn = init_db(db_path)
        with conn:
            conn.execute("INSERT OR REPLACE INTO year_snapshots (id, year, snapshot_data, created_at) VALUES (?, ?, ?, ?)",
                         (f"wrapped_{prior_year}", prior_year, json.dumps(wrapped), now_utc().isoformat()))
        conn.close()

    ev = create_event("settings_updated", {
        "last_processed_season": key,
        # A first install has no old season to show.
        "pending_recap": "" if first_run else f"{prior_year}-S{prior_num}",
    })
    append_event(ev, events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)
    return {"transition_occurred": True, "prior_season": f"{prior_year}-S{prior_num}",
            "new_season": {"number": cur_num, "year": current_date.year,
                           "theme": next(s["theme"] for s in rules["seasons"] if int(s["season"]) == cur_num)},
            "snapshot_id": snapshot_id, "first_run": first_run}


def get_unlocks_status(db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Section 4o: calendar unlocks inside the season (they need at least 1 win
    in the season) and lifetime milestone unlocks by focus hours.
    """
    rules = load_rules()
    dsh = rules.get("day_start_hour", 4)
    today = to_logical_day(now_utc())
    s_start, s_end = season_bounds(today, rules)
    week_no = season_week_number(today, rules)
    conn = init_db(db_path)
    total_min = 0
    season_wins = 0
    for r in conn.execute("SELECT duration_minutes, start_time FROM matches WHERE is_win = 1"):
        total_min += r["duration_minutes"]
        st = parse_local(r["start_time"])
        if st and s_start <= (st - timedelta(hours=dsh)).date() <= s_end:
            season_wins += 1
    event_nodes = 0
    ucfg = rules.get("unlocks", {})
    event = next((w for w in ucfg.get("season_weeks", []) if w["kind"] == "event"), None)
    if event:
        ev_start = s_start + timedelta(days=7 * (event["week"] - 1))
        ev_end = ev_start + timedelta(days=7 * event.get("length_weeks", 2) - 1)
        for r in conn.execute("SELECT done_at FROM tree_nodes WHERE state = 'done' AND done_at IS NOT NULL"):
            at = parse_local(r["done_at"])
            if at and ev_start <= (at - timedelta(hours=dsh)).date() <= ev_end:
                event_nodes += 1
    conn.close()

    total_hours = _hours(total_min)
    needs_win = ucfg.get("requires_win_in_season", True)
    calendar = []
    for w in ucfg.get("season_weeks", []):
        date_open = s_start + timedelta(days=7 * (w["week"] - 1))
        reached = week_no >= w["week"]
        calendar.append({**w, "date": date_open.isoformat(), "reached": reached,
                         "unlocked": reached and (season_wins > 0 or not needs_win)})
    milestones = []
    for m in ucfg.get("milestones", []) or [{"hours": h, "id": f"gem_{h}", "kind": "crest_gem"}
                                             for h in rules.get("milestone_unlock_hours", [])]:
        milestones.append({**m, "unlocked": total_hours >= m["hours"],
                           "progress_pct": min(100, round(total_hours / m["hours"] * 100)) if m["hours"] else 100,
                           "title": f"{m['hours']}h"})
    return {
        "lifetime_hours": total_hours,
        "season_week": week_no,
        "season_wins": season_wins,
        "season_start": s_start.isoformat(),
        "season_end": s_end.isoformat(),
        "calendar": calendar,
        "event_badges": event_nodes,
        "milestones": milestones,
        "themes": rules.get("seasons", []),
    }
