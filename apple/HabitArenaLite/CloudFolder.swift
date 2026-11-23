// The HabitArena folder in iCloud Drive (SPEC 4n). A free Apple ID gives an app no iCloud
// container of its own, so you pick the folder once and the app keeps a bookmark to it.
// Every read and write goes through a file coordinator, so iCloud never sees half a file.

import ArenaCore
import Foundation

struct CloudFolder: Sendable {
    let root: URL
    var events: URL { root.appendingPathComponent("events", isDirectory: true) }

    private static let key = "lite.folder.bookmark"

    /// The folder picked before, if any.
    static func saved() -> CloudFolder? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale {
            let ok = url.startAccessingSecurityScopedResource()
            if let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                UserDefaults.standard.set(fresh, forKey: key)
            }
            if ok { url.stopAccessingSecurityScopedResource() }
        }
        return CloudFolder(root: url)
    }

    enum PickError: Error { case notHabitArena, noAccess }

    /// Keeps the folder you picked, if it is a HabitArena folder (it has events/ or summary.json).
    static func keep(_ url: URL) throws -> CloudFolder {
        guard url.startAccessingSecurityScopedResource() else { throw PickError.noAccess }
        defer { url.stopAccessingSecurityScopedResource() }
        let fm = FileManager.default
        let looks = fm.fileExists(atPath: url.appendingPathComponent("events").path)
            || fm.fileExists(atPath: url.appendingPathComponent("summary.json").path)
            || fm.fileExists(atPath: url.appendingPathComponent(".summary.json.icloud").path)
        guard looks else { throw PickError.notHabitArena }
        let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: key)
        return CloudFolder(root: url)
    }

    static func forget() { UserDefaults.standard.removeObject(forKey: key) }

    /// Runs `body` with access to the folder.
    func withAccess<T>(_ body: () throws -> T) rethrows -> T {
        let ok = root.startAccessingSecurityScopedResource()
        defer { if ok { root.stopAccessingSecurityScopedResource() } }
        return try body()
    }

    /// The whole file (downloaded first if iCloud keeps it only in the cloud).
    func read(_ url: URL) throws -> Data {
        var err: NSError?
        var out: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &err) { u in
            out = Result { try Data(contentsOf: u) }
        }
        if let err { throw err }
        return try out.get()
    }

    /// Adds whole lines at the end, on a fresh line (never joined to a cut-off line).
    func append(lines: [String], to url: URL) throws {
        guard !lines.isEmpty else { return }
        var err: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forMerging, error: &err) { u in
            do { try EventLines.append(lines, to: u) } catch { failure = error }
        }
        if let err { throw err }
        if let failure { throw failure }
    }

    /// The event files there; any that iCloud has not brought to the phone yet are asked for.
    func eventFiles() -> [URL] {
        let fm = FileManager.default
        try? fm.createDirectory(at: events, withIntermediateDirectories: true)
        var out: [URL] = []
        for n in (try? fm.contentsOfDirectory(atPath: events.path)) ?? [] {
            var name = n
            if n.hasPrefix("."), n.hasSuffix(".icloud") { name = String(n.dropFirst().dropLast(".icloud".count)) }
            guard name.hasSuffix(".jsonl") else { continue }
            let u = events.appendingPathComponent(name)
            try? fm.startDownloadingUbiquitousItem(at: u)
            out.append(u)
        }
        return out
    }
}

/// Sync with the iCloud folder: the other devices' files are copied in whole (they only grow);
/// this phone's file is joined both ways by event id, so a line written by a Shortcut, an older
/// install or this app is never lost and never counted twice.
enum LiteSync {
    struct Result: Sendable {
        var changed = false
        var pushed = 0
        var problem: String?
    }

    static func run(_ cloud: CloudFolder, local: URL) -> Result {
        cloud.withAccess {
            var r = Result()
            let fm = FileManager.default
            try? fm.createDirectory(at: local, withIntermediateDirectories: true)
            for f in cloud.eventFiles() where f.lastPathComponent != "iphone.jsonl" {
                do {
                    let data = try cloud.read(f)
                    let dest = local.appendingPathComponent(f.lastPathComponent)
                    if (try? Data(contentsOf: dest)) != data {
                        try data.write(to: dest, options: .atomic)
                        r.changed = true
                    }
                } catch {
                    r.problem = "\(f.lastPathComponent): \(error.localizedDescription)"
                }
            }
            let cloudFile = cloud.events.appendingPathComponent("iphone.jsonl")
            let localFile = local.appendingPathComponent("iphone.jsonl")
            let cloudLines = EventLines.parse(fm.fileExists(atPath: cloudFile.path) ? (try? cloud.read(cloudFile)) : nil)
            let localLines = EventLines.parse(try? Data(contentsOf: localFile))
            let (toCloud, toLocal) = EventLines.missing(localLines, cloudLines)
            if !toLocal.isEmpty {
                do { try EventLines.append(toLocal, to: localFile); r.changed = true } catch { r.problem = error.localizedDescription }
            }
            if !toCloud.isEmpty {
                do { try cloud.append(lines: toCloud, to: cloudFile); r.pushed = toCloud.count } catch { r.problem = error.localizedDescription }
            }
            return r
        }
    }
}
