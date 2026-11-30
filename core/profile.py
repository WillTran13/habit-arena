"""
Champion profile and season history (sections 4d, 4f, 5).
Read-only views built from the ledger and the raw tables.
"""

import json
from collections import defaultdict
from datetime import date, timedelta
from typing import Any, Dict, List, Optional

from core.clock import now_utc, parse_local
from core.database import init_db
from core.queries import get_current_app_state
from core.proof import season_rank
from core.scoring import load_rules, rank_progress
from core.seasons_calc import parse_season_key, season_key
from core.streaks import to_logical_day, week_start_of


def champion_profile(champion_id: str) -> Optional[Dict[str, Any]]:
    state = get_current_app_state()
    champ = next((c for c in state["champions"] if c["id"] == champion_id), None)
    if champ is None:
        # A retired Champion: read only, with the rank it had on the day it retired.
        champ = next((c for c in state.get("retired_champions", []) if c["id"] == champion_id), None)
    conn = init_db()
    if champ is None:
        row = conn.execute("SELECT * FROM champions WHERE id = ?", (champion_id,)).fetchone()
        if row is None:
            conn.close()
            return None
        champ = {"id": row["id"], "name": row["name"], "color": row["color"], "icon": row["icon"],
                 "role": row["role"], "is_retired": bool(row["is_retired"]), "is_vitality": bool(row["is_vitality"]),
                 "rank": rank_progress(0), "tree_nodes": [], "branches": {}}
    rules = load_rules()
    dsh = rules.get("day_start_hour", 4)
    today = to_logical_day(now_utc())
    cur_week = week_start_of(today)
    skey = season_key(today, rules)

    matches = []
    day_minutes: Dict[date, int] = defaultdict(int)
    week_minutes: Dict[date, int] = defaultdict(int)
    blockers = []
    for r in conn.execute("""SELECT m.*, t.title AS task_title FROM matches m LEFT JOIN tasks t ON t.id = m.task_id
                             WHERE m.champion_id = ? ORDER BY m.start_time DESC""", (champion_id,)):
        st = parse_local(r["start_time"])
        if not st:
            continue
        d = (st - timedelta(hours=dsh)).date()
        if r["is_win"]:
            day_minutes[d] += r["duration_minutes"]
            week_minutes[week_start_of(d)] += r["duration_minutes"]
        if r["outcome"] == "stuck" and (r["blocker_note"] or "").strip():
            blockers.append({"date": d.isoformat(), "note": r["blocker_note"].strip()})
        if len(matches) < 60:
            matches.append({"id": r["id"], "date": d.isoformat(), "start": st.isoformat(timespec="minutes"),
                            "duration_minutes": r["duration_minutes"], "outcome": r["outcome"],
                            "lp": r["lp_earned"], "is_win": bool(r["is_win"]), "guard": r["guard"],
                            "note": r["note"] or "", "task_title": r["task_title"],
                            "breakdown": json.loads(r["lp_breakdown"] or "{}")})

    ledger = [dict(r) for r in conn.execute(
        "SELECT source, points, local_day, note, ref_id FROM lp_ledger WHERE champion_id = ? AND season_key = ? "
        "ORDER BY local_day DESC, id DESC", (champion_id, skey))]
    by_source: Dict[str, int] = defaultdict(int)
    for r in ledger:
        by_source[r["source"]] += r["points"]

    weeks = [dict(r) for r in conn.execute(
        "SELECT week_start, goal, wins, goal_met, frozen, in_progress FROM weeks WHERE champion_id = ? "
        "ORDER BY week_start DESC LIMIT 16", (champion_id,))]
    weeks.reverse()

    start = week_start_of(today - timedelta(days=7 * 25))
    heatmap = []
    d = start
    while d <= today:
        heatmap.append({"date": d.isoformat(), "minutes": day_minutes.get(d, 0)})
        d += timedelta(days=1)
    bars = []
    for i in range(11, -1, -1):
        wk = cur_week - timedelta(days=7 * i)
        bars.append({"week_start": wk.isoformat(), "label": f"{wk.strftime('%b')} {wk.day}",
                     "hours": round(week_minutes.get(wk, 0) / 60.0, 1)})

    seasons = []
    for r in conn.execute("SELECT * FROM season_results WHERE champion_id = ? ORDER BY season_key DESC", (champion_id,)):
        rp = season_rank(conn, champion_id, r["final_lp"], r["end_streak"], r["season_key"])
        seasons.append({"season_key": r["season_key"], "final_lp": r["final_lp"], "carry_lp": r["carry_lp"],
                        "rank": rp["display_name"], "tier": rp["crest_tier"], "activity": r["activity"],
                        "is_current": r["season_key"] == skey})

    hours = sum(day_minutes.values()) / 60.0 if day_minutes else 0.0
    mastery_path = [{"level": m["level"], "hours": m["hours"], "reached": hours >= m["hours"]}
                    for m in rules["mastery_levels"]]

    tasks = [dict(r) for r in conn.execute(
        "SELECT * FROM tasks WHERE champion_id = ? AND is_archived = 0 ORDER BY is_done ASC, "
        "is_main_quest DESC, CASE WHEN due_date IS NULL OR due_date = '' THEN 1 ELSE 0 END, due_date, created_at",
        (champion_id,))]
    quests_done = sum(1 for t in tasks if t["is_done"])
    conn.close()

    return {
        "champion": champ,
        "matches": matches,
        "ledger": ledger[:80],
        "lp_by_source": dict(by_source),
        "weeks": weeks,
        "heatmap": heatmap,
        "weekly_bars": bars,
        "blockers": blockers[:30],
        "seasons": seasons,
        "mastery_path": mastery_path,
        "lifetime_hours": round(hours, 1),
        "open_quests": [t for t in tasks if not t["is_done"]],
        "done_quests": [t for t in tasks if t["is_done"]][:20],
        "quests_done": quests_done,
        "deadlines": [d for d in state["deadlines"] if d["champion_id"] == champion_id],
    }


