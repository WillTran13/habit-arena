// The Still Pool's things (StillPool.swift, November 30, 2026): what a reading and the Big Idea Log
// put in the cave. Pure: the same input always gives the same things, ids and order.
import XCTest
@testable import ArenaCore

final class StillPoolTests: XCTestCase {
    let facts: JSON = [
        ["id": "F1", "code": "total", "tone": "info", "text": "9 wins"],
        ["id": "F2", "code": "peak_span", "tone": "good", "text": "Most focus 08:00 to 11:00"],
        ["id": "F3", "code": "goal_steady", "tone": "good", "text": "Goal met 3 of 4 weeks"],
        ["id": "F4", "code": "stuck", "tone": "threat", "text": "Stuck 3 times"],
        ["id": "F5", "code": "weak_day", "tone": "watch", "text": "Thursday is the weakest day"],
    ]
    func reading(_ r: JSON) -> JSON { ["id": 12, "facts": facts, "reading": r] }
    let places = StillPool.Places(lanterns: 3, storms: 3, river: 3, ideas: 3)

    func testEmptyPoolHoldsTheKeeperTheAltarAndTheTablet() {
        let things = StillPool.things(reading: nil, ideas: [], openQuests: [], places: places)
        XCTAssertEqual(things.map(\.id), ["keeper", "altar", "tablet"])
    }

    func testLanternShapesComeFromTheFactsTheyCite() {
        let r = reading(["lanterns": [
            ["title": "Mornings", "insight": "Keep them.", "facts": ["F2"]],
            ["title": "A steady month", "insight": "Nine wins.", "facts": ["F1"]],
            ["title": "Goals", "insight": "Keep the goal.", "facts": ["F3"]],
            ["title": "Another total", "insight": "Again.", "facts": ["F1"]],
        ]])
        let lanterns = StillPool.things(reading: r, ideas: [], openQuests: [], places: places).filter { $0.kind == .lantern }
        // The summary comes first; a second lantern that cites only the total is left out.
        XCTAssertEqual(lanterns.map(\.variant), ["round", "tall", "small"])
        XCTAssertEqual(lanterns.map { $0.data["title"].stringValue }, ["A steady month", "Mornings", "Goals"])
        XCTAssertEqual(lanterns.map(\.id), ["r12-lantern-1", "r12-lantern-0", "r12-lantern-2"])
        XCTAssertEqual(lanterns.map(\.order), [0, 1, 2])
    }

    func testStormStates() {
        let r = reading(["storms": [
            ["name": "Weak Thursdays", "cause": "c", "action": "Plan Thursday", "facts": ["F5"]],
            ["name": "Stuck", "cause": "c", "action": "Write the blocker down", "facts": ["F4", "F5"]],
            ["name": "Stuck again", "cause": "c", "action": "Ask one person", "facts": ["F4"]],
        ]])
        var storms = StillPool.things(reading: r, ideas: [], openQuests: [], places: places).filter { $0.kind == .storm }
        // Full storms (they cite a problem) come before forming ones (only watch facts).
        XCTAssertEqual(storms.map(\.variant), ["full", "full", "forming"])
        XCTAssertEqual(storms.map { $0.data["name"].stringValue }, ["Stuck", "Stuck again", "Weak Thursdays"])
        // Its fix is an open quest: the storm breaks. Case and spaces do not matter.
        storms = StillPool.things(reading: r, ideas: [], openQuests: [StillPool.key("  write the BLOCKER down ")], places: places).filter { $0.kind == .storm }
        XCTAssertEqual(storms.first { $0.data["name"] == "Stuck" }?.variant, "breaking")
        XCTAssertEqual(storms.map(\.id).sorted(), ["r12-storm-0", "r12-storm-1", "r12-storm-2"])
    }

