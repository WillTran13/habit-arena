// One device's sync with a shared folder of event files: the iPhone with the HabitArena folder in
// iCloud Drive (SPEC 4n). Each file has one writer (its device) and only grows, so every other
// device's file is copied in whole when it changed. This device's own file is joined both ways
// by event id (EventLines): a line written by a Shortcut, an older install or this app is never
// lost and never counted twice. Reading and adding lines go through `read` and `append`, which the
// phone runs under a file coordinator; the tests use plain files (SyncSimulationTests).

import Foundation

public struct DeviceSync {
    public struct Result: Sendable, Equatable {
        public var changed = false     // a local file changed: read the state again
        public var pushed = 0          // lines added to the shared copy of this device's file
        public var problem: String?
        public init() {}
    }

    public var device: String
    public var read: (URL) throws -> Data
    public var append: ([String], URL) throws -> Void
    /// Whether a shared file is on this device now. One that is not (iCloud keeps it only in the
    /// cloud) is asked for elsewhere and left for the next sync: reading it would wait for the
    /// download, and every log would wait behind it.
    public var ready: (URL) -> Bool

    public init(device: String,
                read: @escaping (URL) throws -> Data = { try Data(contentsOf: $0) },
                append: @escaping ([String], URL) throws -> Void = { try EventLines.append($0, to: $1) },
                ready: @escaping (URL) -> Bool = { _ in true }) {
        self.device = device
        self.read = read
        self.append = append
        self.ready = ready
    }

    /// Size and modification time, to skip a file that did not change since the last copy.
    static func stamp(_ u: URL) -> (size: Int, time: Date)? {
        guard let a = try? FileManager.default.attributesOfItem(atPath: u.path),
              let size = (a[.size] as? NSNumber)?.intValue, let time = a[.modificationDate] as? Date else { return nil }
        return (size, time)
    }

    /// `files`: the event files in the shared folder, also those iCloud has not brought to this
    /// device yet (by their real names). `local`: this device's event folder.
    public func run(shared: URL, files: [URL], local: URL) -> Result {
        var r = Result()
        let fm = FileManager.default
        try? fm.createDirectory(at: local, withIntermediateDirectories: true)
        let own = "\(device).jsonl"
        for f in files where f.lastPathComponent != own && f.lastPathComponent.hasSuffix(".jsonl") && ready(f) {
            let dest = local.appendingPathComponent(f.lastPathComponent)
            // The same size and time as at the last copy: nothing to read (most syncs).
            if let a = Self.stamp(f), let b = Self.stamp(dest), a.size == b.size, abs(a.time.timeIntervalSince(b.time)) < 0.001 { continue }
            do {
                let data = try read(f)
                if (try? Data(contentsOf: dest)) != data {
                    try data.write(to: dest, options: .atomic)
                    r.changed = true
                }
                if let t = Self.stamp(f)?.time { try? fm.setAttributes([.modificationDate: t], ofItemAtPath: dest.path) }
            } catch {
                r.problem = "\(f.lastPathComponent): \(error.localizedDescription)"
            }
        }
        // This device's own file. When the shared copy exists but cannot be read now (iCloud has
        // not downloaded it yet), nothing is joined: pushing every line into an empty copy would
        // make a second version of the file.
        let sharedOwn = shared.appendingPathComponent(own), localOwn = local.appendingPathComponent(own)
        var sharedData: Data?
        if files.contains(where: { $0.lastPathComponent == own }) {
            guard ready(sharedOwn) else { return r }
            do { sharedData = try read(sharedOwn) } catch {
                r.problem = "\(own): \(error.localizedDescription)"
                return r
            }
        }
        let localData = try? Data(contentsOf: localOwn)
        if let s = sharedData, let l = localData, s == l { return r }
        let (toShared, toLocal) = EventLines.missing(EventLines.parse(localData), EventLines.parse(sharedData))
        if !toLocal.isEmpty {
            do { try EventLines.append(toLocal, to: localOwn); r.changed = true } catch { r.problem = "\(own): \(error.localizedDescription)" }
        }
        if !toShared.isEmpty {
            do { try append(toShared, sharedOwn); r.pushed = toShared.count } catch { r.problem = "\(own): \(error.localizedDescription)" }
        }
        return r
    }
}
