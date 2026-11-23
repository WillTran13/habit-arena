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
        let text = line("a") + "\r\n" + "{not json\n" + line("b") + "\n" + line("a") + "\n\n" + line("c") + "\n"
            + #"{"event_id": 42, "event_type": "care_action_logged", "data": {}}"# + "\n" + #"{"event_id": ["x"], "data": {}}"#
        let got = EventLines.parse(Data(text.utf8))
        XCTAssertEqual(got.map(\.id), ["a", "b", "c", "42"], "a number id is read as the engine reads it; a list is not an id")
    }

    /// A line cut inside a letter (an app stopped while writing "Đọc sách") is not UTF-8. It spoils
    /// only its own line: if the whole file failed to read, every line would look missing and be
    /// sent again on every sync, and the file would grow without end (found November 23, 2026).
    func testACutLetterSpoilsOnlyItsOwnLine() throws {
        var data = Data((line("a") + "\n").utf8)
        let cut = Data(#"{"event_id": "cut", "device": "iphone", "data": {"title": "Đọ"#.utf8)
        data.append(cut.prefix(cut.count - 1))   // the last letter's bytes, cut in the middle
        data.append(Data(("\n" + line("b") + "\n").utf8))
        XCTAssertNil(String(data: data, encoding: .utf8), "the file is not UTF-8 as a whole")
        XCTAssertEqual(EventLines.parse(data).map(\.id), ["a", "b"])
    }

    func testASyncWithACutLineSendsNothingTwice() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("cut-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let shared = base.appendingPathComponent("cloud", isDirectory: true), local = base.appendingPathComponent("local", isDirectory: true)
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
        var cloudData = Data((line("a") + "\n").utf8)
        let cut = Data(#"{"event_id": "cut", "device": "iphone", "data": {"title": "Đọ"#.utf8)
        cloudData.append(cut.prefix(cut.count - 1))
        try cloudData.write(to: shared.appendingPathComponent("iphone.jsonl"))
        try (line("a") + "\n" + line("b") + "\n").write(to: local.appendingPathComponent("iphone.jsonl"), atomically: true, encoding: .utf8)
        let sync = DeviceSync(device: "iphone")
        let files = [shared.appendingPathComponent("iphone.jsonl")]
        let first = sync.run(shared: shared, files: files, local: local)
        XCTAssertEqual(first.pushed, 1, "only b was missing")
        let size = try Data(contentsOf: files[0]).count
        for _ in 0..<3 { XCTAssertEqual(sync.run(shared: shared, files: files, local: local).pushed, 0) }
        XCTAssertEqual(try Data(contentsOf: files[0]).count, size, "nothing is sent twice")
        XCTAssertEqual(EventLines.parse(try Data(contentsOf: local.appendingPathComponent("iphone.jsonl"))).map(\.id), ["a", "b"])
    }

    /// A file iCloud keeps only in the cloud is not read (and the phone's own lines are not sent
    /// into a copy that is not there yet); the next sync, with the file there, does both.
    func testAFileNotDownloadedWaitsForTheNextSync() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("wait-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let shared = base.appendingPathComponent("cloud", isDirectory: true), local = base.appendingPathComponent("local", isDirectory: true)
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
        try (line("m1") + "\n").write(to: shared.appendingPathComponent("mac.jsonl"), atomically: true, encoding: .utf8)
        try (line("a") + "\n").write(to: shared.appendingPathComponent("iphone.jsonl"), atomically: true, encoding: .utf8)
        try (line("a") + "\n" + line("b") + "\n").write(to: local.appendingPathComponent("iphone.jsonl"), atomically: true, encoding: .utf8)
        let files = ["mac.jsonl", "iphone.jsonl"].map { shared.appendingPathComponent($0) }
        let waiting = DeviceSync(device: "iphone", ready: { _ in false }).run(shared: shared, files: files, local: local)
        XCTAssertEqual(waiting.pushed, 0)
        XCTAssertFalse(waiting.changed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: local.appendingPathComponent("mac.jsonl").path))
        let there = DeviceSync(device: "iphone").run(shared: shared, files: files, local: local)
        XCTAssertEqual(there.pushed, 1)
        XCTAssertTrue(there.changed)
        XCTAssertEqual(EventLines.parse(try Data(contentsOf: local.appendingPathComponent("mac.jsonl"))).map(\.id), ["m1"])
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
