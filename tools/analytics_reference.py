#!/usr/bin/env python3
"""
A second, separate implementation of the analytics math (docs/ALGORITHM_PLAN.md, Stage F).

The Swift engine owns the analytics (apple/HabitArenaKit/Sources/ArenaCore/Analytics/).
This script exists only to check it: it computes the same numbers another way, with the
Python engine as the answer key for the tables, and writes them as the Swift tests'
fixtures. It never touches your data (each contract case runs on a private copy).

    python3 tools/analytics_reference.py --fixtures   # rewrite the fixtures
    python3 tools/analytics_reference.py --check      # exit 1 when a fixture is out of date

Rules shared with Swift (SPEC 4u):
- Rounding is half up: floor(x * 10**places + 0.5) / 10**places (never round()).
- Random numbers come from SplitMix64, seeded with FNV-1a 64 of a text key.
- Quantiles interpolate between sorted values (type 7).
"""
import json
import math
import sys
from datetime import timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

FIXTURES = ROOT / "apple" / "HabitArenaKit" / "Tests" / "ArenaCoreTests" / "Fixtures" / "analytics"
CASES = ROOT / "contract" / "cases"
MASK = (1 << 64) - 1


# ── Shared helpers (Swift: Analytics/Common.swift) ───────────────────────────
def round_to(x, places=3):
    """Half up; never -0.0."""
    if not math.isfinite(x):
        return x
    m = 10 ** places
    r = math.floor(x * m + 0.5) / m
    return 0.0 if r == 0 else r


def fnv1a64(text):
    h = 0xCBF29CE484222325
    for b in text.encode("utf-8"):
        h ^= b
        h = (h * 0x100000001B3) & MASK
    return h


class SplitMix64:
    def __init__(self, seed=None, key=None):
        self.state = fnv1a64(key) if key is not None else (seed or 0) & MASK

    def next(self):
        self.state = (self.state + 0x9E3779B97F4A7C15) & MASK
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK
        return z ^ (z >> 31)

    def uniform(self):
        return (self.next() >> 11) * 2.0 ** -53

    def below(self, n):
        return min(n - 1, int(self.uniform() * n))


