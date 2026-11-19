"""
Deadlines, Busy Days, Capacity, and Clash Engine for Habit Arena.
Implements Section 4q: Pace line calculation, Busy day scaling, Capacity checks,
Clash crunch mode, and Recovery week.
"""

from datetime import datetime, timezone, date, timedelta
from typing import Dict, Any, List, Optional
import math
import sqlite3

from core.database import init_db
from core.events import create_event, append_event, rebuild_database
from core.scoring import load_rules
from core.streaks import to_logical_day


def calculate_deadline_pace(
    due_date_str: str,
    estimate_matches: int,
    completed_matches: int = 0,
    today: Optional[date] = None
) -> Dict[str, Any]:
    """
    Computes pace line (Section 4q):
    Spreads remaining matches before due date with 1 buffer day at the end.
    Returns status (Ahead, On pace, Behind) and matches needed this week.
    """
    if today is None:
        today = to_logical_day(datetime.now(timezone.utc))

    rules = load_rules()
    buffer_days = rules.get("deadlines", {}).get("buffer_days", 1)

    due_d = date.fromisoformat(due_date_str)
    days_remaining = (due_d - today).days
    effective_days = max(1, days_remaining - buffer_days)
    matches_needed = max(0, estimate_matches - completed_matches)

    if matches_needed == 0:
        return {
            "days_remaining": days_remaining,
            "matches_needed": 0,
            "matches_this_week": 0,
            "status": "Done",
            "status_message": "Deadline completed"
        }

    matches_per_day = matches_needed / effective_days
    matches_this_week = min(matches_needed, max(1, math.ceil(matches_per_day * min(7, effective_days))))

    # Status classification
    if days_remaining <= 3 and matches_needed > 2 and completed_matches == 0:
        status = "Behind"
    elif matches_per_day > 2.0:
        status = "Behind"
    elif completed_matches >= estimate_matches * 0.75:
        status = "Ahead"
    elif matches_per_day <= 0.8 and completed_matches > 0:
        status = "Ahead"
    else:
        status = "On pace"

    return {
        "days_remaining": days_remaining,
        "matches_needed": matches_needed,
        "matches_this_week": matches_this_week,
        "status": status,
        "status_message": f"{matches_this_week} matches this week keeps you on pace."
    }


def check_capacity(
    champions_goals: List[int],
    deadline_pace_needs: List[int],
    capacity: int = 10
) -> Dict[str, Any]:
    """
    Section 4q Capacity check:
    Adds weekly goals + deadline pace needs. Warns if over capacity.
    """
    total_planned = sum(champions_goals) + sum(deadline_pace_needs)
    is_over = total_planned > capacity
    warning = (
        f"Planned {total_planned} matches. Capacity {capacity}. Lower a goal, bench a Champion, or start Clash?"
        if is_over else ""
    )

    return {
        "total_planned": total_planned,
        "capacity": capacity,
        "is_over": is_over,
        "warning": warning
    }


