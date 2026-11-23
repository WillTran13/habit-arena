"""
JSON backups (section 4k, item 7; schedule changed November 23, 2026).

A backup holds every event (the source of truth) plus a table snapshot for reading.
The folder is in iCloud Drive after the move (docs/DATA_AND_BACKUP.md), so each
backup is off the Mac minutes after it is made.

When:  at launch and at every check, if the newest backup is backup.every_minutes old
       and the event log changed since (the sizes of the event files tell).
Kept:  every backup from the last keep_all_hours, then the newest of each day for
       keep_daily_days, then the newest of each week for keep_weekly_weeks.
       The newest backup always stays.
Safe:  a backup is written beside its place, read back and checked, and only then takes
       its name in one step. Older backups thin out only after that check.
"""

import json
import os
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Dict, List, Optional

from core import paths
from core.clock import now_utc
from core.database import get_db_path, init_db
from core.events import can_write, get_events_dir, rebuild_database, require_writer

# Defaults; config/rules.json backup.* wins.
DEFAULTS = {"every_minutes": 60, "keep_all_hours": 24, "keep_daily_days": 30, "keep_weekly_weeks": 12}
NAME_FORMAT = "%Y-%m-%d_%H%M%S_%f"   # backup_2026-11-23_101500_123456.json, local time


def _cfg() -> Dict[str, Any]:
    from core.scoring import rules_readonly
    return rules_readonly().get("backup", {})


def _num(cfg: Dict[str, Any], key: str) -> int:
    return int(cfg.get(key, DEFAULTS[key]))


def get_backups_dir(custom_path: Optional[str] = None) -> Path:
    if custom_path:
        p = Path(custom_path)
        p.mkdir(parents=True, exist_ok=True)
        return p
    return paths.backups_dir()


def state_file(db_path: Optional[str] = None) -> Path:
    """Beside the database (local, never synced): what the event log looked like at the last backup."""
    return get_db_path(db_path).parent / "backup_state.json"


def _log_sizes(e_dir: Path) -> Dict[str, int]:
    """Name and size of every event file. The files only grow, so any new event changes this."""
    out: Dict[str, int] = {}
    for f in sorted(e_dir.glob("*.jsonl")):
        try:
            out[f.name] = f.stat().st_size
        except OSError:
            pass
    return out


def _stamp(name: str) -> Optional[datetime]:
    """When a backup was made, from its name. None for a file this app did not name."""
    if not (name.startswith("backup_") and name.endswith(".json")):
        return None
    try:
        return datetime.strptime(name[len("backup_"):-len(".json")], NAME_FORMAT)
    except ValueError:
        return None


def keep_plan(stamps: List[datetime], now: datetime, cfg: Dict[str, Any]) -> List[bool]:
    """For each backup time: does it stay? Newest first, each older step keeps fewer.
    A time in the future (the clock was set back) always stays."""
    all_for = timedelta(hours=_num(cfg, "keep_all_hours"))
    daily_for = timedelta(days=_num(cfg, "keep_daily_days"))
    weekly_for = timedelta(weeks=_num(cfg, "keep_weekly_weeks"))
    keep = [False] * len(stamps)
    seen = set()
    order = sorted(range(len(stamps)), key=lambda i: stamps[i], reverse=True)
    for rank, i in enumerate(order):
        at = stamps[i]
        age = now - at
        day = ("day", at.date())
        week = ("week", at.isocalendar()[0], at.isocalendar()[1])
        if rank == 0 or age < all_for:
            keep[i] = True
        elif age < daily_for:
            keep[i] = day not in seen
        elif age < weekly_for:
            keep[i] = week not in seen
        if keep[i]:            # a kept backup is the newest of its day and of its week
            seen.update((day, week))
    return keep


def _thin(b_dir: Path) -> int:
    """Remove the backups the plan lets go. Files this app did not name are left alone."""
    named = [(f, _stamp(f.name)) for f in b_dir.glob("backup_*.json")]
    named = [(f, at) for f, at in named if at is not None]
    plan = keep_plan([at for _, at in named], datetime.now(), _cfg())
    removed = 0
    for (f, _), stays in zip(named, plan):
        if not stays:
            try:
                f.unlink()
                removed += 1
            except OSError:
                pass
    return removed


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


