// The switch-over (docs/SWIFT_TRANSITION.md, section 9). Frozen Season Recaps and Year Wrapped
// pages are rows in Python's database, not events, so a rebuild can't make them. The first
// time this app is the writer on your real data, it copies those rows once from Python's
// database file, which it opens read-only and never changes.

import Foundation

extension Arena {
    static let snapshotTables = ["season_snapshots", "year_snapshots"]

    /// Python's database file beside this app's own (paths.db_file()).
    public var pythonDatabase: URL { folders.data.appendingPathComponent("habit_arena.db") }

    /// Copies the snapshot rows this database lacks. Once: a meta row remembers it. Returns
    /// how many rows came in.
    @discardableResult
    public func importPythonSnapshots(from url: URL? = nil) throws -> Int {
        let file = url ?? pythonDatabase
        if try db.row("SELECT value FROM meta WHERE key = 'python_snapshots_imported'") != nil { return 0 }
        var added = 0
        if FileManager.default.fileExists(atPath: file.path) {
            let py = try SQLiteDB(path: file.path, readOnly: true)
            try db.transaction {
                for t in Self.snapshotTables where try py.tableExists(t) {
                    let mine = Set(try db.rows("PRAGMA table_info(\(t))").map { pyStr($0.v("name")) })
                    for row in try py.rows("SELECT * FROM \(t)") {
                        let cols = row.keys.filter { mine.contains($0) }
                        guard !cols.isEmpty else { continue }
                        let marks = cols.map { _ in "?" }.joined(separator: ", ")
                        added += try db.run("INSERT OR IGNORE INTO \(t) (\(cols.joined(separator: ", "))) VALUES (\(marks))",
                                            cols.map { row[$0] ?? .null })
                    }
                }
            }
        }
        try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('python_snapshots_imported', ?)", [.string(nowUTC().iso)])
        return added
    }
}
