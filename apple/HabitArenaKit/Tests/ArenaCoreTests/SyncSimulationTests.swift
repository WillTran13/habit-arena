// The Mac and the iPhone, simulated together (November 23, 2026). Each device writes only its own
// event file; the Mac syncs with its copy of the iCloud folder (Sync.swift), the phone with its
// own copy (DeviceSync), and "iCloud" moves whole files between the two copies, late and in any
// order. After random days of logging on both, and one last round of syncs:
//   - both devices hold every event, once;
//   - both read the same numbers (LP, ranks, streaks, quests, Vitality);
//   - those numbers are the same as a fresh replay of the same files (the order events arrived
//     in never matters).

import XCTest
@testable import ArenaCore

final class SyncSimulationTests: XCTestCase {
    let zone = TimeZone(identifier: "America/Los_Angeles")!
    let fm = FileManager.default

    struct RNG {
        var s: UInt64
        init(_ seed: UInt64) { s = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
        mutating func next() -> Double {
            s ^= s >> 12; s ^= s << 25; s ^= s >> 27
            return Double((s &* 0x2545_F491_4F6C_DD1D) >> 11) / Double(1 << 53)
        }
        mutating func int(_ a: Int, _ b: Int) -> Int { a + Int(next() * Double(b - a + 1)) % (b - a + 1) }
        mutating func pick<T>(_ xs: [T]) -> T { xs[int(0, xs.count - 1)] }
    }

    /// Every event id in a folder's files, and how many lines carry each.
    func ids(_ dir: URL) -> [String: Int] {
        var out: [String: Int] = [:]
        for ev in EventLogReader.read(dir) { out[pyStr(ev["event_id"]), default: 0] += 1 }
        return out
    }

    /// The numbers both devices must agree on.
    func numbers(_ a: Arena) throws -> JSON {
        let s = try a.currentAppState()
        let champs: [JSON] = s["champions"].arrayValue.map { c in
            ["id": c["id"], "lp": c["season_lp"], "hours": c["total_hours"], "rank": c["rank"]["display_name"], "wins": c["wins_this_week"],
             "weekly": c["weekly_streak"]["current"]]
        }.sorted { $0["id"].stringValue < $1["id"].stringValue }
        let open = try a.db.rows("SELECT id FROM tasks WHERE is_done = 0 AND is_archived = 0 ORDER BY id").map { $0.v("id") }
        let done = try a.db.rows("SELECT id FROM tasks WHERE is_done = 1 ORDER BY id").map { $0.v("id") }
        let matches = try a.db.rows("SELECT id, duration_minutes FROM matches ORDER BY id").map { JSON.object($0) }
        return ["account": s["account_points"], "daily": s["daily_streak"]["current"], "champions": .array(champs),
                "open": .array(open), "done": .array(done), "matches": .array(matches), "balance": s["balance"]["today_cp"],
                "mood": s["mood_today"]]
    }

