#!/usr/bin/env python3
"""
Parity: the Swift engine must turn the same events into the same tables, the same
state and the same page data as the Python engine (docs/SWIFT_TRANSITION.md, section 10).

    python3 apple/tools/parity.py --arena PATH/TO/arena [--out DIR] [--only CASE]

Cases: every contract case, plus apple/build-output/real-events when it exists (a
read-only copy of the real log made by `apple/build.sh events`). Each engine works on
its own private copy. Prints every difference with its path; exits 1 when any differ.
"""
import argparse
import json
import re
import math
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

APPLE = Path(__file__).resolve().parent.parent
ROOT = APPLE.parent
sys.path.insert(0, str(ROOT))

# Fields that differ by design: the moment each engine read the clock, file paths.
IGNORE = {
    "state.now.local", "state.active_match.elapsed_seconds", "reads.summary.generated_at",
}
IGNORE_SUFFIX = ("rebuild_seconds",)

# Added after the switch (November 2026), so only the Swift engine has them. Python never
# writes these events, so in every case these must be empty or absent; they are not compared.
# Each is matched as the end of a path (the command tool puts "step N ..." in front).

# Swift-only features that change a value Python also has, on purpose (November 2026): the rest
# day planner (Rest.swift) picks the week's rest day, so the healthy-week suggestions differ,
# and its plan (rest_plan) exists only in Swift. Paths that match are not compared at all.
INTENDED = re.compile(r"(^|[.\]])rest_plan($|[.\[])|health(\.\w+|\[\d+\])\.suggestions")
SWIFT_ONLY = {
    "tables.match_pauses", "tables.moods", "mood_today", "tables.deadline_steps", "step_quests",
    "tables.insider_readings", "tables.big_ideas",
    "active_match.paused", "active_match.paused_at", "active_match.pause_seconds",
    "active_match.paused_seconds", "active_match.pauses",
}
# Since switch day the Mac app writes your log, so a real log can hold the events behind those
# fields. Python skips these events, so a log that has one may fill a Swift-only field: then the
# field is not compared (and the run says so). Every other value is still compared.
SWIFT_ONLY_EVENTS = {"match_paused", "match_resumed", "mood_logged",
                     "insider_reading_saved", "big_idea_added", "big_idea_updated"}   # the Insider (November 30, 2026)


def swift_only_events(events_dir) -> set:
    """The Swift-only event types in a log folder."""
    found = set()
    for f in Path(events_dir).glob("*.jsonl"):
        for line in f.read_text(encoding="utf-8", errors="replace").splitlines():
            try:
                kind = json.loads(line).get("event_type")
            except (ValueError, AttributeError):
                continue
            if kind in SWIFT_ONLY_EVENTS:
                found.add(kind)
    return found


def python_one(events: str, now: str, tz: str) -> dict:
    """Run the Python engine on a private copy (in this process; called in a child)."""
    home = Path(tempfile.mkdtemp(prefix="ha-py-"))
    (home / "events").mkdir()
    for f in Path(events).glob("*.jsonl"):
        shutil.copy2(f, home / "events" / f.name)
    os.environ["HABIT_ARENA_HOME"] = str(home)
    os.environ["HABIT_ARENA_NOW"] = now
    os.environ["HABIT_ARENA_TZ"] = tz
    from core.events import rebuild_database
    from core.queries import get_current_app_state
    rebuild_database()
    tables = python_tables()
    state = get_current_app_state()
    reads = python_reads()
    shutil.rmtree(home, ignore_errors=True)
    return {"tables": tables, "state": state, "reads": reads}


def python_tables() -> dict:
    """Every table, rows sorted, in the same shape as Swift's dumpTables()."""
    from core.database import ALL_TABLES, init_db
    conn = init_db()
    tables = {}
    for t in ALL_TABLES:
        rows = []
        for r in conn.execute(f"SELECT * FROM {t}"):
            o = dict(r)
            if t == "processed_events":
                o.pop("processed_at", None)
                if str(o.get("event_type", "")).startswith("error:"):
                    o["event_type"] = ":".join(str(o["event_type"]).split(":")[:2])
            if t == "meta" and o.get("key") == "schema_version":
                continue
            rows.append(o)
        rows.sort(key=lambda o: json.dumps(o, sort_keys=True))
        tables[t] = rows
    conn.close()
    return tables


def python_reads() -> dict:
    """The other read endpoints, in the same shape as Swift's parityReads()."""
    out = {}
    try:
        from core.stats import compute_stats_summary, compute_weekly_recap
        for period in ("week", "month", "season", "year", "all"):
            out[f"stats_{period}"] = compute_stats_summary(period=period)
        out["weekly_recap"] = compute_weekly_recap()
    except Exception as e:  # noqa: BLE001
        out["stats_error"] = str(e)
    try:
        from core.database import init_db
        from core.shop import wishlist
        conn = init_db()
        out["wishlist"] = wishlist(conn)
        conn.close()
    except Exception as e:  # noqa: BLE001
        out["wishlist_error"] = str(e)
    try:
        from core.deadlines import get_deadlines_summary
        out["deadlines"] = get_deadlines_summary()
    except Exception as e:  # noqa: BLE001
        out["deadlines_error"] = str(e)
    try:
        from core.profile import champion_profile, season_history
        from core.queries import get_current_app_state
        s = get_current_app_state()
        out["profiles"] = {c["id"]: champion_profile(c["id"]) for c in s["champions"]}
        out["season_history"] = season_history()
    except Exception as e:  # noqa: BLE001
        out["profile_error"] = str(e)
    try:
        from core.seasons import get_unlocks_status
        out["unlocks"] = get_unlocks_status()
    except Exception as e:  # noqa: BLE001
        out["unlocks_error"] = str(e)
    try:
        from core.sync import generate_summary_json
        out["summary"] = generate_summary_json()
    except Exception as e:  # noqa: BLE001
        out["summary_error"] = str(e)
    return out


