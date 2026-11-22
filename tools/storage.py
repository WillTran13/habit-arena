#!/usr/bin/env python3
"""
Where your data lives, and moving it safely (Revision 6). See docs/DATA_AND_BACKUP.md.

  python3 tools/storage.py status             show every folder, its files, and the numbers they give
  python3 tools/storage.py move --dry-run     show what a move would do, change nothing
  python3 tools/storage.py move               move the data out of the code folder (copy, check, then switch)
  python3 tools/storage.py drill              restore every kind of copy into a throwaway folder and check it (docs/RECOVERY.md)

The move never deletes anything. It copies the event files and backups, checks every
copy byte for byte, writes the storage file, rebuilds the database from the new copy,
and compares the totals (LP, ranks, streaks, CP, Embers) before and after. If anything
differs, it removes the storage file again, so the app keeps using the old folder.
"""
import argparse
import hashlib
import json
import os
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from core import paths  # noqa: E402
from core.clock import now_utc  # noqa: E402
from core.contract import snapshot_of  # noqa: E402


def sha(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def default_targets() -> dict:
    cloud = paths.ICLOUD_DRIVE / "HabitArena"
    return {"events": str(paths.APP_SUPPORT / "events"), "data": str(paths.APP_SUPPORT / "data"),
            "backups": str(cloud / "backups"), "cloud": str(cloud)}


def describe(folder: Path, pattern: str) -> str:
    if not folder.exists():
        return "missing"
    files = sorted(folder.glob(pattern))
    size = sum(f.stat().st_size for f in files)
    return f"{len(files)} file(s), {size / 1024:.1f} KB" + (f": {', '.join(f.name for f in files[:6])}" if files else "")


def status() -> int:
    lay = paths.layout()
    print("Storage file:", lay["storage_file"], "(in use)" if lay["configured"] else "(none: data lives in the code folder)")
    for kind, pattern in (("events", "*.jsonl"), ("data", "*.db"), ("backups", "*.json"), ("cloud", "*")):
        print(f"  {kind:8} {lay[kind]}\n           {describe(Path(lay[kind]), pattern)}")
    events = Path(lay["events"])
    if list(events.glob("*.jsonl")):
        snap = snapshot_of(events)
        print("Totals:", json.dumps({"embers": snap["embers"], "account": snap["account"],
                                     "champions": {c["id"]: c["season_lp"] for c in snap["champions"]}}))
    return 0


def copy_checked(src: Path, dst: Path, pattern: str, dry: bool) -> list:
    """Copy matching files; skip identical ones; stop on a different file with the same name."""
    done = []
    for f in sorted(src.glob(pattern)):
        target = dst / f.name
        if target.exists():
            if sha(target) == sha(f):
                print(f"  same     {f.name}")
                continue
            raise SystemExit(f"Stopped: {target} already exists and is different. Nothing was changed. "
                             f"Compare the two files, then move one away and run again.")
        print(f"  {'would copy' if dry else 'copy'}     {f.name} -> {dst}")
        if not dry:
            dst.mkdir(parents=True, exist_ok=True)
            shutil.copy2(f, target)
            if sha(target) != sha(f):
                raise SystemExit(f"Stopped: the copy of {f.name} does not match. Nothing was switched.")
        done.append(f.name)
    return done


def move(args) -> int:
    if paths.is_sandboxed():
        raise SystemExit("HABIT_ARENA_HOME is set; unset it to move your real data.")
    if paths.storage_config() and not args.force:
        raise SystemExit(f"Already moved: {paths.storage_file()} exists. Run status to see where data lives.")
    target = default_targets()
    for k in ("events", "data", "backups", "cloud"):
        if getattr(args, k):
            target[k] = str(Path(getattr(args, k)).expanduser())
    if not Path(target["cloud"]).parent.exists():
        raise SystemExit("iCloud Drive is not on this Mac (System Settings > Apple Account > iCloud > iCloud Drive). "
                         "Turn it on, or pass --cloud and --backups with other folders.")
    src_events = paths.location("events")
    src_backups = paths.location("backups")
    print("Moving data out of", paths.PROJECT_ROOT)
    for k, v in target.items():
        print(f"  {k:8} -> {v}")

    now = now_utc().isoformat()
    before = snapshot_of(src_events, now) if list(src_events.glob("*.jsonl")) else None
    print("\nEvents:")
    copy_checked(src_events, Path(target["events"]), "*.jsonl", args.dry_run)
    print("Backups:")
    copy_checked(src_backups, Path(target["backups"]), "*.json", args.dry_run)
    if args.dry_run:
        print("\nDry run: nothing was changed.")
        return 0

    sf = paths.storage_file()
    sf.parent.mkdir(parents=True, exist_ok=True)
    tmp = sf.with_suffix(".tmp")
    tmp.write_text(json.dumps(target, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, sf)
    for k in ("events", "data", "backups", "cloud"):
        Path(target[k]).mkdir(parents=True, exist_ok=True)

    after = snapshot_of(Path(target["events"]), now) if before else None
    if before != after:
        sf.unlink()
        diff = [k for k in (before or {}) if (before or {}).get(k) != (after or {}).get(k)]
        raise SystemExit(f"Stopped: totals differ after the move ({', '.join(diff)}). The storage file was removed, "
                         "so the app still uses the old folder. Your copies are left in place for checking.")
    print("\nChecked: the totals match before and after the move.")
    print(f"Storage file written: {sf}")
    print("The old folders were not touched. After a week of normal use you can delete their event and backup files.")
    return 0


def drill() -> int:
    from core.recovery import run_drill
    if paths.is_sandboxed():
        print("Note: HABIT_ARENA_HOME is set, so this drills the test folder, not your real data.")
    res = run_drill()
    print(f"Live log: {res['live_events']} events · totals {json.dumps(res['live_totals'])}")
    names = {"history": "Daily history copy (GitHub)", "weekly": "Newest weekly backup (iCloud Drive)"}
    for c in res["checks"]:
        mark = {True: "PASS", False: "FAIL", None: "SKIP"}[c["ok"]]
        print(f"  {mark}  {names[c['copy']]}: {c['detail']}")
    print("Drill passed." if res["ok"] else "Drill did not pass. See docs/RECOVERY.md before changing anything.")
    return 0 if res["ok"] else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd")
    sub.add_parser("status")
    sub.add_parser("drill")
    mv = sub.add_parser("move")
    mv.add_argument("--dry-run", action="store_true")
    mv.add_argument("--force", action="store_true", help="move again even if a storage file exists")
    for k in ("events", "data", "backups", "cloud"):
        mv.add_argument(f"--{k}", help=f"folder for {k} (default: see docs/DATA_AND_BACKUP.md)")
    args = ap.parse_args()
    if args.cmd == "move":
        return move(args)
    if args.cmd == "drill":
        return drill()
    return status()


if __name__ == "__main__":
    sys.exit(main())
