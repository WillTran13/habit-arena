// Ported from core/events.py (reading the log, undo voiding, _record_action,
// rebuild_database) at commit a39408a.
// Idempotent: an event id is applied once. When the set of undone actions changes,
// every table is rebuilt from the whole log, skipping the undone events.

import Foundation

let META_EVENT_TYPES: Set<String> = ["action_logged", "action_undone", "action_restored"]

/// Events without an action (the iPhone, older logs) still show in today's list.
let FALLBACK_ACTION_KINDS: [String: String] = [
    "care_action_logged": "care", "match_finished": "match", "task_created": "quest_added",
    "task_completed": "quest_done", "busy_day_marked": "busy_day", "busy_day_removed": "busy_day_off",
    "shutdown_note_saved": "shutdown_note", "deadline_completed": "deadline_done",
    "backup_confirmed": "backup_done",
]

/// The action an event belongs to; a phone event is its own action.
func actionKey(_ ev: JSON) -> String {
    let a = ev.get("action_id") ?? .null
    if a.truthy { return pyStr(a) }
    return pyStr(ev.get("event_id") ?? .null)
}

public struct EventLogReader {
    /// The non-empty lines of an event file, trimmed. Lines end at "\n", "\r\n" or "\r", as in
    /// Python's text mode. The split is on scalars, not Characters: Swift reads "\r\n" as one
    /// Character, so a split on "\n" finds no line ends in a file with Windows line ends and
    /// every event in it is skipped. Bytes that are not UTF-8 (a file cut inside a letter by
    /// a half-finished sync) become U+FFFD and spoil only their own line.
    static func lines(_ data: Data) -> [String] {
        String(decoding: data, as: UTF8.self).unicodeScalars
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { String(Substring($0)).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Every event in every *.jsonl file, files in name order, lines in file order.
    /// Broken lines (a half-synced line) are skipped, as Python does (trap 12).
    public static func read(_ dir: URL) -> [JSON] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return [] }
        var out: [JSON] = []
        for name in names.filter({ $0.hasSuffix(".jsonl") }).sorted(by: { Array($0.unicodeScalars.map(\.value)).lexicographicallyPrecedes($1.unicodeScalars.map(\.value)) }) {
            guard let data = fm.contents(atPath: dir.appendingPathComponent(name).path) else { continue }
            for line in lines(data) {
                guard var ev = try? JSON.parse(line), ev.object != nil else { continue }
                // An id must be text or a number (a list or true/false is a line a Shortcut or a
                // hand edit got wrong, and it stopped the rebuild; Python skips it the same way).
                switch ev.get("event_id") ?? .null {
                case .string, .int, .double: guard (ev.get("event_id") ?? .null).truthy else { continue }
                default: continue
                }
                // The envelope's other fields go into the database as they are: text only, as in
                // Python (a device that was a list stopped the rebuild at its error record).
                if let d = ev.get("device"), d.string == nil { ev["device"] = "?" }
                if let t = ev.get("event_type"), t.string == nil { ev["event_type"] = "" }
                switch ev.get("timestamp") ?? .null {
                case .null, .string, .int, .double: break
                default: ev["timestamp"] = .null
                }
                out.append(ev)
            }
        }
        return out
    }
}

extension Arena {
    /// _event_sort_key: the UTC time as text; events with no readable time go last.
    func eventSortKey(_ ev: JSON) -> (Int, String) {
        guard let s = Timestamps.parse(ev.get("timestamp") ?? .null) else { return (1, "") }
        return (0, clock.utcISO(s))
    }

    /// Events sorted by time; equal times keep file order (Python's sort is stable; trap 8).
    func sortedEvents(_ events: [JSON]) -> [JSON] { sortedTimed(events).map(\.e) }

    /// The same, with whether each event has a readable time (each time is read once).
    func sortedTimed(_ events: [JSON]) -> [(e: JSON, timed: Bool)] {
        let keyed = events.enumerated().map { (i, e) in (key: eventSortKey(e), i: i, e: e) }
        return keyed.sorted { a, b in
            if a.key.0 != b.key.0 { return a.key.0 < b.key.0 }
            if a.key.1 != b.key.1 { return a.key.1.unicodeScalars.lexicographicallyPrecedes(b.key.1.unicodeScalars) }
            return a.i < b.i
        }.map { ($0.e, $0.key.0 == 0) }
    }

