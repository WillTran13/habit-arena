"""
Default folders for Habit Arena data.

By default everything lives inside the project folder:
events/ (source of truth), data/ (SQLite, Banked.md), backups/.

HABIT_ARENA_HOME moves all of them to another folder. Tests set it to a
temporary folder, so a test run never touches real data or iCloud Drive.
"""

import os
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent


def data_home() -> Path:
    override = os.environ.get("HABIT_ARENA_HOME", "").strip()
    return Path(override).expanduser() if override else PROJECT_ROOT


def is_sandboxed() -> bool:
    """True when HABIT_ARENA_HOME points somewhere else (tests, demos)."""
    return bool(os.environ.get("HABIT_ARENA_HOME", "").strip())


def events_dir() -> Path:
    p = data_home() / "events"
    p.mkdir(parents=True, exist_ok=True)
    return p


def db_file() -> Path:
    p = data_home() / "data"
    p.mkdir(parents=True, exist_ok=True)
    return p / "habit_arena.db"


def backups_dir() -> Path:
    p = data_home() / "backups"
    p.mkdir(parents=True, exist_ok=True)
    return p


def local_data_dir() -> Path:
    p = data_home() / "data"
    p.mkdir(parents=True, exist_ok=True)
    return p
