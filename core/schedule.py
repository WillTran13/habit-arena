"""
Day-by-day work schedule (Revision 3, chunk S1).

Each date is one of four day types: AM, PM, Full day, or Off. A date with no
entry counts as Off. Default times live in config/rules.json ("schedule");
Settings can change the defaults, and one day can have its own times.

From the schedule, every day gets:
- its prime hours (by day type),
- the bedtime for the night after it, and
- the sleep hours for that night.

Bedtime for the night after day D (all times local):
    preferred = your regular bedtime (default 23:30)
    latest    = next day's shift start - travel - get-ready time - sleep target (7.5 h)
    earliest  = today's shift end + travel + wind-down time
    bedtime   = max(earliest, min(preferred, latest))
    wake      = min(bedtime + sleep target, next shift start - travel - get-ready time)
So an AM shift tomorrow pulls bedtime earlier; a late shift today pushes it
later. When the two collide (PM today, AM tomorrow), the night is short.
"""

from datetime import date, datetime, time, timedelta
from typing import Any, Callable, Dict, Iterable, List, Optional, Tuple

from core.clock import parse_local
from core.scoring import rules_readonly

DAY_TYPES = ("am", "pm", "full", "off")
WORK_TYPES = ("am", "pm", "full")


def parse_hhmm(value: Any) -> Optional[Tuple[int, int]]:
    try:
        h, m = str(value).strip().split(":")[:2]
        h, m = int(h), int(m)
        if 0 <= h < 24 and 0 <= m < 60:
            return h, m
    except (ValueError, AttributeError):
        pass
    return None


def valid_hhmm(value: Any) -> bool:
    return parse_hhmm(value) is not None


def _clock(d: date, hhmm: str, after_midnight_before: int = 0) -> datetime:
    """Local datetime for a time on day d. Times before the given hour belong to the next calendar day."""
    h, m = parse_hhmm(hhmm) or (0, 0)
    dt = datetime.combine(d, time(h, m))
    if h < after_midnight_before:
        dt += timedelta(days=1)
    return dt