def toggle_busy_day(
    date_str: str,
    reason: str = "",
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Toggles a day as Busy (Section 4q).
    """
    conn = init_db(db_path)
    existing = conn.execute("SELECT date FROM busy_days WHERE date = ?", (date_str,)).fetchone()
    conn.close()

    if existing:
        ev = create_event("busy_day_removed", {"date": date_str}, device="mac")
        append_event(ev, device="mac", events_dir=events_dir)
        rebuild_database(events_dir=events_dir, db_path=db_path)
        return {"date": date_str, "is_busy": False}
    else:
        ev = create_event("busy_day_marked", {"date": date_str, "reason": reason}, device="mac")
        append_event(ev, device="mac", events_dir=events_dir)
        rebuild_database(events_dir=events_dir, db_path=db_path)
        return {"date": date_str, "is_busy": True, "reason": reason}


def start_clash(
    deadline_id: str,
    champion_id: str,
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Starts Clash crunch mode (Section 4q):
    Max 14 days, freezes other champions, elevates daily focus limit to 5h.
    """
    conn = init_db(db_path)
    active = conn.execute("SELECT id FROM clashes WHERE is_active = 1").fetchone()
    if active:
        conn.close()
        return {"success": False, "error": "A Clash is already active"}

    d_row = conn.execute("SELECT due_date FROM deadlines WHERE id = ?", (deadline_id,)).fetchone()
    conn.close()

    today_str = datetime.now().strftime("%Y-%m-%d")
    max_end = (date.today() + timedelta(days=14)).isoformat()
    end_date = min(d_row["due_date"], max_end) if d_row else max_end

    cid_clash = f"clash_{int(datetime.now().timestamp()*1000)}"
    ev = create_event("clash_started", {
        "id": cid_clash,
        "champion_id": champion_id,
        "deadline_id": deadline_id,
        "start_date": today_str,
        "end_date": end_date
    }, device="mac")
    append_event(ev, device="mac", events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "success": True,
        "clash_id": cid_clash,
        "champion_id": champion_id,
        "end_date": end_date
    }


def finish_clash(
    clash_id: str,
    is_victorious: bool,
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Finishes Clash (Section 4q):
    On time/early = Clash Victory badge + 50 LP bonus.
    Starts a 7-day Recovery Week (2x CP, 50% weekly goals).
    """
    conn = init_db(db_path)
    row = conn.execute("SELECT champion_id FROM clashes WHERE id = ?", (clash_id,)).fetchone()
    champ_id = row["champion_id"] if row else None
    conn.close()

    rules = load_rules()
    bonus_lp = rules.get("scoring", {}).get("clash_victory_bonus_lp", 50) if is_victorious else 0

    # 1. Clash finished event
    ev_finish = create_event("clash_finished", {
        "id": clash_id,
        "is_victorious": is_victorious
    }, device="mac")
    append_event(ev_finish, device="mac", events_dir=events_dir)

    # 2. Award bonus LP if victorious
    if is_victorious and champ_id:
        now_iso = datetime.now(timezone.utc).isoformat()
        ev_lp = create_event("match_finished", {
            "id": f"clash_bonus_{int(datetime.now().timestamp()*1000)}",
            "champion_id": champ_id,
            "start_time": now_iso,
            "end_time": now_iso,
            "duration_minutes": 10,
            "outcome": "shipped",
            "note": "Clash Victory Bonus (+50 LP)",
            "lp_earned": bonus_lp,
            "is_win": True
        }, device="mac")
        append_event(ev_lp, device="mac", events_dir=events_dir)

    # 3. Start Recovery Week (7 days)
    today = date.today()
    recovery_end = today + timedelta(days=7)
    ev_rec = create_event("settings_updated", {
        "recovery_week_end": recovery_end.isoformat(),
        "last_clash_end": today.isoformat()
    }, device="mac")
    append_event(ev_rec, device="mac", events_dir=events_dir)

    rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "success": True,
        "is_victorious": is_victorious,
        "bonus_lp": bonus_lp,
        "recovery_week_end": recovery_end.isoformat()
    }


def get_active_clash_info(db_path: Optional[str] = None) -> Optional[Dict[str, Any]]:
    """
    Returns active clash details or None.
    """
    conn = init_db(db_path)
    row = conn.execute("""
    SELECT c.*, d.title as deadline_title, ch.name as champion_name, ch.color as champion_color
    FROM clashes c
    JOIN deadlines d ON c.deadline_id = d.id
    JOIN champions ch ON c.champion_id = ch.id
    WHERE c.is_active = 1
    """).fetchone()
    conn.close()

    if row:
        return dict(row)
    return None


def is_in_recovery_week(db_path: Optional[str] = None) -> bool:
    """
    Returns True if today is within a post-Clash Recovery Week.
    """
    conn = init_db(db_path)
    row = conn.execute("SELECT value FROM settings WHERE key = 'recovery_week_end'").fetchone()
    conn.close()

    if not row:
        return False
    try:
        rec_end = date.fromisoformat(row["value"])
        return date.today() <= rec_end
    except Exception:
        return False


def get_deadlines_summary(db_path: Optional[str] = None) -> List[Dict[str, Any]]:
    """
    Returns all deadlines with calculated pace lines.
    """
    conn = init_db(db_path)
    rows = conn.execute("""
    SELECT d.*, c.name as champion_name, c.color as champion_color, c.icon as champion_icon
    FROM deadlines d
    JOIN champions c ON d.champion_id = c.id
    ORDER BY d.is_done ASC, d.due_date ASC
    """).fetchall()

    matches = conn.execute("SELECT champion_id, is_win FROM matches WHERE is_win = 1").fetchall()
    conn.close()

    # Count wins per champion
    champ_wins: Dict[str, int] = {}
    for m in matches:
        champ_wins[m["champion_id"]] = champ_wins.get(m["champion_id"], 0) + 1

    deadlines_list = []
    for r in rows:
        pace = calculate_deadline_pace(
            due_date_str=r["due_date"],
            estimate_matches=r["estimate_matches"],
            completed_matches=champ_wins.get(r["champion_id"], 0)
        )
        deadlines_list.append({
            "id": r["id"],
            "champion_id": r["champion_id"],
            "champion_name": r["champion_name"],
            "champion_color": r["champion_color"],
            "champion_icon": r["champion_icon"],
            "title": r["title"],
            "due_date": r["due_date"],
            "size": r["size"],
            "estimate_matches": r["estimate_matches"],
            "next_action": r["next_action"] or "",
            "is_done": bool(r["is_done"]),
            "pace": pace
        })

    return deadlines_list
