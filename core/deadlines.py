"""
Deadlines, Busy days, Capacity, and Clash (section 4q).

The rank rewards what the user controls. Deadlines and busy days come from
outside, so they get their own tools and never lower a rank.
"""

import math
from datetime import date, datetime, timedelta
from typing import Any, Dict, List, Optional

from core.clock import now_utc, parse_local
from core.database import init_db
from core.events import create_event, append_event, new_id, rebuild_database
from core.scoring import load_rules
from core.streaks import to_logical_day, week_start_of


def _today() -> date:
    return to_logical_day(now_utc())


def calculate_deadline_pace(
    due_date_str: str,
    estimate_matches: int,
    completed_matches: int = 0,
    today: Optional[date] = None,
    created_day: Optional[date] = None,
) -> Dict[str, Any]:
    """
    Pace line (section 4q): the plan spreads the matches from the day the
    deadline was added to the due date, and keeps 1 buffer day at the end.

    Status compares finished matches with the plan line for today:
    Ahead (1 or more over), Behind (1 or more under), or On pace.
    """
    if today is None:
        today = _today()
    if created_day is None or created_day > today:
        created_day = today

    rules = load_rules()
    buffer_days = rules.get("deadlines", {}).get("buffer_days", 1)

    due_d = date.fromisoformat(due_date_str[:10])
    days_remaining = (due_d - today).days
    plan_end = due_d - timedelta(days=buffer_days)
    if plan_end < created_day:
        plan_end = created_day
    total_days = (plan_end - created_day).days + 1
    matches_needed = max(0, estimate_matches - completed_matches)

    if matches_needed == 0:
        return {
            "days_remaining": days_remaining, "matches_needed": 0, "matches_this_week": 0,
            "expected_by_today": estimate_matches, "plan_end": plan_end.isoformat(),
            "progress": 1.0, "expected_progress": 1.0,
            "status": "Done", "status_message": "All planned matches are done.",
        }

    def planned_by(d: date) -> float:
        days = max(0, min(total_days, (d - created_day).days + 1))
        return estimate_matches * days / total_days

    expected_today = planned_by(today)
    diff = completed_matches - expected_today
    if days_remaining < 0:
        status = "Behind"
    elif diff >= 1:
        status = "Ahead"
    elif diff <= -1:
        status = "Behind"
    else:
        status = "On pace"

    week_end = week_start_of(today) + timedelta(days=6)
    target_week = planned_by(min(week_end, plan_end)) if today <= plan_end else estimate_matches
    matches_this_week = max(0, math.ceil(target_week - completed_matches - 1e-9))
    if status == "Behind":
        matches_this_week = max(1, matches_this_week)
    matches_this_week = min(matches_this_week, matches_needed)

    if matches_this_week == 0:
        message = "This week's planned matches are done."
    elif matches_this_week == 1:
        message = "1 match this week keeps you on pace."
    else:
        message = f"{matches_this_week} matches this week keeps you on pace."

    return {
        "days_remaining": days_remaining,
        "matches_needed": matches_needed,
        "matches_this_week": matches_this_week,
        "expected_by_today": round(expected_today, 1),
        "plan_end": plan_end.isoformat(),
        "progress": round(completed_matches / estimate_matches, 3) if estimate_matches else 0.0,
        "expected_progress": round(expected_today / estimate_matches, 3) if estimate_matches else 0.0,
        "status": status,
        "status_message": message,
    }


def check_capacity(champions_goals: List[int], deadline_pace_needs: List[int], capacity: int = 10) -> Dict[str, Any]:
    """Weekly goals + deadline pace needs, compared with weekly capacity."""
    total_planned = sum(champions_goals) + sum(deadline_pace_needs)
    is_over = total_planned > capacity
    warning = (f"Planned {total_planned} matches. Capacity {capacity}. "
               "Lower a goal, bench a Champion, or start Clash?") if is_over else ""
    return {"total_planned": total_planned, "capacity": capacity, "is_over": is_over, "warning": warning}


def toggle_busy_day(date_str: str, reason: str = "", events_dir: Optional[str] = None,
                    db_path: Optional[str] = None) -> Dict[str, Any]:
    """Mark or unmark a Busy day. A Busy day never breaks a streak and never uses a shield."""
    conn = init_db(db_path)
    existing = conn.execute("SELECT date FROM busy_days WHERE date = ?", (date_str,)).fetchone()
    conn.close()
    if existing:
        ev = create_event("busy_day_removed", {"date": date_str}, device="mac")
        append_event(ev, device="mac", events_dir=events_dir)
        rebuild_database(events_dir=events_dir, db_path=db_path)
        return {"date": date_str, "is_busy": False}
    ev = create_event("busy_day_marked", {"date": date_str, "reason": reason}, device="mac")
    append_event(ev, device="mac", events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)
    return {"date": date_str, "is_busy": True, "reason": reason}


