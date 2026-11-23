// Ported from core/backup.py (JSON backups, restore). The schedule is the one of
// November 23, 2026 (Python commit 3074a66): a backup when the newest is
// backup.every_minutes old and the event log changed; old backups thin out by age;
// each backup is read back and checked before it takes its place.
// A backup holds every event (the source of truth) plus a table snapshot for reading.
// Only the writer makes backups or restores; the files are the same as Python's, so either
// app can restore what the other made.

import Foundation

/// keep_plan() and the backup names (backup_2026-11-23_101500_123456.json, local time).
public enum BackupPlan {
    /// _stamp(): when a backup was made, from its name. nil for a file this app did not name.
    public static func stamp(_ name: String) -> Date? {
        guard name.hasPrefix("backup_"), name.hasSuffix(".json") else { return nil }
        let core = String(name.dropFirst("backup_".count).dropLast(".json".count))
        let parts = core.split(separator: "_", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 10, parts[1].count == 6,
              (1...6).contains(parts[2].count), parts[1].allSatisfy(\.isNumber), parts[2].allSatisfy(\.isNumber),
              let micro = Double(parts[2]) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        f.isLenient = false
        guard let at = f.date(from: "\(parts[0])_\(parts[1])") else { return nil }
        return at.addingTimeInterval(micro / 1_000_000)
    }

    /// keep_plan(): for each backup time, does it stay? Newest first, each older step keeps
    /// fewer. A time in the future (the clock was set back) always stays.
    public static func keep(_ stamps: [Date], now: Date, allHours: Int, dailyDays: Int, weeklyWeeks: Int) -> [Bool] {
        let allFor = Double(allHours) * 3600
        let dailyFor = Double(dailyDays) * 86_400
        let weeklyFor = Double(weeklyWeeks) * 7 * 86_400
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = .current
        var stays = [Bool](repeating: false, count: stamps.count)
        var seen = Set<String>()
        let order = stamps.indices.sorted { a, b in stamps[a] != stamps[b] ? stamps[a] > stamps[b] : a < b }
        for (rank, i) in order.enumerated() {
            let at = stamps[i]
            let age = now.timeIntervalSince(at)
            let d = cal.dateComponents([.year, .month, .day], from: at)
            let w = iso.dateComponents([.yearForWeekOfYear, .weekOfYear], from: at)
            let day = "day \(d.year ?? 0)-\(d.month ?? 0)-\(d.day ?? 0)"
            let week = "week \(w.yearForWeekOfYear ?? 0)-\(w.weekOfYear ?? 0)"
            if rank == 0 || age < allFor {
                stays[i] = true
            } else if age < dailyFor {
                stays[i] = !seen.contains(day)
            } else if age < weeklyFor {
                stays[i] = !seen.contains(week)
            }
            if stays[i] {   // a kept backup is the newest of its day and of its week
                seen.insert(day)
                seen.insert(week)
            }
        }
        return stays
    }
}

extension Arena {
    static let backupTables = ["champions", "matches", "tree_nodes", "tasks", "care_actions", "deadlines", "settings"]

    /// One number of the schedule (config/rules.json backup.*; the defaults are Python's DEFAULTS).
    func backupNumber(_ key: String, _ fallback: Int) -> Int {
        rules.get("backup", [:]).get(key, .int(fallback)).int ?? fallback
    }

    /// state_file(): beside the database (local, never synced): what the event log looked
    /// like at the last backup. Python reads and writes the same file.
    var backupStateFile: URL { folders.data.appendingPathComponent("backup_state.json") }

    /// _log_sizes(): name and size of every event file. The files only grow, so any new
    /// event changes this.
    func logSizes() -> JSON {
        var o = JSONObject()
        for name in jsonlNames(folders.events) {
            o[name] = .int(size(folders.events.appendingPathComponent(name)))
        }
        return .object(o)
    }

    /// _log_changed(): no note of the last backup means "changed", to be safe.
    func logChangedSinceBackup() -> Bool {
        guard let d = FileManager.default.contents(atPath: backupStateFile.path),
              let j = try? JSON.parse(data: d), let last = j.get("log"), last.object != nil else { return true }
        return last != logSizes()
    }

