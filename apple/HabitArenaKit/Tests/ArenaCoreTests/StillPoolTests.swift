// The Still Pool's things (StillPool.swift): what a reading puts in the Iron Saint's cave. Pure: the same input always gives the same things, ids and order.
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
    let places = StillPool.Places(lanterns: 3, koi: 3, lotus: 3)

    func testEmptyPoolHoldsTheKeeperAndTheSaint() {
        let things = StillPool.things(reading: nil, openQuests: [], places: places)
        XCTAssertEqual(things.map(\.id), ["keeper", "saint"])
    }

    func testLanternShapesComeFromTheFactsTheyCite() {
        let r = reading(["lanterns": [
            ["title": "Mornings", "insight": "Keep them.", "facts": ["F2"]],
            ["title": "A steady month", "insight": "Nine wins.", "facts": ["F1"]],
            ["title": "Goals", "insight": "Keep the goal.", "facts": ["F3"]],
            ["title": "Another total", "insight": "Again.", "facts": ["F1"]],
        ]])
        let lanterns = StillPool.things(reading: r, openQuests: [], places: places).filter { $0.kind == .lantern }
        // The summary comes first; a second lantern that cites only the total is left out.
        XCTAssertEqual(lanterns.map(\.variant), ["round", "tall", "small"])
        XCTAssertEqual(lanterns.map { $0.data["title"].stringValue }, ["A steady month", "Mornings", "Goals"])
        XCTAssertEqual(lanterns.map(\.id), ["r12-lantern-1", "r12-lantern-0", "r12-lantern-2"])
        XCTAssertEqual(lanterns.map(\.order), [0, 1, 2])
    }

    func testAKoiForEachSetback() {
        let r = reading(["storms": [
            ["name": "Weak Thursdays", "cause": "c", "action": "Plan Thursday", "facts": ["F5"]],
            ["name": "Stuck", "cause": "c", "action": "Write the blocker down", "facts": ["F4", "F5"]],
            ["name": "Stuck again", "cause": "c", "action": "Ask one person", "facts": ["F4"]],
        ]])
        var koi = StillPool.things(reading: r, openQuests: [], places: places).filter { $0.kind == .koi }
        // Big koi (they cite a problem) come before small ones (only watch facts).
        XCTAssertEqual(koi.map(\.variant), ["big", "big", "small"])
        XCTAssertEqual(koi.map { $0.data["name"].stringValue }, ["Stuck", "Stuck again", "Weak Thursdays"])
        // Its fix is an open quest: the koi swims calm. Case and spaces do not matter.
        koi = StillPool.things(reading: r, openQuests: [StillPool.key("  write the BLOCKER down ")], places: places).filter { $0.kind == .koi }
        XCTAssertEqual(koi.first { $0.data["name"] == "Stuck" }?.variant, "calm")
        XCTAssertEqual(koi.map(\.id).sorted(), ["r12-koi-0", "r12-koi-1", "r12-koi-2"])
        // No setbacks: clear water.
        XCTAssertTrue(StillPool.things(reading: reading(["storms": []]), openQuests: [], places: places).allSatisfy { $0.kind != .koi })
        // The cave has room for only so many.
        let two = StillPool.Places(lanterns: 3, koi: 2, lotus: 3)
        XCTAssertEqual(StillPool.things(reading: r, openQuests: [], places: two).filter { $0.kind == .koi }.map { $0.data["name"].stringValue }, ["Stuck", "Stuck again"])
    }

    func testALotusIsGoneWhileItsQuestIsOpenAndComesBack() {
        let r = reading(["river": [
            ["action": "Do 2 short matches", "champion": "Deep Learning", "when": "Thursday 07:00", "fact": "F2"],
            ["action": "Finish the oldest quest", "champion": .null, "when": "Tomorrow", "fact": "F4"],
        ]])
        var lotus = StillPool.things(reading: r, openQuests: [], places: places).filter { $0.kind == .lotus }
        XCTAssertEqual(lotus.map(\.id), ["r12-lotus-0", "r12-lotus-1"])
        lotus = StillPool.things(reading: r, openQuests: [StillPool.key("do 2 short matches")], places: places).filter { $0.kind == .lotus }
        XCTAssertEqual(lotus.map(\.id), ["r12-lotus-1"])
        XCTAssertEqual(lotus[0].order, 1, "a lotus keeps its spot when another one is released")
        // Undo the quest: the lotus is back.
        lotus = StillPool.things(reading: r, openQuests: [], places: places).filter { $0.kind == .lotus }
        XCTAssertEqual(lotus.count, 2)
    }

    func testOlderReadingsMapToTheSameThings() {
        let old = reading(["oracle": "x",
                           "threats": [["name": "Late starts", "facts": ["F4"], "counter": "Start before noon."]],
                           "peaks": [["fact": "F2", "use": "Put the hard quest here."]],
                           "orders": [["action": "Read 20 pages", "champion": "Any", "when": "Tuesday 19:00", "fact": "F1"]]])
        let things = StillPool.things(reading: old, openQuests: [], places: places)
        let koi = things.first { $0.kind == .koi }
        XCTAssertEqual(koi?.data["action"], "Start before noon.")
        XCTAssertEqual(koi?.variant, "big")
        let lantern = things.first { $0.kind == .lantern }
        XCTAssertEqual(lantern?.variant, "tall")
        XCTAssertEqual(lantern?.data["insight"], "Put the hard quest here.")
        XCTAssertEqual(things.first { $0.kind == .lotus }?.data["action"], "Read 20 pages")
    }

    func testTheWalkOrderAndTheSameInputGivesTheSameThings() {
        let r = reading(["lanterns": [["title": "A", "insight": "i", "facts": ["F1"]]],
                         "storms": [["name": "S", "cause": "c", "action": "a", "facts": ["F4"]]],
                         "river": [["action": "Do it", "champion": .null, "when": "", "fact": "F1"]]])
        let a = StillPool.things(reading: r, openQuests: [], places: places)
        let b = StillPool.things(reading: r, openQuests: [], places: places)
        XCTAssertEqual(a, b)
        XCTAssertEqual(StillPool.walk(a).map(\.kind), [.keeper, .saint, .lantern, .koi, .lotus])
    }
}
