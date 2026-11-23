"""
The restore drill (Revision 6, D3; docs/RECOVERY.md).

A backup you never restored is a hope, not a backup. The drill restores each kind of
copy into a throwaway folder, rebuilds the app's numbers from it, and checks them:

1. The daily history copy (GitHub): must give exactly the same totals as the live log.
2. The newest weekly backup (iCloud Drive): must rebuild cleanly, and every event in it
   must still be in the live log (an older backup may simply be a few days behind).

Nothing real is touched. The result is saved next to the data, and Settings shows it.
"""

import json
import shutil
import tempfile
from pathlib import Path
from typing import Any, Dict, List, Optional

from core import history, paths
from core.backup import list_backups
from core.clock import now_utc


def drill_file() -> Path:
    return paths.location("events").parent / "drill.json"


def last_drill() -> Optional[Dict[str, Any]]:
    try:
        return json.loads(drill_file().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def _ids(folder: Path) -> set:
    out = set()
    for f in folder.glob("*.jsonl"):
        for line in f.read_text(encoding="utf-8", errors="replace").splitlines():   # a cut letter spoils only its line
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            if isinstance(ev, dict) and ev.get("event_id"):
                out.add(ev["event_id"])
    return out


def _totals(snap: Dict[str, Any]) -> Dict[str, Any]:
    return {"embers": snap["embers"], "account": snap["account"],
            "champions": {c["id"]: c["season_lp"] for c in snap["champions"]},
            "daily_streak": snap["daily_streak"]["current"]}


def run_drill(push_history: bool = True) -> Dict[str, Any]:
    from core.contract import snapshot_of
    now = now_utc().isoformat()
    live = paths.events_dir()
    checks: List[Dict[str, Any]] = []
    live_ids = _ids(live)
    live_totals = _totals(snapshot_of(live, now))
    tmp = Path(tempfile.mkdtemp(prefix="ha-drill-"))
    try:
        # 1. The daily history copy
        if history.is_configured():
            history.snapshot(push=push_history)  # make it current first
            hist = tmp / "history"
            n = history.restore_events(hist)
            got = _totals(snapshot_of(hist, now))
            checks.append({"copy": "history", "events": n, "ok": got == live_totals,
                           "detail": "same totals as the live log" if got == live_totals else
                           f"totals differ: {json.dumps(got)}"})
        else:
            checks.append({"copy": "history", "ok": None, "detail": "not set up (tools/history.py setup)"})

        # 2. The newest weekly backup
        backups = list_backups()
        if backups:
            newest = backups[0]
            data = json.loads(Path(newest["file_path"]).read_text(encoding="utf-8"))
            folder = tmp / "backup"
            folder.mkdir()
            by_device: Dict[str, list] = {}
            for ev in data.get("events", []):
                by_device.setdefault(str(ev.get("device") or "mac"), []).append(ev)
            for device, evs in by_device.items():
                with open(folder / f"{device}.jsonl", "w", encoding="utf-8") as f:
                    f.writelines(json.dumps(ev, ensure_ascii=False) + "\n" for ev in evs)
            backup_ids = _ids(folder)
            snapshot_of(folder, now)  # must rebuild without an error
            missing = backup_ids - live_ids
            behind = len(live_ids - backup_ids)
            checks.append({"copy": "weekly", "file": newest["file_name"], "events": len(backup_ids),
                           "ok": not missing,
                           "detail": (f"rebuilds cleanly; {behind} newer event(s) are only in the live log"
                                      if not missing else
                                      f"{len(missing)} event(s) in the backup are missing from the live log")})
        else:
            checks.append({"copy": "weekly", "ok": None, "detail": "no weekly backup yet"})
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    ok = all(c["ok"] is not False for c in checks) and any(c["ok"] for c in checks)
    result = {"at": now, "ok": ok, "live_events": len(live_ids), "live_totals": live_totals, "checks": checks}
    try:
        drill_file().write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    except OSError:
        pass
    return result