def median(xs):
    if not xs:
        return None
    s = sorted(xs)
    n = len(s)
    return s[n // 2] if n % 2 == 1 else (s[n // 2 - 1] + s[n // 2]) / 2


def mad(xs):
    m = median(xs)
    return None if m is None else median([abs(x - m) for x in xs])


def quantile(xs, q):
    if not xs:
        return None
    s = sorted(xs)
    h = (len(s) - 1) * max(0.0, min(1.0, q))
    lo = math.floor(h)
    hi = min(lo + 1, len(s) - 1)
    return s[lo] + (h - lo) * (s[hi] - s[lo])


def alpha(half_life):
    return 1 - 0.5 ** (1 / half_life)


def smooth(xs, a, start=0.0):
    v, out = start, []
    for x in xs:
        v += a * (x - v)
        out.append(v)
    return out


def hex64(v):
    return format(v, "016x")


# ── Fixtures ─────────────────────────────────────────────────────────────────
def common_vectors():
    """Fixed inputs and the outputs above, for AnalyticsTests.testHelpersMatchTheReference."""
    rounds = [(0.0, 3), (1.0, 3), (0.0625, 3), (2.5, 0), (-2.5, 0), (-0.0004, 3), (1.2345, 3), (2.675, 2),
              (123456.78949, 3), (1 / 3, 3), (2 / 3, 3), (1e-12, 3), (-1.0005, 3), (0.1 + 0.2, 1), (0.72, 2)]
    texts = ["", "a", "foobar", "deadline|d_1|2026-11-23", "goal|2026-11-23|c_1", "Nguyễn", "\U0001F525 streak"]
    keys = ["deadline|d_1|2026-11-23", "week|2026-11-23", ""]
    samples = [[], [5], [3, 1, 2], [4, 1, 3, 2], [1, 1, 1, 50], [2.5, -1, 0, 10.25, 3, 3]]
    qs = [0, 0.1, 0.25, 0.5, 0.85, 0.9, 1]
    series = [(2, [1, 1, 0, 1, 1, 1, 0.5, 1], 0.0), (14, [1, 0] * 10, 0.0), (42, [30, 60, 0, 90, 45], 30.0)]

    def stream(key):
        g, u, b = SplitMix64(key=key), SplitMix64(key=key), SplitMix64(key=key)
        return {"key": key, "next": [hex64(g.next()) for _ in range(5)],
                "uniform": [u.uniform() for _ in range(5)], "below10": [b.below(10) for _ in range(20)]}

    return {
        "round": [{"x": x, "places": p, "out": round_to(x, p)} for x, p in rounds],
        "fnv1a64": [{"text": t, "hex": hex64(fnv1a64(t))} for t in texts],
        "splitmix64": [stream(k) for k in keys],
        "stats": [{"xs": xs, "median": median(xs), "mad": mad(xs),
                   "quantiles": [{"q": q, "out": quantile(xs, q)} for q in qs]} for xs in samples],
        "smooth": [{"half_life": h, "alpha": alpha(h), "xs": xs, "start": s, "out": smooth(xs, alpha(h), s)}
                   for h, xs, s in series],
    }


def max_days():
    """rules.json analytics.max_days: how far back the input reaches."""
    rules = json.loads((ROOT / "config" / "rules.json").read_text())
    return max(1, int((rules.get("analytics") or {}).get("max_days", 3660)))


def first_day(starts, today, max_days):
    """The input's first day (Swift: AnalyticsInput.firstDay): the first match or care action,
    never later than today and at most max_days days back."""
    first = min(min(starts) if starts else today, today)
    return max(first, today - timedelta(days=max(1, max_days) - 1))


def input_summary(case_dir):
    """The day-by-day counts of AnalyticsInput.summary(), built from the Python engine's tables."""
    from core.clock import now_utc, parse_local
    from core.contract import _private_env
    from core.database import init_db
    from core.queries import get_current_app_state
    from core.streaks import to_logical_day

    meta = json.loads((case_dir / "case.json").read_text())
    with _private_env(case_dir / "events", meta["now"], meta["tz"]):
        get_current_app_state()   # rebuilds the tables, as the app does
        conn = init_db()
        try:
            today = to_logical_day(now_utc())
            schedule = {r["date"]: (r["type"] or "off") for r in conn.execute("SELECT date, type FROM schedule_days")}
            busy = {r["date"]: (r["reason"] or "") for r in conn.execute("SELECT date, reason FROM busy_days")}
            matches, care = [], []
            for r in conn.execute("SELECT * FROM matches ORDER BY start_time, id"):
                st = parse_local(r["start_time"])
                if st is not None:
                    matches.append((to_logical_day(st), dict(r)))
            for r in conn.execute("SELECT action_type, cp_earned, created_at FROM care_actions ORDER BY created_at, id"):
                at = parse_local(r["created_at"])
                if at is not None:
                    care.append((to_logical_day(at), dict(r)))
            weeks = [{"champion_id": r["champion_id"], "week_start": r["week_start"], "goal": int(r["goal"] or 0),
                      "wins": int(r["wins"] or 0), "met": bool(r["goal_met"]), "frozen": bool(r["frozen"]),
                      "in_progress": bool(r["in_progress"])}
                     for r in conn.execute("SELECT champion_id, week_start, goal, wins, goal_met, frozen, in_progress "
                                           "FROM weeks ORDER BY champion_id, week_start")]
        finally:
            conn.close()

    first = first_day([d for d, _ in matches] + [d for d, _ in care], today, max_days())
    days, d = [], first
    while d <= today:
        ms = [m for x, m in matches if x == d]
        cs = [c for x, c in care if x == d]
        iso = d.isoformat()
        days.append({
            "day": iso, "type": schedule.get(iso, "off"), "busy": busy.get(iso),
            "matches": len(ms), "wins": sum(1 for m in ms if m["is_win"]),
            "shipped": sum(1 for m in ms if m["outcome"] == "shipped"),
            "warmups": sum(1 for m in ms if m["is_warmup"]),
            "minutes": sum(int(m["duration_minutes"] or 0) for m in ms),
            "low": sum(1 for m in ms if m["energy"] == "low"),
            "medium": sum(1 for m in ms if m["energy"] == "medium"),
            "high": sum(1 for m in ms if m["energy"] == "high"),
            "care": len(cs), "care_cp": sum(int(c["cp_earned"] or 0) for c in cs),
        })
        d += timedelta(days=1)
    return {"today": today.isoformat(), "first": first.isoformat(), "days": days, "weeks": weeks}


def fixtures():
    """Every fixture file: name -> content."""
    out = {"common.json": common_vectors()}
    for case in sorted(p for p in CASES.iterdir() if p.is_dir()):
        out[f"input-{case.name}.json"] = input_summary(case)
    return out


def text(obj):
    return json.dumps(obj, indent=1, ensure_ascii=False) + "\n"


def write():
    FIXTURES.mkdir(parents=True, exist_ok=True)
    for name, obj in fixtures().items():
        (FIXTURES / name).write_text(text(obj))
        print("wrote", name)


def check():
    """The names of the fixtures that are missing or out of date."""
    stale = []
    for name, obj in fixtures().items():
        p = FIXTURES / name
        if not p.exists() or p.read_text() != text(obj):
            stale.append(name)
    return stale


if __name__ == "__main__":
    if "--fixtures" in sys.argv:
        write()
    else:
        bad = check()
        print("OK: the fixtures are current." if not bad else "Out of date: " + ", ".join(bad)
              + ". Run: python3 tools/analytics_reference.py --fixtures")
        sys.exit(1 if bad else 0)
