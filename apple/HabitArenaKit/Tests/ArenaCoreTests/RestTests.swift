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
        let r = RestPlanner.plan(week(), need: 6, deadlines: [], carryIn: 6, s)
        let best = try XCTUnwrap(r.best)
        XCTAssertTrue(best < monday + 5, "resting on a weekday keeps the weekend's free time for matches; got \(best.iso)")
        XCTAssertEqual(r.options.count, 7)
        XCTAssertEqual(r.options.filter { $0.rating == "best" }.count, 1)
    }

    func testAQuickReturnPullsTheRestDayThere() throws {
        // Tuesday PM into Wednesday AM: 6 hours of sleep before Wednesday.
        let r = RestPlanner.plan(week(sleep: [2: (6, true)]), need: 6, deadlines: [], carryIn: 6, s)
        XCTAssertEqual(r.best, monday + 2)
        let why = try XCTUnwrap(r.options.first { $0.date == monday + 2 }?.why.first)
        XCTAssertEqual(why["code"], "quick_return")
    }

    func testADeadlineBlocksTheDaysItNeeds() throws {
        // Due Thursday and needs 11 hours: Monday to Wednesday hold 12 at most (3 x 4 h).
        let dl = RestDeadlineInput(title: "Assignment 3", due: monday + 3, hours: 11)
        let r = RestPlanner.plan(week(), need: 11, deadlines: [dl], carryIn: 6, s)
        for i in 0..<3 {
            let o = try XCTUnwrap(r.options.first { $0.date == monday + i })
            XCTAssertEqual(o.rating, "blocked")
            XCTAssertEqual(o.blocked, "Assignment 3")
        }
        let best = try XCTUnwrap(r.best)
        XCTAssertGreaterThanOrEqual(best, monday + 3)
    }

    func testPastDaysAndPlayedTodayAreNotOptions() {
        var days = week()
        days[0].fixed = true; days[0].doneHours = 1
        days[1].fixed = true; days[1].doneHours = 0.5   // today, a match played
        let r = RestPlanner.plan(days, need: 4, deadlines: [], carryIn: 6, s)
        XCTAssertFalse(r.options.contains { $0.date == monday || $0.date == monday + 1 })
        XCTAssertNotNil(r.best)
    }

    func testRestingLowersThePeak() throws {
        let days = week(sleep: [3: (6.5, false)])
        let r = RestPlanner.plan(days, need: 8, deadlines: [], carryIn: 7, s)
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
