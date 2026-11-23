// The deadline forecast and the what-if check (DeadlinePlan.swift, asked for on November 22,
// 2026), and splitting a deadline into steps. The planner is pure, so the first tests build the
// days by hand; the last one runs the read model and the commands on a sandbox.
import XCTest
@testable import ArenaCore

final class DeadlinePlanTests: XCTestCase {
    let monday = LocalDay(iso: "2026-11-23")!

    /// Room for deadline matches, in hours, from Monday on.
    func room(_ hours: [Double]) -> [LocalDay: Double] {
        Dictionary(uniqueKeysWithValues: hours.enumerated().map { (monday + $0.offset, $0.element) })
    }

    func load(_ id: String, due: Int, hours: Double) -> DeadlineLoad {
        DeadlineLoad(id: id, title: id.uppercased(), due: monday + due, planEnd: monday + due - 1, hours: hours, matchHours: 0.5)
    }

    func testEarliestDeadlineFirstFinishesBoth() {
        // A is due Wednesday and needs 3 hours; B is due Friday and needs 4; 2 hours a day.
        let f = DeadlinePlanner.allocate([load("b", due: 4, hours: 4), load("a", due: 2, hours: 3)], room: room([2, 2, 2, 2, 2]), from: monday)
        XCTAssertEqual(f["a"]?.status, "ok")
        XCTAssertEqual(f["a"]?.finish, monday + 1)
        XCTAssertEqual(f["b"]?.status, "ok")
        XCTAssertEqual(f["b"]?.finish, monday + 3)
    }

    func testLatestStartsWorkBackFromThePlanEnds() {
        // B (plan end Thursday) takes Thursday and Wednesday; A (plan end Tuesday) Tuesday and Monday.
        let starts = DeadlinePlanner.latestStarts([load("a", due: 2, hours: 3), load("b", due: 4, hours: 4)], room: room([2, 2, 2, 2, 2]), from: monday)
        XCTAssertEqual(starts["a"], monday)
        XCTAssertEqual(starts["b"], monday + 2)
        // Too much to fit by the plan end: no latest start.
        XCTAssertNil(DeadlinePlanner.latestStarts([load("a", due: 2, hours: 5)], room: room([2, 2, 2]), from: monday)["a"])
    }

    func testARestDayCanMakeADeadlineTightOrLate() {
        let a = load("a", due: 2, hours: 3)
        let tight = DeadlinePlanner.allocate([a], room: room([0, 2, 2]), from: monday)
        XCTAssertEqual(tight["a"]?.status, "tight", "it finishes only on the due day")
        let late = DeadlinePlanner.allocate([a], room: room([0, 0, 2]), from: monday)
        XCTAssertEqual(late["a"]?.status, "late")
        XCTAssertEqual(late["a"]?.shortHours ?? 0, 1, accuracy: 1e-9)
    }

    func testNothingLeftIsOkAndOverdueIsLate() {
        let f = DeadlinePlanner.allocate([load("d", due: 3, hours: 0), load("o", due: -1, hours: 1)], room: room([2, 2, 2, 2]), from: monday)
        XCTAssertEqual(f["d"]?.status, "ok")
        XCTAssertEqual(f["o"]?.status, "late")
    }

    func testTheForecastTheWhatIfCheckAndSteps() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-dlplan-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T18:00:00Z")!)   // Monday 10:00
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
        let limit = arena.rules.limits["daily_focus_hours_limit"].double ?? 4
        let c = try arena.perform("/api/champions", ["name": "Deep Learning", "default_duration": 60])
        let cid = c["champion"]["id"]
        // Due Thursday; 2.5 days of matches at the daily limit: Monday, Tuesday and half of Wednesday.
        let est = Int(2.5 * limit)
        let made = try arena.perform("/api/deadlines", ["champion_id": cid, "title": "Assignment 3", "due_date": "2026-11-26", "estimate_matches": .int(est)])
        let did = try XCTUnwrap(made["deadline_id"].string)
        _ = try arena.perform("/api/busy-days/toggle", ["date": "2026-11-28", "reason": "Exam"])

        let plan = try arena.deadlinePlan()
        let d = try XCTUnwrap(plan["deadlines"].arrayValue.first)
        XCTAssertEqual(d["status"], "ok")
        XCTAssertEqual(d["finish"], "2026-11-25")
        XCTAssertEqual(d["spare_days"], 1)
        XCTAssertEqual(d["latest_start"], "2026-11-23", "10 hours by Wednesday at 4 a day: start today")
        let days = plan["days"].arrayValue
        XCTAssertEqual(days.count, 14)
        func rating(_ iso: String) -> String { days.first { $0["date"].stringValue == iso }?["rating"].stringValue ?? "" }
        XCTAssertEqual(rating("2026-11-23"), "tight", "resting today pushes the finish to the due day")
        XCTAssertEqual(rating("2026-11-26"), "safe", "after the work is done")
        XCTAssertEqual(rating("2026-11-28"), "busy")
        XCTAssertEqual(days.first { $0["date"].stringValue == "2026-11-23" }?["worst"]["title"], "Assignment 3")
        // Try a rest day and a later due date.
        XCTAssertEqual(try arena.deadlinePlan(rest: ["2026-11-23"])["deadlines"][0]["status"], "tight")
        let later = try arena.deadlinePlan(due: [did: "2026-11-30"])["deadlines"][0]
        XCTAssertEqual(later["status"], "ok")
        XCTAssertEqual(later["due"], "2026-11-30")

        // Split into steps: three quests, due before the plan end, in order, one undo for all.
        let steps = try arena.perform("/api/deadlines/steps", ["id": .string(did), "steps": ["Read the paper", "Write the code", " ", "Write the report"]])
        XCTAssertEqual(steps["tasks"].arrayValue.count, 3, "an empty line is skipped")
        XCTAssertEqual(steps["tasks"].arrayValue.map { $0["due_date"].stringValue }, ["2026-11-24", "2026-11-24", "2026-11-25"])
        var quests = try arena.deadlinesSummary().first?["step_quests"].arrayValue ?? []
        XCTAssertEqual(quests.map { $0["title"].stringValue }, ["Read the paper", "Write the code", "Write the report"])
        _ = try arena.perform("/api/tasks/complete", ["id": quests[0]["id"]])
        quests = try arena.deadlinesSummary().first?["step_quests"].arrayValue ?? []
        XCTAssertEqual(quests[0]["is_done"], true)
        XCTAssertThrowsError(try arena.perform("/api/deadlines/steps", ["id": .string(did), "steps": ["", " "]]))
        _ = try arena.perform("/api/actions/undo", ["action_id": steps["action"]["id"]])
        XCTAssertTrue(try arena.deadlinesSummary().first?["step_quests"].arrayValue.isEmpty ?? false, "undo removes every step")
        XCTAssertFalse(try arena.currentAppState()["open_tasks"].arrayValue.contains { $0["title"] == "Write the code" })
    }
}
