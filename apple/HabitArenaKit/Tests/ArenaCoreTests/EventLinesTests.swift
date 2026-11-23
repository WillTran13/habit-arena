import XCTest
@testable import ArenaCore

/// The iPhone's file joined with its iCloud copy (EventLines; used by the phone app's sync).
final class EventLinesTests: XCTestCase {
    private func line(_ id: String, _ type: String = "care_action_logged") -> String {
        #"{"event_id": "\#(id)", "device": "iphone", "event_type": "\#(type)", "timestamp": "2026-11-23T10:00:00+00:00", "data": {}}"#
    }
    private func tmp() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("lines-\(UUID().uuidString).jsonl")
    }

    func testParseSkipsBrokenLinesAndRepeatsAndReadsAnyLineEnd() {
        let text = line("a") + "\r\n" + "{not json\n" + line("b") + "\n" + line("a") + "\n\n" + line("c")
        let got = EventLines.parse(Data(text.utf8))
        XCTAssertEqual(got.map(\.id), ["a", "b", "c"])
    }

    func testJoinBothWaysThenNothingMore() throws {
        let phone = tmp(), cloud = tmp()
        try (line("a") + "\n" + line("b") + "\n").write(to: phone, atomically: true, encoding: .utf8)
        // iCloud has a Shortcut's line (s) and is missing b; its last line has no newline.
        try (line("a") + "\n" + line("s")).write(to: cloud, atomically: true, encoding: .utf8)
        var p = EventLines.parse(try Data(contentsOf: phone)), c = EventLines.parse(try Data(contentsOf: cloud))
        let m = EventLines.missing(p, c)
        XCTAssertEqual(m.toSecond.count, 1)
        XCTAssertEqual(m.toFirst.count, 1)
        try EventLines.append(m.toSecond, to: cloud)
        try EventLines.append(m.toFirst, to: phone)
        p = EventLines.parse(try Data(contentsOf: phone)); c = EventLines.parse(try Data(contentsOf: cloud))
        XCTAssertEqual(Set(p.map(\.id)), ["a", "b", "s"])
        XCTAssertEqual(Set(c.map(\.id)), ["a", "b", "s"])
        // The cut-off last line got its own line: every line still parses.
        let cloudText = try String(contentsOf: cloud, encoding: .utf8)
        XCTAssertEqual(cloudText.split(separator: "\n").count, 3)
        let again = EventLines.missing(p, c)
        XCTAssertTrue(again.toSecond.isEmpty && again.toFirst.isEmpty)
    }

    func testAppendMakesTheFileAndKeepsOrder() throws {
        let f = tmp()
        try EventLines.append([line("x"), line("y")], to: f)
        try EventLines.append([], to: f)
        XCTAssertEqual(EventLines.parse(try Data(contentsOf: f)).map(\.id), ["x", "y"])
    }

    /// The phone's events replay on the Mac like any device's: an iPhone file beside the Mac's.
    func testPhoneEventsReplayBesideTheMacFile() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("lite-\(UUID().uuidString)")
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: TimeZone(identifier: "America/Los_Angeles")!, fixedNow: Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!), dayStartHour: 4),
                              device: "iphone")
        let r = arena.performResponse("/api/care/log", ["action_type": "workout_or_run"])
        XCTAssertEqual(r.status, 200)
        let phoneFile = home.appendingPathComponent("events/iphone.jsonl")
        let lines = EventLines.parse(try Data(contentsOf: phoneFile))
        // The care event and its undoable action record, both in the phone's own file.
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines.contains { $0.line.contains("care_action_logged") })
        XCTAssertTrue(lines.allSatisfy { $0.line.contains("\"device\": \"iphone\"") || $0.line.contains("\"device\":\"iphone\"") })
        XCTAssertEqual(try arena.currentAppState()["balance"]["today_cp"].int, 20)
    }
}
