#!/usr/bin/env python3
"""
The nightly check: every copy of your data and code is current (core/nightly.py).

  python3 tools/nightly.py install    run it every night at 03:30 (macOS launch agent;
                                      a missed run happens when the Mac wakes)
  python3 tools/nightly.py run        run it now
  python3 tools/nightly.py status     what the last run found
  python3 tools/nightly.py uninstall  stop the nightly run (every copy stays)

What one run does:
  data    copies the event files to your private data repo and pushes
  drill   restores the copies into throwaway folders and checks the numbers
  backup  checks that the newest iCloud backup keeps up with the log
  code    pushes commits that are not on GitHub yet (never forced; nothing is committed for you)

It never asks for a password and never shows an alert. Settings shows the result.
The time and the code push are in config/rules.json (backup.nightly).
"""
import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from core import history, nightly, paths  # noqa: E402

MARK = {True: "OK  ", False: "FIX ", None: "--  "}


def _report(res: dict) -> None:
    for s in res.get("steps", []):
        print(f"{MARK[s['ok']]} {s['step']:<7} {s['detail']}")
    print()
    print("Every copy is current." if res.get("ok") else f"{len(res.get('problems', []))} thing(s) to fix (the FIX lines above).")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd")
    for name in ("run", "status", "install", "uninstall"):
        sub.add_parser(name)
    args = ap.parse_args()

    if args.cmd in ("install", "uninstall") and paths.is_sandboxed():
        raise SystemExit("HABIT_ARENA_HOME is set; unset it to change the nightly run for your real data.")
    if args.cmd == "run":
        res = nightly.run()
        _report(res)
        return 0 if res["ok"] else 1
    if args.cmd == "install":
        res = nightly.install_agent(sys.executable, ROOT)
        print(("Installed: " if res["ok"] else "Could not start the launch agent: ") + (res["error"] or res["path"]))
        cfg = nightly._cfg()
        print(f"It runs every night at {int(cfg['hour']):02d}:{int(cfg['minute']):02d}. If the code folder moves, run install again.")
        if not history.is_configured():
            print("One step is missing: python3 tools/history.py setup --remote <your habit-arena-data URL>")
        print("Try it now: python3 tools/nightly.py run")
        return 0 if res["ok"] else 1
    if args.cmd == "uninstall":
        history.uninstall_agent()
        print("Stopped the nightly run. Every copy stays as it is.")
        return 0
    last = nightly.last_run()
    if not last:
        print("The nightly check has not run yet. Run it now: python3 tools/nightly.py run")
        return 0
    print(f"Last run: {last.get('at')}")
    _report(last)
    print(json.dumps({"agent_installed": history.agent_path().exists()}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