def season_history() -> Dict[str, Any]:
    """Season page: every past season with its frozen recap and each Champion's final rank."""
    rules = load_rules()
    today = to_logical_day(now_utc())
    cur = season_key(today, rules)
    conn = init_db()
    names = {r["id"]: dict(r) for r in conn.execute("SELECT id, name, color, is_vitality, is_retired FROM champions")}
    results: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    for r in conn.execute("SELECT * FROM season_results ORDER BY season_key DESC"):
        c = names.get(r["champion_id"])
        if not c or c["is_vitality"]:
            continue
        rp = season_rank(conn, c["id"], r["final_lp"], r["end_streak"], r["season_key"])
        results[r["season_key"]].append({"champion_id": c["id"], "name": c["name"], "color": c["color"],
                                         "final_lp": r["final_lp"], "rank": rp["display_name"],
                                         "tier": rp["crest_tier"], "carry_lp": r["carry_lp"],
                                         "activity": r["activity"]})
    snaps = {(r["season_number"], r["year"]): r["theme"] for r in conn.execute(
        "SELECT season_number, year, theme FROM season_snapshots")}
    wrapped = [r["year"] for r in conn.execute("SELECT year FROM year_snapshots ORDER BY year DESC")]
    pending = conn.execute("SELECT value FROM settings WHERE key = 'pending_recap'").fetchone()
    conn.close()

    seasons = []
    keys = set(results.keys()) | {f"{y}-S{n}" for (n, y) in snaps}
    for key in sorted(keys, reverse=True):
        year, num = parse_season_key(key)
        theme = next((s["theme"] for s in rules["seasons"] if int(s["season"]) == num), "")
        seasons.append({"key": key, "year": year, "number": num, "theme": theme, "is_current": key == cur,
                        "has_recap": (num, year) in snaps or key != cur,
                        "champions": sorted(results.get(key, []), key=lambda x: -x["final_lp"])})
    return {"current": cur, "seasons": seasons, "wrapped_years": wrapped,
            "pending_recap": pending["value"] if pending and pending["value"] else None}
