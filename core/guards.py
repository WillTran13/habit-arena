"""
Guards and Rhythm Logic for Habit Arena.
Handles Prime Hours, Energy Checks, Sleep Windows, and 10-day inactivity balance hints.
All constants loaded from config/rules.json.
"""

from datetime import datetime, timedelta, time
from typing import Optional
from core.scoring import load_rules


def is_in_prime_hours(dt: datetime, shift: str = "morning") -> bool:
    """
    Checks if the given datetime is inside the user's prime focus hours.
    Morning shift: 10:00 - 18:00.
    Evening shift: 15:00 - 23:30.
    """
    rules = load_rules()
    prime_cfg = rules.get("prime_hours", {})

    t = dt.time()
    if shift.lower() == "evening":
        start_h = prime_cfg.get("evening_shift_start", 15)
        # 15:00 to 23:30
        return (t >= time(start_h, 0)) and (t <= time(23, 30))
    else:
        # Default morning shift: 10:00 to 18:00
        start_h = prime_cfg.get("morning_shift_start", 10)
        end_h = prime_cfg.get("morning_shift_end", 18)
        return (t >= time(start_h, 0)) and (t < time(end_h, 0))


def is_champion_inactive_10d(last_match_dt: Optional[datetime], now_dt: Optional[datetime] = None) -> bool:
    """
    Section 4d: If a Champion has no match for 10 days, card dims and shows 'Ready when you are'.
    No red alerts.
    """
    if last_match_dt is None:
        return False

    if now_dt is None:
        now_dt = datetime.now()

    rules = load_rules()
    limit_days = rules.get("balance", {}).get("inactive_champion_days_hint", 10)

    delta = now_dt - last_match_dt
    return delta.total_seconds() >= (limit_days * 86400)
