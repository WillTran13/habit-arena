#!/usr/bin/env python3
"""
Command parity (docs/SWIFT_TRANSITION.md, plan P6): every write must be the same.

    python3 apple/tools/commands.py --arena PATH/TO/arena [--only NAME] [--out DIR]

A command script (apple/tools/scripts/*.json) is a list of steps: POST commands with their
bodies (exactly what a web button sends), raw events (like the Python tests write), clock
moves, and reads. Each engine runs the script from its own empty folder (or a copy of a
contract case's events) with a frozen clock and counting ids: Python's uuid.uuid4 is
patched, Swift's IDSource counts the same way. So:

- the event logs must be equal byte for byte (trap 11: either app can read what the other wrote),
- every response must be equal (the 500 error text aside: it comes from each language),
- the final tables, state and page data must be equal,
- Banked.md must be equal.

Python runs through server.py's own do_POST, so routing, Undo grouping and the action
labels are tested too, not only the core functions.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

APPLE = Path(__file__).resolve().parent.parent
ROOT = APPLE.parent
SCRIPTS = APPLE / "tools" / "scripts"
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(APPLE / "tools"))


def python_run(script_path: str, home_dir: str) -> dict:
    """Run one script through Python (in a child process: it patches uuid and the clock)."""
    script = json.loads(Path(script_path).read_text(encoding="utf-8"))
    home = Path(home_dir)
    (home / "events").mkdir(parents=True, exist_ok=True)
    if script.get("seed"):
        for f in sorted((ROOT / "contract" / "cases" / script["seed"] / "events").glob("*.jsonl")):
            shutil.copy2(f, home / "events" / f.name)
    os.environ["HABIT_ARENA_HOME"] = str(home)
    os.environ["HABIT_ARENA_TZ"] = script.get("tz", "America/Los_Angeles")
    os.environ["HABIT_ARENA_NOW"] = script["start"]
    if script.get("campaign_date"):
        # A stand-in day for the campaign (dev mode), so world projects can open in a test.
        os.environ["HABIT_ARENA_DEV"] = "1"
        os.environ["HABIT_ARENA_CAMPAIGN_DATE"] = script["campaign_date"]

    # Counting ids: the n-th uuid4 is UUID(int=n << 96), like Swift's IDSource.
    import uuid
    counter = [0]

    def counting_uuid4():
        counter[0] += 1
        return uuid.UUID(int=counter[0] << 96)
    uuid.uuid4 = counting_uuid4

    # A frozen clock: now_utc() is exactly HABIT_ARENA_NOW (it normally runs on in real time).
    from datetime import datetime, timedelta, timezone
    import core.clock as clock
    frozen = datetime(2000, 1, 1, tzinfo=timezone.utc)

    class Frozen(datetime):
        @classmethod
        def now(cls, tz=None):
            return frozen if tz is not None else frozen.replace(tzinfo=None)
    clock.datetime = Frozen
    clock._REAL_START = frozen

    import server
    server.set_macos_focus_mode = lambda *_a, **_k: None
    from core.events import append_event, create_event
    from core.queries import get_current_app_state
    from core.streaks import to_logical_day, week_start_of
    from parity import python_reads, python_tables

    saved = {}

    def now_utc():
        return clock.now_utc()

    def token(s: str):
        if s.startswith("$ref:"):
            parts = s[5:].split(".")
            cur = saved.get(parts[0])
            for p in parts[1:]:
                if isinstance(cur, list) and p.isdigit():
                    cur = cur[int(p)] if int(p) < len(cur) else None
                elif isinstance(cur, dict):
                    cur = cur.get(p)
                else:
                    cur = None
            return cur
        m = re.fullmatch(r"\$now(?:([+-]\d+)m)?", s)
        if m:
            return (now_utc() + timedelta(minutes=int(m.group(1) or 0))).isoformat()
        m = re.fullmatch(r"\$today([+-]\d+)?", s)
        if m:
            return (to_logical_day(now_utc()) + timedelta(days=int(m.group(1) or 0))).isoformat()
        m = re.fullmatch(r"\$week([+-]\d+)?", s)
        if m:
            return (week_start_of(to_logical_day(now_utc())) + timedelta(days=int(m.group(1) or 0))).isoformat()
        raise ValueError(f"unknown value {s}")

    def resolve(v):
        if isinstance(v, dict):
            return {k: resolve(x) for k, x in v.items()}
        if isinstance(v, list):
            return [resolve(x) for x in v]
        if isinstance(v, str) and v.startswith("$"):
            return token(v)
        return v

    def web(data):
        """What the browser receives: send_json() writes with default=str."""
        return json.loads(json.dumps(data, ensure_ascii=False, default=str))

    def handler(path: str):
        h = object.__new__(server.HabitArenaHandler)
        h.path = path
        return h

    def post(path: str, body: dict):
        h = handler(path)
        h.read_json_body = lambda: body
        got = {}

        def send_json(data, status=200):
            got["status"], got["body"] = status, web(data)
        h.send_json = send_json
        h.do_POST()
        return got["status"], got["body"]

    def read(what: str, args: list):
        from core.codex import get_changelog, get_codex_chapters
        from core.content import campaign, campaign_today
        from core.deadlines import get_deadlines_summary
        from core.profile import champion_profile, season_history
        from core.seasons import get_unlocks_status
        from core.seasons_calc import parse_season_key
        from core.stats import compute_stats_summary, compute_weekly_recap
        from core.sync import generate_summary_json
        from core.tree import parse_quick_capture
        arg = args[0] if args else None
        h = handler("/api/" + what)
        if what == "state":
            return get_current_app_state()
        if what == "shop":
            return server._shop()
        if what == "schedule":
            return h._schedule(arg)
        if what == "deadlines":
            return {"deadlines": get_deadlines_summary()}
        if what == "recap":
            return compute_weekly_recap()
        if what == "stats":
            return compute_stats_summary(period=arg or "season", champion_id=args[1] if len(args) > 1 else None)
        if what == "unlocks":
            return get_unlocks_status()
        if what == "season_history":
            return season_history()
        if what == "season_recap":
            year, season = parse_season_key(arg)
            return h._season_recap(season, year)
        if what == "year_wrapped":
            return h._year_wrapped(int(arg))
        if what == "profile":
            return champion_profile(arg)
        if what == "codex":
            return {"chapters": get_codex_chapters(), "changelog": get_changelog()}
        if what == "campaign":
            return campaign(campaign_today())
        if what == "summary":
            return generate_summary_json()
        if what == "capture_preview":
            return parse_quick_capture(arg, get_current_app_state()["champions"])
        raise ValueError(f"unknown read {what}")

    steps = []
    for i, step in enumerate(script["steps"]):
        if "at" in step:
            os.environ["HABIT_ARENA_NOW"] = step["at"]
            steps.append({"i": i, "clock": now_utc().isoformat()})
        elif "advance" in step:
            os.environ["HABIT_ARENA_NOW"] = (now_utc() + timedelta(minutes=int(step["advance"]))).isoformat()
            steps.append({"i": i, "clock": now_utc().isoformat()})
        elif "post" in step:
            status, body = post(step["post"], resolve(step.get("body", {})))
            if step.get("save"):
                saved[step["save"]] = body
            steps.append({"i": i, "post": step["post"], "status": status, "body": body})
        elif "event" in step:
            dev = step.get("device", "mac")
            append_event(create_event(step["event"], resolve(step.get("data", {})), device=dev), device=dev)
            steps.append({"i": i, "event": step["event"]})
        elif "read" in step:
            body = web(read(step["read"], [resolve(a) for a in step.get("args", [])]))
            if step.get("save"):
                saved[step["save"]] = body
            steps.append({"i": i, "read": step["read"], "body": body})
        else:
            raise ValueError(f"unknown step {i}")

    log = {f.name: f.read_text(encoding="utf-8") for f in sorted((home / "events").glob("*.jsonl"))}
    files = {}
    banked = home / "data" / "Banked.md"
    if banked.exists():
        files["Banked.md"] = banked.read_text(encoding="utf-8")
    state = get_current_app_state()
    return web({"steps": steps, "log": log, "files": files, "tables": python_tables(), "state": state,
                "reads": python_reads()})


def compare(name: str, py: dict, sw: dict) -> list:
    from parity import diff
    problems = []
    # 1. The event logs, byte for byte.
    for fname in sorted(set(py["log"]) | set(sw["log"])):
        a, b = py["log"].get(fname), sw["log"].get(fname)
        if a == b:
            continue
        if a is None or b is None:
            problems.append(f"log {fname}: only in {'Swift' if a is None else 'Python'}")
            continue
        la, lb = a.split("\n"), b.split("\n")
        for n, (x, y) in enumerate(zip(la, lb)):
            if x != y:
                problems.append(f"log {fname} line {n + 1}:\n      Python {x[:400]}\n      Swift  {y[:400]}")
                break
        else:
            problems.append(f"log {fname}: {len(la)} lines in Python, {len(lb)} in Swift")
    # 2. Every response.
    if len(py["steps"]) != len(sw["steps"]):
        problems.append(f"steps: {len(py['steps'])} in Python, {len(sw['steps'])} in Swift")
    for a, b in zip(py["steps"], sw["steps"]):
        label = f"step {a['i']} {a.get('post') or a.get('read') or a.get('event') or 'clock'}"
        if a.get("status") == 500 or b.get("status") == 500:
            # Unexpected errors: the message comes from each language; the status and code must agree.
            if (a.get("status"), (a.get("body") or {}).get("code")) != (b.get("status"), (b.get("body") or {}).get("code")):
                problems.append(f"{label}: Python {a.get('status')} {json.dumps(a.get('body'))[:300]}"
                                f" != Swift {b.get('status')} {json.dumps(b.get('body'))[:300]}")
            continue
        out = []
        diff(a, b, label, out, limit=12)
        problems += out
    # 3. Files outside the log, the final tables, state and page data.
    out = []
    diff(py["files"], sw["files"], "files", out)
    for part in ("tables", "state", "reads"):
        diff(py.get(part), sw.get(part), part, out)
    return problems + out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--arena")
    ap.add_argument("--only")
    ap.add_argument("--out", default=str(APPLE / "build-output" / "commands"))
    ap.add_argument("--python-run", nargs=2)
    ap.add_argument("--fuzz", type=int, default=0, help="run this many random scripts (apple/tools/fuzz.py) instead")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--steps", type=int, default=80)
    a = ap.parse_args()
    if a.python_run:
        print(json.dumps(python_run(*a.python_run), ensure_ascii=False))
        return 0
    out_dir = Path(a.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    bad = 0
    if a.fuzz:
        from fuzz import generate
        scripts = generate(a.fuzz, a.seed, a.steps, out_dir / "fuzz-scripts")
    else:
        scripts = sorted(SCRIPTS.glob("*.json"))
    for path in scripts:
        name = path.stem
        if a.only and name != a.only:
            continue
        py_home, sw_home = tempfile.mkdtemp(prefix="ha-cmd-py-"), tempfile.mkdtemp(prefix="ha-cmd-sw-")
        try:
            env = dict(os.environ, PYTHONIOENCODING="utf-8")
            py = subprocess.run([sys.executable, __file__, "--python-run", str(path), py_home],
                                capture_output=True, text=True, encoding="utf-8", cwd=str(ROOT), env=env)
            if py.returncode != 0:
                print(f"[{name}] Python failed:\n{py.stderr[-3000:]}")
                bad += 1
                continue
            sw = subprocess.run([a.arena, "script", "--script", str(path), "--home", sw_home, "--repo", str(ROOT)],
                                capture_output=True, text=True, encoding="utf-8")
            if sw.returncode != 0:
                print(f"[{name}] Swift failed:\n{sw.stderr[-3000:]}")
                bad += 1
                continue
            pj, sj = json.loads(py.stdout), json.loads(sw.stdout)
        finally:
            shutil.rmtree(py_home, ignore_errors=True)
            shutil.rmtree(sw_home, ignore_errors=True)
        private = json.loads(path.read_text(encoding="utf-8")).get("private", False)
        problems = compare(name, pj, sj)
        if private:
            # This script opens season content before its time: keep it in memory only, and
            # report where a difference is, never what the content says.
            problems = [p.split("\n")[0].split(": ")[0] + ": differs" for p in problems]
        elif problems or not a.fuzz:
            (out_dir / f"{name}.python.json").write_text(json.dumps(pj, indent=1, ensure_ascii=False))
            (out_dir / f"{name}.swift.json").write_text(json.dumps(sj, indent=1, ensure_ascii=False))
        writes = sum(len([x for x in t.split("\n") if x]) for t in pj["log"].values())
        print(f"[{name}] {'OK' if not problems else f'{len(problems)} differences'}  "
              f"({len(pj['steps'])} steps, {writes} event lines)")
        for p in problems[:40]:
            print("   ", p)
        bad += bool(problems)
    print("COMMANDS", "PASSED" if not bad else f"FAILED in {bad} script(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
