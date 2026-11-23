// The weekly wellbeing check (Wellbeing.swift, asked for on November 22, 2026): sleep, load,
// recovery and mood, each good, watch or strained; the week is healthy when nothing needs
// watching. The model is pure, so most tests build a week by hand; the last ones run the
// mood command and the read model on a sandbox.
import XCTest
@testable import ArenaCore

final class WellbeingTests: XCTestCase {
    let s = WellbeingSettings()
    let monday = LocalDay(iso: "2026-11-16")!

    /// Monday to Friday on `shift`-hour shifts, the weekend off, `focus` hours of matches a day
    /// (one won match, one Recall break) up to `today` (0 is Monday; 6, the default, is Sunday).
    func week(shift: Double = 8, focus: Double = 1, today: Int = 6, edit: (inout [WellbeingDay]) -> Void = { _ in }) -> WellbeingWeek {
        var days = (0..<7).map { i -> WellbeingDay in
            var d = WellbeingDay(date: monday + i)
            if i < 5 { d.shift = true; d.workHours = shift }
            if i <= today && focus > 0 { d.focusHours = focus; d.matches = 1; d.wins = 1; d.breaks = 1 }
            return d
        }
        edit(&days)
        return WellbeingWeek(weekStart: monday, today: monday + today, days: days)
    }

    func codes(_ j: JSON) -> [String] { j["suggestions"].arrayValue.map { $0["code"].stringValue } }
    func tip(_ j: JSON, _ code: String) -> JSON? { j["suggestions"].arrayValue.first { $0["code"].stringValue == code } }

    func testASteadyWeekIsHealthy() {
        let r = Wellbeing.evaluate(week { $0[2].focusHours = 0; $0[2].matches = 0; $0[2].wins = 0; $0[2].breaks = 0 }, s)
        XCTAssertEqual(r["status"], "healthy")
        XCTAssertEqual(r["level"], 0)
        XCTAssertEqual(r["pillars"]["load"]["hours"].double, 46, "40 hours of shifts and 6 of matches")
        XCTAssertTrue(codes(r).isEmpty)
        XCTAssertTrue(r["good"].arrayValue.contains("rest_ok"), "Wednesday had no matches: a rest day")
        XCTAssertTrue(r["good"].arrayValue.contains("breaks_ok"))
    }

    func testFiftyFiveHoursIsAStrainedWeek() throws {
        let r = Wellbeing.evaluate(week(shift: 9, focus: 10.0 / 7), s)   // 45 hours of shifts, 10 of matches
        XCTAssertEqual(r["pillars"]["load"]["hours"].double, 55)
        XCTAssertEqual(r["pillars"]["load"]["level"], 2)
        XCTAssertEqual(r["status"], "strained")
        let first = try XCTUnwrap(r["suggestions"].arrayValue.first)
        XCTAssertEqual(first["code"], "hours_high")
        XCTAssertEqual(first["level"], 2)
        XCTAssertEqual(first["vars"]["cut"], 5, "5 hours of matches less brings it under 50")
    }

    func testShiftsAloneOverTheLineAskToKeepMatchesLight() {
        let r = Wellbeing.evaluate(week(shift: 10.5, focus: 0), s)   // 52.5 hours of shifts
        XCTAssertEqual(codes(r).first, "hours_high_work")
        XCTAssertEqual(r["pillars"]["load"]["level"], 2, "five days over 10 hours")
    }

    func testAJumpAgainstTheUsualWeek() throws {
        var w = week(shift: 6, focus: 2)   // 30 + 14 = 44 hours
        w.usualHours = 32
        let r = Wellbeing.evaluate(w, s)
        XCTAssertEqual(r["pillars"]["load"]["level"], 1)
        XCTAssertEqual(r["pillars"]["load"]["ratio"].double, 1.38)
        XCTAssertEqual(try XCTUnwrap(tip(r, "load_jump"))["vars"]["pct"], 38)
        w.usualHours = 5   // too little history to compare with
        XCTAssertNil(tip(Wellbeing.evaluate(w, s), "load_jump"))
    }

    func testTheRestOfTheWeekIsProjectedAtTheUsualPace() {
        var w = week(focus: 3, today: 0)   // Monday: 3 hours of matches so far
        w.usualFocusPerDay = 1
        let load = Wellbeing.evaluate(w, s)["pillars"]["load"]
        XCTAssertEqual(load["focus_hours"].double, 9, "3 played and 6 days at 1 hour")
        XCTAssertEqual(load["hours_so_far"].double, 11, "Monday's shift and matches")
        XCTAssertEqual(load["hours"].double, 49)
    }

