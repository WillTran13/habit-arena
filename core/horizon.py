"""
A Champion's horizon (November 30, 2026): an optional Target End Date on a Champion.

The horizon runs from the day the Champion was created to its end date, both days counted.
("Campaign" already names the season stories, core/content.py.) These helpers only read
dates; the rank lines for a Champion with a horizon are in core/scoring.py.
"""
import re
from datetime import date, timedelta
from typing import Any, Dict, Optional

from core.clock import parse_ts, to_local

_DAY = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def parse_end_date(value: Any) -> Optional[date]:
    """A Target End Date ('YYYY-MM-DD'); anything else (empty, a time, words) is no date."""
    text = str(value).strip() if value is not None else ""
    if not _DAY.match(text):
        return None
    try:
        return date.fromisoformat(text)
    except ValueError:
        return None


def created_day(created_at: Any, day_start_hour: int) -> Optional[date]:
    """The habit day a Champion was created on (the day starts at day_start_hour)."""
    dt = parse_ts(created_at)
    if dt is None:
        return None
    return (to_local(dt) - timedelta(hours=day_start_hour)).date()


def horizon_days(start: date, end: date) -> int:
    """Days in a horizon, its first and last day both counted; at least 1."""
    return max(1, (end - start).days + 1)


def horizon_info(created_at: Any, end_date: Any, today: date, day_start_hour: int) -> Optional[Dict[str, Any]]:
    """The horizon as the screens show it, or None for a Champion with no end date."""
    end = parse_end_date(end_date)
    start = created_day(created_at, day_start_hour)
    if end is None or start is None:
        return None
    return {"start": start.isoformat(), "end": end.isoformat(), "days": horizon_days(start, end),
            "days_left": max(0, (end - today).days), "over": today > end}
