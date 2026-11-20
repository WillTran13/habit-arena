"""
Guards and rhythm helpers for Habit Arena (sections 4b, 4d, 4g, 4i).

Prime hours, the sleep window, and the 10-day inactivity hint.
All default numbers come from config/rules.json. Settings can override
prime hours and bedtime per shift.
"""

from datetime import datetime
from typing import Optional, Dict, Any, Tuple

from core.scoring import load_rules, rules_readonly


def parse_hhmm(text: str, default: Tuple[int, int] = (0, 0)) -> Tuple[int, int]:
    try:
        h, m = str(text).strip().split(":")[:2]
        return max(0, min(23, int(h))), max(0, min(59, int(m)))
    except Exception:
        return default


def _minutes(hm: Tuple[int, int]) -> int:
    return hm[0] * 60 + hm[1]


def prime_window(shift: str = "morning", settings: Optional[Dict[str, Any]] = None) -> Tuple[str, str]:
    """Start and end of prime hours for a shift, as "HH:MM" strings."""
    shift = "evening" if str(shift).lower() == "evening" else "morning"
    settings = settings or {}
    cfg = rules_readonly().get("prime_hours", {}).get(shift, {})
    start = settings.get(f"prime_{shift}_start") or cfg.get("start", "07:00")
    end = settings.get(f"prime_{shift}_end") or cfg.get("end", "09:30")
    return start, end


def is_in_prime_hours(
    dt: datetime,
    shift: str = "morning",
    window: Optional[Tuple[str, str]] = None,
    settings: Optional[Dict[str, Any]] = None,
) -> bool:
    """
    True when local time dt is inside the prime-hours window of the shift.
    A window may cross midnight, for example 22:00-01:00.
    """
    start, end = window if window else prime_window(shift, settings)
    s = _minutes(parse_hhmm(start))
    e = _minutes(parse_hhmm(end))
    t = dt.hour * 60 + dt.minute
    if s == e:
        return False
    if s < e:
        return s <= t < e
    return t >= s or t < e


def bedtime_for(shift: str = "morning", settings: Optional[Dict[str, Any]] = None) -> str:
    shift = "evening" if str(shift).lower() == "evening" else "morning"
    settings = settings or {}
    cfg = rules_readonly().get("shifts", {}).get(shift, {})
    return settings.get(f"bedtime_{shift}") or cfg.get("bedtime", "23:00")


def is_in_sleep_window(local_dt: datetime, bedtime: str) -> bool:
    """
    Section 4i: a match that starts less than 1 hour before planned bedtime
    earns 0 LP. Starting after bedtime (until the 04:00 day boundary) counts too.
    """
    rules = rules_readonly()
    day_start = rules.get("day_start_hour", 4) * 60
    guard = int(rules.get("limits", {}).get("bedtime_cutoff_hours", 1.0) * 60)
    # Minutes since the start of the habit day (04:00 = 0).
    t = (local_dt.hour * 60 + local_dt.minute - day_start) % 1440
    b = (_minutes(parse_hhmm(bedtime, (23, 0))) - day_start) % 1440
    b = max(b, guard)  # a bedtime right after 04:00 makes no sense; keep the window small
    return t >= b - guard


def is_champion_inactive_10d(last_match_dt: Optional[datetime], now_dt: Optional[datetime] = None) -> bool:
    """
    Section 4d: if a Champion has no match for 10 days, its card dims
    and shows "Ready when you are". No red alerts.
    """
    if last_match_dt is None:
        return False
    if now_dt is None:
        now_dt = datetime.now()
    limit_days = load_rules().get("balance", {}).get("inactive_champion_days_hint", 10)
    return (now_dt - last_match_dt).total_seconds() >= limit_days * 86400
