"""
State and Query Aggregator for Habit Arena.
Calculates real-time ranks, marks, streaks, balance, and quests from SQLite and event log.
"""

from datetime import datetime, timezone, date, timedelta
from typing import Dict, Any, List, Optional
import sqlite3
import json

from core.database import get_db_path, init_db
from core.events import rebuild_database
from core.scoring import load_rules, calculate_rank, calculate_mastery, score_match, RankInfo
from core.streaks import to_logical_day, to_logical_week_start, compute_daily_streaks, compute_weekly_streaks, calculate_effective_weekly_goal
from core.seasons import get_season_for_date
from core.guards import is_in_prime_hours, is_champion_inactive_10d
from core.vitality import check_overload_condition
from core.stats import is_checkup_open
from core.deadlines import get_active_clash_info, is_in_recovery_week, get_deadlines_summary


def get_current_app_state(db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Computes full live state for the frontend.
    """
    # Ensure DB is up to date with any newly written events
    rebuild_database(db_path=db_path)

    conn = init_db(db_path)
    now_utc = datetime.now(timezone.utc)
    today_logical = to_logical_day(now_utc)
    week_start_logical = to_logical_week_start(now_utc)
    current_season = get_season_for_date(today_logical)
    rules = load_rules()

    # 1. Fetch settings and busy days
    settings_rows = conn.execute("SELECT key, value FROM settings").fetchall()
    settings_dict = {r["key"]: r["value"] for r in settings_rows}
    shift = settings_dict.get("shift", "morning")
    low_decision_mode = (settings_dict.get("low_decision_mode", "false").lower() == "true")
    last_shutdown_note = settings_dict.get("last_shutdown_note", "")
    pinned_checkup_raw = settings_dict.get("pinned_checkup")
    pinned_checkup = None
    if pinned_checkup_raw:
        try:
            pinned_checkup = json.loads(pinned_checkup_raw)
        except Exception:
            pass
    prime_active = is_in_prime_hours(datetime.now(), shift=shift)

    busy_days_rows = conn.execute("SELECT date FROM busy_days").fetchall()
    busy_dates = {date.fromisoformat(r["date"]) for r in busy_days_rows}

    # Fetch tree nodes
    tree_nodes_rows = conn.execute("""
    SELECT id, champion_id, branch_name, parent_id, title, state, order_index, created_at, done_at
    FROM tree_nodes
    ORDER BY order_index ASC
    """).fetchall()

    # 2. Fetch all finished matches
    matches_rows = conn.execute("""
    SELECT id, champion_id, start_time, end_time, duration_minutes, outcome, note, blocker_note, lp_earned, is_win, created_at
    FROM matches
    ORDER BY created_at DESC
    """).fetchall()

    # Pre-aggregate matches by champion and by date
    all_win_dates = []
    champion_matches: Dict[str, List[sqlite3.Row]] = {}
    champion_today_wins: Dict[str, int] = {}
    daily_focus_minutes_today = 0
    weekly_lp_total = 0

    for m in matches_rows:
        cid = m["champion_id"]
        champion_matches.setdefault(cid, []).append(m)

        try:
            m_time_str = m["end_time"] if m["end_time"] else m["start_time"]
            m_dt = datetime.fromisoformat(m_time_str)
            m_logical_day = to_logical_day(m_dt)
            m_logical_week = to_logical_week_start(m_dt)
        except Exception:
            continue

        if m["is_win"]:
            all_win_dates.append(m_logical_day)
            if m_logical_day == today_logical:
                champion_today_wins[cid] = champion_today_wins.get(cid, 0) + 1
                daily_focus_minutes_today += m["duration_minutes"]

            if m_logical_week == week_start_logical:
                weekly_lp_total += m["lp_earned"]

    # 3. Overall Daily Streak
    daily_streak_res = compute_daily_streaks(all_win_dates, busy_dates, today_logical)

    # 4. Care Actions & Balance Meter
    care_rows = conn.execute("""
    SELECT id, action_type, cp_earned, created_at
    FROM care_actions
    ORDER BY created_at DESC
    """).fetchall()

    weekly_cp_total = 0
    today_cp_total = 0

    for c in care_rows:
        try:
            c_dt = datetime.fromisoformat(c["created_at"])
            c_logical_day = to_logical_day(c_dt)
            c_logical_week = to_logical_week_start(c_dt)
        except Exception:
            continue

        if c_logical_week == week_start_logical:
            weekly_cp_total += c["cp_earned"]
        if c_logical_day == today_logical:
            today_cp_total += c["cp_earned"]

    # Balance calculation
    total_points = weekly_lp_total + weekly_cp_total
    cp_percent = (weekly_cp_total / total_points * 100.0) if total_points > 0 else 0.0
    is_balanced_week = cp_percent >= rules["balance"]["balanced_week_min_cp_percent"]

    # Overload detection (Section 4i): CP share < 15% for 2 weeks in a row
    past_weeks_lp: Dict[date, int] = {}
    for m in matches_rows:
        try:
            m_time_str = m["end_time"] if m["end_time"] else m["start_time"]
            m_dt = datetime.fromisoformat(m_time_str)
            w = to_logical_week_start(m_dt)
            past_weeks_lp[w] = past_weeks_lp.get(w, 0) + m["lp_earned"]
        except Exception:
            pass

    past_weeks_cp: Dict[date, int] = {}
    for c in care_rows:
        try:
            c_dt = datetime.fromisoformat(c["created_at"])
            w = to_logical_week_start(c_dt)
            past_weeks_cp[w] = past_weeks_cp.get(w, 0) + c["cp_earned"]
        except Exception:
            pass

    w1 = week_start_logical - timedelta(days=7)
    w2 = week_start_logical - timedelta(days=14)
    past_two_weeks = [
        {"lp": past_weeks_lp.get(w2, 0), "cp": past_weeks_cp.get(w2, 0)},
        {"lp": past_weeks_lp.get(w1, 0), "cp": past_weeks_cp.get(w1, 0)},
    ]
    is_overloaded = check_overload_condition(past_two_weeks)
    if today_logical in busy_dates:
        is_overloaded = False

    # 5. Champions Aggregation
    active_clash = get_active_clash_info(db_path=db_path)
    in_recovery = is_in_recovery_week(db_path=db_path)

    # Busy days in current logical week
    busy_days_this_week = 0
    for b in busy_dates:
        if week_start_logical <= b < (week_start_logical + timedelta(days=7)):
            busy_days_this_week += 1
    free_days_this_week = max(1, 7 - busy_days_this_week)

    champions_rows = conn.execute("""
    SELECT id, name, role, mode, is_benched, banked_section, weekly_goal, default_duration, color, icon, created_at, is_vitality, is_retired
    FROM champions
    WHERE is_retired = 0
    ORDER BY is_vitality DESC, is_benched ASC, created_at ASC
    """).fetchall()

    champions_data = []
    active_champions_count = 0

    for champ in champions_rows:
        cid = champ["id"]
        is_vitality = bool(champ["is_vitality"])
        is_benched = bool(champ["is_benched"])

        if not is_vitality and not is_benched:
            active_champions_count += 1

        c_matches = champion_matches.get(cid, [])
        season_start_iso = current_season.start_date.isoformat()

        # Season LP & Total Minutes
        season_lp = 0
        total_lifetime_minutes = 0
        weeks_activity: Dict[date, int] = {}
        stuck_notes: List[str] = []

        for m in c_matches:
            dur = m["duration_minutes"]
            total_lifetime_minutes += dur
            if m["blocker_note"]:
                stuck_notes.append(m["blocker_note"])

            try:
                m_time_str = m["end_time"] if m["end_time"] else m["start_time"]
                m_dt = datetime.fromisoformat(m_time_str)
                if m_dt.date() >= current_season.start_date:
                    season_lp += m["lp_earned"]
                m_week = to_logical_week_start(m_dt)
                if m["is_win"]:
                    weeks_activity[m_week] = weeks_activity.get(m_week, 0) + 1
            except Exception:
                pass

        # Calculate weekly streak for this champion
        is_clash = bool(active_clash and cid == active_clash["champion_id"])
        is_frozen = bool(active_clash and not is_clash and not is_vitality and not is_benched)

        effective_goal = calculate_effective_weekly_goal(
            champ["weekly_goal"],
            free_days=free_days_this_week,
            is_clash_recovery=in_recovery
        )
        # Collect weeks
        weekly_records = []
        if weeks_activity:
            sorted_weeks = sorted(weeks_activity.keys())
            start_wk = sorted_weeks[0]
            cur_wk = start_wk
            while cur_wk <= week_start_logical:
                w_wins = weeks_activity.get(cur_wk, 0)
                is_met = w_wins >= effective_goal
                weekly_records.append({
                    "week_start": cur_wk,
                    "goal_met": is_met,
                    "is_frozen": False
                })
                cur_wk += timedelta(days=7)

        weekly_streak_res = compute_weekly_streaks(weekly_records)

        # Calculate Rank and Mastery
        # For Vitality, season LP = total CP
        calc_lp = season_lp if not is_vitality else weekly_cp_total
        rank_info = calculate_rank(calc_lp, current_weekly_streak=weekly_streak_res.current_streak)
        mastery_level = calculate_mastery(total_lifetime_minutes)

        # Inactivity check (10 days)
        last_match_dt = None
        if c_matches:
            try:
                last_match_dt = datetime.fromisoformat(c_matches[0]["start_time"]).replace(tzinfo=None)
            except Exception:
                pass
        is_inactive_10d = is_champion_inactive_10d(last_match_dt, now_utc.replace(tzinfo=None))

        # Champion tree nodes grouped by branch
        c_nodes = [dict(n) for n in tree_nodes_rows if n["champion_id"] == cid]
        branches_dict: Dict[str, List[dict]] = {}
        for n in c_nodes:
            branches_dict.setdefault(n["branch_name"], []).append(n)

        wins_this_week = weeks_activity.get(week_start_logical, 0)

        champions_data.append({
            "id": cid,
            "name": champ["name"],
            "role": champ["role"],
            "mode": champ["mode"],
            "is_benched": is_benched,
            "is_vitality": is_vitality,
            "is_clash": is_clash,
            "is_frozen": is_frozen,
            "is_inactive_10d": is_inactive_10d,
            "banked_section": champ["banked_section"],
            "weekly_goal": champ["weekly_goal"],
            "effective_weekly_goal": effective_goal,
            "wins_this_week": wins_this_week,
            "default_duration": champ["default_duration"],
            "color": champ["color"],
            "icon": champ["icon"],
            "season_lp": calc_lp,
            "total_hours": round(total_lifetime_minutes / 60.0, 1),
            "mastery_level": mastery_level,
            "rank": {
                "tier": rank_info.tier,
                "division": rank_info.division,
                "marks": rank_info.marks,
                "marks_total": rank_info.marks_total,
                "display_name": rank_info.display_name,
                "sub_label": rank_info.sub_label,
                "is_apex": rank_info.is_apex,
                "is_master_ready": rank_info.is_master_ready,
                "lp_above_tier": rank_info.lp_above_tier,
                "crest_tier": rank_info.crest_tier
            },
            "weekly_streak": {
                "current": weekly_streak_res.current_streak,
                "best": weekly_streak_res.best_streak,
                "status_message": weekly_streak_res.status_message
            },
            "today_wins": champion_today_wins.get(cid, 0),
            "stuck_blockers": stuck_notes[:5],
            "branches": branches_dict,
            "tree_nodes": c_nodes
        })

    # 6. Tasks / Today View
    tasks_rows = conn.execute("""
    SELECT t.id, t.champion_id, t.title, t.size, t.priority, t.due_date, t.is_done, t.is_main_quest, t.physical_action,
           c.name as champion_name, c.color as champion_color, c.icon as champion_icon
    FROM tasks t
    JOIN champions c ON t.champion_id = c.id
    WHERE t.is_done = 0
    ORDER BY t.is_main_quest DESC, t.due_date ASC, t.priority DESC, t.created_at ASC
    """).fetchall()

    tasks_data = [dict(t) for t in tasks_rows]

    # 7. Recent Matches
    recent_matches = []
    for m in matches_rows[:15]:
        c_row = conn.execute("SELECT name, color FROM champions WHERE id = ?", (m["champion_id"],)).fetchone()
        recent_matches.append({
            "id": m["id"],
            "champion_id": m["champion_id"],
            "champion_name": c_row["name"] if c_row else "Unknown",
            "champion_color": c_row["color"] if c_row else "#C8AA6E",
            "start_time": m["start_time"],
            "end_time": m["end_time"],
            "duration_minutes": m["duration_minutes"],
            "outcome": m["outcome"],
            "lp_earned": m["lp_earned"],
            "is_win": bool(m["is_win"]),
            "note": m["note"] or "",
            "blocker_note": m["blocker_note"] or ""
        })

    lifetime_lp_all = sum(m["lp_earned"] for m in matches_rows)
    lifetime_cp_all = sum(c["cp_earned"] for c in care_rows)
    account_level = (lifetime_lp_all + lifetime_cp_all) // 100 + 1

    visible_quests = tasks_data[:1] if low_decision_mode else tasks_data[:4]

    # Sort champions: if Clash active, Clash champion first
    if active_clash:
        champions_data.sort(key=lambda c: (0 if c["id"] == active_clash["champion_id"] else (1 if not c["is_benched"] else 2)))

    daily_focus_limit_hours = (
        rules["limits"]["daily_focus_hours_limit_clash"]
        if active_clash else rules["limits"]["daily_focus_hours_limit"]
    )

    deadlines_summary = get_deadlines_summary(db_path=db_path)

    conn.close()

    return {
        "account_level": account_level,
        "account_points": lifetime_lp_all + lifetime_cp_all,
        "is_prime_hours": prime_active,
        "shift": shift,
        "low_decision_mode": low_decision_mode,
        "last_shutdown_note": last_shutdown_note,
        "pinned_checkup": pinned_checkup,
        "is_checkup_ready": is_checkup_open(),
        "clash": active_clash,
        "is_recovery_week": in_recovery,
        "deadlines": deadlines_summary,
        "busy_days": [d.isoformat() for d in sorted(busy_dates)],
        "season": {
            "number": current_season.season_number,
            "theme": current_season.theme,
            "accent": current_season.accent,
            "start_date": current_season.start_date.isoformat(),
            "end_date": current_season.end_date.isoformat(),
        },
        "daily_streak": {
            "current": daily_streak_res.current_streak,
            "best": daily_streak_res.best_streak,
            "total_wins": daily_streak_res.total_wins,
            "shields_available": daily_streak_res.shields_available,
            "shields_used": daily_streak_res.shields_used_total,
            "is_active_today": daily_streak_res.is_streak_active_today,
            "status_message": daily_streak_res.status_message
        },
        "balance": {
            "weekly_lp": weekly_lp_total,
            "weekly_cp": weekly_cp_total,
            "cp_percent": round(cp_percent, 1),
            "target_cp_percent": rules["balance"]["target_cp_percent"],
            "is_balanced_week": is_balanced_week,
            "today_cp": today_cp_total,
            "daily_cp_cap": rules["limits"]["max_daily_cp"],
            "overload_warning": is_overloaded
        },
        "focus": {
            "today_minutes": daily_focus_minutes_today,
            "daily_limit_hours": daily_focus_limit_hours,
            "daily_limit_minutes": int(daily_focus_limit_hours * 60)
        },
        "active_champions_count": active_champions_count,
        "max_active_champions": rules["limits"]["max_active_champions"],
        "champions": champions_data,
        "today_quests": visible_quests,
        "recent_matches": recent_matches,
    }
