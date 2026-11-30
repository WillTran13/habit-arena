"""
SQLite schema for Habit Arena.

The SQLite file is a cache. The event log (events/*.jsonl) is the source of
truth, so the database can be deleted and rebuilt at any time.

When SCHEMA_VERSION changes, init_db() drops the old tables and the next
rebuild_database() call replays every event into the new tables.
"""

import json
import sqlite3
from pathlib import Path
from typing import Optional

from core import paths

SCHEMA_VERSION = "8"   # 7: champions.parallel_branches (several branches In Progress at once); 8: champions.end_date

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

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
    role TEXT NOT NULL,                       -- School, Work, Health, Personal
    mode TEXT NOT NULL DEFAULT 'ranked',      -- ranked, normal
    is_benched INTEGER NOT NULL DEFAULT 0,
    banked_section TEXT NOT NULL DEFAULT 'life', -- data, school, social, life
    weekly_goal INTEGER NOT NULL DEFAULT 4,
    default_duration INTEGER NOT NULL DEFAULT 25,
    color TEXT NOT NULL DEFAULT '#C8AA6E',
    icon TEXT NOT NULL DEFAULT 'shield',
    created_at TEXT NOT NULL,
    is_vitality INTEGER NOT NULL DEFAULT 0,
    is_retired INTEGER NOT NULL DEFAULT 0,
    rank_preset TEXT NOT NULL DEFAULT 'standard',  -- light, standard, intense (rank revamp)
    parallel_branches INTEGER NOT NULL DEFAULT 0,  -- 1: one node In Progress per branch (several books at once)
    end_date TEXT NOT NULL DEFAULT ''             -- Target End Date (a horizon, core/horizon.py); '' = none
);

