// Table dumps and sandboxes for the parity tool (apple/tools/parity.py).
// A dump lists every table's rows in a stable order, with the columns that differ by
// design left out (processing times, the schema version, Python's error text).

import Foundation

extension Arena {
    /// Every table, rows sorted, for comparing with Python's dump of the same log.
    public func dumpTables() throws -> JSON {
        var out = JSONObject()
        for t in Schema.allTables {
            var rows: [JSON] = []
            for r in try db.rows("SELECT * FROM \(t)") {
                var o = r
                if t == "processed_events" {
                    o["processed_at"] = nil
                    if let et = o["event_type"]?.string, et.hasPrefix("error:") {
                        o["event_type"] = .string(et.split(separator: ":").prefix(2).joined(separator: ":"))
                    }
                }
                if t == "meta" {
                    let k = o["key"]?.string ?? ""
                    if k == "schema_version" { continue }
                }
                rows.append(.object(o))
            }
            rows.sort { $0.dumps(sortKeys: true) < $1.dumps(sortKeys: true) }
            out[t] = .array(rows)
        }
        return .object(out)
    }

    /// A private copy of an events folder with its own clock (Python's contract._private_env).
    public static func sandboxCopy(events: URL, resources: ArenaResources, now: Instant?, timeZone: TimeZone) throws -> Arena {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-swift-\(UUID().uuidString)", isDirectory: true)
        let folders = Folders.sandbox(home: home)
        try FileManager.default.createDirectory(at: folders.events, withIntermediateDirectories: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: events.path)) ?? []
        for n in names where n.hasSuffix(".jsonl") {
            try FileManager.default.copyItem(at: events.appendingPathComponent(n), to: folders.events.appendingPathComponent(n))
        }
        let rules = try Rules.load(from: resources.rules)
        let clock = EngineClock(timeZone: timeZone, fixedNow: now, dayStartHour: rules.dayStartHour)
        return try Arena(folders: folders, resources: resources, clock: clock)
    }
}