    func testShortNightsAndQuickTurnarounds() throws {
        func night(_ days: inout [WellbeingDay], _ i: Int, _ h: Double, quick: Bool = false) {
            days[i].shortBefore = true; days[i].sleepBefore = h; days[i].quickReturn = quick
        }
        func level(_ w: WellbeingWeek) -> JSON { Wellbeing.evaluate(w, s)["pillars"]["sleep"]["level"] }
        XCTAssertEqual(level(week { night(&$0, 3, 6.5) }), 0, "one short night is not a pattern")
        XCTAssertEqual(level(week { night(&$0, 3, 6.5); night(&$0, 4, 6.8) }), 1)
        XCTAssertEqual(level(week { night(&$0, 3, 5.5) }), 1, "6 hours or less is never enough")
        XCTAssertEqual(level(week { night(&$0, 3, 5.5); night(&$0, 4, 6) }), 2)
        XCTAssertEqual(level(week { night(&$0, 1, 6.9, quick: true); night(&$0, 2, 6.9, quick: true); night(&$0, 3, 6.9, quick: true) }), 2)
        let ahead = Wellbeing.evaluate(week(today: 2) { night(&$0, 3, 6.5); night(&$0, 4, 6.8) }, s)
        let t = try XCTUnwrap(tip(ahead, "short_night_ahead"))
        XCTAssertEqual(t["vars"]["date"], "2026-11-19", "the first short night still ahead: Thursday")
        XCTAssertEqual(t["vars"]["hours"].double, 6.5)
    }

    func testDaysInARowWithoutRest() throws {
        var w = week()
        w.daysWithoutRest = 8
        w.restBest = monday + 6
        let r = Wellbeing.evaluate(w, s)
        XCTAssertEqual(r["pillars"]["recovery"]["level"], 1)
        let t = try XCTUnwrap(tip(r, "no_rest"))
        XCTAssertEqual(t["vars"]["n"], 8)
        XCTAssertEqual(t["vars"]["date"], "2026-11-22", "the rest planner's day")
        w.daysWithoutRest = 12
        XCTAssertEqual(Wellbeing.evaluate(w, s)["pillars"]["recovery"]["level"], 2)
    }

    func testFewBreaksAndLateFinishes() throws {
        // 1 break for 7 wins: a small thing to try (level 0), and the week stays healthy.
        let few = Wellbeing.evaluate(week { days in for i in 1..<7 { days[i].breaks = 0 } }, s)
        XCTAssertEqual(try XCTUnwrap(tip(few, "few_breaks"))["level"], 0)
        XCTAssertEqual(few["status"], "healthy")
        // 3 matches that ended late: watch.
        let r = Wellbeing.evaluate(week { $0[1].lateFinishes = 2; $0[2].lateFinishes = 1 }, s)
        XCTAssertEqual(r["pillars"]["recovery"]["level"], 1)
        XCTAssertTrue(codes(r).contains("late_finishes"))
    }

    func testMoodLowDaysAndADrop() {
        let two = Wellbeing.evaluate(week { $0[0].mood = 2; $0[1].mood = 1; $0[2].mood = 3 }, s)
        XCTAssertEqual(two["pillars"]["mood"]["level"], 1)
        XCTAssertEqual(two["pillars"]["mood"]["low_days"], 2)
        XCTAssertEqual(two["pillars"]["mood"]["average"].double, 2)
        let four = Wellbeing.evaluate(week { for i in 0..<4 { $0[i].mood = 2 } }, s)
        XCTAssertEqual(four["pillars"]["mood"]["level"], 2)
        var drop = week { for i in 0..<5 { $0[i].mood = 3 } }
        drop.lastWeekMood = 4.2
        XCTAssertTrue(codes(Wellbeing.evaluate(drop, s)).contains("mood_drop"))
        // No mood logged and too few matches with an energy: the part is unknown and not counted.
        let none = Wellbeing.evaluate(week(), s)
        XCTAssertEqual(none["pillars"]["mood"]["level"], .null)
        XCTAssertEqual(none["status"], "healthy")
    }