    /// Which events to skip, from the undo and redo events in the log.
    func computeVoided(_ events: [JSON]) -> (voided: Set<String>, state: [(String, Bool, JSON)]) {
        var order: [String] = []
        var state: [String: (Bool, JSON)] = [:]
        for ev in events {
            let t = (ev.get("event_type") ?? .null).string ?? ""
            if t == "action_undone" || t == "action_restored" {
                let aid = (ev.get("data") ?? .null)["action_id"]
                if aid.truthy {
                    let k = pyStr(aid)
                    if state[k] == nil { order.append(k) }
                    state[k] = (t == "action_undone", ev.get("timestamp") ?? .null)
                }
            }
        }
        let undone = Set(state.filter { $0.value.0 }.keys)
        var voided = Set<String>()
        var matchIDs = Set<String>()
        for ev in events {
            let t = (ev.get("event_type") ?? .null).string ?? ""
            if META_EVENT_TYPES.contains(t) { continue }
            if undone.contains(actionKey(ev)) {
                voided.insert(pyStr(ev.get("event_id") ?? .null))
                if t == "match_finished" {
                    let data = ev.get("data") ?? .null
                    for x in [data["id"], data["start_id"]] where x.truthy { matchIDs.insert(pyStr(x)) }
                }
            }
        }
        if !matchIDs.isEmpty {
            for ev in events where (ev.get("event_type") ?? .null).string == "match_started" {
                let id = (ev.get("data") ?? .null)["id"]
                if id.truthy, matchIDs.contains(pyStr(id)) { voided.insert(pyStr(ev.get("event_id") ?? .null)) }
            }
        }
        return (voided, order.map { ($0, state[$0]?.0 ?? false, state[$0]?.1 ?? .null) })
    }

    func recordAction(_ ev: JSON) throws {
        let evType = (ev.get("event_type") ?? .null).string ?? ""
        let data = ev.get("data") ?? .null
        let aid: JSON
        let kind: JSON
        var vars = JSONObject()
        if evType == "action_logged" {
            aid = data["id"]
            kind = data["kind"]
            vars = data["vars"].truthy ? data["vars"].objectValue : JSONObject()
            if data["vars"].truthy, data["vars"].object == nil { throw PyValueError("vars is not an object") }
        } else if !(ev.get("action_id") ?? .null).truthy, let k = FALLBACK_ACTION_KINDS[evType] {
            aid = ev.get("event_id") ?? .null
            kind = .string(k)
            for key in ["action_type", "champion_id", "outcome", "title", "date", "id"] {
                if let v = data.get(key), !v.isNull { vars[key] = v }
            }
            if evType == "care_action_logged" {
                vars = JSONObject([("type", data.get("action_type", "recall_break_finished"))])
            }
        } else {
            return
        }
        guard aid.truthy, kind.truthy else { return }
        let atRaw = evType == "action_logged" ? data["at"] : JSON.null
        let at = atRaw.truthy ? atRaw : (ev.get("timestamp") ?? .null)
        let whenStamp = Timestamps.parse(at) ?? .aware(nowUTC())
        let createdAt: JSON = at.truthy ? at : .string(clock.utcISO(whenStamp))
        try db.run("INSERT OR IGNORE INTO actions (id, kind, vars, created_at, local_day, device) VALUES (?, ?, ?, ?, ?, ?)",
                   [aid, kind, .string(JSON.object(vars).dumps(ensureASCII: false)), createdAt,
                    .string(toLogicalDay(whenStamp).iso), ev.get("device", "mac")])
    }

    func ensureVitalityChampion(createdAt: JSON) throws {
        if try db.row("SELECT id FROM champions WHERE id = 'vitality'") == nil {
            let when: JSON = createdAt.truthy ? createdAt : .string(nowUTC().iso)
            try db.run("""
            INSERT INTO champions (
                id, name, role, mode, is_benched, banked_section,
                weekly_goal, default_duration, color, icon, created_at, is_vitality
            ) VALUES ('vitality', 'Vitality', 'Health', 'ranked', 0, 'life', 1, 20, '#8FB89A', 'leaf', ?, 1)
            """, [when])
        }
    }

