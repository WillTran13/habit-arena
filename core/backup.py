"""
Automatic JSON Backup Engine for Habit Arena.
Implements Section 4k #7: Automatic weekly backups keeping the last 12 snapshots.
"""

from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, Any, List, Optional
import json
import sqlite3

from core.database import init_db
from core.events import get_events_dir, rebuild_database


def get_backups_dir(custom_path: Optional[str] = None) -> Path:
    if custom_path:
        p = Path(custom_path)
    else:
        p = Path(__file__).parent.parent / "backups"
    p.mkdir(parents=True, exist_ok=True)
    return p


def create_backup(
    backup_dir: Optional[str] = None,
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Creates a full system JSON backup and rotates so only 12 newest backups are kept.
    """
    b_dir = get_backups_dir(backup_dir)
    e_dir = get_events_dir(events_dir)

    # 1. Read all events
    all_events: List[Dict[str, Any]] = []
    for file_path in sorted(e_dir.glob("*.jsonl")):
        try:
            with open(file_path, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line:
                        try:
                            all_events.append(json.loads(line))
                        except Exception:
                            pass
        except Exception:
            pass

    # 2. Dump DB tables summary
    conn = init_db(db_path)
    tables = {}
    for table_name in ["champions", "matches", "tree_nodes", "tasks", "care_actions", "deadlines", "settings"]:
        try:
            rows = conn.execute(f"SELECT * FROM {table_name}").fetchall()
            tables[table_name] = [dict(r) for r in rows]
        except Exception:
            pass
    conn.close()

    now_str = datetime.now().strftime("%Y-%m-%d_%H%M%S_%f")
    backup_data = {
        "version": 1,
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "events_count": len(all_events),
        "events": all_events,
        "tables_snapshot": tables
    }

    file_name = f"backup_{now_str}.json"
    dest_path = b_dir / file_name

    with open(dest_path, "w", encoding="utf-8") as f:
        json.dump(backup_data, f, ensure_ascii=False, indent=2)

    # 3. Rotate backups: keep last 12
    all_backups = sorted(b_dir.glob("backup_*.json"), key=lambda p: p.stat().st_mtime, reverse=True)
    if len(all_backups) > 12:
        for old_file in all_backups[12:]:
            try:
                old_file.unlink()
            except Exception:
                pass

    return {
        "success": True,
        "file_name": file_name,
        "file_path": str(dest_path),
        "size_bytes": dest_path.stat().st_size,
        "events_count": len(all_events)
    }


def list_backups(backup_dir: Optional[str] = None) -> List[Dict[str, Any]]:
    """
    Returns list of existing backups sorted newest first.
    """
    b_dir = get_backups_dir(backup_dir)
    files = sorted(b_dir.glob("backup_*.json"), key=lambda p: p.stat().st_mtime, reverse=True)
    result = []
    for f in files:
        result.append({
            "file_name": f.name,
            "file_path": str(f),
            "size_kb": round(f.stat().st_size / 1024.0, 1),
            "modified": datetime.fromtimestamp(f.stat().st_mtime).isoformat()
        })
    return result


def restore_backup(
    backup_file_path: str,
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Restores events from a backup file.
    """
    p = Path(backup_file_path)
    if not p.exists():
        return {"success": False, "error": "Backup file not found"}

    with open(p, "r", encoding="utf-8") as f:
        data = json.load(f)

    events = data.get("events", [])
    e_dir = get_events_dir(events_dir)

    # Write restored events to mac.jsonl
    mac_file = e_dir / "mac.jsonl"
    with open(mac_file, "w", encoding="utf-8") as f:
        for ev in events:
            f.write(json.dumps(ev, ensure_ascii=False) + "\n")

    rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "success": True,
        "restored_events": len(events)
    }
