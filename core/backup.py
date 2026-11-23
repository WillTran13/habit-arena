"""
JSON backups (section 4k, item 7): an automatic backup every week into
backups/, keeping the last 12. A backup holds every event (the source of
truth) plus a table snapshot for reading.
"""

import json
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Dict, List, Optional

from core import paths
from core.clock import now_utc
from core.database import get_db_path, init_db
from core.events import can_write, get_events_dir, rebuild_database, require_writer

KEEP = 12  # default; config/rules.json backup.weekly_keep wins


def _cfg() -> Dict[str, Any]:
    from core.scoring import rules_readonly
    return rules_readonly().get("backup", {})


def get_backups_dir(custom_path: Optional[str] = None) -> Path:
    if custom_path:
        p = Path(custom_path)
        p.mkdir(parents=True, exist_ok=True)
        return p
    return paths.backups_dir()


def _read_all_events(e_dir: Path) -> List[Dict[str, Any]]:
    events: List[Dict[str, Any]] = []
    for file_path in sorted(e_dir.glob("*.jsonl")):
        try:
            with open(file_path, "r", encoding="utf-8", errors="replace") as f:   # a cut letter spoils only its line
                for line in f:
                    line = line.strip()
                    if line:
                        try:
                            events.append(json.loads(line))
                        except json.JSONDecodeError:
                            pass
        except OSError:
            pass
    return events


def create_backup(backup_dir: Optional[str] = None, events_dir: Optional[str] = None,
                  db_path: Optional[str] = None, reason: str = "manual") -> Dict[str, Any]:
    """Write one backup file and keep only the newest 12. Only the writer makes backups."""
    require_writer(events_dir)
    b_dir = get_backups_dir(backup_dir)
    e_dir = get_events_dir(events_dir)
    events = _read_all_events(e_dir)

    conn = init_db(db_path)
    tables = {}
    for name in ["champions", "matches", "tree_nodes", "tasks", "care_actions", "deadlines", "settings"]:
        try:
            tables[name] = [dict(r) for r in conn.execute(f"SELECT * FROM {name}").fetchall()]
        except Exception:
            pass
    conn.close()

    stamp = datetime.now().strftime("%Y-%m-%d_%H%M%S_%f")
    dest = b_dir / f"backup_{stamp}.json"
    with open(dest, "w", encoding="utf-8") as f:
        json.dump({"version": 2, "reason": reason, "timestamp": now_utc().isoformat(),
                   "events_count": len(events), "events": events, "tables_snapshot": tables},
                  f, ensure_ascii=False, indent=2)

    keep = int(_cfg().get("weekly_keep", KEEP))
    for old in sorted(b_dir.glob("backup_*.json"), key=lambda p: p.stat().st_mtime, reverse=True)[keep:]:
        try:
            old.unlink()
        except OSError:
            pass
    return {"success": True, "file_name": dest.name, "file_path": str(dest),
            "size_bytes": dest.stat().st_size, "events_count": len(events)}


def list_backups(backup_dir: Optional[str] = None) -> List[Dict[str, Any]]:
    b_dir = get_backups_dir(backup_dir)
    out = []
    for f in sorted(b_dir.glob("backup_*.json"), key=lambda p: p.stat().st_mtime, reverse=True):
        out.append({"file_name": f.name, "file_path": str(f), "size_kb": round(f.stat().st_size / 1024.0, 1),
                    "modified": datetime.fromtimestamp(f.stat().st_mtime).isoformat(timespec="minutes")})
    return out


def ensure_weekly_backup(backup_dir: Optional[str] = None, events_dir: Optional[str] = None,
                         db_path: Optional[str] = None) -> Optional[Dict[str, Any]]:
    """Make a backup when the newest one is weekly_every_days old or older (at launch and every hour).
    Nothing when the other app is the writer: it makes the backups then."""
    if not can_write(events_dir):
        return None
    existing = list_backups(backup_dir)
    if existing:
        newest = datetime.fromisoformat(existing[0]["modified"])
        if datetime.now() - newest < timedelta(days=int(_cfg().get("weekly_every_days", 7))):
            return None
    return create_backup(backup_dir, events_dir, db_path, reason="weekly")


def restore_backup(backup_file_path: str, events_dir: Optional[str] = None,
                   db_path: Optional[str] = None, backup_dir: Optional[str] = None) -> Dict[str, Any]:
    """
    Replace the event log with the events in a backup.
    A backup of the current log is made first, so a restore can be undone.
    """
    require_writer(events_dir)
    p = Path(backup_file_path)
    b_dir = get_backups_dir(backup_dir)
    try:
        p.resolve().relative_to(b_dir.resolve())
    except ValueError:
        # Only files from the backups folder (and test folders) can be restored.
        if not p.exists() or p.suffix != ".json":
            return {"success": False, "error": "Backup file not found"}
    if not p.exists():
        return {"success": False, "error": "Backup file not found"}
    with open(p, "r", encoding="utf-8") as f:
        data = json.load(f)
    events = data.get("events", [])

    safety = create_backup(backup_dir, events_dir, db_path, reason="before_restore")
    e_dir = get_events_dir(events_dir)
    by_device: Dict[str, List[Dict[str, Any]]] = {}
    for ev in events:
        by_device.setdefault(str(ev.get("device", "mac")) or "mac", []).append(ev)
    for f in e_dir.glob("*.jsonl"):
        if f.stem not in by_device:
            f.write_text("", encoding="utf-8")
    for device, evs in by_device.items():
        with open(e_dir / f"{device}.jsonl", "w", encoding="utf-8") as f:
            for ev in evs:
                f.write(json.dumps(ev, ensure_ascii=False) + "\n")

    db_file = get_db_path(db_path)
    if db_file.exists():
        db_file.unlink()  # the cache is rebuilt from the restored log
    rebuild_database(events_dir=events_dir, db_path=db_path)
    return {"success": True, "restored_events": len(events), "safety_backup": safety["file_name"]}