def _reads_back(path: Path, events_count: int) -> bool:
    """The check: the file on disk parses and holds every event that went in."""
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return False
    return data.get("events_count") == events_count and len(data.get("events", [])) == events_count


def create_backup(backup_dir: Optional[str] = None, events_dir: Optional[str] = None,
                  db_path: Optional[str] = None, reason: str = "manual") -> Dict[str, Any]:
    """Write one backup, check it, then thin out the old ones. Only the writer makes backups."""
    require_writer(events_dir)
    b_dir = get_backups_dir(backup_dir)
    e_dir = get_events_dir(events_dir)
    sizes = _log_sizes(e_dir)
    events = _read_all_events(e_dir)

    conn = init_db(db_path)
    tables = {}
    for name in ["champions", "matches", "tree_nodes", "tasks", "care_actions", "deadlines", "settings"]:
        try:
            tables[name] = [dict(r) for r in conn.execute(f"SELECT * FROM {name}").fetchall()]
        except Exception:
            pass
    conn.close()

    stamp = datetime.now().strftime(NAME_FORMAT)
    dest = b_dir / f"backup_{stamp}.json"
    tmp = b_dir / f".backup_{stamp}.json.tmp"   # not a backup until it is checked
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"version": 2, "reason": reason, "timestamp": now_utc().isoformat(),
                       "events_count": len(events), "events": events, "tables_snapshot": tables},
                      f, ensure_ascii=False, indent=2)
        if not _reads_back(tmp, len(events)):
            raise OSError("The backup did not read back whole. Nothing was changed; the older backups are all still there.")
        os.replace(tmp, dest)
    finally:
        if tmp.exists():
            try:
                tmp.unlink()
            except OSError:
                pass

    try:
        state_file(db_path).write_text(json.dumps({"log": sizes, "file_name": dest.name}) + "\n", encoding="utf-8")
    except OSError:
        pass   # without it the next check simply makes one more backup
    removed = _thin(b_dir)
    return {"success": True, "file_name": dest.name, "file_path": str(dest), "checked": True,
            "size_bytes": dest.stat().st_size, "events_count": len(events), "removed": removed}


def list_backups(backup_dir: Optional[str] = None) -> List[Dict[str, Any]]:
    b_dir = get_backups_dir(backup_dir)
    out = []
    for f in sorted(b_dir.glob("backup_*.json"), key=lambda p: p.stat().st_mtime, reverse=True):
        out.append({"file_name": f.name, "file_path": str(f), "size_kb": round(f.stat().st_size / 1024.0, 1),
                    "modified": datetime.fromtimestamp(f.stat().st_mtime).isoformat(timespec="minutes")})
    return out


def _log_changed(e_dir: Path, db_path: Optional[str]) -> bool:
    try:
        last = json.loads(state_file(db_path).read_text(encoding="utf-8")).get("log")
    except (OSError, ValueError, AttributeError):
        return True   # no note of the last backup: make one to be safe
    return last != _log_sizes(e_dir)


def ensure_backup(backup_dir: Optional[str] = None, events_dir: Optional[str] = None,
                  db_path: Optional[str] = None) -> Optional[Dict[str, Any]]:
    """Make a backup when one is due (at launch and at every check): the newest is
    every_minutes old and the event log changed since. Nothing when the other app is
    the writer: it makes the backups then."""
    if not can_write(events_dir):
        return None
    b_dir = get_backups_dir(backup_dir)
    made = [at for at in (_stamp(f.name) for f in b_dir.glob("backup_*.json")) if at is not None]
    if made:
        if datetime.now() - max(made) < timedelta(minutes=_num(_cfg(), "every_minutes")):
            return None
        if not _log_changed(get_events_dir(events_dir), db_path):
            return None
    return create_backup(backup_dir, events_dir, db_path, reason="auto")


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
