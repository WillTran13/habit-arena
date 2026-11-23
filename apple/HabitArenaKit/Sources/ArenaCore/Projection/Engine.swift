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
    /// The undoable action being written (Python's thread-local user_action).
    var currentAction: ActionContext?
    /// Things only the app can do (macOS Focus, Time Machine). Tests leave them empty.
    public var hooks = ArenaHooks()
    /// The other devices' files at the last look (pull_if_changed).
    var lastRemoteSignature: [String]?
    /// The event files and the day at the last rebuild: the same files on the same day need no
    /// new read of the log (rebuildDatabase).
    var rebuildSignature: String?
    var rebuildDay: String?
    /// Write summary.json after each rebuild that applied new events, as Python's real app
    /// does (rebuild_database with no test folders). The app and the command scripts set it.
    public var exportsSummary = false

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

/// Things only the app can do, outside the log: turn macOS Focus on or off, ask Time Machine
/// for its last backup. Tests and the parity tool leave them empty.
public struct ArenaHooks {
    public var focus: ((Bool) -> Void)?
    public var detectBackup: (() -> JSON)?
    public init() {}
}

/// Where new ids come from. Random in the app. Tests and the command parity tool count
/// instead, and Python's uuid.uuid4 is patched to count the same way, so both engines make
/// the same ids in the same order and their event logs can be compared byte for byte.
public final class IDSource: @unchecked Sendable {
    public static let shared = IDSource()
    private let lock = NSLock()
    private var counter: Int?

    /// Count from n: the next id uses n + 1 (Python: uuid.UUID(int=(n + 1) << 96)).
    public func startCounting(at n: Int = 0) { lock.lock(); counter = n; lock.unlock() }
    public func useRandom() { lock.lock(); counter = nil; lock.unlock() }

    /// One uuid4 as 32 lowercase hex digits.
    func nextHex() -> String {
        lock.lock()
        defer { lock.unlock() }
        if let n = counter {
            counter = n + 1
            return String(format: "%08x", n + 1) + String(repeating: "0", count: 24)
        }
        return UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
    }
}

/// new_id("m") = "m_" + the first 10 hex digits of one uuid4, like Python.
public func newID(_ prefix: String) -> String { "\(prefix)_\(IDSource.shared.nextHex().prefix(10))" }

/// str(uuid.uuid4()) in Python: lowercase with hyphens.
public func newUUID() -> String {
    let h = Array(IDSource.shared.nextHex())
    return [h[0..<8], h[8..<12], h[12..<16], h[16..<20], h[20..<32]].map { String($0) }.joined(separator: "-")
}
