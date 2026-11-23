// Lines a Shortcut or a hand edit could get wrong (November 23, 2026): a rebuild never stops at
// one. The good events around it still count, and a second rebuild is just as calm.
import XCTest
@testable import ArenaCore

final class MalformedLinesTests: XCTestCase {
    static let cases: [(String, String)] = [
        ("time is a number", #"{"event_id": "a", "device": "iphone", "event_type": "care_action_logged", "timestamp": 12345, "data": {"id": "c1", "action_type": "workout_or_run"}}"#),
        ("time is null", #"{"event_id": "b", "device": "iphone", "event_type": "care_action_logged", "timestamp": null, "data": {"id": "c2", "action_type": "workout_or_run"}}"#),
        ("time is words", #"{"event_id": "c", "device": "iphone", "event_type": "care_action_logged", "timestamp": "not a time", "data": {"id": "c3", "action_type": "workout_or_run"}}"#),
        ("data is text", #"{"event_id": "d", "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": "oops"}"#),
        ("data has odd types", #"{"event_id": "e", "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": 5, "action_type": ["x"]}}"#),
        ("id is a list", #"{"event_id": ["weird"], "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {}}"#),
        ("id is a number", #"{"event_id": 42, "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "c9", "action_type": "workout_or_run"}}"#),
        ("device and type are numbers", #"{"event_id": "g", "device": 7, "event_type": 9, "timestamp": "2026-11-20T10:00:00Z", "data": {}}"#),
        ("unknown type", #"{"event_id": "h", "device": "iphone", "event_type": "no_such_event", "timestamp": "2026-11-20T10:00:00Z", "data": {}}"#),
        ("undo of a list", #"{"event_id": "i", "device": "iphone", "event_type": "action_undone", "timestamp": "2026-11-20T10:00:00Z", "data": {"action_id": ["x"]}}"#),
        ("match with odd fields", #"{"event_id": "j", "device": "iphone", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m1", "duration_minutes": "abc", "start_time": 5}}"#),
        ("deadline with no due date", #"{"event_id": "k", "device": "iphone", "event_type": "deadline_created", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "d1", "champion_id": "vitality", "title": "Essay", "due_date": "", "estimate_matches": 6}}"#),
        ("capacity with a decimal", #"{"event_id": "l", "device": "mac", "event_type": "settings_updated", "timestamp": "2026-11-20T10:00:00Z", "data": {"capacity": 3.7}}"#),
        ("a match of 9e18 minutes, no start", #"{"event_id": "m", "device": "mac", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m9", "champion_id": "vitality", "start_time": {}, "end_time": "2026-11-20T10:00:00Z", "duration_minutes": 9000000000000000000, "planned_minutes": 25, "outcome": "progress"}}"#),
        ("a match of 9e18 minutes", #"{"event_id": "n", "device": "mac", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m8", "champion_id": "vitality", "start_time": "2026-11-20T09:00:00Z", "end_time": "2026-11-20T10:00:00Z", "duration_minutes": 9000000000000000000, "planned_minutes": 9000000000000000000, "outcome": "shipped"}}"#),
        ("a match of minus 9e18 minutes", #"{"event_id": "o", "device": "mac", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m7", "champion_id": "vitality", "end_time": "2026-11-20T10:00:00Z", "duration_minutes": -9000000000000000000, "outcome": "stuck"}}"#),
        ("a huge wish price", #"{"event_id": "p", "device": "mac", "event_type": "wish_added", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "w1", "name": "Tea", "price": 9000000000000000000}}"#),
    ]

    func testARebuildNeverStopsAtAMalformedLine() throws {
        let good = #"{"event_id": "ok", "device": "mac", "event_type": "care_action_logged", "timestamp": "2026-11-20T09:00:00Z", "data": {"id": "c0", "action_type": "workout_or_run"}}"#
        var stopped: [String] = []
        for (name, line) in Self.cases {
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("bad-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: home) }
            let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                                  clock: EngineClock(timeZone: TimeZone(identifier: "America/Los_Angeles")!,
                                                     fixedNow: Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!), dayStartHour: 4))
            let dir = try arena.folders.ensure(arena.folders.events)
            try (good + "\n" + line + "\n").write(to: dir.appendingPathComponent("iphone.jsonl"), atomically: true, encoding: .utf8)
            do {
                _ = try arena.currentAppState()
                _ = try arena.rebuildDatabase(forceLedger: true)
                let kept = try arena.db.row("SELECT id FROM care_actions WHERE id = 'c0'")
                if kept == nil { stopped.append("\(name): the good event was lost") }
            } catch {
                stopped.append("\(name): \(error)")
            }
        }
        print("SIM malformed lines: \(Self.cases.count) kinds, stopped at \(stopped.count)")
        XCTAssertTrue(stopped.isEmpty, "\(stopped)")
    }

    /// Real lines from the contract cases, each with one to three fields swapped for an odd value
    /// (a list, an object, true, a huge number, a bad date...). After each, a rebuild and a full
    /// state read: nothing may stop, and nothing may crash the process.
    func testFuzzedLinesNeverStopTheEngine() throws {
        let cases = SwitchTests.repo.appendingPathComponent("contract/cases")
        var seeds: [JSON] = []
        if let walker = FileManager.default.enumerator(at: cases, includingPropertiesForKeys: nil) {
            for case let u as URL in walker where u.pathExtension == "jsonl" {
                if let d = try? Data(contentsOf: u) { seeds += EventLogReader.lines(d).compactMap { try? JSON.parse($0) }.filter { $0.object != nil } }
            }
        }
        XCTAssertGreaterThan(seeds.count, 100)
        let odd: [JSON] = [.null, .bool(true), .int(0), .int(-5), .double(3.7), .string(""), .string("x"), .string("2026-13-45"),
                           .array([]), .array([.string("a")]), .object(JSONObject()), .int(1_000_000_000_000), .string(String(repeating: "9", count: 40)),
                           .int(9_000_000_000_000_000_000), .string("9000000000000000000"), .int(-9_000_000_000_000_000_000), .double(8.9e18)]
        var r = SimulationTests.RNG(31)
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!)
        let history = seeds.prefix(200).map { $0.dumps() }.joined(separator: "\n")
        var stops: [String] = []
        let runs = 150
        for n in 0..<runs {
            var ev = seeds[r.int(0, seeds.count - 1)]
            ev["event_id"] = .string("fz\(n)")
            var data = ev["data"].object ?? JSONObject()
            let keys = data.keys.isEmpty ? ["id"] : Array(data.keys)
            for _ in 0..<r.int(1, 3) {
                let k = r.int(0, keys.count + 1)
                let v = odd[r.int(0, odd.count - 1)]
                if k == keys.count { ev["timestamp"] = v } else if k == keys.count + 1 { ev["device"] = v } else { data[keys[k]] = v }
            }
            ev["data"] = .object(data)
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("fz-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: home) }
            let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                                  clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
            let dir = try arena.folders.ensure(arena.folders.events)
            try (history + "\n" + ev.dumps() + "\n").write(to: dir.appendingPathComponent("mac.jsonl"), atomically: true, encoding: .utf8)
            do { _ = try arena.currentAppState() } catch { stops.append("\(ev["event_type"].stringValue): \(error)") }
        }
        print("SIM fuzzed lines: \(runs) odd lines, \(stops.count) stops")
        XCTAssertTrue(stops.isEmpty, "\(stops.prefix(5))")
    }
}
