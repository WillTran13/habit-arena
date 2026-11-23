#!/usr/bin/env python3
"""The last check before the Mac app becomes the writer of your data.

    cd ~/Developer/habit-arena/apple && ./build.sh preflight

Read-only: it copies your event log into build-output, reads it, builds and tests.
It never writes your events, your databases, the writer lock, or anything outside
apple/build-output.

  1. Both apps find the same folders (storage.json).
  2. Who writes your data now.
  3. Nothing from the web app is still running.
  4. Every event in your log is applied by both engines, and both give the same numbers.
  5. Engine tests, every command script, and 20 new random scripts.
  6. The Mac app builds in Release (the copy you install).
  7. The Mac app has the web app's backup schedule (core/backup.py).

The last line is PREFLIGHT PASSED or PREFLIGHT FAILED. A WARN line needs a look, not a fix.
"""
import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

APPLE = Path(__file__).resolve().parents[1]
ROOT = APPLE.parent
OUT = APPLE / "build-output"
sys.path.insert(0, str(ROOT))

fails, warns = [], []


def say(level, text):
    (fails if level == "FAIL" else warns if level == "WARN" else []).append(text)
    print(f"{level:<5} {text}", flush=True)


def run(args, cwd=None):
    p = subprocess.run(args, capture_output=True, text=True, cwd=cwd)
    return p.returncode, p.stdout, p.stderr


def job(mode):
    """One build.sh job. Its full log is kept as build-output/preflight-<mode>.txt."""
    code, out, err = run(["/bin/bash", str(APPLE / "build.sh"), mode], cwd=str(APPLE))
    (OUT / f"preflight-{mode}.txt").write_text(out + err, encoding="utf-8")
    return code, out + err


def same_folders(arena):
    print("== 1. Both apps find the same folders")
    from core import paths
    py = paths.layout()
    code, out, err = run([arena, "folders"])
    try:
        sw = json.loads(out)
    except ValueError:
        say("FAIL", f"the Mac app's folders: {(out + err).strip()[:300]}")
        return None
    for kind in ("events", "data", "backups", "cloud"):
        a, b = os.path.normpath(py[kind]), os.path.normpath(sw[kind])
        if a == b:
            say("OK", f"{kind}: {a}")
        else:
            say("FAIL", f"{kind}: the web app uses {a}, the Mac app would use {b}")
    files = sorted(Path(sw["events"]).glob("*.jsonl"))
    if files:
        say("OK", "event files: " + ", ".join(f.name for f in files))
    else:
        say("FAIL", f"no event files in {sw['events']}")
    return sw


def writer(sw):
    print("== 2. Who writes your data now")
    from core.events import writer_lock_owner
    py = writer_lock_owner()
    if (py or None) != (sw.get("writer") or None):
        say("FAIL", f"the apps read the lock differently: web app {py!r}, Mac app {sw.get('writer')!r}")
    elif py == "swift":
        say("OK", "the Mac app already writes (events/.writer says swift)")
    else:
        say("OK", "the web app writes now (" + ("events/.writer says python" if py else "no lock file")
            + "); the Mac app only reads")


def web_app():
    print("== 3. The web app")
    found = []
    for pattern in ("server.py", "menubar.py"):
        code, out, err = run(["pgrep", "-fl", pattern])
        found += [line.strip() for line in out.splitlines() if line.strip()]
    code, out, err = run(["lsof", "-nP", "-iTCP:8080", "-sTCP:LISTEN"])
    port = [line.strip() for line in out.splitlines()[1:] if line.strip()]
    for line in found:
        say("WARN", f"still running: {line[:150]}")
    for line in port:
        say("WARN", f"port 8080 is open: {line[:150]}")
    if found or port:
        say("WARN", "stop the web app before you switch: Ctrl+C in its Terminal, and quit its menu bar icon")
    else:
        say("OK", "the web app is not running")
    agents = Path.home() / "Library" / "LaunchAgents"
    for f in sorted(agents.glob("*")) if agents.exists() else []:
        n = f.name.lower()
        if "habit" in n or "arena" in n:
            if "history" in n:
                say("OK", f"login job {f.name}: the daily history copy; it serves both apps, keep it")
            elif "shadow" in n:
                say("OK", f"login job {f.name}: the nightly check; not needed after the switch")
            else:
                say("WARN", f"login job {f.name}: if it starts the web app, turn it off")


