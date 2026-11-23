// The rest day planner (Rest.swift): one rest day a week, where it lowers fatigue most, never
// on a day a deadline needs. The planner is pure, so most tests build a week by hand.
import XCTest
@testable import ArenaCore

final class RestTests: XCTestCase {
    let s = RestSettings()
    let monday = LocalDay(iso: "2026-11-23")!

    /// A week: Monday to Friday on an 8.5-hour shift (with travel), the weekend off.
    func week(sleep: [Int: (hours: Double, quick: Bool)] = [:]) -> [RestDayInput] {
        (0..<7).map { i in
            let work = i < 5
            let night = sleep[i]
            return RestDayInput(date: monday + i, type: work ? "am" : "off", workHours: work ? 8.5 : 0,
                                sleepHours: night?.hours ?? 7.5, sleepDebt: night.map { max(0, 7.5 - $0.hours) } ?? 0,
                                quickReturn: night?.quick ?? false, doneHours: 0, fixed: false, busy: nil)
        }
    }

    func testSpreadFollowsFreeTimeAndTheFocusLimit() {
        let days = week()
        let (alloc, short) = RestPlanner.spread(6, over: days, s)
        XCTAssertEqual(short, 0, accuracy: 1e-9)
        XCTAssertEqual(alloc.values.reduce(0, +), 6, accuracy: 1e-9)
        XCTAssertGreaterThan(alloc[monday + 5] ?? 0, alloc[monday] ?? 0, "a day off gets more of the week's matches")
        // Far more than fits: every day is full at the focus limit and the rest is left over.
        let (full, left) = RestPlanner.spread(40, over: days, s)
        XCTAssertEqual(left, 40 - 7 * 4, accuracy: 1e-9)
        for v in full.values { XCTAssertLessThanOrEqual(v, s.focusLimit + 1e-9) }
    }

    func testRestLandsOnAHeavyWorkDayNotTheWeekend() throws {
        let r = RestPlanner.plan(week(), need: 6, carryIn: 6, s)
        let best = try XCTUnwrap(r.best)
        XCTAssertTrue(best < monday + 5, "resting on a weekday keeps the weekend's free time for matches; got \(best.iso)")
        XCTAssertEqual(r.options.count, 7)
        XCTAssertEqual(r.options.filter { $0.rating == "best" }.count, 1)
    }

    func testAQuickReturnPullsTheRestDayThere() throws {
        // Tuesday PM into Wednesday AM: 6 hours of sleep before Wednesday.
        let r = RestPlanner.plan(week(sleep: [2: (6, true)]), need: 6, carryIn: 6, s)
        XCTAssertEqual(r.best, monday + 2)
        let why = try XCTUnwrap(r.options.first { $0.date == monday + 2 }?.why.first)
        XCTAssertEqual(why["code"], "quick_return")
    }

    /// Each day's room for deadline matches, as the deadline forecast counts it.
    func room(_ days: [RestDayInput]) -> [LocalDay: Double] {
        Dictionary(uniqueKeysWithValues: days.map { ($0.date, min(s.focusLimit, RestPlanner.freeHours($0, s))) })
    }

    func testADeadlineBlocksTheDaysItNeeds() throws {
        // Due Thursday and needs 13 hours: Monday to Thursday hold 16 at most (4 x 4 h; the due
        // day counts, as in the deadline forecast), so resting on any of them leaves only 12.
        let days = week()
        let dl = DeadlineLoad(id: "a3", title: "Assignment 3", due: monday + 3, planEnd: monday + 2, hours: 13, matchHours: 50.0 / 60)
        let blocks = DeadlinePlanner.restBlocks([dl], room: room(days), from: monday, days: days.map(\.date))
        XCTAssertEqual(Set(blocks.keys), Set((0..<4).map { monday + $0 }))
        let r = RestPlanner.plan(days, need: 13, blocks: blocks, carryIn: 6, s)
        for i in 0..<4 {
            let o = try XCTUnwrap(r.options.first { $0.date == monday + i })
            XCTAssertEqual(o.rating, "blocked")
            XCTAssertEqual(o.blocked, "Assignment 3")
        }
        let best = try XCTUnwrap(r.best)
        XCTAssertGreaterThanOrEqual(best, monday + 4)
    }

