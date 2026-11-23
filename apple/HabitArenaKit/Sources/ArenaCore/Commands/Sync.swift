// Ported from core/sync.py (iCloud sync with the iPhone, summary.json) at commit ee1e9ca.
// Only the writer syncs: pulling copies another device's file into the event folder, and
// pushing and summary.json write files the iPhone reads. In shadow mode nothing here writes.

import Foundation

extension Arena {
    /// Refuses with the read-only error unless this engine may write (the writer lock).
    func requireWriter() throws {
        guard canWrite else { throw APIError("Read-only: the other app is active.", status: 409, code: "read_only") }
    }

    /// resolve_icloud_path(): a dev folder or storage.json first, then the icloud_folder
    /// setting, then iCloud Drive when it is on, else a sync folder beside the events.
    public func cloudRoot() -> URL {
        let fm = FileManager.default
        if folders.sandboxed || folders.cloudFromStorage { return (try? folders.ensure(folders.cloud)) ?? folders.cloud }
        if let s = (try? db.row("SELECT value FROM settings WHERE key = 'icloud_folder'"))?.v("value").string,
           !s.trimmingCharacters(in: .whitespaces).isEmpty {
            let u = URL(fileURLWithPath: (s as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL
            return (try? folders.ensure(u)) ?? u
        }
        if fm.fileExists(atPath: folders.cloud.deletingLastPathComponent().path), let u = try? folders.ensure(folders.cloud) {
            return u
        }
        let fallback = folders.events.appendingPathComponent("sync", isDirectory: true)
        return (try? folders.ensure(fallback)) ?? fallback
    }

    /// export_summary_json(): summary.json for the iPhone and its widgets, in the iCloud
    /// folder and beside the events.
    @discardableResult
    public func exportSummary() throws -> JSON {
        try requireWriter()
        let summary = try summaryJSON()
        let text = summary.dumps(indent: 2, ensureASCII: false)
        let target = cloudRoot().appendingPathComponent("summary.json")
        let local = try folders.ensure(folders.events).appendingPathComponent("summary.json")
        try Data(text.utf8).write(to: target)
        try Data(text.utf8).write(to: local)
        return ["success": true, "generated_at": summary["generated_at"], "icloud_path": .string(target.path),
                "local_path": .string(local.path), "champions_count": .int(summary["champions"].arrayValue.count),
                "has_main_quest": .bool(summary["main_quest"].truthy)]
    }

    /// sync_device_events(): pull the other devices' files, push this Mac's, rebuild,
    /// export summary.json, and note the time.
    public func syncDeviceEvents() throws -> JSON {
        try requireWriter()
        let fm = FileManager.default
        let local = try folders.ensure(folders.events)
        let cloudEvents = try folders.ensure(cloudRoot().appendingPathComponent("events", isDirectory: true))
        var synced: [JSON] = []
        // 1. Pull: another device's file comes in when it is newer (Python's copy2).
        for name in jsonlNames(cloudEvents) where (name as NSString).deletingPathExtension != "mac" {
            let src = cloudEvents.appendingPathComponent(name), dest = local.appendingPathComponent(name)
            if !fm.fileExists(atPath: dest.path) || newer(src, than: dest) {
                try copyKeepingTime(src, dest)
                synced.append(.string(name))
            }
        }
        // 2. Push this Mac's own file when it is newer.
        let mac = local.appendingPathComponent("mac.jsonl"), cloudMac = cloudEvents.appendingPathComponent("mac.jsonl")
        if fm.fileExists(atPath: mac.path), !fm.fileExists(atPath: cloudMac.path) || newer(mac, than: cloudMac) {
            try copyKeepingTime(mac, cloudMac)
        }
        // 3. Rebuild, 4. summary.json, 5. the time.
        let processed = try rebuildDatabase()
        let export = try exportSummary()
        let now = nowUTC().iso
        try db.run("""
            INSERT INTO settings (key, value, updated_at) VALUES ('last_sync_timestamp', ?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at
            """, [.string(now), .string(now)])
        return ["success": true, "sync_time": .string(now), "new_events_processed": .int(processed),
                "synced_files": .array(synced), "summary_exported": export["success"], "icloud_summary_path": export["icloud_path"]]
    }

    /// Pushes this device's own file to the iCloud folder when it changed (Swift only), so the
    /// iPhone sees a match, a quest or an undo from the Mac within seconds, not at the next sync.
    @discardableResult
    public func pushOwnLog() -> Bool {
        guard canWrite else { return false }
        let fm = FileManager.default
        let own = folders.events.appendingPathComponent("\(device).jsonl")
        guard fm.fileExists(atPath: own.path),
              let dir = try? folders.ensure(cloudRoot().appendingPathComponent("events", isDirectory: true)) else { return false }
        let dest = dir.appendingPathComponent("\(device).jsonl")
        if fm.fileExists(atPath: dest.path), !newer(own, than: dest) { return false }
        return (try? copyKeepingTime(own, dest)) != nil
    }

    /// pull_if_changed(): on launch and on each state read, sync when another device's file
    /// changed. One folder listing; iCloud being away is never an error.
    @discardableResult
    public func pullIfChanged() -> JSON? {
        guard canWrite else { return nil }
        let cloudEvents = cloudRoot().appendingPathComponent("events", isDirectory: true)
        guard FileManager.default.fileExists(atPath: cloudEvents.path) else { return nil }
        let signature = jsonlNames(cloudEvents).filter { ($0 as NSString).deletingPathExtension != "mac" }.map { n -> String in
            let u = cloudEvents.appendingPathComponent(n)
            return "\(n):\(size(u)):\(Int(mtime(u)))"
        }
        if signature == lastRemoteSignature { return nil }
        if signature.isEmpty { lastRemoteSignature = signature; return nil }
        guard let result = try? syncDeviceEvents() else { return nil }
        lastRemoteSignature = signature   // only a pull that worked: a failed one is tried again
        return result
    }

    /// get_sync_status(): where the iCloud folder is, the last sync, summary.json, the devices.
    public func syncStatus() throws -> JSON {
        let cloud = cloudRoot()
        let last = try db.row("SELECT value FROM settings WHERE key = 'last_sync_timestamp'")?.v("value") ?? .null
        let configured = try db.row("SELECT value FROM settings WHERE key = 'icloud_folder'")?.v("value") ?? .string(cloud.path)
        let summary = cloud.appendingPathComponent("summary.json")
        let has = FileManager.default.fileExists(atPath: summary.path)
        let localDevices = jsonlNames(folders.events).map { ($0 as NSString).deletingPathExtension }
        let cloudEvents = cloud.appendingPathComponent("events", isDirectory: true)
        let cloudDevices = jsonlNames(cloudEvents).map { ($0 as NSString).deletingPathExtension }
        var modified: JSON = .null
        if has, let d = try? FileManager.default.attributesOfItem(atPath: summary.path)[.modificationDate] as? Date {
            modified = .string(Instant(date: d).iso)
        }
        return ["is_configured": true, "icloud_path": .string(cloud.path), "configured_folder": configured,
                "last_sync": last, "has_summary_file": .bool(has), "summary_file_size": .int(has ? size(summary) : 0),
                "summary_last_modified": modified, "known_devices": .array(Set(localDevices + cloudDevices).sorted().map { .string($0) }),
                "local_devices": .array(localDevices.map { .string($0) }), "cloud_devices": .array(cloudDevices.map { .string($0) })]
    }

    // MARK: - Files

    func jsonlNames(_ dir: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".jsonl") }.sorted()
    }

    func mtime(_ u: URL) -> Double {
        ((try? FileManager.default.attributesOfItem(atPath: u.path)[.modificationDate]) as? Date)?.timeIntervalSince1970 ?? 0
    }

    /// Newer by more than a millisecond: a copy keeps its source's time, but setting a file time
    /// from a Date can lose the last few nanoseconds.
    func newer(_ a: URL, than b: URL) -> Bool { mtime(a) > mtime(b) + 0.001 }

    func size(_ u: URL) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? NSNumber)?.intValue ?? 0
    }

    /// shutil.copy2: the bytes, then the source's modification time.
    func copyKeepingTime(_ src: URL, _ dest: URL) throws {
        let data = try Data(contentsOf: src)
        try data.write(to: dest, options: .atomic)
        if let d = try FileManager.default.attributesOfItem(atPath: src.path)[.modificationDate] as? Date {
            try FileManager.default.setAttributes([.modificationDate: d], ofItemAtPath: dest.path)
        }
    }
}
