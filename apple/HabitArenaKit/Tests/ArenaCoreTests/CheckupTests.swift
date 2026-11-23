// A Checkup request that cannot be read saves nothing (November 23, 2026). Before, it wrote the
// Checkup and its +10 CP, then stopped at the first odd plan (Python: test_a_bad_checkup_writes_nothing).
import XCTest
@testable import ArenaCore

final class CheckupTests: XCTestCase {
    func testABadCheckupWritesNothing() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ck-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T17:00:00Z")!)
        let a = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                          clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
        let cid = a.performResponse("/api/champions", ["name": "Deep Learning", "default_duration": 25]).body["champion"]["id"]
        func lines() throws -> Int {
            var n = 0
            let files = (try? FileManager.default.contentsOfDirectory(at: a.folders.events, includingPropertiesForKeys: nil)) ?? []
            for f in files where f.pathExtension == "jsonl" {
                let d = try Data(contentsOf: f)
                n += EventLogReader.lines(d).count
            }
            return n
        }
        let bad: [JSON] = [
            ["champion_plans": ["a", 5]],
            ["champion_plans": "x"],
            ["champion_plans": ["c1": 5]],
            ["champion_plans": [["champion_id": cid, "weekly_goal": "abc"]]],
            ["champion_plans": [["champion_id": cid, "weekly_goal": [3]]]],
            ["week_start": "next monday"],
            ["week_start": "2026-11-16", "capacity": "lots"],
        ]
        XCTAssertGreaterThan(try lines(), 0)
        for body in bad {
            let before = try lines()
            let res = a.performResponse("/api/checkup/submit", body)
            XCTAssertNotEqual(res.status, 200, body.dumps())
            XCTAssertEqual(try lines(), before, "nothing written for \(body.dumps())")
        }
        // A plan for Vitality or with no Champion is skipped, as before, and the rest still saves.
        let ok = a.performResponse("/api/checkup/submit", ["week_start": "2026-11-16", "champion_plans": [
            ["champion_id": "vitality", "weekly_goal": "abc"], ["weekly_goal": "abc"], ["champion_id": cid, "weekly_goal": "4"]]])
        XCTAssertEqual(ok.status, 200, ok.body.dumps())
        let goal = try a.currentAppState()["champions"].arrayValue.first { $0["id"] == cid }?["weekly_goal"]
        XCTAssertEqual(goal, 4)
    }
}
