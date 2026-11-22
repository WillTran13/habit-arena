// Ported from core/backup.py (weekly JSON backups, restore) at commit ee1e9ca.
// A backup holds every event (the source of truth) plus a table snapshot for reading.
// Only the writer makes backups or restores; the files are the same as Python's, so either
// app can restore what the other made.

import Foundation

extension Arena {
    static let backupTables = ["champions", "matches", "tree_nodes", "tasks", "care_actions", "deadlines", "settings"]

    /// _read_all_events(): every readable line of every *.jsonl file, files in name order.
    func readAllEventLines() -> [JSON] {
        var out: [JSON] = []
        for name in jsonlNames(folders.events) {
            guard let data = FileManager.default.contents(atPath: folders.events.appendingPathComponent(name).path) else { continue }
            for raw in String(decoding: data, as: UTF8.self).split(separator: "\n") {
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !line.isEmpty, let ev = try? JSON.parse(line) { out.append(ev) }
            }
        }
        return out
    }

    /// create_backup(): one file, then keep only the newest weekly_keep.
    @discardableResult
    public func createBackup(reason: String = "manual") throws -> JSON {
        try requireWriter()
        let dir = try folders.ensure(folders.backups)
        let events = readAllEventLines()
        var tables = JSONObject()
        for name in Self.backupTables {
            if let rows = try? db.rows("SELECT * FROM \(name)") { tables[name] = .array(rows.map { .object($0) }) }
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        let now = Date()
        let micro = Int((now.timeIntervalSince1970 - floor(now.timeIntervalSince1970)) * 1_000_000)
        let name = "backup_\(f.string(from: now))_\(String(format: "%06d", micro)).json"
        let dest = dir.appendingPathComponent(name)
        let body: JSON = ["version": 2, "reason": .string(reason), "timestamp": .string(nowUTC().iso),
                          "events_count": .int(events.count), "events": .array(events), "tables_snapshot": .object(tables)]
        try Data(body.dumps(indent: 2, ensureASCII: false).utf8).write(to: dest, options: .atomic)

        let keep = rules.get("backup", [:]).get("weekly_keep", 12).int ?? 12
        for old in backupFiles().dropFirst(keep) {
            try? FileManager.default.removeItem(at: old)
        }
        return ["success": true, "file_name": .string(name), "file_path": .string(dest.path),
                "size_bytes": .int(size(dest)), "events_count": .int(events.count)]
    }

    /// The backup files, newest first (by modification time, like Python).
    func backupFiles() -> [URL] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folders.backups.path)) ?? [])
            .filter { $0.hasPrefix("backup_") && $0.hasSuffix(".json") }
        return names.map { folders.backups.appendingPathComponent($0) }.sorted { mtime($0) > mtime($1) }
    }

    /// list_backups(): name, path, size in KB (one decimal), and the local time to the minute.
    public func listBackups() -> JSON {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return .array(backupFiles().map { u in
            ["file_name": .string(u.lastPathComponent), "file_path": .string(u.path),
             "size_kb": .double((Double(size(u)) / 1024 * 10).rounded() / 10),
             "modified": .string(f.string(from: Date(timeIntervalSince1970: mtime(u))))]
        })
    }

    /// ensure_weekly_backup(): at launch and every hour, a backup when the newest is
    /// weekly_every_days old. Nothing when the other app is the writer.
    @discardableResult
    public func ensureWeeklyBackup() -> JSON? {
        guard canWrite else { return nil }
        let days = rules.get("backup", [:]).get("weekly_every_days", 7).int ?? 7
        if let newest = backupFiles().first, Date().timeIntervalSince1970 - mtime(newest) < Double(days) * 86_400 {
            return nil
        }
        return try? createBackup(reason: "weekly")
    }

    /// restore_backup(): replace the event log with a backup's events. A backup of the log as
    /// it is comes first, so a restore can be undone. Only files in the backups folder.
    public func restoreBackup(fileName: String) throws -> JSON {
        try requireWriter()
        let name = (fileName as NSString).lastPathComponent
        let target = folders.backups.appendingPathComponent(name)
        guard !name.isEmpty, FileManager.default.fileExists(atPath: target.path) else {
            throw APIError("Backup file not found.", code: "not_found")
        }
        let data = try JSON.parse(data: try Data(contentsOf: target))
        let events = data.get("events", []).arrayValue
        let safety = try createBackup(reason: "before_restore")

        var byDevice: [(String, [JSON])] = []
        for ev in events {
            let d = pyStr(ev.get("device", "mac"))
            let dev = d.isEmpty ? "mac" : d
            if let i = byDevice.firstIndex(where: { $0.0 == dev }) { byDevice[i].1.append(ev) } else { byDevice.append((dev, [ev])) }
        }
        let devices = Set(byDevice.map(\.0))
        for n in jsonlNames(folders.events) where !devices.contains((n as NSString).deletingPathExtension) {
            try Data().write(to: folders.events.appendingPathComponent(n))
        }
        for (dev, evs) in byDevice {
            let text = evs.map { $0.dumps(ensureASCII: false) + "\n" }.joined()
            try Data(text.utf8).write(to: folders.events.appendingPathComponent("\(dev).jsonl"), options: .atomic)
        }
        // Python deletes its database; this one starts over from the restored log the same way.
        try db.transaction {
            for t in Schema.allTables where t != "meta" { try db.run("DELETE FROM \(t)") }
            try db.run("DELETE FROM meta WHERE key != 'schema_version'")
            // A new database file also counts its row ids from 1 again.
            if try db.tableExists("sqlite_sequence") { try db.run("DELETE FROM sqlite_sequence") }
        }
        try rebuildDatabase()
        return ["success": true, "restored_events": .int(events.count), "safety_backup": safety["file_name"]]
    }
}