    /// The phone finishes a match the Mac started, and the Mac finishes it too before the
    /// phone's event comes in. The phone's older event arriving late means a replay in time order,
    /// so the Mac's numbers are those of a fresh rebuild (they used to keep whichever came last).
    func testALateOlderEventIsReplayedInOrder() throws {
        let base = fm.temporaryDirectory.appendingPathComponent("ha-late-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: base) }
        let t0 = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T17:00:00Z")!)
        func clock(_ m: Int) -> EngineClock { EngineClock(timeZone: zone, fixedNow: t0.adding(seconds: m * 60), dayStartHour: 4) }
        let mac = try Arena(folders: .sandbox(home: base.appendingPathComponent("mac")), resources: .repo(SwitchTests.repo), clock: clock(0))
        let phone = try Arena(folders: .sandbox(home: base.appendingPathComponent("phone")), resources: .repo(SwitchTests.repo),
                              clock: clock(0), device: "iphone")
        let c = try mac.perform("/api/champions", ["name": "Deep Learning", "default_duration": 25])
        _ = try mac.perform("/api/matches/start", ["champion_id": c["champion"]["id"], "planned_minutes": 25])
        let macFile = mac.folders.events.appendingPathComponent("mac.jsonl")
        try fm.copyItem(at: macFile, to: try phone.folders.ensure(phone.folders.events).appendingPathComponent("mac.jsonl"))
        phone.clock = clock(20)
        _ = try phone.perform("/api/matches/finish", ["outcome": "shipped"])
        mac.clock = clock(25)
        _ = try mac.perform("/api/matches/finish", ["outcome": "progress"])
        try fm.copyItem(at: phone.folders.events.appendingPathComponent("iphone.jsonl"), to: mac.folders.events.appendingPathComponent("iphone.jsonl"))
        let fresh = try Arena(folders: .sandbox(home: base.appendingPathComponent("fresh")), resources: .repo(SwitchTests.repo), clock: clock(25))
        for n in ["mac.jsonl", "iphone.jsonl"] {
            try fm.copyItem(at: mac.folders.events.appendingPathComponent(n), to: try fresh.folders.ensure(fresh.folders.events).appendingPathComponent(n))
        }
        XCTAssertEqual(try numbers(mac), try numbers(fresh))
        let row = try XCTUnwrap(try mac.db.row("SELECT outcome FROM matches"))
        XCTAssertEqual(row.v("outcome").string, "progress", "the finish logged last counts, as in a fresh rebuild")
    }

    func testTwoDevicesConverge() throws {
        var r = RNG(2026_11_23)
        var runs = 0, steps = 0, crossCompletes = 0
        for run in 0..<16 {
            let base = fm.temporaryDirectory.appendingPathComponent("ha-sync-\(UUID().uuidString)", isDirectory: true)
            defer { try? fm.removeItem(at: base) }
            var now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T16:00:00Z")!)   // Monday 8:00
            func clock() -> EngineClock { EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4) }
            let mac = try Arena(folders: .sandbox(home: base.appendingPathComponent("mac")), resources: .repo(SwitchTests.repo), clock: clock())
            let phone = try Arena(folders: .sandbox(home: base.appendingPathComponent("phone")), resources: .repo(SwitchTests.repo),
                                  clock: clock(), device: "iphone")
            // The two copies of the iCloud folder: the Mac's (where its sync looks) and the phone's.
            let macCloud = try mac.folders.ensure(mac.cloudRoot().appendingPathComponent("events", isDirectory: true))
            let phoneCloud = base.appendingPathComponent("phone-icloud/events", isDirectory: true)
            try fm.createDirectory(at: phoneCloud, withIntermediateDirectories: true)
            let sync = DeviceSync(device: "iphone")
            func phoneSync() -> DeviceSync.Result {
                let files = ((try? fm.contentsOfDirectory(at: phoneCloud, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "jsonl" }
                return sync.run(shared: phoneCloud, files: files, local: phone.folders.events)
            }
            /// iCloud: one file moves from its writer's copy to the other copy, keeping its time.
            func icloud(_ name: String) {
                let (src, dst) = name == "mac.jsonl" ? (macCloud, phoneCloud) : (phoneCloud, macCloud)
                let s = src.appendingPathComponent(name), d = dst.appendingPathComponent(name)
                guard let data = try? Data(contentsOf: s), (try? Data(contentsOf: d)) != data else { return }
                try? data.write(to: d, options: .atomic)
                if let t = (try? fm.attributesOfItem(atPath: s.path))?[.modificationDate] as? Date {
                    try? fm.setAttributes([.modificationDate: t], ofItemAtPath: d.path)
                }
            }
            // The Mac makes the Champions; the phone sees them after a sync.
            for name in ["Deep Learning", "Running", "Reading"] {
                _ = try mac.perform("/api/champions", ["name": .string(name), "default_duration": 30])
            }
            func act(_ a: Arena) {
                let champs = (try? a.db.rows("SELECT id FROM champions WHERE is_vitality = 0").map { $0.v("id") }) ?? []
                let open = (try? a.db.rows("SELECT id FROM tasks WHERE is_done = 0 AND is_archived = 0").map { $0.v("id") }) ?? []
                switch r.int(0, 6) {
                case 0: _ = a.performResponse("/api/care/log", ["action_type": .string(r.pick(["workout_or_run", "meal_outside_people", "sleep_in_window"]))])
                case 1: _ = a.performResponse("/api/quick-capture", ["text": .string("Quest \(r.int(1, 999))")])
                case 2:
                    if !open.isEmpty {
                        let t = r.pick(open)
                        let res = a.performResponse("/api/tasks/complete", ["id": t])
                        if res.status == 200, a === phone, (try? mac.db.row("SELECT id FROM tasks WHERE id = ?", [t])) != nil { crossCompletes += 1 }
                    }
                case 3: _ = a.performResponse("/api/mood", ["value": .int(r.int(1, 5))])
                case 4:
                    guard !champs.isEmpty else { return }
                    _ = a.performResponse("/api/matches/start", ["champion_id": r.pick(champs), "planned_minutes": 30])
                case 5: _ = a.performResponse("/api/matches/finish", ["outcome": .string(r.pick(["shipped", "progress", "stuck"]))])
                default:
                    // Undo the last action, sometimes.
                    if let last = try? a.db.row("SELECT id FROM actions WHERE undone = 0 ORDER BY created_at DESC LIMIT 1") {
                        _ = a.performResponse("/api/actions/undo", ["action_id": last.v("id")])
                    }
                }
            }
            for _ in 0..<r.int(40, 90) {
                steps += 1
                now = now.adding(seconds: 60 * r.int(1, 40))
                mac.clock = clock(); phone.clock = clock()
                switch r.int(0, 7) {
                case 0, 1: act(mac)
                case 2, 3: act(phone)
                case 4: _ = mac.pushOwnLog()
                case 5: _ = try? mac.syncDeviceEvents()
                case 6: _ = phoneSync()
                default: icloud(r.pick(["mac.jsonl", "iphone.jsonl"]))
                }
                usleep(2500)   // file times a few milliseconds apart, as between real taps
            }
            // The last round: every device syncs, iCloud catches up, twice.
            for _ in 0..<2 {
                _ = mac.pushOwnLog(); icloud("mac.jsonl")
                _ = phoneSync(); usleep(2500); icloud("iphone.jsonl")
                _ = try mac.syncDeviceEvents(); usleep(2500)
            }
            runs += 1
            let macIDs = ids(mac.folders.events), phoneIDs = ids(phone.folders.events)
            XCTAssertEqual(Set(macIDs.keys), Set(phoneIDs.keys), "run \(run): both devices hold every event")
            XCTAssertTrue(macIDs.values.allSatisfy { $0 == 1 } && phoneIDs.values.allSatisfy { $0 == 1 }, "run \(run): each event once")
            let m = try numbers(mac), p = try numbers(phone)
            XCTAssertEqual(m, p, "run \(run): the Mac and the phone read the same numbers")
            // A fresh replay of the Mac's files gives the same numbers as the Mac built up step by step.
            let fresh = try Arena(folders: .sandbox(home: base.appendingPathComponent("fresh")), resources: .repo(SwitchTests.repo), clock: clock())
            for n in ["mac.jsonl", "iphone.jsonl"] {
                let src = mac.folders.events.appendingPathComponent(n)
                if fm.fileExists(atPath: src.path) { try fm.copyItem(at: src, to: try fresh.folders.ensure(fresh.folders.events).appendingPathComponent(n)) }
            }
            XCTAssertEqual(try numbers(fresh), m, "run \(run): the order events arrived in does not matter")
        }
        print("SIM sync: \(runs) runs, \(steps) random steps, \(crossCompletes) quests done on the phone that the Mac made")
    }

    /// A pull that fails once (a file iCloud is still writing) is tried again at the next refresh,
    /// not only when the phone writes again (November 23, 2026; Python: test_a_failed_pull_is_tried_again).
    func testAFailedPullIsTriedAgain() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("pull-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let mac = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                            clock: EngineClock(timeZone: TimeZone(identifier: "America/Los_Angeles")!,
                                               fixedNow: Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!), dayStartHour: 4))
        let cloud = try mac.folders.ensure(mac.cloudRoot().appendingPathComponent("events", isDirectory: true))
        let phone = cloud.appendingPathComponent("iphone.jsonl")
        let line = #"{"event_id": "p1", "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T17:00:00Z", "data": {"id": "c_phone_1", "action_type": "workout_or_run"}}"#
        try (line + "\n").write(to: phone, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: phone.path)
        XCTAssertNil(mac.pullIfChanged(), "the first pull fails: the file cannot be read yet")
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: phone.path)
        XCTAssertNotNil(mac.pullIfChanged(), "the same file is pulled again")
        XCTAssertNotNil(try mac.db.row("SELECT id FROM care_actions WHERE id = 'c_phone_1'"))
    }
}