    func testARiverLanternLeavesWhenItsQuestIsOpenAndComesBack() {
        let r = reading(["river": [
            ["action": "Do 2 short matches", "champion": "Deep Learning", "when": "Thursday 07:00", "fact": "F2"],
            ["action": "Finish the oldest quest", "champion": .null, "when": "Tomorrow", "fact": "F4"],
        ]])
        var river = StillPool.things(reading: r, ideas: [], openQuests: [], places: places).filter { $0.kind == .river }
        XCTAssertEqual(river.map(\.id), ["r12-river-0", "r12-river-1"])
        river = StillPool.things(reading: r, ideas: [], openQuests: [StillPool.key("do 2 short matches")], places: places).filter { $0.kind == .river }
        XCTAssertEqual(river.map(\.id), ["r12-river-1"])
        XCTAssertEqual(river[0].order, 1, "a lantern keeps its mooring when another one leaves")
        // Undo the quest: the lantern is back.
        river = StillPool.things(reading: r, ideas: [], openQuests: [], places: places).filter { $0.kind == .river }
        XCTAssertEqual(river.count, 2)
    }

    func testOlderReadingsMapToTheSameThings() {
        let old = reading(["oracle": "x",
                           "threats": [["name": "Late starts", "facts": ["F4"], "counter": "Start before noon."]],
                           "peaks": [["fact": "F2", "use": "Put the hard quest here."]],
                           "orders": [["action": "Read 20 pages", "champion": "Any", "when": "Tuesday 19:00", "fact": "F1"]]])
        let things = StillPool.things(reading: old, ideas: [], openQuests: [], places: places)
        let storm = things.first { $0.kind == .storm }
        XCTAssertEqual(storm?.data["action"], "Start before noon.")
        XCTAssertEqual(storm?.variant, "full")
        let lantern = things.first { $0.kind == .lantern }
        XCTAssertEqual(lantern?.variant, "tall")
        XCTAssertEqual(lantern?.data["insight"], "Put the hard quest here.")
        XCTAssertEqual(things.first { $0.kind == .river }?.data["action"], "Read 20 pages")
    }

    func testOpenIdeasFillTheMooringsAndGlowWithTheirQuests() {
        let ideas: [JSON] = [
            ["id": 1, "title": "Novel", "status": "open", "quests": [["id": 1], ["id": 2], ["id": 3], ["id": 4]], "quests_done": 1],
            ["id": 2, "title": "Done one", "status": "done", "quests": [], "quests_done": 0],
            ["id": 3, "title": "Half marathon", "status": "open", "quests": [], "quests_done": 0],
            ["id": 4, "title": "A", "status": "open", "quests": [["id": 9]], "quests_done": 1],
            ["id": 5, "title": "B", "status": "open", "quests": [], "quests_done": 0],
        ]
        let moored = StillPool.things(reading: nil, ideas: ideas, openQuests: [], places: places).filter { $0.kind == .idea }
        XCTAssertEqual(moored.map(\.id), ["idea-1", "idea-3", "idea-4"])
        XCTAssertEqual(moored.map(\.glow), [0.25, 0, 1])
    }

    func testTheWalkOrderAndTheSameInputGivesTheSameThings() {
        let r = reading(["lanterns": [["title": "A", "insight": "i", "facts": ["F1"]]],
                         "storms": [["name": "S", "cause": "c", "action": "a", "facts": ["F4"]]],
                         "river": [["action": "Do it", "champion": .null, "when": "", "fact": "F1"]]])
        let ideas: [JSON] = [["id": 7, "title": "Idea", "status": "open", "quests": [], "quests_done": 0]]
        let a = StillPool.things(reading: r, ideas: ideas, openQuests: [], places: places)
        let b = StillPool.things(reading: r, ideas: ideas, openQuests: [], places: places)
        XCTAssertEqual(a, b)
        XCTAssertEqual(StillPool.walk(a).map(\.kind), [.keeper, .lantern, .storm, .river, .altar, .idea, .tablet])
    }
}
