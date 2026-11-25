"""
Vitality and Balance (section 4i): the 70/30 rule.

Care actions earn Care points (CP). The ledger applies the 60 CP daily cap
and the Recovery week multiplier, so this module only records facts.
"""

from datetime import date
from typing import Any, Dict, List, Optional

from core.clock import now_utc
from core.database import init_db
from core.events import append_event, create_event, new_id, rebuild_database
from core.scoring import load_rules
from core.streaks import to_logical_day, week_start_of


def get_daily_cp_total(logical_d: Optional[date] = None, db_path: Optional[str] = None) -> int:
    """CP earned so far on a logical day (after caps)."""
    if logical_d is None:
        logical_d = to_logical_day(now_utc())
    conn = init_db(db_path)
    row = conn.execute(
        "SELECT COALESCE(SUM(points), 0) AS p FROM lp_ledger WHERE champion_id = 'vitality' AND local_day = ?",
        (logical_d.isoformat(),)).fetchone()
    conn.close()
    return int(row["p"] or 0)


# What the care-log command says for a care action that counts by itself (as Swift checkManualCare).
CARE_AUTOMATIC = {
    "recall_break_finished": "A recall break counts when you finish a break in the app.",
    "planned_rest_day": "A planned rest day counts by itself on the day. Mark it on the Schedule page.",
    "shutdown_note": "The shutdown note counts when you save it.",
    "weekly_checkup": "The Weekly Checkup counts when you finish it.",
}
CARE_UNKNOWN = "Unknown care action. Log a workout or run, a meal, time outside or with people, or sleep in your window."


class CareRefused(ValueError):
    def __init__(self, message: str, code: str):
        super().__init__(message)
        self.code = code


def manual_care_type(action_type: Any, source: Any = None) -> str:
    """
    The care-log command (section 4i, November 25, 2026): it takes the care actions you log by
    hand (rules.json care_manual, or one of their words in care_aliases), and the recall break that
    the break screen's Done sends (source "break"). The others count by themselves: refused with
    code "care_automatic"; anything else with "care_unknown". Returns the care key.
    """
    rules = load_rules()
    if not isinstance(action_type, str):
        raise CareRefused(CARE_UNKNOWN, "care_unknown")
    key = rules.get("care_aliases", {}).get(action_type, action_type)
    if key in rules.get("care_manual", []):
        return key
    if key == "recall_break_finished" and source == "break":
        return key
    if key in rules["care_points"]:
        raise CareRefused(CARE_AUTOMATIC.get(key, CARE_UNKNOWN), "care_automatic")
    raise CareRefused(CARE_UNKNOWN, "care_unknown")


def log_care_action(action_type: str, events_dir: Optional[str] = None, db_path: Optional[str] = None,
                    device: str = "mac") -> Dict[str, Any]:
    """Record one care action. The ledger decides the CP (daily cap 60)."""
    rules = load_rules()
    if not isinstance(action_type, str) or (action_type not in rules["care_points"]
                                            and action_type not in rules.get("care_aliases", {})):
        action_type = "recall_break_finished"  # an unknown care action (as Swift)
    care_id = new_id("care")
    ev = create_event("care_action_logged", {"id": care_id, "action_type": action_type}, device=device)
    append_event(ev, device=device, events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)

    conn = init_db(db_path)
    row = conn.execute("SELECT cp_earned FROM care_actions WHERE id = ?", (care_id,)).fetchone()
    conn.close()
    awarded = int(row["cp_earned"]) if row else 0
    total_today = get_daily_cp_total(db_path=db_path)
    return {
        "success": True,
        "id": care_id,
        "action_type": action_type,
        "cp_awarded": awarded,
        "total_today_cp": total_today,
        "cap_reached": total_today >= rules["limits"]["max_daily_cp"],
    }


def check_overload_condition(past_two_weeks: List[Dict[str, int]]) -> bool:
    """CP share under 15% for 2 weeks in a row -> one calm card on Home."""
    if len(past_two_weeks) < 2:
        return False
    threshold = load_rules().get("balance", {}).get("overload_warning_cp_percent", 15.0)
    for w in past_two_weeks[-2:]:
        total = w.get("lp", 0) + w.get("cp", 0)
        if total == 0:
            return False
        if w.get("cp", 0) * 100.0 / total >= threshold:
            return False
    return True


def apply_balanced_week_bonus(weekly_lp: int, weekly_cp: int, champions_meeting_goal: List[str],
                              events_dir: Optional[str] = None, db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Evaluate a Balanced Week (CP share 25% or more): +20 LP to every Champion
    that met its weekly goal. The ledger awards it when the week closes, so
    this function only reports the result.
    """
    rules = load_rules()
    total = weekly_lp + weekly_cp
    cp_pct = (weekly_cp * 100.0 / total) if total else 0.0
    is_balanced = total > 0 and cp_pct >= rules["balance"]["balanced_week_min_cp_percent"]
    bonus = rules["scoring"]["balanced_week_bonus_lp"]
    return {
        "is_balanced_week": is_balanced,
        "cp_percent": round(cp_pct, 1),
        "champions_awarded": list(champions_meeting_goal) if is_balanced else [],
        "lp_per_champion": bonus if is_balanced else 0,
    }


def accept_overload_rest_day(events_dir: Optional[str] = None, db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    "Heavy two weeks. Plan a rest day?" Accepting grants 1 free shield (section 4i), and the app
    opens the rest-day picker. The rest day's CP comes on the day itself, by itself (ledger.py
    refresh_auto_rest_days): since November 25, 2026 a tap no longer gives rest-day CP, so one rest
    day cannot count twice. The card hides for the rest of the week. (As Swift.)
    """
    today = to_logical_day(now_utc())
    append_event(create_event("shield_granted", {"id": new_id("shield"), "reason": "overload_rest_day"}),
                 events_dir=events_dir)
    append_event(create_event("settings_updated", {"overload_dismissed_week": week_start_of(today).isoformat()}),
                 events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)
    return {"success": True, "shield_granted": True, "date": today.isoformat()}