# ── Preferences ─────────────────────────────────────────────────────────
def prefs_from(get: Callable[[str], Any], rules: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Merge Settings (via a getter, so the ledger can use values as they were) over rules.json."""
    rules = rules or rules_readonly()
    sc = rules["schedule"]
    prime_cfg = rules.get("prime_hours", {})

    def setting(key, default):
        v = get(key)
        return default if v in (None, "") else v

    types = {}
    for t in WORK_TYPES:
        cfg = sc["day_types"][t]
        start = setting(f"day_{t}_start", cfg["start"])
        end = setting(f"day_{t}_end", cfg["end"])
        types[t] = {"start": start if valid_hhmm(start) else cfg["start"],
                    "end": end if valid_hhmm(end) else cfg["end"]}
    def prime_setting(key, default):
        # A cleared time ("") means no prime hours; a missing setting means the default.
        v = get(key)
        return default if v is None else v

    prime = {}
    for t in DAY_TYPES:
        cfg = prime_cfg.get(t) or {}
        start = prime_setting(f"prime_{t}_start", cfg.get("start") or "")
        end = prime_setting(f"prime_{t}_end", cfg.get("end") or "")
        prime[t] = (start, end) if valid_hhmm(start) and valid_hhmm(end) else None
    bedtime = setting("regular_bedtime", sc["regular_bedtime"])

    def minutes(key, default):
        try:
            return max(0, min(240, int(float(setting(key, default)))))
        except (TypeError, ValueError):
            return int(default)

    return {
        "types": types,
        "prime": prime,
        "get_ready": minutes("get_ready_minutes", sc["get_ready_minutes"]),
        "wind_down": minutes("wind_down_minutes", sc["wind_down_minutes"]),
        "travel": minutes("travel_minutes", sc.get("travel_minutes", 0)),
        "regular_bedtime": bedtime if valid_hhmm(bedtime) else sc["regular_bedtime"],
        "sleep_target": float(sc["sleep_target_hours"]),
        "late_end_hour": int(sc.get("late_end_hour", 20)),
        "day_start_hour": int(rules.get("day_start_hour", 4)),
    }


# ── One day ─────────────────────────────────────────────────────────────
def resolve(entry: Optional[Dict[str, Any]], prefs: Dict[str, Any]) -> Dict[str, Any]:
    """A schedule entry with defaults filled in. No entry = Off (not set)."""
    if not entry or entry.get("type") not in DAY_TYPES:
        return {"type": "off", "is_set": False, "start": None, "end": None, "custom": False}
    t = entry["type"]
    if t == "off":
        return {"type": "off", "is_set": True, "start": None, "end": None, "custom": False}
    default = prefs["types"][t]
    start = entry.get("start") if valid_hhmm(entry.get("start")) else default["start"]
    end = entry.get("end") if valid_hhmm(entry.get("end")) else default["end"]
    return {"type": t, "is_set": True, "start": start, "end": end,
            "custom": (start, end) != (default["start"], default["end"])}


def work_span(d: date, day: Dict[str, Any]) -> Optional[Tuple[datetime, datetime]]:
    if day["type"] == "off" or not day.get("start"):
        return None
    start = _clock(d, day["start"])
    end = _clock(d, day["end"])
    if end <= start:
        end += timedelta(days=1)  # a shift that ends after midnight
    return start, end


def night_after(d: date, day: Dict[str, Any], next_day: Dict[str, Any], prefs: Dict[str, Any]) -> Dict[str, Any]:
    """Bedtime, wake-up, and sleep hours for the night after day d."""
    target = timedelta(hours=prefs["sleep_target"])
    preferred = _clock(d, prefs["regular_bedtime"], after_midnight_before=12)
    span = work_span(d, day)
    next_span = work_span(d + timedelta(days=1), next_day)
    travel = timedelta(minutes=prefs.get("travel", 0))
    # After a shift: travel home, then wind down. Before a shift: wake, get ready, then travel.
    earliest = span[1] + travel + timedelta(minutes=prefs["wind_down"]) if span else None
    wake_by = next_span[0] - travel - timedelta(minutes=prefs["get_ready"]) if next_span else None
    latest = wake_by - target if next_span else None
    bed = preferred
    if latest is not None and latest < bed:
        bed = latest
    if earliest is not None and earliest > bed:
        bed = earliest
    # You wake after a full night, or earlier when the next shift needs it.
    wake = bed + target
    if wake_by is not None:
        wake = min(wake, wake_by)
    hours = (wake - bed).total_seconds() / 3600
    short = next_span is not None and hours < prefs["sleep_target"] - 1e-6
    late_end = span is not None and (span[1].hour >= prefs["late_end_hour"] or span[1].date() > d)
    return {
        "bedtime": bed, "wake": wake, "sleep_hours": round(hours, 2), "short": short,
        # A short night caused by a late shift followed by an early one.
        "turnaround": short and late_end,
    }


def plan_day(d: date, entries: Dict[date, Dict[str, Any]], prefs: Dict[str, Any]) -> Dict[str, Any]:
    """Everything the app needs to know about one date."""
    one = timedelta(days=1)
    prev, day, nxt = (resolve(entries.get(x), prefs) for x in (d - one, d, d + one))
    before = night_after(d - one, prev, day, prefs)
    after = night_after(d, day, nxt, prefs)
    prime = prefs["prime"].get(day["type"])
    return {
        "date": d.isoformat(), **day,
        "prime": {"start": prime[0], "end": prime[1]} if prime else None,
        "wake": before["wake"].strftime("%H:%M"),
        "sleep_before": before["sleep_hours"], "short_before": before["short"],
        "turnaround_before": before["turnaround"],
        "bedtime": after["bedtime"].strftime("%H:%M"), "bedtime_at": after["bedtime"].isoformat(),
        "next_wake": after["wake"].strftime("%H:%M"),
        "sleep_after": after["sleep_hours"], "short_after": after["short"], "turnaround_after": after["turnaround"],
    }


def plan_days(days: Iterable[date], entries: Dict[date, Dict[str, Any]], prefs: Dict[str, Any]) -> List[Dict[str, Any]]:
    return [plan_day(d, entries, prefs) for d in days]


# ── Storage ─────────────────────────────────────────────────────────────
def load_entries(conn, start: date, end: date) -> Dict[date, Dict[str, Any]]:
    """Current schedule entries from start to end (inclusive)."""
    out = {}
    for r in conn.execute("SELECT date, type, start, end FROM schedule_days WHERE date BETWEEN ? AND ?",
                          (start.isoformat(), end.isoformat())):
        out[date.fromisoformat(r["date"])] = {"type": r["type"], "start": r["start"], "end": r["end"]}
    return out


class ScheduleHistory:
    """Each date's entry as it was at a given moment (the ledger never rewrites the past)."""

    def __init__(self, conn):
        self.items: Dict[date, List[Tuple[datetime, Dict[str, Any]]]] = {}
        for r in conn.execute("SELECT date, type, start, end, effective_at FROM schedule_history ORDER BY id"):
            at = parse_local(r["effective_at"])
            if at is None:
                continue
            self.items.setdefault(date.fromisoformat(r["date"]), []).append(
                (at, {"type": r["type"], "start": r["start"], "end": r["end"]}))
        for v in self.items.values():
            v.sort(key=lambda x: x[0])

    def entry(self, d: date, at: datetime) -> Optional[Dict[str, Any]]:
        found = None
        for when, e in self.items.get(d, []):
            if when <= at:
                found = e
            else:
                break
        return found

    def entries_around(self, d: date, at: datetime) -> Dict[date, Dict[str, Any]]:
        out = {}
        for x in (d - timedelta(days=1), d, d + timedelta(days=1)):
            e = self.entry(x, at)
            if e:
                out[x] = e
        return out


def clean_day(item: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    """Check one day from a request or event: a date, a type, and optional times."""
    try:
        d = date.fromisoformat(str(item.get("date", ""))[:10])
    except ValueError:
        return None
    t = str(item.get("type", "")).lower()
    if t not in DAY_TYPES and t != "unset":
        return None
    out = {"date": d.isoformat(), "type": t, "start": None, "end": None}
    if t in WORK_TYPES:
        out["start"] = item.get("start") if valid_hhmm(item.get("start")) else None
        out["end"] = item.get("end") if valid_hhmm(item.get("end")) else None
    return out
