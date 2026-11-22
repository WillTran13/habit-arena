// The engine object: one database, one clock, one rule set. Every Python module becomes
// an extension of `Arena` with the same function names (computeLedger, applyEvent, ...),
// so a reader can open the Python file and the Swift file side by side.
// Only the `ArenaEngine` actor (Commands/ArenaEngine.swift) touches an Arena, so all
// writes and rebuilds happen one at a time (Python's _REBUILD_LOCK).

import Foundation

public struct ArenaResources: Sendable {
    public let rules: URL
    public let words: URL
    public let content: URL

    public init(rules: URL, words: URL, content: URL) {
        self.rules = rules
        self.words = words
        self.content = content
    }

    /// The shared files in a checkout of the repo (tests, the parity tool).
    public static func repo(_ root: URL) -> ArenaResources {
        ArenaResources(rules: root.appendingPathComponent("config/rules.json"),
                       words: root.appendingPathComponent("locales/en.json"),
                       content: root.appendingPathComponent("content", isDirectory: true))
    }
}

public final class Arena {
    public let folders: Folders
    public let rules: Rules
    public let words: Words
    public let resources: ArenaResources
    public var clock: EngineClock
    public let device: String
    public let db: SQLiteDB
    /// Shadow mode (decision 14): read the log, never write it.
    public var readOnly: Bool
    /// A stand-in day for checking season content (Python's HABIT_ARENA_CAMPAIGN_DATE in dev mode).
    public var campaignDateOverride: LocalDay?
    /// The last Time Machine backup macOS reported (the app fills this; tests leave it empty).
    public var detectedBackup: JSON = ["date": .null, "source": .null, "checked": false]

    public var dsh: Int { rules.dayStartHour }

    public init(folders: Folders, resources: ArenaResources, clock: EngineClock? = nil,
                device: String = "mac", readOnly: Bool = false) throws {
        self.folders = folders
        self.resources = resources
        self.rules = try Rules.load(from: resources.rules)
        self.words = (try? Words.load(from: resources.words)) ?? Words(json: [:])
        self.clock = clock ?? EngineClock(timeZone: .current, fixedNow: nil, dayStartHour: rules.dayStartHour)
        self.device = device
        self.readOnly = readOnly
        _ = try folders.ensure(folders.data)
        _ = try folders.ensure(folders.events)
        self.db = try SQLiteDB(path: folders.database.path)
        try initDB()
    }

    // Shorthands used everywhere in the port.
    func nowUTC() -> Instant { clock.nowUTC() }
    func nowLocal() -> WallTime { clock.nowLocal() }
    func parseLocal(_ v: JSON) -> WallTime? { clock.parseLocal(v) }
    func toLogicalDay(_ s: Stamp) -> LocalDay { clock.logicalDay(s) }
    func toLogicalDay(_ i: Instant) -> LocalDay { clock.logicalDay(i) }
    func logicalDayOf(_ w: WallTime) -> LocalDay { w.logicalDay(dayStartHour: dsh) }
    func dayStart(_ d: LocalDay) -> WallTime { WallTime(day: d, hour: dsh, minute: 0) }
    public var today: LocalDay { toLogicalDay(nowUTC()) }
}

/// new_id("m") = "m_" + 10 hex characters, lowercase like Python.
public func newID(_ prefix: String) -> String {
    let hex = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
    return "\(prefix)_\(hex.prefix(10))"
}

/// str(uuid.uuid4()) in Python: lowercase with hyphens.
public func newUUID() -> String { UUID().uuidString.lowercased() }
