"""
Where Habit Arena keeps its files.

Three kinds of files, three places (docs/DATA_AND_BACKUP.md explains why):
  events/   the event log, the source of truth. Small text files, one per device.
  data/     the SQLite database and other files rebuilt from the events.
  backups/  weekly JSON snapshots.
Plus cloud/: the iCloud Drive folder the devices use to swap their event files.

How a location is chosen, first match wins:
  1. HABIT_ARENA_HOME: everything in one folder. Tests and demos use it, so a test
     run never touches real data, the storage file, or iCloud Drive.
  2. The storage file (STORAGE_FILE below): one path per kind, set by
     tools/storage.py when the data moves out of the code folder.
  3. Inside the project folder (the layout before Revision 6).
"""

import json
import os
from pathlib import Path
from typing import Dict, Optional

PROJECT_ROOT = Path(__file__).resolve().parent.parent

# Apple's place for files an app manages for the user. Time Machine backs it up.
APP_SUPPORT = Path.home() / "Library" / "Application Support" / "HabitArena"
STORAGE_FILE = APP_SUPPORT / "storage.json"
ICLOUD_DRIVE = Path.home() / "Library" / "Mobile Documents" / "com~apple~CloudDocs"
KINDS = ("events", "data", "backups", "cloud")


def is_sandboxed() -> bool:
    """True when HABIT_ARENA_HOME points somewhere else (tests, demos)."""
    return bool(os.environ.get("HABIT_ARENA_HOME", "").strip())


def data_home() -> Path:
    override = os.environ.get("HABIT_ARENA_HOME", "").strip()
    return Path(override).expanduser() if override else PROJECT_ROOT


def storage_file() -> Path:
    custom = os.environ.get("HABIT_ARENA_STORAGE_FILE", "").strip()
    return Path(custom).expanduser() if custom else STORAGE_FILE


def storage_config() -> Dict[str, str]:
    """The storage file's paths, or {} when there is none (or in tests)."""
    if is_sandboxed():
        return {}
    f = storage_file()
    if not f.exists():
        return {}
    try:
        raw = json.loads(f.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return {k: str(v) for k, v in raw.items() if k in KINDS and isinstance(v, str) and v.strip()}


def location(kind: str) -> Path:
    """The folder for one kind of file (without creating it)."""
    configured = storage_config().get(kind)
    if configured:
        return Path(configured).expanduser()
    if kind == "cloud":
        return data_home() / "icloud" / "HabitArena" if is_sandboxed() else ICLOUD_DRIVE / "HabitArena"
    return data_home() / kind


def layout() -> Dict[str, str]:
    """Every location, for the Settings page and tools/storage.py."""
    out = {k: str(location(k)) for k in KINDS}
    out.update(storage_file=str(storage_file()), configured=bool(storage_config()))
    return out


def _ensure(p: Path) -> Path:
    p.mkdir(parents=True, exist_ok=True)
    return p


def events_dir() -> Path:
    return _ensure(location("events"))


def local_data_dir() -> Path:
    return _ensure(location("data"))


def db_file() -> Path:
    return local_data_dir() / "habit_arena.db"


def backups_dir() -> Path:
    return _ensure(location("backups"))


def cloud_dir(create: bool = True) -> Optional[Path]:
    """The shared iCloud folder; None when iCloud Drive is not on this Mac."""
    p = location("cloud")
    if create:
        try:
            if is_sandboxed() or storage_config().get("cloud") or p.parent.exists():
                return _ensure(p)
        except OSError:
            return None
        return None
    return p