def norm(v):
    if isinstance(v, bool) or v is None or isinstance(v, str):
        return v
    if isinstance(v, (int, float)):
        return float(v)
    return v


def diff(a, b, path, out, limit=60, swift_only_ok=False):
    """swift_only_ok: the log has Swift-only events, so a Swift-only field may have content."""
    if len(out) >= limit or path in IGNORE or path.endswith(IGNORE_SUFFIX):
        return
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b)):
            if INTENDED.search(f"{path}.{k}"):
                continue   # differs from Python on purpose (see INTENDED)
            if k not in a:
                if any(f"{path}.{k}".endswith(x) for x in SWIFT_ONLY) and (swift_only_ok or not b[k]):
                    continue   # a Swift-only field: empty, or filled by Swift-only events
                out.append(f"{path}.{k}: only in Swift = {json.dumps(b[k])[:160]}")
            elif k not in b:
                out.append(f"{path}.{k}: only in Python = {json.dumps(a[k])[:160]}")
            else:
                diff(a[k], b[k], f"{path}.{k}", out, limit, swift_only_ok)
        return
    if isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            out.append(f"{path}: {len(a)} items in Python, {len(b)} in Swift")
        for i, (x, y) in enumerate(zip(a, b)):
            diff(x, y, f"{path}[{i}]", out, limit, swift_only_ok)
        return
    na, nb = norm(a), norm(b)
    if isinstance(na, float) and isinstance(nb, float):
        if math.isclose(na, nb, rel_tol=1e-9, abs_tol=1e-9):
            return
    elif na == nb:
        return
    out.append(f"{path}: Python {json.dumps(a)[:160]} != Swift {json.dumps(b)[:160]}")


def cases(only=None):
    found = []
    for c in sorted((ROOT / "contract" / "cases").iterdir()):
        meta = c / "case.json"
        if meta.exists():
            m = json.loads(meta.read_text())
            found.append((c.name, str(c / "events"), m["now"], m["tz"]))
    # Stress cases that have no expected.json: Python and Swift are compared directly.
    extra = APPLE / "tools" / "cases"
    for c in sorted(extra.iterdir()) if extra.exists() else []:
        meta = c / "case.json"
        if meta.exists():
            m = json.loads(meta.read_text())
            found.append((c.name, str(c / "events"), m["now"], m["tz"]))
    real = APPLE / "build-output" / "real-events"
    if real.exists() and any(real.glob("*.jsonl")):
        now = (real / "NOW").read_text().strip() if (real / "NOW").exists() else "2026-11-22T12:00:00Z"
        found.append(("real-data", str(real), now, os.environ.get("PARITY_TZ", "America/Los_Angeles")))
    return [c for c in found if not only or c[0] == only]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--arena", required=False)
    ap.add_argument("--out", default=str(APPLE / "build-output" / "parity"))
    ap.add_argument("--only")
    ap.add_argument("--python-one", nargs=3)
    a = ap.parse_args()
    if a.python_one:
        print(json.dumps(python_one(*a.python_one), default=str))
        return 0
    out_dir = Path(a.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    bad = 0
    for name, events, now, tz in cases(a.only):
        py = subprocess.run([sys.executable, __file__, "--python-one", events, now, tz],
                            capture_output=True, text=True, cwd=str(ROOT))
        if py.returncode != 0:
            print(f"[{name}] Python failed:\n{py.stderr[-2000:]}")
            bad += 1
            continue
        sw = subprocess.run([a.arena, "dump", "--events", events, "--repo", str(ROOT), "--now", now, "--tz", tz],
                            capture_output=True, text=True)
        if sw.returncode != 0:
            print(f"[{name}] Swift failed:\n{sw.stderr[-2000:]}")
            bad += 1
            continue
        pj, sj = json.loads(py.stdout), json.loads(sw.stdout)
        (out_dir / f"{name}.python.json").write_text(json.dumps(pj, indent=1, sort_keys=True))
        (out_dir / f"{name}.swift.json").write_text(json.dumps(sj, indent=1, sort_keys=True))
        problems = []
        swift_events = swift_only_events(events)
        for part in ("tables", "state", "reads"):
            if part in sj:
                diff(pj.get(part), sj.get(part), part, problems, swift_only_ok=bool(swift_events))
        secs = sj.get("rebuild_seconds")
        print(f"[{name}] {'OK' if not problems else f'{len(problems)} differences'}"
              + (f"  (Swift rebuild {secs:.2f}s)" if isinstance(secs, (int, float)) else ""))
        if swift_events:
            print(f"    note: the log has Swift-only events ({', '.join(sorted(swift_events))}); "
                  "their Swift-only fields are not compared")
        for p in problems:
            print("   ", p)
        bad += bool(problems)
    print("PARITY", "PASSED" if not bad else f"FAILED in {bad} case(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
