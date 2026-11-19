"""
Stats and Weekly Checkup Engine for Habit Arena.
Implements Level 1 Stats, Level 2 Weekly Recap, Play Style classification (Section 4l),
and the 4-step Weekly Checkup flow (Section 4p).
"""

from datetime import datetime, timezone, date, timedelta, time
from typing import Dict, Any, List, Optional
import json
import sqlite3
from collections import Counter

from core.database import init_db
from core.events import create_event, append_event, rebuild_database
from core.scoring import load_rules
from core.streaks import to_logical_day, to_logical_week_start
from core.seasons import get_season_for_date
from core.guards import is_in_prime_hours


def determine_play_style(
    weeks_active: int,
    weeks_goal_met: int,
    balanced_weeks: int,
    early_matches: int,
    late_matches: int,
    total_matches: int,
    champion_hours: Dict[str, float]
) -> str:
    """
    Classifies player's style based on data rules in Section 4l.
    If multiple labels match, the first match in this table wins.
    """
    # 1. The Marathoner: Weekly goal met in >= 80% of weeks
    if weeks_active > 0 and (weeks_goal_met / weeks_active) >= 0.80:
        return "The Marathoner"

    # 2. The Balanced Monk: Balanced Week in >= 60% of weeks
    if weeks_active > 0 and (balanced_weeks / weeks_active) >= 0.60:
        return "The Balanced Monk"

    # 3. The Early Riser: >= 50% of matches start before 10:00
    if total_matches > 0 and (early_matches / total_matches) >= 0.50:
        return "The Early Riser"

    # 4. The Night Owl: >= 50% of matches start after 20:00
    if total_matches > 0 and (late_matches / total_matches) >= 0.50:
        return "The Night Owl"

    # 5. The Specialist: One Champion has >= 60% of all hours
    total_hrs = sum(champion_hours.values())
    if total_hrs > 0:
        for h in champion_hours.values():
            if (h / total_hrs) >= 0.60:
                return "The Specialist"

    # 6. The Explorer: >= 4 Champions each have >= 10% of hours
    if total_hrs > 0:
        qualifying = sum(1 for h in champion_hours.values() if (h / total_hrs) >= 0.10)
        if qualifying >= 4:
            return "The Explorer"

    # 7. The Sprinter: Default fallback
    return "The Sprinter"


def is_checkup_open(now: Optional[datetime] = None) -> bool:
    """
    Checkup window opens Sunday 16:00 and closes Monday 23:59 local time.
    """
    if now is None:
        now = datetime.now()

    rules = load_rules()
    cfg = rules.get("checkup", {
        "open_weekday": 6,
        "open_hour": 16,
        "close_weekday": 0,
        "close_hour": 23,
        "close_minute": 59
    })

    wd = now.weekday()
    h = now.hour
    m = now.minute

    if wd == cfg.get("open_weekday", 6):
        return h >= cfg.get("open_hour", 16)
    elif wd == cfg.get("close_weekday", 0):
        c_h = cfg.get("close_hour", 23)
        c_m = cfg.get("close_minute", 59)
        return (h < c_h) or (h == c_h and m <= c_m)

    return False


