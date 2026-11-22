#!/usr/bin/env python3
"""
The daily history copy of your event files (Revision 6, D3). See docs/RECOVERY.md.

  python3 tools/history.py setup --remote https://github.com/<you>/habit-arena-data.git
                                     clone your private data repo next to the data, take the first copy, push
  python3 tools/history.py install   run the copy every day at 03:30 (macOS launch agent; missed runs happen at wake)
  python3 tools/history.py run       copy now (commit only when something changed), then push
  python3 tools/history.py status    where the history lives and how the last copy went
  python3 tools/history.py uninstall stop the daily run (the history itself stays)

Pushing uses your Git login (for example `gh auth login`). It never asks for a password:
if the push fails, the copy is still committed locally and the next run pushes it.
"""
import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from core import history, paths  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd")
    s = sub.add_parser("setup")
    s.add_argument("--remote", required=True, help="the private repo URL, for example https://github.com/you/habit-arena-data.git")
    s.add_argument("--no-push", action="store_true")
    sub.add_parser("run")
    sub.add_parser("status")
    sub.add_parser("install")
    sub.add_parser("uninstall")
    args = ap.parse_args()

    if args.cmd in ("setup", "install") and paths.is_sandboxed():
        raise SystemExit("HABIT_ARENA_HOME is set; unset it to set up the history for your real data.")
    if args.cmd == "setup":
        res = history.setup(args.remote, push=not args.no_push)
        print(f"History folder: {history.history_dir()}")
        _report(res)
        if res.get("ok"):
            print("Next: python3 tools/history.py install   (runs the copy every day)")
        return 0 if res.get("ok") else 1
    if args.cmd == "run":
        res = history.snapshot()
        _report(res)
        return 0 if res.get("ok") else 1
    if args.cmd == "install":
        if not history.is_configured():
            raise SystemExit("Run setup first.")
        res = history.install_agent(sys.executable, ROOT)
        print(("Installed: " if res["ok"] else "Could not start the launch agent: ") + (res["error"] or res["path"]))
        print("It runs every day at 03:30. If the code folder moves, run install again.")
        return 0 if res["ok"] else 1
    if args.cmd == "uninstall":
        history.uninstall_agent()
        print("Stopped the daily run. The history folder and the GitHub repo stay as they are.")
        return 0
    print(json.dumps(history.status(), indent=2))
    return 0


def _report(res: dict) -> None:
    if res.get("reason") == "not_set_up":
        print("Not set up yet. Run: python3 tools/history.py setup --remote <your habit-arena-data URL>")
        return
    print(f"Events in the history: {res.get('events')}")
    print("Copied: " + (", ".join(res.get("copied") or []) or "nothing new"))
    if res.get("commit"):
        print(f"Committed: {res['commit']}")
    if res.get("pushed") is True:
        print("Pushed to GitHub.")
    elif res.get("pushed") is False:
        print(f"Not pushed: {res.get('error')}. The copy is saved locally; the next run pushes it. "
              "Check your Git login (gh auth status).")


if __name__ == "__main__":
    sys.exit(main())