    func testRestBlocksShareTheRoomBetweenDeadlines() {
        // Two deadlines that each fit around any one rest day, but not together: 4 hours by
        // Tuesday and 7 by Wednesday, with 12 hours from Monday to Wednesday. Checked one at a
        // time (as the picker did before November 23), no day was blocked; together, Monday to
        // Wednesday are, and the deadline that would be late is named. A deadline that is out of
        // reach already blocks nothing.
        let days = week()
        let a = DeadlineLoad(id: "a", title: "Essay", due: monday + 1, planEnd: monday, hours: 4, matchHours: 0.5)
        let b = DeadlineLoad(id: "b", title: "Quiz", due: monday + 2, planEnd: monday + 1, hours: 7, matchHours: 0.5)
        let all = days.map(\.date)
        XCTAssertTrue(DeadlinePlanner.restBlocks([a], room: room(days), from: monday, days: all).isEmpty)
        XCTAssertTrue(DeadlinePlanner.restBlocks([b], room: room(days), from: monday, days: all).isEmpty)
        let blocks = DeadlinePlanner.restBlocks([a, b], room: room(days), from: monday, days: all)
        XCTAssertEqual(blocks, [monday: "Quiz", monday + 1: "Quiz", monday + 2: "Quiz"])
        let hopeless = DeadlineLoad(id: "c", title: "Thesis", due: monday + 1, planEnd: monday, hours: 30, matchHours: 0.5)
        XCTAssertTrue(DeadlinePlanner.restBlocks([hopeless], room: room(days), from: monday, days: all).isEmpty)
    }

    func testPastDaysAndPlayedTodayAreNotOptions() {
        var days = week()
        days[0].fixed = true; days[0].doneHours = 1
        days[1].fixed = true; days[1].doneHours = 0.5   // today, a match played
        let r = RestPlanner.plan(days, need: 4, carryIn: 6, s)
        XCTAssertFalse(r.options.contains { $0.date == monday || $0.date == monday + 1 })
        XCTAssertNotNil(r.best)
    }

    func testRestingLowersThePeak() throws {
        let days = week(sleep: [3: (6.5, false)])
        let r = RestPlanner.plan(days, need: 8, carryIn: 7, s)
        let best = try XCTUnwrap(r.options.first { $0.rating == "best" })
        XCTAssertLessThanOrEqual(best.peak, r.peakWithoutRest + 1e-9)
        XCTAssertTrue(r.options.allSatisfy { $0.score >= best.score - 1e-9 })
    }

    // MARK: The commands

    func testChoosingARestDayMovesTheOneAlreadyPlanned() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-rest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T18:00:00Z")!)   // Monday 10:00
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
        _ = try arena.perform("/api/rest-day/set", ["date": "2026-11-25"])
        XCTAssertEqual(try arena.busyMap(monday, monday + 6)[monday + 2], "rest")
        let r = try arena.perform("/api/rest-day/set", ["date": "2026-11-27"])
        XCTAssertEqual(r["moved_from"], ["2026-11-25"])
        let busy = try arena.busyMap(monday, monday + 6)
        XCTAssertNil(busy[monday + 2], "one rest day a week: Wednesday's moved to Friday")
        XCTAssertEqual(busy[monday + 4], "rest")
        XCTAssertNotNil(r["action"]["id"].string, "an undoable action")
        _ = try arena.perform("/api/rest-day/clear", ["date": "2026-11-27"])
        XCTAssertTrue(try arena.busyMap(monday, monday + 6).isEmpty)
        XCTAssertThrowsError(try arena.perform("/api/rest-day/clear", ["date": "2026-11-27"]))
        // The week's health check carries the plan: 7 days, each with a rating.
        let health = try arena.currentAppState()["schedule"]["health"]["this_week"]
        XCTAssertEqual(health["rest_plan"]["days"].arrayValue.count, 7)
    }
}
