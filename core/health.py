"""
Healthy-week check (Revision 3, chunk S2).

A week (Monday to Sunday) is healthy when:
  1. Sleep: every night gives at least the sleep target (7.5 h). A night is short
     when a late shift is followed by an early one.
  2. Rest day: at least one day with no matches. A planned rest day is a Busy day
     with the reason "rest"; a day that already passed with no matches also counts.

A short night caused by the work schedule can't be fixed here. It counts as
"planned around" when the day after it is a Busy day or the rest day.
Status: "healthy" (nothing to fix), "planned" (short nights planned around,
rest day set), or "fix".

Work sets the shifts, so a suggestion never changes a shift. It only marks days:
  - "rest": the rest day, on the hardest day that is still ahead,
  - "busy": a Busy day after a short night, so weekly goals shrink.
Nothing changes until the user applies a suggestion (server: /api/schedule/apply).
"""
from datetime import date, timedelta
from typing import Any, Dict, Iterable, List, Optional, Set

from core.scoring import rules_readonly
from core.schedule import plan_day, plan_days

REST = "rest"
SHORT_NIGHT = "short_night"
DEFAULT_REST_SCORE = {"after_short_night": 3, "full": 2, "work": 1, "off": 0}


def _score(p: Dict[str, Any], weights: Dict[str, int]) -> int:
    """How much a day needs rest (weights in rules.json: schedule.health.rest_score)."""
    s = weights["after_short_night"] if p["short_before"] else 0
    if p["type"] == "full":
        s += weights["full"]
    elif p["type"] == "off":
        s += weights["off"]
    else:
        s += weights["work"]
    return s


def _why(p: Dict[str, Any]) -> str:
    if p["short_before"]:
        return SHORT_NIGHT
    return {"full": "full_day", "off": "off_day"}.get(p["type"], "work_day")


def check_week(week_start: date, entries: Dict[date, Dict[str, Any]], prefs: Dict[str, Any],
               busy: Dict[date, str], match_days: Set[date], today: date) -> Dict[str, Any]:
    """Check one week. busy: {date: reason}; match_days: days that have a match."""
    days = [week_start + timedelta(days=i) for i in range(7)]
    plans = plan_days(days, entries, prefs)
    target = prefs["sleep_target"]

    # 1. Sleep: the night before each day of the week (the first one starts on the Sunday before).
    nights = []
    for d, p in zip(days, plans):
        if not p["short_before"]:
            continue
        before = plan_day(d - timedelta(days=1), entries, prefs)
        nights.append({
            "date": d.isoformat(), "from": (d - timedelta(days=1)).isoformat(),
            "bedtime": before["bedtime"], "wake": p["wake"], "hours": p["sleep_before"],
            "short_by": round(target - p["sleep_before"], 2), "turnaround": p["turnaround_before"],
            # Work sets the shift, so the fix is a lighter day: a Busy day or the rest day.
            "handled": d in busy,
            # The night into today or an earlier day already happened: nothing left to plan.
            "past": d <= today,
        })

    # 2. Rest day.
    planned = [d for d in days if str(busy.get(d, "")).lower() == REST]
    done = [d for d in days if d < today and d not in match_days]
    rest_ok = bool(planned or done)

    # Suggestions: only for days still ahead (today counts while it has no match yet).
    def ahead(d: date) -> bool:
        return d > today or (d == today and d not in match_days)

    suggestions: List[Dict[str, Any]] = []
    rest_day: Optional[date] = None
    if not rest_ok:
        weights = {**DEFAULT_REST_SCORE,
                   **rules_readonly().get("schedule", {}).get("health", {}).get("rest_score", {})}
        best = None
        for d, p in zip(days, plans):
            if not ahead(d):
                continue
            key = (_score(p, weights), d)  # ties go to the later day
            if best is None or key > best[0]:
                best = (key, d, p)
        if best:
            _, rest_day, p = best
            item = {"id": f"rest:{rest_day.isoformat()}", "kind": "rest", "date": rest_day.isoformat(), "why": _why(p)}
            if p["short_before"]:
                item["hours"] = p["sleep_before"]
            suggestions.append(item)
    for night in nights:
        d = date.fromisoformat(night["date"])
        if d == rest_day or d in busy or not ahead(d):
            continue
        suggestions.append({"id": f"busy:{night['date']}", "kind": "busy", "date": night["date"],
                            "why": SHORT_NIGHT, "hours": night["hours"]})

    unset = [p["date"] for p in plans if not p["is_set"]]
    healthy = not nights and rest_ok
    # Count only what can still change: a rest day while days are left, short nights still ahead.
    rest_fixable = not rest_ok and any(ahead(d) for d in days)
    to_fix = int(rest_fixable) + sum(1 for n in nights if not n["handled"] and not n["past"])
    return {
        "week_start": week_start.isoformat(),
        "healthy": healthy,
        # healthy: nothing to fix; planned: nothing left to fix, but the week is not perfect
        # (short nights from the work schedule, or a past week without a rest day); fix: to_fix > 0.
        "status": "healthy" if healthy else "fix" if to_fix else "planned",
        "to_fix": to_fix,
        "days_set": 7 - len(unset),
        "unset": unset,
        "sleep": {"ok": not nights, "target": target, "nights": nights},
        "rest": {"ok": rest_ok, "planned": [d.isoformat() for d in planned], "done": [d.isoformat() for d in done]},
        "suggestions": suggestions,
    }


# ── Data from the database ─────────────────────────────────────────────────
def busy_map(conn, start: date, end: date) -> Dict[date, str]:
    out = {}
    for r in conn.execute("SELECT date, reason FROM busy_days WHERE date BETWEEN ? AND ?",
                          (start.isoformat(), end.isoformat())):
        out[date.fromisoformat(r["date"])] = r["reason"] or ""
    return out


def match_days(conn, start: date, end: date) -> Set[date]:
    """Logical days (04:00 boundary) that have at least one match."""
    from core.clock import parse_local
    from core.streaks import to_logical_day
    out = set()
    lo = (start - timedelta(days=1)).isoformat()
    hi = (end + timedelta(days=2)).isoformat()
    for r in conn.execute("SELECT start_time FROM matches WHERE start_time BETWEEN ? AND ?", (lo, hi)):
        dt = parse_local(r["start_time"])
        if dt is not None:
            d = to_logical_day(dt)
            if start <= d <= end:
                out.add(d)
    return out


def check_weeks(conn, week_starts: Iterable[date], entries: Dict[date, Dict[str, Any]], prefs: Dict[str, Any],
                today: date) -> List[Dict[str, Any]]:
    """Check several weeks. entries must cover each week plus the day before and after."""
    weeks = list(week_starts)
    if not weeks:
        return []
    lo, hi = min(weeks), max(weeks) + timedelta(days=6)
    busy = busy_map(conn, lo, hi)
    played = match_days(conn, lo, min(hi, today))
    return [check_week(w, entries, prefs, busy, played, today) for w in weeks]