    /// _read_all_events(): every readable line of every *.jsonl file, files in name order.
    func readAllEventLines() -> [JSON] {
        var out: [JSON] = []
        for name in jsonlNames(folders.events) {
            guard let data = FileManager.default.contents(atPath: folders.events.appendingPathComponent(name).path) else { continue }
            for line in EventLogReader.lines(data) {
                if let ev = try? JSON.parse(line) { out.append(ev) }
            }
        }
        return out
    }

    /// _reads_back(): the file on disk parses and holds every event that went in.
    func backupReadsBack(_ url: URL, _ eventsCount: Int) -> Bool {
        guard let d = FileManager.default.contents(atPath: url.path), let j = try? JSON.parse(data: d) else { return false }
        return j["events_count"].int == eventsCount && j["events"].arrayValue.count == eventsCount
    }

    /// _thin(): remove the backups the plan lets go. Files this app did not name are left alone.
    @discardableResult
    func thinBackups() -> Int {
        var named: [(URL, Date)] = []
        for u in backupFiles() {
            if let at = BackupPlan.stamp(u.lastPathComponent) { named.append((u, at)) }
        }
        let plan = BackupPlan.keep(named.map { $0.1 }, now: Date(),
                                   allHours: backupNumber("keep_all_hours", 24),
                                   dailyDays: backupNumber("keep_daily_days", 30),
                                   weeklyWeeks: backupNumber("keep_weekly_weeks", 12))
        var removed = 0
        for (i, item) in named.enumerated() where !plan[i] {
            if (try? FileManager.default.removeItem(at: item.0)) != nil { removed += 1 }
        }
        return removed
    }

    /// create_backup(): write one backup, check it, then thin out the old ones.
    @discardableResult
    public func createBackup(reason: String = "manual") throws -> JSON {
        try requireWriter()
        let dir = try folders.ensure(folders.backups)
        let sizes = logSizes()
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
        let tmp = dir.appendingPathComponent(".\(name).tmp")   // not a backup until it is checked
        let body: JSON = ["version": 2, "reason": .string(reason), "timestamp": .string(nowUTC().iso),
                          "events_count": .int(events.count), "events": .array(events), "tables_snapshot": .object(tables)]
        do {
            try Data(body.dumps(indent: 2, ensureASCII: false).utf8).write(to: tmp, options: .atomic)
            guard backupReadsBack(tmp, events.count) else {
                throw APIError("The backup did not read back whole. Nothing was changed; the older backups are all still there.",
                               status: 500, code: "server_error")
            }
            try FileManager.default.moveItem(at: tmp, to: dest)
        } catch {
            try? FileManager.default.removeItem(at: tmp)
            throw error
        }

        // Without this note the next check simply makes one more backup.
        let state: JSON = ["log": sizes, "file_name": .string(name)]
        try? Data((state.dumps() + "\n").utf8).write(to: backupStateFile, options: .atomic)
        let removed = thinBackups()
        return ["success": true, "file_name": .string(name), "file_path": .string(dest.path), "checked": true,
                "size_bytes": .int(size(dest)), "events_count": .int(events.count), "removed": .int(removed)]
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

    /// ensure_backup(): at launch and at every check, a backup when the newest is
    /// every_minutes old and the event log changed since. Nothing when the other app is the writer.
    @discardableResult
    public func ensureBackup() -> JSON? {
        guard canWrite else { return nil }
        let made = backupFiles().compactMap { BackupPlan.stamp($0.lastPathComponent) }
        if let newest = made.max() {
            if Date().timeIntervalSince(newest) < Double(backupNumber("every_minutes", 60)) * 60 { return nil }
            if !logChangedSinceBackup() { return nil }
        }
        return try? createBackup(reason: "auto")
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
        rebuildSignature = nil   // the database is empty now, whatever the files look like
        try rebuildDatabase()
        return ["success": true, "restored_events": .int(events.count), "safety_backup": safety["file_name"]]
    }
}
