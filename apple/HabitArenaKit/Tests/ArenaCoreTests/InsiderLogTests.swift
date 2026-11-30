// The Insider's records (InsiderLog.swift, November 30, 2026): readings saved as written, and the
// Big Idea Log (ideas, proposed steps, the quests made from them). Each write is one action that
// Undo takes back, and a full replay gives the same tables.
import XCTest
@testable import ArenaCore

final class InsiderLogTests: XCTestCase {
    var home: URL!
    var arena: Arena!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-insiderlog-\(UUID().uuidString)", isDirectory: true)
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-30T20:00:00Z")!)
        arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                          clock: EngineClock(timeZone: TimeZone(identifier: "America/Los_Angeles")!, fixedNow: now, dayStartHour: 4))
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: home) }

    func replay() throws {
        try arena.db.transaction { try arena.resetDerived() }
        try arena.db.run("DELETE FROM meta WHERE key = 'voided_events'")
        try arena.db.run("DELETE FROM processed_events")
        try arena.rebuildDatabase(forceLedger: true)
    }
    func eventLines() throws -> Int {
        try FileManager.default.contentsOfDirectory(at: arena.folders.events, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jsonl" }
            .reduce(0) { $0 + (try String(contentsOf: $1, encoding: .utf8)).split(separator: "\n").count }
    }

    func testAReadingIsSavedAsWrittenAndUndoTakesItBack() throws {
        let facts = try arena.insiderFacts()
        let reading: JSON = ["oracle": "The tide favors the evening.",
                             "threats": [["name": "Late starts", "facts": ["F1"], "counter": "Start before noon."]],
                             "peaks": [], "orders": [["action": "Read 20 pages", "champion": "Any", "when": "Tuesday 19:00", "fact": "F1"]]]
        let r = try arena.perform("/api/insider/save", ["facts": facts["facts"], "heat": facts["heat"], "from": facts["from"],
                                                        "to": facts["to"], "reading": reading])
        let list = try arena.insiderReadings()
        XCTAssertEqual(list.arrayValue.count, 1)
        XCTAssertEqual(list[0]["reading"]["oracle"], "The tide favors the evening.")
        XCTAssertEqual(list[0]["facts"][0]["id"], "F1")
        XCTAssertEqual(list[0]["from"], "2026-11-03")
        try replay()
        XCTAssertEqual(try arena.insiderReadings()[0]["reading"], reading, "a replay keeps it as written")
        _ = try arena.perform("/api/actions/undo", ["action_id": r["action"]["id"]])
        XCTAssertEqual(try arena.insiderReadings().arrayValue.count, 0)
        let lines = try eventLines()
        XCTAssertThrowsError(try arena.perform("/api/insider/save", ["facts": [], "reading": reading]))
        XCTAssertEqual(try eventLines(), lines, "a refused save writes nothing")
    }

    func testBigIdeasStepsAndQuests() throws {
        let champ = try arena.perform("/api/champions", ["name": "Writing", "role": "Personal"])["champion"]["id"]
        let added = try arena.perform("/api/ideas/add", ["title": "  Write a novel  ", "why": "A story I keep thinking about", "someday": "2027-12-31"])
        let id = added["idea"]["id"]
        XCTAssertEqual(added["idea"]["title"], "Write a novel")
        var ideas = try arena.bigIdeas()
        XCTAssertEqual(ideas[0]["status"], "open")
        XCTAssertEqual(ideas[0]["someday"], "2027-12-31")
        XCTAssertEqual(ideas[0]["plan"], [])

        let steps: JSON = [["title": "Outline three acts", "size": "medium", "first_action": "Open a blank page"],
                           ["title": "Write the first scene", "size": "huge", "first_action": ""],
                           ["title": "   ", "size": "small"]]
        let planned = try arena.perform("/api/ideas/plan", ["id": id, "steps": steps])
        XCTAssertEqual(planned["steps"].arrayValue.count, 2, "an empty title is dropped")
        XCTAssertEqual(planned["steps"][1]["size"], "small", "an unknown size is Small")
        XCTAssertEqual(try arena.bigIdeas()[0]["plan"].arrayValue.count, 2)

        let accepted = try arena.perform("/api/ideas/accept", ["id": id, "champion_id": champ, "steps": [planned["steps"][0]]])
        let task = accepted["tasks"][0]
        XCTAssertEqual(task["title"], "Outline three acts")
        let row = try XCTUnwrap(try arena.db.row("SELECT champion_id, size, physical_action FROM tasks WHERE id = ?", [task["id"]]))
        XCTAssertEqual(row.v("champion_id"), champ)
        XCTAssertEqual(row.v("size"), "medium")
        XCTAssertEqual(row.v("physical_action"), "Open a blank page")
        ideas = try arena.bigIdeas()
        XCTAssertEqual(ideas[0]["quests"].arrayValue.map { $0["title"] }, ["Outline three acts"])
        XCTAssertEqual(ideas[0]["quests_done"], 0)

        _ = try arena.perform("/api/tasks/complete", ["id": task["id"]])
        XCTAssertEqual(try arena.bigIdeas()[0]["quests_done"], 1)
        try replay()
        XCTAssertEqual(try arena.bigIdeas()[0]["quests"].arrayValue.count, 1, "a replay gives the same log")

        // Undo the accept: the quest and the link go together.
        _ = try arena.perform("/api/actions/undo", ["action_id": try arena.perform("/api/ideas/accept",
            ["id": id, "champion_id": champ, "steps": [planned["steps"][1]]])["action"]["id"]])
        XCTAssertEqual(try arena.bigIdeas()[0]["quests"].arrayValue.count, 1)
        XCTAssertNil(try arena.db.row("SELECT id FROM tasks WHERE title = 'Write the first scene'"))

        _ = try arena.perform("/api/ideas/update", ["id": id, "status": "done"])
        XCTAssertEqual(try arena.bigIdeas()[0]["status"], "done")
    }

    func testRefusedIdeaCommandsWriteNothing() throws {
        let id = try arena.perform("/api/ideas/add", ["title": "Run a marathon"])["idea"]["id"]
        let lines = try eventLines()
        XCTAssertThrowsError(try arena.perform("/api/ideas/add", ["title": "  "]))
        XCTAssertThrowsError(try arena.perform("/api/ideas/add", ["title": "X", "someday": "one day"]))
        XCTAssertThrowsError(try arena.perform("/api/ideas/update", ["id": id, "status": "lost"]))
        XCTAssertThrowsError(try arena.perform("/api/ideas/update", ["id": "nope", "title": "A"]))
        XCTAssertThrowsError(try arena.perform("/api/ideas/update", ["id": id]))
        XCTAssertThrowsError(try arena.perform("/api/ideas/plan", ["id": id, "steps": []]))
        XCTAssertThrowsError(try arena.perform("/api/ideas/plan", ["id": id, "steps": .array((1...6).map { ["title": .string("Step \($0)")] })]))
        XCTAssertThrowsError(try arena.perform("/api/ideas/accept", ["id": id, "champion_id": "vitality", "steps": [["title": "Go"]]]))
        XCTAssertEqual(try eventLines(), lines)
    }
}
