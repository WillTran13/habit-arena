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
}
