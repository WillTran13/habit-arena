// The All-Being Insider's facts (Insider.swift, November 30, 2026): the app counts, the model only
// explains. The facts are pure, so most tests build four weeks by hand; the last one runs the read
// model on a sandbox.
import XCTest
@testable import ArenaCore

final class InsiderTests: XCTestCase {
    let s = InsiderSettings()
    let today = LocalDay(iso: "2026-11-30")!   // a Monday; the window starts Tuesday, November 3
    var from: LocalDay { today - 27 }
    func day(_ iso: String) -> LocalDay { LocalDay(iso: iso)! }
    func input() -> InsiderInput { InsiderInput(today: today, from: from) }
    func match(_ d: LocalDay, _ h: Int, _ minutes: Int = 60, _ outcome: String = "shipped", champion: String = "Reading") -> InsiderMatch {
        InsiderMatch(day: d, start: WallTime(day: d, hour: h, minute: 0), minutes: minutes, outcome: outcome, win: true, champion: champion)
    }
    func codes(_ r: InsiderResult) -> [String] { r.facts.map(\.code) }
    func fact(_ r: InsiderResult, _ code: String) throws -> InsiderFact { try XCTUnwrap(r.facts.first { $0.code == code }, code) }
    let tuesdays = ["2026-11-03", "2026-11-10", "2026-11-17", "2026-11-24"]
    let thursdays = ["2026-11-05", "2026-11-12", "2026-11-19", "2026-11-26"]

    func testTooFewWinsSaysSo() {
        var x = input()
        x.matches = (1...3).map { match(today - $0, 19) }
        let r = Insider.evaluate(x, s)
        XCTAssertEqual(codes(r), ["total", "not_enough"])
        XCTAssertEqual(r.facts.map(\.id), ["F1", "F2"])
        XCTAssertFalse(r.enough)
        XCTAssertEqual(r.facts[0].vars["hours"], "3.0")
        XCTAssertEqual(r.facts[1].vars["need"], "5")
    }

    func testPeakWindowBestDaysAndTheWeakDay() throws {
        var x = input()
        for (i, d) in (tuesdays + thursdays).enumerated() { x.matches.append(match(day(d), 19, 60, i < 6 ? "shipped" : "progress")) }
        x.matches += [match(day("2026-11-14"), 9, 60, "progress"), match(day("2026-11-21"), 9, 60, "progress")]
        let r = Insider.evaluate(x, s)
        XCTAssertTrue(r.enough)
        XCTAssertEqual(r.facts[0].vars, ["hours": "10.0", "matches": "10", "shipped": "60", "active": "10", "days": "28", "weeks": "4"])
        let peak = try fact(r, "peak_span")
        XCTAssertEqual([peak.vars["start"], peak.vars["end"], peak.vars["hours"], peak.vars["share"], peak.vars["shipped"]],
                       ["19:00", "20:00", "8.0", "80", "75"], "the empty hours around it are trimmed")
        let best = try fact(r, "best_days")
        XCTAssertEqual([best.vars["day1"], best.vars["h1"], best.vars["day2"], best.vars["h2"]], ["Tuesday", "4.0", "Thursday", "4.0"])
        XCTAssertEqual(try fact(r, "weak_day").vars["day"], "Monday", "no focus on 3 free Mondays")
        XCTAssertEqual(r.heat[1][19], 240, "Tuesday 19:00, four hours")
        XCTAssertEqual(r.heat[5][9], 120)
        XCTAssertEqual(codes(r), ["total", "peak_span", "best_days", "weak_day"])
    }

    func testPrimeHoursUnusedAndALateStart() throws {
        var x = input()
        var d = from
        while d <= today {
            var info = InsiderDay(date: d)
            info.type = "off"; info.isSet = true; info.primeStart = 9 * 60; info.primeEnd = 12 * 60
            x.days[d] = info
            d = d + 1
        }
        x.matches = (1...6).map { match(today - $0 * 2, 14) }
        let r = Insider.evaluate(x, s)
        let late = try fact(r, "late_start")
        XCTAssertEqual([late.vars["type"], late.vars["avg"], late.vars["prime"], late.vars["hours"], late.vars["days"]], ["off", "14:00", "09:00", "5.0", "6"])
        let prime = try fact(r, "prime_use")
        XCTAssertEqual([prime.vars["pct"], prime.vars["used"], prime.vars["unused"], prime.vars["days"]], ["0", "0", "27", "27"])
        XCTAssertEqual(prime.tone, "watch")
        XCTAssertEqual(try fact(r, "idle_off_days").vars, ["n": "21", "of": "27", "weeks": "4"])
        XCTAssertLessThan(codes(r).firstIndex(of: "late_start")!, codes(r).firstIndex(of: "prime_use")!)
    }