    func testLowEnergyAtMatchStart() {
        let r = Wellbeing.evaluate(week { for i in 0..<5 { $0[i].energyAll = 1; $0[i].energyLow = i < 3 ? 1 : 0 } }, s)
        XCTAssertTrue(codes(r).contains("energy_low"), "3 of 5 matches started on low energy")
        XCTAssertEqual(r["pillars"]["mood"]["level"], 1)
    }

    func testTwoWeeksOfLowMoodAsksToTalkToSomeone() {
        var w = week { $0[5].mood = 2; $0[6].mood = 1 }
        w.recentMoods = [2, 1, 2, 3, 2, 1, 2, 2, 4, 2]   // low on 8 of 10 logged days
        let r = Wellbeing.evaluate(w, s)
        XCTAssertEqual(codes(r).first, "support")
        XCTAssertEqual(r["status"], "strained")
        XCTAssertEqual(r["pillars"]["mood"]["support"], true)
        w.recentMoods = [2, 4, 3, 4, 2, 4]
        XCTAssertFalse(codes(Wellbeing.evaluate(w, s)).contains("support"))
    }

    func testSuggestionsComeStrainedFirst() {
        var w = week(shift: 11.2, focus: 0) { $0[0].mood = 2; $0[1].mood = 2 }   // 56 hours of shifts
        w.daysWithoutRest = 8
        let c = codes(Wellbeing.evaluate(w, s))
        XCTAssertEqual(c.first, "hours_high_work")
        XCTAssertLessThan(try XCTUnwrap(c.firstIndex(of: "no_rest")), try XCTUnwrap(c.firstIndex(of: "mood_low")))
    }

    // MARK: The mood command and the read model

    func testMoodCommandUndoReplayAndTheWeek() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-wellbeing-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-24T04:00:00Z")!)   // Monday 20:00
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
        XCTAssertEqual(try arena.currentAppState()["mood_today"], .null)
        let first = try arena.perform("/api/mood", ["value": 4])
        XCTAssertEqual(first["value"], 4)
        XCTAssertNotNil(first["action"]["id"].string, "an undoable action")
        XCTAssertEqual(try arena.currentAppState()["mood_today"], 4)
        let second = try arena.perform("/api/mood", ["value": 2])
        XCTAssertEqual(try arena.currentAppState()["mood_today"], 2, "one mood a day: the last one counts")
        _ = try arena.perform("/api/actions/undo", ["action_id": second["action"]["id"]])
        XCTAssertEqual(try arena.currentAppState()["mood_today"], 4, "undo brings the first one back")
        XCTAssertThrowsError(try arena.perform("/api/mood", ["value": 6]))
        XCTAssertThrowsError(try arena.perform("/api/mood", ["value": 3, "date": "2026-12-01"]), "not a day ahead")
        // A full replay gives the same mood.
        try arena.db.transaction { try arena.resetDerived() }
        try arena.db.run("DELETE FROM meta WHERE key = 'voided_events'")
        try arena.db.run("DELETE FROM processed_events")
        try arena.rebuildDatabase(forceLedger: true)
        XCTAssertEqual(try arena.currentAppState()["mood_today"], 4)

        // The week: Monday to Friday on AM shifts (07:30 to 16:00).
        let days: [JSON] = (0..<5).map { ["date": .string((LocalDay(iso: "2026-11-23")! + $0).iso), "type": "am"] }
        _ = try arena.perform("/api/schedule/week", ["days": .array(days)])
        let w = try arena.wellbeing(nil)
        XCTAssertEqual(w["week_start"], "2026-11-23")
        XCTAssertEqual(w["history"].arrayValue.count, 9, "8 weeks before and this one")
        XCTAssertEqual(w["history"].arrayValue.last?["current"], true)
        XCTAssertEqual(w["pillars"]["mood"]["logged"], 1)
        XCTAssertEqual(w["pillars"]["load"]["work_hours"].double, 42.5)
        XCTAssertEqual(w["pillars"]["mood"]["level"], 0)
        XCTAssertTrue(["healthy", "watch", "strained"].contains(w["status"].stringValue))
        XCTAssertEqual(w["pillars"]["sleep"]["nights"].arrayValue.count, 7, "the night before each day")
        XCTAssertEqual(try arena.wellbeing("2026-11-16")["history"].arrayValue.last?["current"], false)
    }
}
