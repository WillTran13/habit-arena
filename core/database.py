"""
SQLite Database Schema and Storage for Habit Arena.
Rebuilt idempotently from the append-only event log.
"""

import sqlite3
from pathlib import Path
from typing import Optional, List, Dict, Any


def get_db_path(custom_path: Optional[str] = None) -> Path:
    if custom_path:
        return Path(custom_path)
    # Default to data/habit_arena.db
    db_dir = Path(__file__).parent.parent / "data"
    db_dir.mkdir(parents=True, exist_ok=True)
    return db_dir / "habit_arena.db"


def init_db(db_path: Optional[str] = None) -> sqlite3.Connection:
    path = get_db_path(db_path)
    conn = sqlite3.connect(str(path))
    conn.row_factory = sqlite3.Row

    with conn:
        conn.executescript("""
        CREATE TABLE IF NOT EXISTS processed_events (
            event_id TEXT PRIMARY KEY,
            device TEXT NOT NULL,
            event_type TEXT NOT NULL,
            timestamp TEXT NOT NULL,
            processed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        );

        CREATE TABLE IF NOT EXISTS champions (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            role TEXT NOT NULL,           -- School, Work, Health, Personal
            mode TEXT NOT NULL DEFAULT 'ranked', -- ranked, normal
            is_benched INTEGER NOT NULL DEFAULT 0,
            banked_section TEXT NOT NULL DEFAULT 'life', -- data, school, social, life
            weekly_goal INTEGER NOT NULL DEFAULT 4,
            default_duration INTEGER NOT NULL DEFAULT 25,
            color TEXT NOT NULL DEFAULT '#C8AA6E',
            icon TEXT NOT NULL DEFAULT 'shield',
            created_at TEXT NOT NULL,
            is_vitality INTEGER NOT NULL DEFAULT 0,
            is_retired INTEGER NOT NULL DEFAULT 0
        );

        CREATE TABLE IF NOT EXISTS matches (
            id TEXT PRIMARY KEY,
            champion_id TEXT NOT NULL,
            start_time TEXT NOT NULL,
            end_time TEXT NOT NULL,
            duration_minutes INTEGER NOT NULL,
            outcome TEXT NOT NULL,         -- shipped, progress, stuck, abandoned
            note TEXT,
            blocker_note TEXT,
            lp_earned INTEGER NOT NULL DEFAULT 0,
            is_win INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            FOREIGN KEY (champion_id) REFERENCES champions(id)
        );

        CREATE TABLE IF NOT EXISTS tree_nodes (
            id TEXT PRIMARY KEY,
            champion_id TEXT NOT NULL,
            branch_name TEXT NOT NULL,
            parent_id TEXT,
            title TEXT NOT NULL,
            state TEXT NOT NULL DEFAULT 'ready', -- locked, ready, in_progress, done
            order_index INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            done_at TEXT,
            FOREIGN KEY (champion_id) REFERENCES champions(id)
        );

        CREATE TABLE IF NOT EXISTS settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL,
            updated_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS tasks (
            id TEXT PRIMARY KEY,
            champion_id TEXT NOT NULL,
            node_id TEXT,
            title TEXT NOT NULL,
            size TEXT NOT NULL DEFAULT 'small', -- small, medium, large
            priority INTEGER NOT NULL DEFAULT 0,
            due_date TEXT,
            is_done INTEGER NOT NULL DEFAULT 0,
            is_main_quest INTEGER NOT NULL DEFAULT 0,
            physical_action TEXT,
            created_at TEXT NOT NULL,
            done_at TEXT,
            FOREIGN KEY (champion_id) REFERENCES champions(id)
        );

        CREATE TABLE IF NOT EXISTS care_actions (
            id TEXT PRIMARY KEY,
            action_type TEXT NOT NULL,
            cp_earned INTEGER NOT NULL,
            created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS busy_days (
            date TEXT PRIMARY KEY,
            reason TEXT,
            created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS deadlines (
            id TEXT PRIMARY KEY,
            champion_id TEXT NOT NULL,
            title TEXT NOT NULL,
            due_date TEXT NOT NULL,
            size TEXT NOT NULL DEFAULT 'medium',
            estimate_matches INTEGER NOT NULL DEFAULT 6,
            next_action TEXT,
            is_done INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            FOREIGN KEY (champion_id) REFERENCES champions(id)
        );

        CREATE TABLE IF NOT EXISTS clashes (
            id TEXT PRIMARY KEY,
            champion_id TEXT NOT NULL,
            deadline_id TEXT NOT NULL,
            start_date TEXT NOT NULL,
            end_date TEXT NOT NULL,
            is_active INTEGER NOT NULL DEFAULT 1,
            is_victorious INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS checkups (
            id TEXT PRIMARY KEY,
            week_start TEXT NOT NULL,
            worked_note TEXT,
            blocked_note TEXT,
            change_note TEXT,
            prev_change_helped TEXT,
            created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS changelog (
            id TEXT PRIMARY KEY,
            date TEXT NOT NULL,
            rule_name TEXT NOT NULL,
            reason TEXT NOT NULL,
            created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS season_snapshots (
            id TEXT PRIMARY KEY,
            season_number INTEGER NOT NULL,
            year INTEGER NOT NULL,
            theme TEXT NOT NULL,
            snapshot_data TEXT NOT NULL,
            created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS year_snapshots (
            id TEXT PRIMARY KEY,
            year INTEGER NOT NULL,
            snapshot_data TEXT NOT NULL,
            created_at TEXT NOT NULL
        );
        """)

    return conn