def recovery_info(db_path: Optional[str] = None) -> Dict[str, Any]:
    """Recovery week: the 7 days that start when a Clash finishes."""
    conn = init_db(db_path)
    row = conn.execute("SELECT finished_at FROM clashes WHERE finished_at IS NOT NULL ORDER BY finished_at DESC LIMIT 1").fetchone()
    conn.close()
    if not row:
        return {"active": False, "end": None, "cooldown_until": None}
    rules = load_rules()
    dsh = rules.get("day_start_hour", 4)
    fin = parse_local(row["finished_at"])
    fin_day = (fin - timedelta(hours=dsh)).date() if fin else _today()
    end = fin_day + timedelta(days=6)
    cooldown = end + timedelta(days=rules.get("deadlines", {}).get("clash_recovery_cooldown_days", 7))
    today = _today()
    return {"active": fin_day <= today <= end, "end": end.isoformat(), "cooldown_until": cooldown.isoformat(),
            "in_cooldown": today <= cooldown}


def is_in_recovery_week(db_path: Optional[str] = None) -> bool:
    return recovery_info(db_path)["active"]


def clash_eligibility(deadline: Dict[str, Any], db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Clash can start when a deadline is 14 days away or less and the pace is
    Behind (or the plan is over capacity). One Clash at a time, and a new
    Clash waits 7 days after the Recovery week, unless two deadlines overlap.
    """
    rules = load_rules()
    cfg = rules.get("deadlines", {})
    pace = deadline.get("pace", {})
    within = 0 <= pace.get("days_remaining", 99) <= cfg.get("clash_trigger_days_before", 14)
    behind = pace.get("status") == "Behind"
    if get_active_clash_info(db_path) is not None:
        return {"eligible": False, "reason": "active"}
    rec = recovery_info(db_path)
    if rec.get("in_cooldown"):
        return {"eligible": False, "reason": "cooldown", "until": rec.get("cooldown_until")}
    if deadline.get("is_done"):
        return {"eligible": False, "reason": "done"}
    if not within:
        return {"eligible": False, "reason": "too_far"}
    return {"eligible": True, "reason": "behind" if behind else "allowed", "suggested": behind}


def start_clash(deadline_id: str, champion_id: str, events_dir: Optional[str] = None,
                db_path: Optional[str] = None) -> Dict[str, Any]:
    """Start Clash: max 14 days, one at a time. Other Champions freeze; the focus limit rises to 5 h."""
    conn = init_db(db_path)
    active = conn.execute("SELECT id FROM clashes WHERE is_active = 1").fetchone()
    d_row = conn.execute("SELECT due_date, champion_id FROM deadlines WHERE id = ?", (deadline_id,)).fetchone()
    conn.close()
    if active:
        return {"success": False, "error": "A Clash is already active"}

    rules = load_rules()
    max_days = rules.get("deadlines", {}).get("clash_max_duration_days", 14)
    today = _today()
    max_end = today + timedelta(days=max_days - 1)
    end_date = max_end
    if d_row and d_row["due_date"]:
        try:
            end_date = min(date.fromisoformat(d_row["due_date"][:10]), max_end)
        except ValueError:
            pass
    if not champion_id and d_row:
        champion_id = d_row["champion_id"]

    clash_id = new_id("clash")
    ev = create_event("clash_started", {
        "id": clash_id, "champion_id": champion_id, "deadline_id": deadline_id,
        "start_date": today.isoformat(), "end_date": end_date.isoformat(),
    }, device="mac")
    append_event(ev, device="mac", events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)
    return {"success": True, "clash_id": clash_id, "champion_id": champion_id, "end_date": end_date.isoformat()}


def finish_clash(clash_id: str, is_victorious: bool, events_dir: Optional[str] = None,
                 db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Finish Clash. On time or early = Clash Victory badge and +50 LP (the
    ledger adds it). Late = no badge and no LP lost. A Recovery week follows.
    """
    rules = load_rules()
    bonus_lp = rules["scoring"].get("clash_victory_bonus_lp", 50) if is_victorious else 0
    conn = init_db(db_path)
    row = conn.execute("SELECT deadline_id FROM clashes WHERE id = ?", (clash_id,)).fetchone()
    conn.close()
    ev = create_event("clash_finished", {"id": clash_id, "is_victorious": bool(is_victorious)}, device="mac")
    append_event(ev, device="mac", events_dir=events_dir)
    if is_victorious and row and row["deadline_id"]:
        append_event(create_event("deadline_completed", {"id": row["deadline_id"]}, device="mac"),
                     device="mac", events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)
    rec = recovery_info(db_path)
    return {"success": True, "is_victorious": bool(is_victorious), "bonus_lp": bonus_lp,
            "recovery_week_end": rec.get("end")}


def get_active_clash_info(db_path: Optional[str] = None) -> Optional[Dict[str, Any]]:
    conn = init_db(db_path)
    row = conn.execute("""
    SELECT c.*, d.title AS deadline_title, d.due_date AS due_date, ch.name AS champion_name,
           ch.color AS champion_color
    FROM clashes c
    JOIN deadlines d ON c.deadline_id = d.id
    JOIN champions ch ON c.champion_id = ch.id
    WHERE c.is_active = 1
    """).fetchone()
    conn.close()
    if not row:
        return None
    info = dict(row)
    today = _today()
    try:
        end = date.fromisoformat(info["end_date"][:10])
        info["days_left"] = (end - today).days
    except Exception:
        info["days_left"] = None
    return info


def get_deadlines_summary(db_path: Optional[str] = None) -> List[Dict[str, Any]]:
    """
    All deadlines with their pace line. Pace counts finished matches (wins):
    a win linked to the deadline, or a free win on its Champion after the
    deadline was added (each free win counts for one deadline only, the most
    urgent). Matches over the daily LP cap still count toward pace.
    """
    conn = init_db(db_path)
    rows = conn.execute("""
    SELECT d.*, c.name AS champion_name, c.color AS champion_color, c.icon AS champion_icon
    FROM deadlines d
    JOIN champions c ON d.champion_id = c.id
    ORDER BY d.is_done ASC, d.due_date ASC
    """).fetchall()
    matches = conn.execute("SELECT champion_id, deadline_id, start_time FROM matches WHERE is_win = 1").fetchall()
    conn.close()

    today = _today()
    # A win linked to a deadline counts for it. A free win on the Champion counts
    # once: for its most urgent deadline that existed (and was open) at match start.
    done_by_id: Dict[str, int] = {r["id"]: 0 for r in rows}
    open_window = {r["id"]: (parse_local(r["created_at"]), parse_local(r["completed_at"]) if r["completed_at"] else None)
                   for r in rows}
    for m in matches:
        if m["deadline_id"]:
            if m["deadline_id"] in done_by_id:
                done_by_id[m["deadline_id"]] += 1
            continue
        st = parse_local(m["start_time"])
        if not st:
            continue
        candidates = [r for r in rows if r["champion_id"] == m["champion_id"]
                      and open_window[r["id"]][0] and open_window[r["id"]][0] <= st
                      and (open_window[r["id"]][1] is None or st <= open_window[r["id"]][1])]
        if candidates:
            target = min(candidates, key=lambda r: (r["due_date"], r["created_at"]))
            done_by_id[target["id"]] += 1

    out = []
    for r in rows:
        # A due date that cannot be read (a hand edit, a Shortcut) leaves this deadline out of the
        # list: it used to stop every page. The Swift engine does the same.
        try:
            date.fromisoformat(str(r["due_date"] or "")[:10])
        except ValueError:
            continue
        created = parse_local(r["created_at"])
        created_day = to_logical_day(created) if created else today
        done = done_by_id[r["id"]]
        pace = calculate_deadline_pace(r["due_date"], r["estimate_matches"], completed_matches=done,
                                       today=today, created_day=created_day)
        item = {
            "id": r["id"], "champion_id": r["champion_id"], "champion_name": r["champion_name"],
            "champion_color": r["champion_color"], "champion_icon": r["champion_icon"],
            "title": r["title"], "due_date": r["due_date"], "size": r["size"],
            "estimate_matches": r["estimate_matches"], "matches_done": done,
            "next_action": r["next_action"] or "", "is_done": bool(r["is_done"]),
            "created_day": created_day.isoformat(), "pace": pace,
        }
        out.append(item)
    for item in out:
        item["clash"] = clash_eligibility(item, db_path)
    return out