def every_event():
    print("== 4. Every event, both engines")
    code, text = job("events")
    real = OUT / "real-events"
    files = sorted(real.glob("*.jsonl"))
    if code != 0 or not files:
        say("FAIL", "could not copy your event log (build-output/preflight-events.txt)")
        return
    ids, bad, lines, repeated = {}, [], 0, 0
    for f in files:
        text = f.read_bytes().decode("utf-8", errors="replace")
        for i, raw in enumerate(text.splitlines(), 1):
            s = raw.strip()
            if not s:
                continue
            lines += 1
            try:
                ev = json.loads(s)
            except ValueError:
                bad.append(f"{f.name} line {i}")
                continue
            if not isinstance(ev, dict) or not ev.get("event_id"):
                bad.append(f"{f.name} line {i}")
                continue
            key = str(ev["event_id"])
            repeated += key in ids
            ids.setdefault(key, ev)
    say("OK", f"your log: {len(ids)} events in {lines} lines, {len(files)} file(s)"
        + (f"; {repeated} repeated, counted once" if repeated else ""))
    for b in bad:
        say("WARN", f"a broken line, skipped by both apps: {b}")

    code, text = job("parity")
    if "PARITY PASSED" in text and "[real-data] OK" in text:
        say("OK", "same tables, state and page data in both engines: every test case and your log")
    else:
        say("FAIL", "the engines differ (build-output/preflight-parity.txt)")
        for line in text.splitlines():
            if line.startswith("[") or line.startswith("    "):
                print("      " + line[:200])
    try:
        both = {name: json.loads((OUT / "parity" / f"real-data.{name}.json").read_text())
                for name in ("python", "swift")}
    except (OSError, ValueError):
        say("FAIL", "no parity output for your log")
        return
    for name, label in (("python", "web app"), ("swift", "Mac app")):
        rows = both[name]["tables"].get("processed_events", [])
        got = {str(r["event_id"]) for r in rows}
        missing = sorted(set(ids) - got)
        undone = sum(1 for r in rows if str(r.get("event_type", "")).startswith("undone:"))
        if missing:
            say("FAIL", f"the {label} did not apply {len(missing)} event(s): " + ", ".join(missing[:8]))
        else:
            say("OK", f"the {label} applied all {len(got)} events" + (f" ({undone} taken back by Undo)" if undone else ""))
        for r in rows:
            if str(r.get("event_type", "")).startswith("error:"):
                say("WARN", f"the {label} could not apply {r['event_id']}: {str(r['event_type'])[:150]}")
    t = both["swift"]["tables"]
    say("OK", "in the Mac app: " + ", ".join(f"{len(t.get(k, []))} {k.replace('_', ' ')}"
                                            for k in ("champions", "matches", "care_actions", "tasks", "deadlines")))


def tests(arena):
    print("== 5. Tests and command scripts")
    code, text = job("test")
    runs = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", text)
    if runs and runs[-1][1] == "0" and "error:" not in text:
        say("OK", f"engine tests: {runs[-1][0]} of {runs[-1][0]} pass")
    else:
        say("FAIL", "engine tests (build-output/preflight-test.txt)")
    code, text = job("commands")
    if "COMMANDS PASSED" in text:
        n = text.count("] OK")
        say("OK", f"command scripts: {n} of {n} write the same events and give the same numbers in both engines")
    else:
        say("FAIL", "command scripts (build-output/preflight-commands.txt)")
    code, out, err = run([sys.executable, str(APPLE / "tools" / "commands.py"), "--arena", arena,
                          "--out", str(OUT / "fuzz"), "--fuzz", "20", "--seed", "300"], cwd=str(APPLE))
    (OUT / "preflight-fuzz.txt").write_text(out + err, encoding="utf-8")
    if "COMMANDS PASSED" in out:
        say("OK", f"20 new random scripts (seeds 300 to 319): equal, {out.count(' event lines')} scripts checked")
    else:
        say("FAIL", "random scripts (build-output/preflight-fuzz.txt)")


def release():
    print("== 6. The Mac app")
    code, text = job("release")
    app = OUT / "Release" / "HabitArena.app"
    if "BUILD SUCCEEDED" in text and app.exists():
        say("OK", f"builds in Release: {app}")
        code, text = job("releaseshots")
        m = re.search(r"release shots exit (\d+), (\d+) pictures", text)
        if code == 0 and m:
            say("OK", f"the Release app starts and draws every page and moment ({m.group(2)} pictures, demo data)")
        else:
            say("FAIL", "the Release app did not draw its pages (build-output/preflight-releaseshots.txt)")
    else:
        say("FAIL", "the Release build (build-output/preflight-release.txt and xcodebuild-release.log)")


def backup_schedule():
    """The backup schedule changed in Python on November 23, 2026 (core/backup.py). With the
    old schedule the Mac app, as the writer, would make one backup a week and keep 12."""
    src = APPLE / "HabitArenaKit" / "Sources" / "ArenaCore" / "Commands" / "Backups.swift"
    try:
        text = src.read_text(encoding="utf-8")
    except OSError:
        return say("FAIL", f"Cannot read {src.name}")
    if "keep_daily_days" in text and "every_minutes" in text:
        say("OK", "The Mac app has the same backup schedule as the web app")
    else:
        say("FAIL", "The Mac app still has the old weekly backup schedule (Backups.swift). "
                    "Port core/backup.py first: as the writer it would keep only the newest 12 backups.")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--arena", required=True)
    a = ap.parse_args()
    sw = same_folders(a.arena)
    if sw is not None:
        writer(sw)
    web_app()
    backup_schedule()
    every_event()
    tests(a.arena)
    release()
    print()
    if fails:
        print(f"PREFLIGHT FAILED: {len(fails)} problem(s) above. Do not switch yet.")
        return 1
    print("PREFLIGHT PASSED: ready to switch" + (f" ({len(warns)} warning(s) above)" if warns else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
