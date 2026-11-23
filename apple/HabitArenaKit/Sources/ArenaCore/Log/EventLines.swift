// Joining two copies of one device's event file (the iPhone's file on the phone and in iCloud,
// SPEC 4n). Lines are matched by event id, so joining twice changes nothing, a line written by a
// Shortcut or an older install is never lost, and no event is counted twice.

import Foundation

public enum EventLines {
    /// Each line of an event file with its event id. Lines that do not parse are skipped, and a
    /// repeated id is kept once (the first). Bytes that are not UTF-8 (a line cut inside a letter
    /// when an app stopped while writing) spoil only their own line, which is skipped whole: if the
    /// whole file failed, every line would look missing and be sent again at each sync (November
    /// 23, 2026), and a line with a mangled id must never pass for a new event.
    public static func parse(_ data: Data?) -> [(id: String, line: String)] {
        guard let data else { return [] }
        var out: [(String, String)] = []
        var seen = Set<String>()
        for line in EventLogReader.lines(data) where !line.unicodeScalars.contains("\u{FFFD}") {
            guard let j = try? JSON.parse(data: Data(line.utf8)) else { continue }
            // The same ids the engine reads (text or a number), so the two copies never differ.
            let id: String
            switch j["event_id"] {
            case let .string(s): id = s
            case .int, .double: id = pyStr(j["event_id"])
            default: continue
            }
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            out.append((id, line))
        }
        return out
    }

    /// What each side lacks, in file order: `toSecond` are lines of `first` missing from `second`,
    /// `toFirst` the other way.
    public static func missing(_ first: [(id: String, line: String)], _ second: [(id: String, line: String)])
        -> (toSecond: [String], toFirst: [String]) {
        let a = Set(first.map(\.id)), b = Set(second.map(\.id))
        return (first.filter { !b.contains($0.id) }.map(\.line), second.filter { !a.contains($0.id) }.map(\.line))
    }

    /// Appends whole lines to a file (made if missing), on a fresh line if the file does not end
    /// with one, so a new event is never joined to a cut-off line.
    public static func append(_ lines: [String], to url: URL) throws {
        guard !lines.isEmpty else { return }
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) { try Data().write(to: url) }
        let h = try FileHandle(forUpdating: url)
        defer { try? h.close() }
        let end = try h.seekToEnd()
        var text = lines.joined(separator: "\n") + "\n"
        if end > 0 {
            try h.seek(toOffset: end - 1)
            if let last = try h.read(upToCount: 1), last != Data([0x0A]) { text = "\n" + text }
            _ = try h.seekToEnd()
        }
        try h.write(contentsOf: Data(text.utf8))
        try h.synchronize()
    }
}
