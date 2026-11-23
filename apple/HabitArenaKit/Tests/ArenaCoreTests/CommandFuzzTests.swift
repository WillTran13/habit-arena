// Commands with odd bodies (November 23, 2026): a Shortcut can send anything. Every command
// answers (200, or an error with a message); none may crash the program, and the state is still
// readable after each. Commands that reach outside the sandbox (settings with folder paths,
// Trello, restore, iCloud) are left out.
import XCTest
@testable import ArenaCore

final class CommandFuzzTests: XCTestCase {
    static let paths = ["/api/actions/redo", "/api/actions/undo", "/api/backup/confirm", "/api/backup/snooze", "/api/busy-days/toggle",
                        "/api/care", "/api/care/log", "/api/care/rest-day", "/api/champions", "/api/champions/update", "/api/checkup/submit",
                        "/api/clash/finish", "/api/clash/start", "/api/codex/propose", "/api/deadlines", "/api/deadlines/complete",
                        "/api/deadlines/steps", "/api/deadlines/update", "/api/matches/cancel", "/api/matches/finish", "/api/matches/pause",
                        "/api/matches/resume", "/api/matches/start", "/api/mood", "/api/nodes/create", "/api/nodes/edit", "/api/nodes/update",
                        "/api/overload/dismiss", "/api/quick-capture", "/api/rest-day/clear", "/api/rest-day/set", "/api/schedule/apply",
                        "/api/schedule/day", "/api/schedule/preview", "/api/schedule/week", "/api/season/recap-seen", "/api/shop/claim",
                        "/api/shop/fund", "/api/shop/wish", "/api/shop/wish/remove", "/api/shop/wish/update", "/api/tasks",
                        "/api/tasks/archive", "/api/tasks/complete", "/api/tasks/main", "/api/tasks/reopen", "/api/tasks/update"]
    static let keys = ["id", "champion_id", "title", "text", "action_type", "value", "date", "due_date", "outcome", "note", "planned_minutes",
                       "duration_minutes", "estimate_matches", "name", "default_duration", "weekly_goal", "mode", "steps", "action_id",
                       "energy", "is_warmup", "task_id", "deadline_id", "state", "price", "amount", "days", "reason", "type", "start", "end",
                       "week", "plans", "size", "complete_task", "blocker_note", "is_victorious", "minutes", "goal",
                       "champion_plans", "week_start", "capacity", "main_quest_id"]

    func testOddBodiesNeverCrash() throws {
        let odd: [JSON] = [.null, .bool(true), .bool(false), .int(0), .int(-7), .int(1_000_000_000_000), .double(3.7), .double(-1e300),
                           .string(""), .string("x"), .string("2026-13-45"), .string("2026-11-21"), .string(String(repeating: "9", count: 40)),
                           .string(String(repeating: "ab", count: 400)), .array([]), .array([.string("a"), .int(2)]), .object(JSONObject())]
        var r = SimulationTests.RNG(97)
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        var now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!)
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("cmdfz-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo), clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
        // A little real data first, so ids sometimes point at something.
        let c = try arena.perform("/api/champions", ["name": "Deep Learning", "default_duration": 25])
        let cid = c["champion"]["id"]
        _ = try arena.perform("/api/quick-capture", ["text": "Read the paper"])
        var counts: [Int: Int] = [:], unreadable = 0
        var internalErrors: [String] = []
        let runs = 600
        for _ in 0..<runs {
            var body = JSONObject()
            for _ in 0..<r.int(0, 4) {
                let k = Self.keys[r.int(0, Self.keys.count - 1)]
                body[k] = r.int(0, 5) == 0 ? (k == "champion_id" ? cid : odd[r.int(0, odd.count - 1)]) : odd[r.int(0, odd.count - 1)]
            }
            let path = Self.paths[r.int(0, Self.paths.count - 1)]
            let res = arena.performResponse(path, .object(body))
            counts[res.status, default: 0] += 1
            if res.status == 500, internalErrors.count < 6 { internalErrors.append("\(path) \(JSON.object(body).dumps()) -> \(res.body["error"].stringValue)") }
            if r.int(0, 9) == 0 {
                now = now.adding(seconds: 60 * r.int(1, 600))
                arena.clock = EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4)
            }
            if (try? arena.currentAppState()) == nil { unreadable += 1 }
        }
        print("SIM command fuzz: \(runs) odd commands; answers \(counts.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")); state unreadable after \(unreadable)")
        for e in internalErrors { print("SIM command fuzz 500: \(e.prefix(300))") }
        XCTAssertEqual(unreadable, 0, "the state must stay readable")
    }
}