def compute_stats_summary(
    period: str = "season",
    champion_id: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Level 1 Stats Page: Computes charts and metrics for given period and champion.
    Periods: week, month, season, year, all_time.
    """
    conn = init_db(db_path)
    now_utc = datetime.now(timezone.utc)
    today_logical = to_logical_day(now_utc)
    cur_week = to_logical_week_start(now_utc)
    cur_season = get_season_for_date(today_logical)

    # Date filter threshold
    min_date = None
    if period == "week":
        min_date = cur_week
    elif period == "month":
        min_date = today_logical - timedelta(days=30)
    elif period == "season":
        min_date = cur_season.start_date
    elif period == "year":
        min_date = date(today_logical.year, 1, 1)

    # Fetch matches
    match_query = "SELECT * FROM matches"
    params = []
    if champion_id:
        match_query += " WHERE champion_id = ?"
        params.append(champion_id)
    match_query += " ORDER BY start_time ASC"

    matches = conn.execute(match_query, params).fetchall()

    # Fetch care actions
    care_actions = conn.execute("SELECT * FROM care_actions ORDER BY created_at ASC").fetchall()

    # Fetch champions for name/color lookup and hours
    champ_rows = conn.execute("SELECT id, name, color, weekly_goal, is_benched, is_vitality FROM champions").fetchall()
    champs_map = {r["id"]: dict(r) for r in champ_rows}

    # Aggregate
    total_minutes = 0
    total_matches = 0
    wins_count = 0
    shipped_count = 0
    stuck_count = 0
    progress_count = 0
    total_lp = 0
    early_matches = 0
    late_matches = 0
    prime_matches = 0

    champion_minutes: Dict[str, int] = {}
    blockers: List[str] = []
    calendar_heatmap: Dict[str, int] = {}
    time_of_day: Dict[int, int] = {h: 0 for h in range(24)}
    weekly_minutes: Dict[date, int] = {}

    for m in matches:
        try:
            m_dt = datetime.fromisoformat(m["start_time"])
            m_day = to_logical_day(m_dt)
            m_week = to_logical_week_start(m_dt)
        except Exception:
            continue

        if min_date and m_day < min_date:
            continue

        total_matches += 1
        dur = m["duration_minutes"]
        total_minutes += dur
        total_lp += m["lp_earned"]
        cid = m["champion_id"]
        champion_minutes[cid] = champion_minutes.get(cid, 0) + dur

        # Daily & Weekly Heatmap
        day_str = m_day.isoformat()
        calendar_heatmap[day_str] = calendar_heatmap.get(day_str, 0) + dur
        weekly_minutes[m_week] = weekly_minutes.get(m_week, 0) + dur

        # Time of day
        h = m_dt.hour
        time_of_day[h] = time_of_day.get(h, 0) + dur
        if h < 10:
            early_matches += 1
        if h >= 20:
            late_matches += 1

        if is_in_prime_hours(m_dt):
            prime_matches += 1

        if m["is_win"]:
            wins_count += 1
        outcome = (m["outcome"] or "").lower()
        if outcome == "shipped":
            shipped_count += 1
        elif outcome == "stuck":
            stuck_count += 1
            if m["blocker_note"]:
                blockers.append(m["blocker_note"])
        elif outcome == "progress":
            progress_count += 1

    # Filter care actions by min_date
    total_cp = 0
    for c in care_actions:
        try:
            c_dt = datetime.fromisoformat(c["created_at"])
            c_day = to_logical_day(c_dt)
            if min_date and c_day < min_date:
                continue
            total_cp += c["cp_earned"]
        except Exception:
            pass

    # Balance
    total_pts = total_lp + total_cp
    cp_pct = (total_cp / total_pts * 100.0) if total_pts > 0 else 0.0

    # Weekly bars (last 12 weeks)
    weekly_bars = []
    for i in range(11, -1, -1):
        wk = cur_week - timedelta(days=7 * i)
        mins = weekly_minutes.get(wk, 0)
        weekly_bars.append({
            "week_start": wk.isoformat(),
            "hours": round(mins / 60.0, 1),
            "label": wk.strftime("%b %d")
        })

    # Play style
    champ_hours = {cid: round(m / 60.0, 1) for cid, m in champion_minutes.items()}
    play_style = determine_play_style(
        weeks_active=max(1, len(weekly_minutes)),
        weeks_goal_met=max(1, len(weekly_minutes) - 1),
        balanced_weeks=1 if cp_pct >= 25 else 0,
        early_matches=early_matches,
        late_matches=late_matches,
        total_matches=total_matches,
        champion_hours=champ_hours
    )

    ship_rate = round((shipped_count / wins_count * 100.0), 1) if wins_count > 0 else 0.0
    prime_rate = round((prime_matches / total_matches * 100.0), 1) if total_matches > 0 else 0.0

    # Top blockers counter
    top_blockers = [item for item, _ in Counter(blockers).most_common(5)]

    conn.close()

    return {
        "period": period,
        "total_focus_hours": round(total_minutes / 60.0, 1),
        "total_matches": total_matches,
        "wins_count": wins_count,
        "shipped_count": shipped_count,
        "progress_count": progress_count,
        "stuck_count": stuck_count,
        "ship_rate": ship_rate,
        "prime_time_hit_rate": prime_rate,
        "total_lp": total_lp,
        "total_cp": total_cp,
        "cp_percent": round(cp_pct, 1),
        "is_balanced_week": cp_pct >= 25.0,
        "top_blockers": top_blockers,
        "calendar_heatmap": calendar_heatmap,
        "weekly_bars": weekly_bars,
        "time_of_day": time_of_day,
        "play_style": play_style,
        "champion_hours": champ_hours
    }


def compute_weekly_recap(
    target_week: Optional[date] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Level 2 Weekly Recap for Step 1 of Weekly Checkup (Section 4l & 4p).
    """
    conn = init_db(db_path)
    now_utc = datetime.now(timezone.utc)
    if target_week is None:
        target_week = to_logical_week_start(now_utc)

    # 1. Fetch matches for this week and past 4 weeks
    four_weeks_ago = target_week - timedelta(days=28)
    matches = conn.execute("""
    SELECT m.*, c.name as champion_name, c.weekly_goal
    FROM matches m
    JOIN champions c ON m.champion_id = c.id
    WHERE m.start_time >= ?
    ORDER BY m.start_time ASC
    """, (four_weeks_ago.isoformat(),)).fetchall()

    care_actions = conn.execute("""
    SELECT * FROM care_actions WHERE created_at >= ?
    """, (four_weeks_ago.isoformat(),)).fetchall()

    # Collect stats for target week
    cur_minutes = 0
    cur_wins = 0
    cur_shipped = 0
    cur_lp = 0
    cur_prime = 0
    day_minutes: Dict[str, int] = {}
    champ_wins: Dict[str, int] = {}
    blockers: List[str] = []

    # 4-week trend tracker
    week_minutes_trend: Dict[date, int] = {target_week - timedelta(days=7*i): 0 for i in range(5)}

    for m in matches:
        try:
            m_dt = datetime.fromisoformat(m["start_time"])
            m_week = to_logical_week_start(m_dt)
            dur = m["duration_minutes"]
            week_minutes_trend[m_week] = week_minutes_trend.get(m_week, 0) + dur

            if m_week == target_week:
                cur_minutes += dur
                cur_lp += m["lp_earned"]
                day_name = m_dt.strftime("%A")
                day_minutes[day_name] = day_minutes.get(day_name, 0) + dur

                if is_in_prime_hours(m_dt):
                    cur_prime += 1

                if m["is_win"]:
                    cur_wins += 1
                    cid = m["champion_id"]
                    champ_wins[cid] = champ_wins.get(cid, 0) + 1

                outcome = (m["outcome"] or "").lower()
                if outcome == "shipped":
                    cur_shipped += 1
                elif outcome == "stuck" and m["blocker_note"]:
                    blockers.append(m["blocker_note"])
        except Exception:
            continue

    # Care points this week
    cur_cp = 0
    for c in care_actions:
        try:
            c_dt = datetime.fromisoformat(c["created_at"])
            if to_logical_week_start(c_dt) == target_week:
                cur_cp += c["cp_earned"]
        except Exception:
            pass

    # Balance
    tot_pts = cur_lp + cur_cp
    cp_pct = (cur_cp / tot_pts * 100.0) if tot_pts > 0 else 0.0

    # Best working day
    best_day = max(day_minutes.items(), key=lambda x: x[1])[0] if day_minutes else "None"

    # Active champions meeting goal
    active_champs = conn.execute("""
    SELECT id, name, weekly_goal FROM champions WHERE is_retired = 0 AND is_benched = 0 AND is_vitality = 0
    """).fetchall()

    goals_met_count = 0
    for c in active_champs:
        if champ_wins.get(c["id"], 0) >= c["weekly_goal"]:
            goals_met_count += 1

    total_active = len(active_champs)
    goals_met_str = f"{goals_met_count}/{total_active}" if total_active > 0 else "0/0"

    # Top blocker
    top_blocker = Counter(blockers).most_common(1)[0][0] if blockers else "No blockers reported"

    # 4-week trend comparison
    past_4_mins = [week_minutes_trend.get(target_week - timedelta(days=7*i), 0) for i in range(1, 5)]
    avg_past = sum(past_4_mins) / 4.0 if past_4_mins else 0.0

    if avg_past == 0:
        trend = "steady"
    elif cur_minutes > avg_past * 1.10:
        trend = "up"
    elif cur_minutes < avg_past * 0.90:
        trend = "down"
    else:
        trend = "steady"

    ship_rate = round((cur_shipped / cur_wins * 100.0), 1) if cur_wins > 0 else 0.0
    prime_hit_rate = round((cur_prime / max(1, cur_wins) * 100.0), 1)

    conn.close()

    return {
        "week_start": target_week.isoformat(),
        "focus_hours": round(cur_minutes / 60.0, 1),
        "matches_won": cur_wins,
        "shipped_count": cur_shipped,
        "ship_rate": ship_rate,
        "weekly_goals_met": goals_met_str,
        "balance_cp_percent": round(cp_pct, 1),
        "is_balanced_week": cp_pct >= 25.0,
        "best_day": best_day,
        "prime_time_hit_rate": prime_hit_rate,
        "top_blocker": top_blocker,
        "trend": trend,
        "four_week_bars": [
            {"week": (target_week - timedelta(days=7*i)).strftime("%b %d"), "hours": round(week_minutes_trend.get(target_week - timedelta(days=7*i), 0) / 60.0, 1)}
            for i in range(4, -1, -1)
        ]
    }


def submit_checkup(
    data: Dict[str, Any],
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Submits the 4-step Weekly Checkup (Section 4p):
    1. Records checkup_completed event
    2. Awards +10 CP outside daily cap
    3. Updates champion weekly goals and modes
    4. Pins commit card to settings
    """
    rules = load_rules()
    reward_cp = rules.get("checkup", {}).get("reward_cp", 10)
    now_ts = datetime.now(timezone.utc).isoformat()
    cid_checkup = f"checkup_{int(datetime.now().timestamp()*1000)}"

    # 1. Event: checkup_completed
    ev_checkup = create_event("checkup_completed", {
        "id": cid_checkup,
        "week_start": data.get("week_start"),
        "worked_note": data.get("worked_note", ""),
        "blocked_note": data.get("blocked_note", ""),
        "change_note": data.get("change_note", ""),
        "prev_change_helped": data.get("prev_change_helped", "yes"),
        "main_quest_title": data.get("main_quest_title", ""),
        "champion_plans": data.get("champion_plans", [])
    }, device="mac")
    append_event(ev_checkup, device="mac", events_dir=events_dir)

    # 2. Award +10 CP (outside daily cap)
    ev_care = create_event("care_action_logged", {
        "id": f"care_checkup_{cid_checkup}",
        "action_type": "weekly_checkup",
        "cp_earned": reward_cp
    }, device="mac")
    append_event(ev_care, device="mac", events_dir=events_dir)

    # 3. Update Champion goals / modes if provided
    for plan in data.get("champion_plans", []):
        cid = plan.get("champion_id")
        if cid:
            ev_champ = create_event("champion_updated", {
                "id": cid,
                "weekly_goal": plan.get("weekly_goal", 4),
                "mode": plan.get("mode", "ranked")
            }, device="mac")
            append_event(ev_champ, device="mac", events_dir=events_dir)

    # 4. Pin commit card
    pinned_info = {
        "week_start": data.get("week_start"),
        "change_note": data.get("change_note", ""),
        "main_quest_title": data.get("main_quest_title", ""),
        "champion_plans": data.get("champion_plans", []),
        "committed_at": now_ts
    }
    ev_pin = create_event("settings_updated", {
        "pinned_checkup": json.dumps(pinned_info)
    }, device="mac")
    append_event(ev_pin, device="mac", events_dir=events_dir)

    rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "success": True,
        "checkup_id": cid_checkup,
        "cp_awarded": reward_cp,
        "pinned_card": pinned_info
    }
