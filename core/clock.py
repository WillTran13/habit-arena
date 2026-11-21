"""
Time helpers for Habit Arena.

One place decides what "local time" means. Timestamps are stored in UTC.
Every day, week, and season rule converts a timestamp to local wall-clock
time here first, because the day starts at 04:00 local time (section 4k).

HABIT_ARENA_TZ (for example "America/Los_Angeles") overrides the system
time zone. Tests use it so results do not depend on the machine.
"""

import os
from datetime import datetime, timezone, tzinfo
from typing import Optional, Any

try:
    from zoneinfo import ZoneInfo
except ImportError:  # Python older than 3.9
    ZoneInfo = None  # type: ignore


def local_zone() -> Optional[tzinfo]:
    """Return the configured zone, or None to use the system zone."""
    name = os.environ.get("HABIT_ARENA_TZ", "").strip()
    if name and ZoneInfo is not None:
        try:
            return ZoneInfo(name)
        except Exception:
            return None
    return None


def to_local(dt: datetime) -> datetime:
    """
    Return naive local wall-clock time.
    A naive input is treated as local wall-clock time already.
    """
    if dt.tzinfo is None:
        return dt
    zone = local_zone()
    local = dt.astimezone(zone) if zone else dt.astimezone()
    return local.replace(tzinfo=None)


# Tests (and only tests) can start the clock at a fixed moment: HABIT_ARENA_NOW="2026-11-18T18:00:00Z".
# The clock then runs forward from there in real time, so order and durations still work.
_REAL_START = datetime.now(timezone.utc)


def _clock_base() -> Optional[datetime]:
    raw = os.environ.get("HABIT_ARENA_NOW", "").strip()
    if not raw:
        return None
    try:
        dt = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    except ValueError:
        return None
    return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)


def now_utc() -> datetime:
    real = datetime.now(timezone.utc)
    base = _clock_base()
    return base + (real - _REAL_START) if base else real


def now_local() -> datetime:
    return to_local(now_utc())


def parse_ts(value: Any) -> Optional[datetime]:
    """
    Parse an ISO timestamp from the event log or the browser.
    Accepts a trailing "Z" (browsers send it; Python 3.10 cannot parse it).
    Returns None for empty or broken values.
    """
    if value is None:
        return None
    if isinstance(value, datetime):
        return value
    text = str(value).strip()
    if not text:
        return None
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    try:
        return datetime.fromisoformat(text)
    except ValueError:
        # Date only, for example "2026-11-19"
        try:
            return datetime.fromisoformat(text[:10])
        except ValueError:
            return None


def parse_local(value: Any) -> Optional[datetime]:
    """Parse a timestamp and return naive local wall-clock time."""
    dt = parse_ts(value)
    return to_local(dt) if dt else None


def utc_iso(dt: Optional[datetime] = None) -> str:
    """ISO string in UTC with offset, the storage format for all events."""
    if dt is None:
        dt = now_utc()
    if dt.tzinfo is None:
        # A naive value is local wall time: attach the local zone, then convert.
        zone = local_zone()
        dt = dt.replace(tzinfo=zone) if zone else dt.astimezone()
    return dt.astimezone(timezone.utc).isoformat()
