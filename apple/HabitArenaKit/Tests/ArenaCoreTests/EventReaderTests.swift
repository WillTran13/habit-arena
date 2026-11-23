// The event reader must lose no good event, whatever state a sync leaves the files in.
import XCTest
@testable import ArenaCore

final class EventReaderTests: XCTestCase {
    func makeDir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("ha-reader-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func event(_ id: String, name: String = "Reading") -> String {
        "{\"event_id\": \"\(id)\", \"device\": \"iphone\", \"event_type\": \"champion_created\", "
            + "\"timestamp\": \"2026-11-18T16:00:00+00:00\", \"data\": {\"id\": \"\(id)\", \"name\": \"\(name)\"}}"
    }

    func testWindowsLineEndsKeepEveryEvent() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let text = [event("a"), event("b"), event("c")].joined(separator: "\r\n") + "\r\n"
        try Data(text.utf8).write(to: dir.appendingPathComponent("iphone.jsonl"))
        XCTAssertEqual(EventLogReader.read(dir).map { $0["event_id"].string }, ["a", "b", "c"])
    }

    func testOldMacLineEndsAndBlankLines() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data((event("a") + "\r\r" + event("b") + "\n\n  \n" + event("c")).utf8)
            .write(to: dir.appendingPathComponent("iphone.jsonl"))
        XCTAssertEqual(EventLogReader.read(dir).map { $0["event_id"].string }, ["a", "b", "c"])
    }

    func testAFileCutInsideALetterLosesOnlyThatLine() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        var bytes = Data((event("a", name: "Đọc sách 📚") + "\n" + event("b") + "\n").utf8)
        let cut = Data(event("c", name: "Đọ").utf8)
        let end = cut.firstRange(of: Data("ọ".utf8))!.lowerBound + 1     // one byte into a 3-byte letter
        bytes.append(cut.prefix(end))
        try bytes.write(to: dir.appendingPathComponent("iphone.jsonl"))
        let read = EventLogReader.read(dir)
        XCTAssertEqual(read.map { $0["event_id"].string }, ["a", "b"])
        XCTAssertEqual(read.first?["data"]["name"].string, "Đọc sách 📚")
    }

    func testTheSameEventInTwoFilesIsAppliedOnce() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-reader-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo))
        let dir = try arena.folders.ensure(arena.folders.events)
        try Data((event("a") + "\n").utf8).write(to: dir.appendingPathComponent("mac.jsonl"))
        try Data((event("a") + "\n").utf8).write(to: dir.appendingPathComponent("mac 2.jsonl"))   // iCloud's conflict copy
        _ = try arena.rebuildDatabase()
        XCTAssertEqual(try arena.db.row("SELECT COUNT(*) AS n FROM champions WHERE id = 'a'")?.v("n").int, 1)
        XCTAssertEqual(try arena.rebuildDatabase(), 0, "a second rebuild applies nothing new")
    }
}