-- Every change to goal, mode, bench, or retire, with the time it happened.
-- The LP ledger reads values "as they were" so old weeks never change.
CREATE TABLE IF NOT EXISTS champion_history (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    champion_id TEXT NOT NULL,
    key TEXT NOT NULL,
    value TEXT,
    effective_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS matches (
    id TEXT PRIMARY KEY,
    champion_id TEXT NOT NULL,
    start_time TEXT NOT NULL,
    end_time TEXT NOT NULL,
    duration_minutes INTEGER NOT NULL,
    planned_minutes INTEGER,
    outcome TEXT NOT NULL,                    -- shipped, progress, stuck, abandoned
    note TEXT,
    blocker_note TEXT,
    task_id TEXT,
    deadline_id TEXT,
    is_warmup INTEGER NOT NULL DEFAULT 0,
    energy TEXT,
    device TEXT NOT NULL DEFAULT 'mac',
    lp_earned INTEGER NOT NULL DEFAULT 0,     -- computed by the ledger
    is_win INTEGER NOT NULL DEFAULT 0,        -- computed by the ledger
    lp_breakdown TEXT,                        -- JSON, computed by the ledger
    guard TEXT,                               -- why LP was 0, if a limit applied
    created_at TEXT NOT NULL,
    stretch INTEGER NOT NULL DEFAULT 0,       -- a stretch goal was set at the start (rank revamp)
    stretch_goal TEXT,
    stretch_result TEXT,                      -- hit, missed
    FOREIGN KEY (champion_id) REFERENCES champions(id)
);

-- A match that started but has no finish yet (survives a page reload).
CREATE TABLE IF NOT EXISTS active_matches (
    id TEXT PRIMARY KEY,
    champion_id TEXT NOT NULL,
    task_id TEXT,
    deadline_id TEXT,
    start_time TEXT NOT NULL,
    planned_minutes INTEGER NOT NULL DEFAULT 25,
    is_warmup INTEGER NOT NULL DEFAULT 0,
    energy TEXT,
    device TEXT NOT NULL DEFAULT 'mac',
    created_at TEXT NOT NULL,
    stretch INTEGER NOT NULL DEFAULT 0,
    stretch_goal TEXT
);

CREATE TABLE IF NOT EXISTS tree_nodes (
    id TEXT PRIMARY KEY,
    champion_id TEXT NOT NULL,
    branch_name TEXT NOT NULL,
    parent_id TEXT,
    title TEXT NOT NULL,
    state TEXT NOT NULL DEFAULT 'ready',      -- locked, ready, in_progress, done
    order_index INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    done_at TEXT,
    size TEXT NOT NULL DEFAULT 'medium',     -- small, medium, large: the node bonus (rank revamp)
    FOREIGN KEY (champion_id) REFERENCES champions(id)
);

CREATE TABLE IF NOT EXISTS settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS settings_history (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    key TEXT NOT NULL,
    value TEXT,
    effective_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS tasks (
    id TEXT PRIMARY KEY,
    champion_id TEXT NOT NULL,
    node_id TEXT,
    title TEXT NOT NULL,
    size TEXT NOT NULL DEFAULT 'small',       -- small, medium, large
    priority INTEGER NOT NULL DEFAULT 0,
    due_date TEXT,                            -- YYYY-MM-DD or NULL
    is_done INTEGER NOT NULL DEFAULT 0,
    is_main_quest INTEGER NOT NULL DEFAULT 0,
    is_archived INTEGER NOT NULL DEFAULT 0,
    physical_action TEXT,
    created_at TEXT NOT NULL,
    done_at TEXT,
    FOREIGN KEY (champion_id) REFERENCES champions(id)
);

CREATE TABLE IF NOT EXISTS care_actions (
    id TEXT PRIMARY KEY,
    action_type TEXT NOT NULL,
    base_cp INTEGER NOT NULL DEFAULT 0,       -- points before caps
    cp_earned INTEGER NOT NULL DEFAULT 0,     -- computed by the ledger
    device TEXT NOT NULL DEFAULT 'mac',
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS shield_grants (
    id TEXT PRIMARY KEY,
    reason TEXT,
    granted_at TEXT NOT NULL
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
    completed_at TEXT,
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
    finished_at TEXT,
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS checkups (
    id TEXT PRIMARY KEY,
    week_start TEXT NOT NULL,
    worked_note TEXT,
    blocked_note TEXT,
    change_note TEXT,
    prev_change_helped TEXT,
    main_quest_id TEXT,
    main_quest_title TEXT,
    plan_json TEXT,
    created_at TEXT NOT NULL
);

-- The work schedule: one row per date (AM, PM, Full day, Off). No row = Off.
CREATE TABLE IF NOT EXISTS schedule_days (
    date TEXT PRIMARY KEY,
    type TEXT NOT NULL,
    start TEXT,
    end TEXT,
    updated_at TEXT NOT NULL
);

-- Every change, so the ledger can use the schedule as it was at match time.
CREATE TABLE IF NOT EXISTS schedule_history (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date TEXT NOT NULL,
    type TEXT NOT NULL,
    start TEXT,
    end TEXT,
    effective_at TEXT NOT NULL
);

-- One row per user action (a group of events), for Undo and today's list.
CREATE TABLE IF NOT EXISTS actions (
    id TEXT PRIMARY KEY,
    kind TEXT NOT NULL,
    vars TEXT NOT NULL DEFAULT '{}',
    created_at TEXT NOT NULL,
    local_day TEXT NOT NULL,
    device TEXT NOT NULL DEFAULT 'mac',
    undone INTEGER NOT NULL DEFAULT 0,
    undone_at TEXT
);

-- Rewards (Revision 5): things you plan to buy in real life with Embers.
CREATE TABLE IF NOT EXISTS wishes (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    price INTEGER NOT NULL,
    note TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    claimed_at TEXT,
    claimed_price INTEGER,
    removed INTEGER NOT NULL DEFAULT 0
);

-- Rewards (Revision 5, E2): Embers put into world projects. A project is built when its funds reach its cost.
CREATE TABLE IF NOT EXISTS project_funds (
    id TEXT PRIMARY KEY,
    project_id TEXT NOT NULL,
    amount INTEGER NOT NULL,
    created_at TEXT NOT NULL
);

-- Backups (Revision 6, D3): each time you said a Time Machine backup was done.
CREATE TABLE IF NOT EXISTS backup_checks (
    id TEXT PRIMARY KEY,
    confirmed_at TEXT NOT NULL,
    backup_date TEXT NOT NULL,
    detected INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS changelog (
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    rule_name TEXT NOT NULL,
    reason TEXT NOT NULL,
    created_at TEXT NOT NULL
);

-- Derived by core/ledger.py. Every LP or CP point has one row here.
CREATE TABLE IF NOT EXISTS lp_ledger (
    id TEXT PRIMARY KEY,
    champion_id TEXT NOT NULL,
    source TEXT NOT NULL,     -- match, weekly_goal, balanced_week, node, clash_victory, season_carry, care
    points INTEGER NOT NULL,
    local_day TEXT NOT NULL,
    season_key TEXT NOT NULL,
    ref_id TEXT,
    note TEXT,
    reward_points INTEGER NOT NULL DEFAULT 0  -- today's point values: Embers, account level, Balance
);

-- Derived by core/ledger.py: one row per Champion per week.
CREATE TABLE IF NOT EXISTS weeks (
    champion_id TEXT NOT NULL,
    week_start TEXT NOT NULL,
    goal INTEGER NOT NULL,
    wins INTEGER NOT NULL,
    goal_met INTEGER NOT NULL,
    frozen INTEGER NOT NULL,
    in_progress INTEGER NOT NULL,
    PRIMARY KEY (champion_id, week_start)
);

-- Derived by core/ledger.py: one row per Champion per season.
CREATE TABLE IF NOT EXISTS season_results (
    champion_id TEXT NOT NULL,
    season_key TEXT NOT NULL,
    carry_lp INTEGER NOT NULL,
    earned_lp INTEGER NOT NULL,
    final_lp INTEGER NOT NULL,
    activity TEXT,
    placements_left INTEGER NOT NULL DEFAULT 0,
    end_streak INTEGER,
    PRIMARY KEY (champion_id, season_key)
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
"""

ALL_TABLES = [
    "meta", "processed_events", "champions", "champion_history", "matches", "active_matches",
    "tree_nodes", "settings", "settings_history", "tasks", "care_actions", "shield_grants",
    "busy_days", "deadlines", "clashes", "checkups", "changelog", "lp_ledger", "weeks",
    "season_results", "season_snapshots", "year_snapshots", "actions", "schedule_days", "schedule_history",
    "wishes", "project_funds", "backup_checks",
]

# Written outside the event log, so a replay keeps them.
KEEP_ON_REPLAY = {"meta", "season_snapshots", "year_snapshots"}
KEEP_SETTINGS_ON_REPLAY = ("last_sync_timestamp",)


def reset_derived(conn: sqlite3.Connection) -> None:
    """Empty every table the event log fills, before a full replay (used by Undo)."""
    for table in ALL_TABLES:
        if table in KEEP_ON_REPLAY:
            continue
        if table == "settings":
            marks = ", ".join("?" for _ in KEEP_SETTINGS_ON_REPLAY)
            conn.execute(f"DELETE FROM settings WHERE key NOT IN ({marks})", KEEP_SETTINGS_ON_REPLAY)
        else:
            conn.execute(f"DELETE FROM {table}")
    conn.execute("DELETE FROM meta WHERE key = 'ledger_day'")


def get_db_path(custom_path: Optional[str] = None) -> Path:
    if custom_path:
        return Path(custom_path)
    return paths.db_file()


def _table_exists(conn: sqlite3.Connection, name: str) -> bool:
    row = conn.execute("SELECT name FROM sqlite_master WHERE type='table' AND name=?", (name,)).fetchone()
    return row is not None


def _needs_reset(conn: sqlite3.Connection) -> bool:
    """True when the file holds tables from an older schema."""
    if _table_exists(conn, "meta"):
        row = conn.execute("SELECT value FROM meta WHERE key='schema_version'").fetchone()
        return row is not None and row[0] != SCHEMA_VERSION
    # No meta table: an empty file is fine, an old schema needs a reset.
    return _table_exists(conn, "processed_events")


# Schema versions from before the rank revamp: their ranks are worth a one-time "how ranks moved" note.
PRE_REVAMP_VERSIONS = ("5", "swift-1")  # Python and Swift caches from before the revamp


def save_rank_recalibration(conn: sqlite3.Connection) -> None:
    """
    Rank revamp: before a pre-revamp cache is dropped, keep each Champion's old season LP and
    old rank (today's tiers table, the one Vitality keeps), so the app can show once how the
    ranks moved. The event log itself never changes.
    """
    if not _table_exists(conn, "meta") or not _table_exists(conn, "lp_ledger") or not _table_exists(conn, "champions"):
        return
    row = conn.execute("SELECT value FROM meta WHERE key='schema_version'").fetchone()
    if row is None or row[0] not in PRE_REVAMP_VERSIONS:
        return
    top = conn.execute("SELECT MAX(season_key) FROM lp_ledger").fetchone()[0]
    if not top:
        return
    from core.scoring import VITALITY_PRESET, calculate_rank
    out = []
    for c in conn.execute("SELECT id, name FROM champions WHERE is_retired = 0 AND is_vitality = 0 ORDER BY created_at, id"):
        lp = conn.execute("SELECT COALESCE(SUM(points), 0) FROM lp_ledger WHERE champion_id = ? AND season_key = ?",
                          (c[0], top)).fetchone()[0] or 0
        out.append({"id": c[0], "name": c[1], "lp": int(lp),
                    "rank": calculate_rank(int(lp), 6, VITALITY_PRESET).display_name})
    if out:
        conn.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('rank_recalibration', ?)",
                     (json.dumps({"season_key": top, "champions": out}, ensure_ascii=False),))


def rank_recalibration(conn: sqlite3.Connection) -> Optional[dict]:
    """The saved note, or None (after "Got it", or on a database made after the revamp)."""
    row = conn.execute("SELECT value FROM meta WHERE key='rank_recalibration'").fetchone()
    if row is None:
        return None
    try:
        data = json.loads(row[0])
    except (TypeError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def init_db(db_path: Optional[str] = None) -> sqlite3.Connection:
    path = get_db_path(db_path)
    path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(path))
    conn.row_factory = sqlite3.Row

    with conn:
        reset = _needs_reset(conn)
        if reset:
            save_rank_recalibration(conn)
            # The event log is the source of truth, so dropping the cache is safe. The frozen
            # Season Recaps and Year Wrapped (and meta) are not in the log, so they stay
            # (rank revamp, schema 6: a version change must never lose them).
            for table in ALL_TABLES:
                if table not in KEEP_ON_REPLAY:
                    conn.execute(f"DROP TABLE IF EXISTS {table}")
        conn.executescript(SCHEMA_SQL)
        conn.execute(
            f"INSERT OR {'REPLACE' if reset else 'IGNORE'} INTO meta (key, value) VALUES ('schema_version', ?)",
            (SCHEMA_VERSION,),
        )
        if reset:
            conn.execute("DELETE FROM meta WHERE key = 'ledger_day'")
    return conn