    /// rebuild_database(): replay new events, then refresh the ledger. Returns how many were applied.
    @discardableResult
    public func rebuildDatabase(forceLedger force: Bool = false) throws -> Int {
        // The same files on the same day as at the last rebuild: nothing to do. Every state read
        // starts here, and reading and sorting the whole log is most of its time (2,200 events:
        // 33 of 47 ms; SimulationTests.testEngineSpeedWithAYearOfEvents).
        let signature = eventFilesSignature()
        let dayNow = today.iso
        if !force, signature == rebuildSignature, dayNow == rebuildDay { return 0 }
        rebuildSignature = nil
        var forceLedger = force
        let timed = sortedTimed(EventLogReader.read(folders.events))
        let all = timed.map(\.e)
        let (voided, undoState) = computeVoided(all)
        let storedRaw = try db.row("SELECT value FROM meta WHERE key = 'voided_events'")?.v("value").string
        var storedSet = Set<String>()
        if let s = storedRaw, !s.isEmpty, let arr = try? JSON.parse(s).array { storedSet = Set(arr.map { pyStr($0) }) }
        var replay = storedSet != voided

        var processed = Set<String>()
        if !replay {
            for r in try db.rows("SELECT event_id FROM processed_events") { processed.insert(pyStr(r.v("event_id"))) }
            // An event older than one already applied (another device's event that came in late,
            // through iCloud) means a replay in time order: applied on top, the numbers would
            // depend on when it arrived (SyncSimulationTests, November 23, 2026). Events with no
            // readable time always sort last, so they are left out of the check.
            var seenNew = false
            for (ev, hasTime) in timed where hasTime {
                if !processed.contains(pyStr(ev.get("event_id") ?? .null)) { seenNew = true } else if seenNew { replay = true; break }
            }
        }
        var raw: [JSON]
        if replay {
            try db.transaction { try resetDerived() }
            processed = []
            raw = all
        } else {
            raw = all.filter { !processed.contains(pyStr($0.get("event_id") ?? .null)) }
        }

        try ensureVitalityChampion(createdAt: all.first?.get("timestamp") ?? .null)

        var newCount = 0
        if !raw.isEmpty || replay {
            try db.transaction {
                for ev in raw {
                    let id = pyStr(ev.get("event_id") ?? .null)
                    if processed.contains(id) { continue }
                    do {
                        try db.run("SAVEPOINT ev")
                        try recordAction(ev)
                        if voided.contains(id) {
                            try db.run("INSERT INTO processed_events (event_id, device, event_type, timestamp) VALUES (?, ?, ?, ?)",
                                       [ev.get("event_id") ?? .null, ev.get("device", "?"),
                                        .string("undone:\(pyStr(ev.get("event_type") ?? .null))"),
                                        .string(pyStr(ev.get("timestamp", "")))])
                        } else {
                            try applyEvent(ev)
                        }
                        try db.run("RELEASE SAVEPOINT ev")
                    } catch {
                        try db.run("ROLLBACK TO SAVEPOINT ev")
                        try db.run("RELEASE SAVEPOINT ev")
                        let msg = String("error:\(pyStr(ev.get("event_type") ?? .null)):\(error)".prefix(200))
                        try db.run("INSERT OR IGNORE INTO processed_events (event_id, device, event_type, timestamp) VALUES (?, ?, ?, ?)",
                                   [ev.get("event_id") ?? .null, ev.get("device", "?"), .string(msg), .string(pyStr(ev.get("timestamp", "")))])
                    }
                    processed.insert(id)
                    newCount += 1
                }
                for (aid, isUndone, when) in undoState {
                    try db.run("UPDATE actions SET undone = ?, undone_at = ? WHERE id = ?", [.int(isUndone ? 1 : 0), when, .string(aid)])
                }
                let sortedVoided = voided.sorted { $0.unicodeScalars.lexicographicallyPrecedes($1.unicodeScalars) }
                try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('voided_events', ?)",
                           [.string(JSON(strings: sortedVoided).dumps())])
                if let r = try db.row("SELECT MIN(timestamp) AS t FROM processed_events"), r.v("t").truthy {
                    try db.run("UPDATE champions SET created_at = ? WHERE id = 'vitality' AND created_at > ?", [r.v("t"), r.v("t")])
                }
            }
            if replay { forceLedger = true }
        }

        let todayISO = today.iso
        let ledgerDay = try db.row("SELECT value FROM meta WHERE key = 'ledger_day'")?.v("value").string
        if newCount > 0 || forceLedger || ledgerDay == nil || ledgerDay != todayISO {
            try recomputeLedger()
        }
        if newCount > 0 && exportsSummary && canWrite {
            // Python's real app writes the iPhone summary after each rebuild with new events.
            _ = try? exportSummary()
        }
        rebuildSignature = signature
        rebuildDay = dayNow
        return newCount
    }

    /// Each event file's name, size and time: changes whenever an event is written or copied in.
    func eventFilesSignature() -> String {
        let fm = FileManager.default
        let dir = folders.events
        let names = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".jsonl") }.sorted()
        return names.map { n -> String in
            let a = try? fm.attributesOfItem(atPath: dir.appendingPathComponent(n).path)
            let size = (a?[.size] as? NSNumber)?.intValue ?? -1
            let t = (a?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(n):\(size):\(Int(t * 1_000_000))"
        }.joined(separator: "|")
    }
}