    func testGoalsQuestsAndDeadlines() throws {
        var x = input()
        x.matches = (1...5).map { match(today - $0, 19) }
        let weeks = ["2026-11-02", "2026-11-09", "2026-11-16", "2026-11-23"].map(day)
        for (i, w) in weeks.enumerated() {
            x.weeks.append(InsiderWeek(champion: "Reading", weekStart: w, goal: 3, wins: [1, 3, 1, 1][i], met: i == 1))
            x.weeks.append(InsiderWeek(champion: "Gym", weekStart: w, goal: 2, wins: 2, met: true))
            x.weeks.append(InsiderWeek(champion: "Benched", weekStart: w, goal: 0, wins: 0, met: false, frozen: true))
        }
        x.quests = [
            InsiderQuest(title: "Write the essay outline", due: today - 5),
            InsiderQuest(title: "Email the advisor", due: today - 2),
            InsiderQuest(title: "Future", due: today + 3),
            InsiderQuest(title: "Late one", due: day("2026-11-10"), done: day("2026-11-12")),
            InsiderQuest(title: "Late two", due: day("2026-11-15"), done: day("2026-11-20")),
            InsiderQuest(title: "On time", due: day("2026-11-20"), done: day("2026-11-19")),
        ]
        x.deadlines = [(title: "Thesis draft", status: "late"), (title: "Taxes", status: "ok")]
        let r = Insider.evaluate(x, s)
        XCTAssertEqual(try fact(r, "goal_missed").vars, ["name": "Reading", "met": "1", "of": "4", "avg": "1.5", "goal": "3", "weeks": "4"])
        XCTAssertEqual(try fact(r, "goal_steady").vars["name"], "Gym")
        XCTAssertEqual(r.facts.filter { $0.code == "goal_missed" }.count, 1, "Gym met every week; a frozen week never counts")
        XCTAssertEqual(try fact(r, "overdue").vars, ["n": "2", "title": "Write the essay outline", "days": "5", "weeks": "4"])
        XCTAssertEqual(try fact(r, "done_late").vars, ["n": "2", "of": "3", "weeks": "4"])
        XCTAssertEqual(try fact(r, "deadline_late").vars["title"], "Thesis draft")
        XCTAssertFalse(codes(r).contains("deadline_tight"))
        XCTAssertLessThan(codes(r).firstIndex(of: "deadline_late")!, codes(r).firstIndex(of: "overdue")!, "a late deadline first")
    }

    func testCancelsStuckAndLateNights() throws {
        var x = input()
        x.cancels = (1...3).map { (day: today - $0, at: WallTime(day: today - $0, hour: 23, minute: 15)) }
        var a = match(today - 4, 15, 30, "stuck", champion: "Thesis")
        a.blocker = "Old note"
        var b = match(today - 3, 15, 30, "stuck", champion: "Thesis")
        b.blocker = "  Could not find the dataset for the second chapter, so I stopped and read papers instead  "
        x.matches = [a, b, match(today - 2, 23), match(today - 5, 23), match(today - 6, 10, 60, "progress", champion: "Gym")]
        let r = Insider.evaluate(x, s)
        XCTAssertEqual(try fact(r, "canceled").vars, ["n": "3", "start": "21:00", "end": "00:00", "late": "3", "weeks": "4"])
        let stuck = try fact(r, "stuck")
        XCTAssertEqual(stuck.vars["name"], "Thesis")
        XCTAssertEqual(stuck.vars["n"], "2")
        XCTAssertLessThanOrEqual(stuck.vars["note"]!.count, 80, "the latest note, trimmed to 80 characters")
        XCTAssertTrue(stuck.vars["note"]!.hasSuffix("…"))
        XCTAssertTrue(stuck.vars["note"]!.hasPrefix("Could not find the dataset"))
        XCTAssertEqual(try fact(r, "late_nights").vars, ["n": "2", "days": "2", "hour": "23:00", "weeks": "4"])
    }

    func testFactsAreCappedAndNumbered() throws {
        var x = input()
        x.matches = (1...6).map { match(today - $0, 23) }
        x.quests = [InsiderQuest(title: "Old", due: today - 9)]
        x.deadlines = [(title: "A", status: "tight")]
        x.cancels = [(day: today - 1, at: WallTime(day: today - 1, hour: 23, minute: 0)), (day: today - 2, at: WallTime(day: today - 2, hour: 23, minute: 0))]
        var few = s
        few.maxFacts = 4
        let r = Insider.evaluate(x, few)
        XCTAssertEqual(r.facts.count, 4)
        XCTAssertEqual(r.facts.map(\.id), ["F1", "F2", "F3", "F4"])
        XCTAssertEqual(r.facts.first?.code, "total")
        XCTAssertEqual(codes(r)[1], "peak_span")
        XCTAssertEqual(try fact(r, "overdue_one").vars["title"], "Old")
    }

    // MARK: The read model

    func testTheFactSheetOnASandbox() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-insider-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-30T20:00:00Z")!)
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
        _ = try arena.perform("/api/champions", ["name": "Reading", "role": "School"])
        let f = try arena.insiderFacts()
        XCTAssertEqual(f["from"], "2026-11-03")
        XCTAssertEqual(f["to"], "2026-11-30")
        XCTAssertEqual(f["enough"], false)
        XCTAssertEqual(f["facts"].arrayValue.map { $0["code"].stringValue }, ["total", "not_enough"])
        XCTAssertEqual(f["heat"].arrayValue.count, 7)
        XCTAssertEqual(f["heat"][0].arrayValue.count, 24)
        XCTAssertEqual(f["champions"].arrayValue.map(\.stringValue), ["Reading"])
        let lines = f["lines"].stringValue
        XCTAssertTrue(lines.hasPrefix("F1: "), lines)
        XCTAssertFalse(lines.contains("{"), "every placeholder is filled: \(lines)")
        XCTAssertFalse(lines.contains("insider.facts"), "every fact has its words: \(lines)")
    }
}
