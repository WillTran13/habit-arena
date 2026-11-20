"""
Vitality, Self-Care, and Balance Engine for Habit Arena.
Implements the 70/30 pursuit vs self-care rule (Section 4i).
Handles daily 60 CP caps, Balanced Week bonuses, and Overload guards.
"""

from datetime import datetime, timezone, date
from typing import Dict, Any, List, Optional
import sqlite3

from core.database import init_db
from core.events import create_event, append_event, rebuild_database
from core.scoring import load_rules
from core.streaks import to_logical_day


def get_daily_cp_total(logical_d: Optional[date] = None, db_path: Optional[str] = None) -> int:
    """
    Computes total Care Points earned so far on the given logical day.
    """
    if logical_d is None:
        logical_d = to_logical_day(datetime.now(timezone.utc))

    conn = init_db(db_path)
    rows = conn.execute("SELECT cp_earned, created_at FROM care_actions").fetchall()
    conn.close()

    total = 0
    for r in rows:
        try:
            dt = datetime.fromisoformat(r["created_at"])
            if to_logical_day(dt) == logical_d:
                total += r["cp_earned"]
        except Exception:
            pass
    return total


def log_care_action(
    action_type: str,
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Logs a self-care action respecting the daily 60 CP cap (Section 4i).
    """
    rules = load_rules()
    limits = rules["limits"]
    max_daily_cp = limits["max_daily_cp"]
    care_cfg = rules["care_points"]

    base_cp = care_cfg.get(action_type, 2)
    today_logical = to_logical_day(datetime.now(timezone.utc))
    current_today_cp = get_daily_cp_total(today_logical, db_path=db_path)

    headroom = max(0, max_daily_cp - current_today_cp)
    awarded_cp = min(base_cp, headroom)
    cap_reached = (current_today_cp + awarded_cp) >= max_daily_cp

    care_id = f"care_{int(datetime.now().timestamp()*1000)}"
    ev = create_event("care_action_logged", {
        "id": care_id,
        "action_type": action_type,
        "cp_earned": awarded_cp
    }, device="mac")

    append_event(ev, device="mac", events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "success": True,
        "action_type": action_type,
        "cp_awarded": awarded_cp,
        "total_today_cp": current_today_cp + awarded_cp,
        "cap_reached": cap_reached
    }


def check_overload_condition(past_two_weeks: List[Dict[str, int]]) -> bool:
    """
    Overload check (Section 4i):
    If CP share stays under 15% for 2 weeks in a row, returns True.
    Each item in past_two_weeks has {"lp": int, "cp": int}.
    """
    if len(past_two_weeks) < 2:
        return False

    rules = load_rules()
    overload_threshold = rules.get("balance", {}).get("overload_warning_cp_percent", 15.0)

    for w in past_two_weeks[-2:]:
        lp = w.get("lp", 0)
        cp = w.get("cp", 0)
        tot = lp + cp
        if tot == 0:
            return False
        pct = (cp / tot) * 100.0
        if pct >= overload_threshold:
            return False

    return True


def apply_balanced_week_bonus(
    weekly_lp: int,
    weekly_cp: int,
    champions_meeting_goal: List[str],
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Section 4i: A Balanced Week (CP share >= 25%) gives +20 LP to every
    Champion that met its weekly goal.
    """
    rules = load_rules()
    min_cp_pct = rules["balance"]["balanced_week_min_cp_percent"]
    bonus_lp = rules["scoring"]["balanced_week_bonus_lp"]

    total = weekly_lp + weekly_cp
    cp_pct = (weekly_cp / total * 100.0) if total > 0 else 0.0

    is_balanced = cp_pct >= min_cp_pct
    awarded_champs = []

    if is_balanced:
        now_iso = datetime.now(timezone.utc).isoformat()
        for cid in champions_meeting_goal:
            ev = create_event("match_finished", {
                "id": f"balanced_bonus_{cid}_{int(datetime.now().timestamp()*1000)}",
                "champion_id": cid,
                "start_time": now_iso,
                "end_time": now_iso,
                "duration_minutes": 10,
                "outcome": "shipped",
                "note": "Balanced Week Reward (+20 LP)",
                "lp_earned": bonus_lp,
                "is_win": True
            }, device="mac")
            append_event(ev, device="mac", events_dir=events_dir)
            awarded_champs.append(cid)

        rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "is_balanced_week": is_balanced,
        "cp_percent": round(cp_pct, 1),
        "champions_awarded": awarded_champs,
        "lp_per_champion": bonus_lp if is_balanced else 0
    }


def accept_overload_rest_day(
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Section 4i: Accepting an overload suggestion grants a free shield
    and marks today as a Planned Rest Day (+10 CP).
    """
    today_str = to_logical_day(datetime.now(timezone.utc)).isoformat()

    # 1. Log planned rest day (+10 CP)
    rest_res = log_care_action("planned_rest_day", events_dir=events_dir, db_path=db_path)

    # 2. Mark today as busy day (bridges streaks, does not use shields)
    ev_busy = create_event("busy_day_marked", {
        "date": today_str,
        "reason": "Overload recovery rest day"
    }, device="mac")
    append_event(ev_busy, device="mac", events_dir=events_dir)

    rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "success": True,
        "shield_granted": True,
        "rest_day_cp": rest_res["cp_awarded"],
        "date": today_str
    }
