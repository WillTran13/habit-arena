// Ported from core/database.py. The SQL is copied unchanged, so every query in the
// port reads the same tables as Python. The file is a cache: the event log is the
// source of truth, and a schema change just rebuilds it.

import Foundation

enum Schema {
    /// "swift-1" keeps this database apart from Python's (each app owns its own file).
    static let version = "swift-4"   // swift-2: rank revamp columns (docs/RANK_REVAMP.md); swift-3: parallel_branches; swift-4: end_date

    static let sql = """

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
    end_date TEXT NOT NULL DEFAULT ''             -- Target End Date (a horizon, Horizon.swift); '' = none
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

-- Pauses of a match (match_paused / match_resumed, Swift only). Paused time is not match time.
-- The row stays after the match ends, so stats can count pauses.
CREATE TABLE IF NOT EXISTS match_pauses (
    match_id TEXT PRIMARY KEY,
    paused_at TEXT,                              -- set while the match is paused
    paused_seconds INTEGER NOT NULL DEFAULT 0,   -- pauses that ended, in seconds
    pauses INTEGER NOT NULL DEFAULT 0            -- how many times it was paused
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

-- The evening mood (1 to 5), one a day (Wellbeing.swift). Swift only: Python ignores its event.
CREATE TABLE IF NOT EXISTS moods (
    date TEXT PRIMARY KEY,
    value INTEGER NOT NULL,
    logged_at TEXT NOT NULL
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

-- Quests made as steps of a deadline (DeadlinePlan.swift). Swift only.
CREATE TABLE IF NOT EXISTS deadline_steps (
    task_id TEXT PRIMARY KEY,
    deadline_id TEXT NOT NULL,
    position INTEGER NOT NULL DEFAULT 0
);

-- The All-Being Insider (Planning/InsiderLog.swift, November 30, 2026). Swift only.
-- Each reading as it was written: the facts the app counted and the on-device model's answer.
CREATE TABLE IF NOT EXISTS insider_readings (
    id TEXT PRIMARY KEY,
    created_at TEXT NOT NULL,
    data TEXT NOT NULL
);

-- The Big Idea Log: long-term goals, the steps the Insider proposed, the quests made from them.
CREATE TABLE IF NOT EXISTS big_ideas (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    why TEXT NOT NULL DEFAULT '',
    someday TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'open',      -- open, done, archived
    plan TEXT NOT NULL DEFAULT '[]',           -- JSON: the steps proposed last
    quest_ids TEXT NOT NULL DEFAULT '[]',      -- JSON: quests made from it
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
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

    static let allTables = ["meta", "processed_events", "champions", "champion_history", "matches", "active_matches", "match_pauses", "tree_nodes", "settings", "settings_history", "tasks", "care_actions", "shield_grants", "busy_days", "moods", "deadlines", "deadline_steps", "clashes", "checkups", "changelog", "lp_ledger", "weeks", "season_results", "season_snapshots", "year_snapshots", "actions", "schedule_days", "schedule_history", "wishes", "project_funds", "backup_checks", "insider_readings", "big_ideas"]

    /// Written outside the event log, so a replay keeps them.
    static let keepOnReplay: Set<String> = ["meta", "season_snapshots", "year_snapshots"]
    static let keepSettingsOnReplay = ["last_sync_timestamp"]
}

extension Arena {
    func initDB() throws {
        try db.transaction {
            let reset = try needsReset()
            if reset {
                try saveRankRecalibration()
                // The frozen Season Recaps and Year Wrapped (and meta) are not in the event log,
                // so a schema change keeps them; every other table is rebuilt from the log.
                for t in Schema.allTables where !Schema.keepOnReplay.contains(t) { try db.run("DROP TABLE IF EXISTS \(t)") }
            }
            try db.exec(Schema.sql)
            try db.run("INSERT OR \(reset ? "REPLACE" : "IGNORE") INTO meta (key, value) VALUES ('schema_version', ?)",
                       [.string(Schema.version)])
            if reset { try db.run("DELETE FROM meta WHERE key = 'ledger_day'") }
        }
    }

    /// Schema versions from before the rank revamp: their ranks are worth a one-time note.
    static let preRevampVersions: Set<String> = ["swift-1", "5"]   // Swift and Python caches from before the revamp

    /// save_rank_recalibration(): before a pre-revamp cache is dropped, keep each Champion's old
    /// season LP and old rank (today's tiers table, the one Vitality keeps), so the app can show
    /// once how the ranks moved. The event log itself never changes.
    func saveRankRecalibration() throws {
        guard try db.tableExists("meta"), try db.tableExists("lp_ledger"), try db.tableExists("champions"),
              let v = try db.row("SELECT value FROM meta WHERE key='schema_version'")?.v("value").string,
              Arena.preRevampVersions.contains(v),
              let top = try db.row("SELECT MAX(season_key) AS k FROM lp_ledger")?.v("k").string, !top.isEmpty
        else { return }
        var list: [JSON] = []
        for c in try db.rows("SELECT id, name FROM champions WHERE is_retired = 0 AND is_vitality = 0 ORDER BY created_at, id") {
            let lp = try db.row("SELECT COALESCE(SUM(points), 0) AS p FROM lp_ledger WHERE champion_id = ? AND season_key = ?",
                                [c.v("id"), .string(top)])?.v("p").int ?? 0
            let info = calculateRank(lp, currentWeeklyStreak: 6, preset: Arena.vitalityPreset)
            list.append(["id": c.v("id"), "name": c.v("name"), "lp": .int(lp), "rank": .string(info.displayName)])
        }
        guard !list.isEmpty else { return }
        let note: JSON = ["season_key": .string(top), "champions": .array(list)]
        try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('rank_recalibration', ?)", [.string(note.dumps())])
    }

    /// rank_recalibration(): the saved note, or null (after "Got it", or on a database made after the revamp).
    func rankRecalibration() throws -> JSON {
        guard let s = try db.row("SELECT value FROM meta WHERE key='rank_recalibration'")?.v("value").string,
              let j = try? JSON.parse(s) else { return .null }
        if case .object = j { return j }
        return .null
    }

    private func needsReset() throws -> Bool {
        if try db.tableExists("meta") {
            guard let r = try db.row("SELECT value FROM meta WHERE key='schema_version'") else { return false }
            return r.v("value").string != Schema.version
        }
        return try db.tableExists("processed_events")
    }

    /// Empty every table the event log fills, before a full replay (used by Undo).
    func resetDerived() throws {
        for t in Schema.allTables where !Schema.keepOnReplay.contains(t) {
            if t == "settings" {
                let marks = Schema.keepSettingsOnReplay.map { _ in "?" }.joined(separator: ", ")
                try db.run("DELETE FROM settings WHERE key NOT IN (\(marks))", Schema.keepSettingsOnReplay.map { .string($0) })
            } else {
                try db.run("DELETE FROM \(t)")
            }
        }
        try db.run("DELETE FROM meta WHERE key = 'ledger_day'")
    }
}
