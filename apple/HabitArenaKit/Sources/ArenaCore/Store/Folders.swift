// Ported from core/paths.py. Where Habit Arena keeps its files, first match wins:
//   1. a home folder given by the caller (tests, the parity tool, dev data): everything inside it
//   2. ~/Library/Application Support/HabitArena/storage.json (written by tools/storage.py, D1/D2)
//   3. the defaults: Application Support for events and data, iCloud Drive for the cloud folder
// The Swift app keeps its own database file (arena-swift.sqlite) next to Python's; neither
// app ever opens the other's database (docs/SWIFT_TRANSITION.md, section 9).

import Foundation

public struct Folders: Sendable, Equatable {
    public var events: URL
    public var data: URL
    public var backups: URL
    public var cloud: URL
    public var storageFile: URL?
    public var configured: Bool
    public var sandboxed: Bool
    /// storage.json names the iCloud folder (Python's storage_config().get("cloud")).
    public var cloudFromStorage = false

    public var database: URL { data.appendingPathComponent("arena-swift.sqlite") }
    public var writerLock: URL { events.appendingPathComponent(".writer") }

    /// The home folder: the user's on the Mac; the app's own container on the iPhone (which
    /// never uses these two paths: the phone app passes its folders in).
    private static var home: URL {
        #if os(macOS)
        FileManager.default.homeDirectoryForCurrentUser
        #else
        URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        #endif
    }
    public static var appSupport: URL {
        home.appendingPathComponent("Library/Application Support/HabitArena", isDirectory: true)
    }
    public static var iCloudDrive: URL {
        home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }

    /// Everything in one folder (Python's HABIT_ARENA_HOME).
    public static func sandbox(home: URL) -> Folders {
        Folders(events: home.appendingPathComponent("events", isDirectory: true),
                data: home.appendingPathComponent("data", isDirectory: true),
                backups: home.appendingPathComponent("backups", isDirectory: true),
                cloud: home.appendingPathComponent("icloud/HabitArena", isDirectory: true),
                storageFile: nil, configured: false, sandboxed: true)
    }

    /// The real locations, read from storage.json like paths.py.
    public static func real(projectRoot: URL?) -> Folders {
        let storage = appSupport.appendingPathComponent("storage.json")
        var cfg: [String: String] = [:]
        if let data = try? Data(contentsOf: storage), let j = try? JSON.parse(data: data), let o = j.object {
            for (k, v) in o.pairs {
                if ["events", "data", "backups", "cloud"].contains(k), let s = v.string,
                   !s.trimmingCharacters(in: .whitespaces).isEmpty { cfg[k] = s }
            }
        }
        func url(_ s: String) -> URL { URL(fileURLWithPath: (s as NSString).expandingTildeInPath, isDirectory: true) }
        let root = projectRoot ?? appSupport
        var f = Folders(events: cfg["events"].map(url) ?? root.appendingPathComponent("events", isDirectory: true),
                        data: cfg["data"].map(url) ?? root.appendingPathComponent("data", isDirectory: true),
                        backups: cfg["backups"].map(url) ?? root.appendingPathComponent("backups", isDirectory: true),
                        cloud: cfg["cloud"].map(url) ?? iCloudDrive.appendingPathComponent("HabitArena", isDirectory: true),
                        storageFile: storage, configured: !cfg.isEmpty, sandboxed: false)
        f.cloudFromStorage = cfg["cloud"] != nil
        return f
    }

    public func ensure(_ u: URL) throws -> URL {
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
}
