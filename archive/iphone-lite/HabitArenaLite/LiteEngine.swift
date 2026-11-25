// The engine on the phone: the same ArenaCore as the Mac, on a local copy of the event files.
// It writes only this phone's own file (events/iphone.jsonl, SPEC 4n); the Mac's file is a copy
// that comes in from iCloud. One actor, so syncing, reading and writing never overlap.

import ArenaCore
import Foundation

actor LiteEngine {
    private let arena: Arena
    let home: URL

    init(home: URL, resources: ArenaResources, clock: EngineClock) throws {
        self.home = home
        arena = try Arena(folders: Folders.sandbox(home: home), resources: resources, clock: clock, device: "iphone")
    }

    var words: Words { arena.words }
    var rules: JSON { arena.rules.json }

    /// The state the Mac's Today page reads (rebuilds first if new events came in).
    func state() throws -> JSON { try arena.currentAppState() }

    /// One command, exactly as the Mac sends it (the same events, the same checks).
    func perform(_ path: String, _ body: JSON) -> (status: Int, body: JSON) { arena.performResponse(path, body) }

    /// Brings the other devices' files in and joins this phone's file both ways (LiteSync).
    func sync(_ cloud: CloudFolder) -> LiteSync.Result { LiteSync.run(cloud, local: arena.folders.events) }

    /// Seeds the local folder with the demo case (the simulator and screenshots; never your data).
    func seedDemo(from folder: URL) {
        let fm = FileManager.default
        let dest = arena.folders.events
        let have = ((try? fm.contentsOfDirectory(atPath: dest.path)) ?? []).filter { $0.hasSuffix(".jsonl") }
        guard have.isEmpty else { return }
        for n in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] where n.hasSuffix(".jsonl") {
            try? fm.copyItem(at: folder.appendingPathComponent(n), to: dest.appendingPathComponent(n))
        }
    }
}
