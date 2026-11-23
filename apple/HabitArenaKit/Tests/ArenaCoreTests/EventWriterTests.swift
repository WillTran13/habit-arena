// The event writer must never lose an event: a line cut short by a crash stays skipped,
// and the next event still lands on a line of its own.
import XCTest
@testable import ArenaCore

final class EventWriterTests: XCTestCase {
    func makeArena() throws -> (Arena, URL) {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("ha-writer-\(UUID().uuidString)", isDirectory: true)
        return (try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo)), home)
    }

    func testAppendAfterACutLineStartsANewLine() throws {
        let (arena, home) = try makeArena()
        defer { try? FileManager.default.removeItem(at: home) }
        let dir = try arena.folders.ensure(arena.folders.events)
        let file = dir.appendingPathComponent("\(arena.device).jsonl")
        try Data("{\"event_id\": \"cut-off".utf8).write(to: file)   // a crash mid-write

        let ev = try arena.appendEvent(arena.createEvent("test_ping", ["n": .int(1)]))

        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.hasSuffix("\n"))
        let lines = text.split(separator: "\n")
        XCTAssertEqual(lines.count, 2, "the new event is on its own line")
        XCTAssertEqual(try JSON.parse(String(lines[1]))["event_id"].string, ev["event_id"].string)
        let read = EventLogReader.read(dir)
        XCTAssertEqual(read.count, 1, "the cut line is skipped, the new event is kept")
        XCTAssertEqual(read.first?["event_id"].string, ev["event_id"].string)
    }

    func testNormalAppendsAddNoBlankLines() throws {
        let (arena, home) = try makeArena()
        defer { try? FileManager.default.removeItem(at: home) }
        let first = try arena.appendEvent(arena.createEvent("test_ping", ["n": .int(1)]))
        let second = try arena.appendEvent(arena.createEvent("test_ping", ["n": .int(2)]))

        let file = arena.folders.events.appendingPathComponent("\(arena.device).jsonl")
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(text, first.dumps(ensureASCII: false) + "\n" + second.dumps(ensureASCII: false) + "\n",
                       "byte for byte what Python writes")
    }
}
