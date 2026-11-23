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
        var halfWrites: [String] = []   // a command that failed but wrote a line
        func lines() -> Int {
            let files = (try? FileManager.default.contentsOfDirectory(at: arena.folders.events, includingPropertiesForKeys: nil)) ?? []
            return files.filter { $0.pathExtension == "jsonl" }.reduce(0) { n, f in n + ((try? Data(contentsOf: f)).map { EventLogReader.lines($0).count } ?? 0) }
        }
        let runs = 600
        for _ in 0..<runs {
            var body = JSONObject()
            for _ in 0..<r.int(0, 4) {
                let k = Self.keys[r.int(0, Self.keys.count - 1)]
                body[k] = r.int(0, 5) == 0 ? (k == "champion_id" ? cid : odd[r.int(0, odd.count - 1)]) : odd[r.int(0, odd.count - 1)]
            }
            let path = Self.paths[r.int(0, Self.paths.count - 1)]
            let before = lines()
            let res = arena.performResponse(path, .object(body))
            counts[res.status, default: 0] += 1
            if res.status != 200, lines() != before, halfWrites.count < 12 {
                halfWrites.append("\(path) \(JSON.object(body).dumps().prefix(160)) -> \(res.status) \(res.body["error"].stringValue.prefix(100))")
            }
            if res.status == 500, internalErrors.count < 6 { internalErrors.append("\(path) \(JSON.object(body).dumps()) -> \(res.body["error"].stringValue)") }
            if r.int(0, 9) == 0 {
                now = now.adding(seconds: 60 * r.int(1, 600))
                arena.clock = EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4)
            }
            if (try? arena.currentAppState()) == nil { unreadable += 1 }
        }
        print("SIM command fuzz: \(runs) odd commands; answers \(counts.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")); state unreadable after \(unreadable)")
        for e in internalErrors { print("SIM command fuzz 500: \(e.prefix(300))") }
        print("SIM command fuzz: \(halfWrites.count) failed commands that wrote a line")
        for h in halfWrites { print("SIM command fuzz half write: \(h)") }
        XCTAssertTrue(halfWrites.isEmpty, "a command that fails must write nothing")
        XCTAssertEqual(unreadable, 0, "the state must stay readable")
    }

    /// A list, an object, a number or true as an id: refused before any line is written (Python:
    /// test_an_id_that_is_not_text_writes_nothing). Before November 23, 2026 /api/tasks/update and
    /// /api/deadlines/update wrote the line first, then the database refused the id with a 500.
    func testAnIDThatIsNotTextWritesNothing() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ids-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let a = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                          clock: EngineClock(timeZone: TimeZone(identifier: "America/Los_Angeles")!,
                                             fixedNow: Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!), dayStartHour: 4))
        _ = try a.perform("/api/champions", ["name": "Deep Learning", "default_duration": 25])
        func lines() throws -> Int {
            var n = 0
            for f in try FileManager.default.contentsOfDirectory(at: a.folders.events, includingPropertiesForKeys: nil) where f.pathExtension == "jsonl" {
                let d = try Data(contentsOf: f)
                n += EventLogReader.lines(d).count
            }
            return n
        }
        let cases: [(String, JSON)] = [("/api/tasks/complete", ["id": ["a", 2]]), ("/api/tasks/archive", ["id": ["a": 1]]),
                                       ("/api/tasks/main", ["id": 5]), ("/api/tasks/update", ["id": ["a", 2], "title": "x"]),
                                       ("/api/deadlines/complete", ["id": true]), ("/api/deadlines/update", ["id": ["a"]]),
                                       ("/api/actions/undo", ["action_id": ["x"]]), ("/api/clash/start", ["deadline_id": []]),
                                       ("/api/matches/start", ["champion_id": [1]])]
        for (path, body) in cases {
            let before = try lines()
            let res = a.performResponse(path, body)
            XCTAssertEqual(res.status, 400, "\(path): \(res.body.dumps())")
            XCTAssertEqual(res.body["code"], "bad_request", path)
            XCTAssertEqual(try lines(), before, "nothing written for \(path)")
        }
        // null still passes to the command as before.
        XCTAssertTrue(a.performResponse("/api/tasks/complete", ["id": .null]).body["error"].stringValue.contains("task id"))
    }
}
