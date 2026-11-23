// Lines a Shortcut or a hand edit could get wrong (November 23, 2026): a rebuild never stops at
// one. The good events around it still count, and a second rebuild is just as calm.
import XCTest
@testable import ArenaCore

final class MalformedLinesTests: XCTestCase {
    static let cases: [(String, String)] = [
        ("time is a number", #"{"event_id": "a", "device": "iphone", "event_type": "care_action_logged", "timestamp": 12345, "data": {"id": "c1", "action_type": "workout_or_run"}}"#),
        ("time is null", #"{"event_id": "b", "device": "iphone", "event_type": "care_action_logged", "timestamp": null, "data": {"id": "c2", "action_type": "workout_or_run"}}"#),
        ("time is words", #"{"event_id": "c", "device": "iphone", "event_type": "care_action_logged", "timestamp": "not a time", "data": {"id": "c3", "action_type": "workout_or_run"}}"#),
        ("data is text", #"{"event_id": "d", "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": "oops"}"#),
        ("data has odd types", #"{"event_id": "e", "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": 5, "action_type": ["x"]}}"#),
        ("id is a list", #"{"event_id": ["weird"], "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {}}"#),
        ("id is a number", #"{"event_id": 42, "device": "iphone", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "c9", "action_type": "workout_or_run"}}"#),
        ("device and type are numbers", #"{"event_id": "g", "device": 7, "event_type": 9, "timestamp": "2026-11-20T10:00:00Z", "data": {}}"#),
        ("unknown type", #"{"event_id": "h", "device": "iphone", "event_type": "no_such_event", "timestamp": "2026-11-20T10:00:00Z", "data": {}}"#),
        ("undo of a list", #"{"event_id": "i", "device": "iphone", "event_type": "action_undone", "timestamp": "2026-11-20T10:00:00Z", "data": {"action_id": ["x"]}}"#),
        ("match with odd fields", #"{"event_id": "j", "device": "iphone", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m1", "duration_minutes": "abc", "start_time": 5}}"#),
        ("deadline with no due date", #"{"event_id": "k", "device": "iphone", "event_type": "deadline_created", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "d1", "champion_id": "vitality", "title": "Essay", "due_date": "", "estimate_matches": 6}}"#),
        ("capacity with a decimal", #"{"event_id": "l", "device": "mac", "event_type": "settings_updated", "timestamp": "2026-11-20T10:00:00Z", "data": {"capacity": 3.7}}"#),
        ("a match of 9e18 minutes, no start", #"{"event_id": "m", "device": "mac", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m9", "champion_id": "vitality", "start_time": {}, "end_time": "2026-11-20T10:00:00Z", "duration_minutes": 9000000000000000000, "planned_minutes": 25, "outcome": "progress"}}"#),
        ("a match of 9e18 minutes", #"{"event_id": "n", "device": "mac", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m8", "champion_id": "vitality", "start_time": "2026-11-20T09:00:00Z", "end_time": "2026-11-20T10:00:00Z", "duration_minutes": 9000000000000000000, "planned_minutes": 9000000000000000000, "outcome": "shipped"}}"#),
        ("a match of minus 9e18 minutes", #"{"event_id": "o", "device": "mac", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m7", "champion_id": "vitality", "end_time": "2026-11-20T10:00:00Z", "duration_minutes": -9000000000000000000, "outcome": "stuck"}}"#),
        ("a huge wish price", #"{"event_id": "p", "device": "mac", "event_type": "wish_added", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "w1", "name": "Tea", "price": 9000000000000000000}}"#),
        ("a backup with a number time and a true date", #"{"event_id": "q", "device": "mac", "event_type": "backup_confirmed", "timestamp": -5, "data": {"id": "bk1", "backup_date": true, "detected": false}}"#),
        ("a backup date that is a list", #"{"event_id": "r", "device": "mac", "event_type": "backup_confirmed", "timestamp": "2026-11-19T18:00:00Z", "data": {"id": "bk2", "backup_date": ["a"]}}"#),
        ("a weekly goal that is a bad date",
         #"{"event_id": "s1", "device": "mac", "event_type": "champion_created", "timestamp": "2026-11-02T15:00:00Z", "data": {"id": "c1", "name": "Essay", "weekly_goal": 3}}"#
         + "\n" + #"{"event_id": "s2", "device": "mac", "event_type": "champion_updated", "timestamp": "2026-11-03T15:00:00Z", "data": {"id": "c1", "weekly_goal": "2026-13-45"}}"#),
        ("a checkup week that is words", #"{"event_id": "t", "device": "mac", "event_type": "checkup_completed", "timestamp": "2026-11-18T18:04:00Z", "data": {"id": "ck1", "week_start": "x", "change_note": "start at 8"}}"#),
        ("an action whose words are a number", #"{"event_id": "u", "device": "mac", "event_type": "action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "act_x", "kind": "care", "vars": 9000000000000000000, "at": -5}}"#),
        ("an action whose words are a list", #"{"event_id": "v", "device": "mac", "event_type": "action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "act_y", "kind": "wish_added", "vars": ["a"]}}"#),
        ("two matches of 9e18 minutes, with a start",
         #"{"event_id": "w1", "device": "mac", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m_w1", "champion_id": "vitality", "start_time": "2026-11-20T09:00:00Z", "end_time": "2026-11-20T10:00:00Z", "duration_minutes": 9000000000000000000, "outcome": "progress"}}"#
         + "\n" + #"{"event_id": "w2", "device": "mac", "event_type": "match_finished", "timestamp": "2026-11-20T11:00:00Z", "data": {"id": "m_w2", "champion_id": "vitality", "start_time": "2026-11-20T10:30:00Z", "end_time": "2026-11-20T11:00:00Z", "duration_minutes": 9000000000000000000, "outcome": "progress"}}"#),
        ("two claims and two funds of 9e18 Embers", [
            #"{"event_id": "x1", "device": "mac", "event_type": "wish_added", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "w_x1", "name": "Tea", "price": 20}}"#,
            #"{"event_id": "x2", "device": "mac", "event_type": "wish_added", "timestamp": "2026-11-20T10:00:01Z", "data": {"id": "w_x2", "name": "Book", "price": 30}}"#,
            #"{"event_id": "x3", "device": "mac", "event_type": "wish_claimed", "timestamp": "2026-11-20T11:00:00Z", "data": {"id": "w_x1", "price": 9000000000000000000}}"#,
            #"{"event_id": "x4", "device": "mac", "event_type": "wish_claimed", "timestamp": "2026-11-20T11:00:01Z", "data": {"id": "w_x2", "price": 9000000000000000000}}"#,
            #"{"event_id": "x5", "device": "mac", "event_type": "project_funded", "timestamp": "2026-11-20T12:00:00Z", "data": {"id": "f1", "project_id": "p1", "amount": 9000000000000000000}}"#,
            #"{"event_id": "x6", "device": "mac", "event_type": "project_funded", "timestamp": "2026-11-20T12:00:01Z", "data": {"id": "f2", "project_id": "p1", "amount": 9000000000000000000}}"#,
        ].joined(separator: "\n")),
    ]

    func testARebuildNeverStopsAtAMalformedLine() throws {
        let good = #"{"event_id": "ok", "device": "mac", "event_type": "care_action_logged", "timestamp": "2026-11-20T09:00:00Z", "data": {"id": "c0", "action_type": "workout_or_run"}}"#
        var stopped: [String] = []
        for (name, line) in Self.cases {
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("bad-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: home) }
            let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                                  clock: EngineClock(timeZone: TimeZone(identifier: "America/Los_Angeles")!,
                                                     fixedNow: Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!), dayStartHour: 4))
            let dir = try arena.folders.ensure(arena.folders.events)
            try (good + "\n" + line + "\n").write(to: dir.appendingPathComponent("iphone.jsonl"), atomically: true, encoding: .utf8)
            do {
                _ = try arena.currentAppState()
                _ = try arena.rebuildDatabase(forceLedger: true)
                let kept = try arena.db.row("SELECT id FROM care_actions WHERE id = 'c0'")
                if kept == nil { stopped.append("\(name): the good event was lost") }
            } catch {
                stopped.append("\(name): \(error)")
            }
        }
        print("SIM malformed lines: \(Self.cases.count) kinds, stopped at \(stopped.count)")
        XCTAssertTrue(stopped.isEmpty, "\(stopped)")
    }

    /// Real lines from the contract cases, each with one to three fields swapped for an odd value
    /// (a list, an object, true, a huge number, a bad date...). After each, a rebuild and a full
    /// state read: nothing may stop, and nothing may crash the process.
    func testFuzzedLinesNeverStopTheEngine() throws {
        let cases = SwitchTests.repo.appendingPathComponent("contract/cases")
        var seeds: [JSON] = []
        if let walker = FileManager.default.enumerator(at: cases, includingPropertiesForKeys: nil) {
            for case let u as URL in walker where u.pathExtension == "jsonl" {
                if let d = try? Data(contentsOf: u) { seeds += EventLogReader.lines(d).compactMap { try? JSON.parse($0) }.filter { $0.object != nil } }
            }
        }
        XCTAssertGreaterThan(seeds.count, 100)
        seeds += try Self.sessionEvents()
        let odd: [JSON] = [.null, .bool(true), .int(0), .int(-5), .double(3.7), .string(""), .string("x"), .string("2026-13-45"),
                           .array([]), .array([.string("a")]), .object(JSONObject()), .int(1_000_000_000_000), .string(String(repeating: "9", count: 40)),
                           .int(9_000_000_000_000_000_000), .string("9000000000000000000"), .int(-9_000_000_000_000_000_000), .double(8.9e18)]
        var r = SimulationTests.RNG(31)
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!)
        let history = seeds.prefix(200).map { $0.dumps() }.joined(separator: "\n")
        var stops: [String] = []
        let runs = 150
        for n in 0..<runs {
            var ev = seeds[r.int(0, seeds.count - 1)]
            ev["event_id"] = .string("fz\(n)")
            var data = ev["data"].object ?? JSONObject()
            let keys = data.keys.isEmpty ? ["id"] : Array(data.keys)
            for _ in 0..<r.int(1, 3) {
                let k = r.int(0, keys.count + 1)
                let v = odd[r.int(0, odd.count - 1)]
                if k == keys.count { ev["timestamp"] = v } else if k == keys.count + 1 { ev["device"] = v } else { data[keys[k]] = v }
            }
            ev["data"] = .object(data)
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("fz-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: home) }
            let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                                  clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
            let dir = try arena.folders.ensure(arena.folders.events)
            try (history + "\n" + ev.dumps() + "\n").write(to: dir.appendingPathComponent("mac.jsonl"), atomically: true, encoding: .utf8)
            do { _ = try arena.currentAppState() } catch { stops.append("\(ev["event_type"].stringValue): \(error)") }
        }
        print("SIM fuzzed lines: \(runs) odd lines, \(stops.count) stops")
        XCTAssertTrue(stops.isEmpty, "\(stops.prefix(5))")
    }

    /// The same odd values inside a whole case history (the line is changed in place, or added a
    /// second time), and then every page reads: shop, schedule, deadlines, recap, stats, unlocks,
    /// seasons, year, champion pages, summary, campaign. A page that throws counts as a stop.
    func testFuzzedLinesNeverStopAnyPage() throws {
        let cases = SwitchTests.repo.appendingPathComponent("contract/cases")
        var files: [[JSON]] = []
        if let walker = FileManager.default.enumerator(at: cases, includingPropertiesForKeys: nil) {
            for case let u as URL in walker where u.pathExtension == "jsonl" {
                guard let d = try? Data(contentsOf: u) else { continue }
                let evs = EventLogReader.lines(d).compactMap { try? JSON.parse($0) }.filter { $0.object != nil }
                if !evs.isEmpty { files.append(evs) }
            }
        }
        files.append(try Self.sessionEvents())
        XCTAssertGreaterThan(files.count, 5)
        let odd: [JSON] = [.null, .bool(true), .int(0), .int(-5), .double(3.7), .string(""), .string("x"), .string("2026-13-45"),
                           .array([]), .array([.string("a")]), .object(JSONObject()), .int(1_000_000_000_000), .string(String(repeating: "9", count: 40)),
                           .int(9_000_000_000_000_000_000), .string("9000000000000000000"), .int(-9_000_000_000_000_000_000), .double(8.9e18)]
        var r = SimulationTests.RNG(47)
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-20T18:00:00Z")!)
        var stops: [String] = []
        var reads = 0
        let runs = 150
        for n in 0..<runs {
            var evs = Array(files[r.int(0, files.count - 1)].prefix(400))
            let i = r.int(0, evs.count - 1)
            var ev = evs[i]
            var data = ev["data"].object ?? JSONObject()
            let keys = data.keys.isEmpty ? ["id"] : Array(data.keys)
            for _ in 0..<r.int(1, 3) {
                let k = r.int(0, keys.count)
                let v = odd[r.int(0, odd.count - 1)]
                if k == keys.count { ev["timestamp"] = v } else { data[keys[k]] = v }
            }
            ev["data"] = .object(data)
            if r.int(0, 1) == 0 { evs[i] = ev } else { ev["event_id"] = .string("fz\(n)"); evs.append(ev) }
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("fzp-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: home) }
            let a = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
            let dir = try a.folders.ensure(a.folders.events)
            try (evs.map { $0.dumps() }.joined(separator: "\n") + "\n").write(to: dir.appendingPathComponent("mac.jsonl"), atomically: true, encoding: .utf8)
            var page = "state"
            do {
                let state = try a.currentAppState()
                let season = state["season"]
                var pages: [(String, () throws -> Any)] = [
                    ("shop", { try a.shop() }), ("schedule", { try a.schedule(nil) }), ("deadlines", { try a.deadlinesSummary() }),
                    ("recap", { try a.weeklyRecap() }), ("unlocks", { try a.unlocksStatus() }), ("season history", { try a.seasonHistory() }),
                    ("season recap", { try a.seasonRecapView(season["number"].int ?? 1, season["year"].int ?? a.today.year) }),
                    ("year", { try a.yearWrappedView(a.today.year) }), ("summary", { try a.summaryJSON() }),
                    ("campaign", { try a.campaign(a.campaignToday) }),
                ]
                for p in ["week", "month", "season", "year", "all"] { pages.append(("stats \(p)", { try a.statsSummary(period: p) })) }
                for c in state["champions"].arrayValue.prefix(4) {
                    let cid = c["id"].stringValue
                    pages.append(("champion page", { try a.championProfile(cid) as Any }))
                    pages.append(("champion stats", { try a.statsSummary(period: "season", championID: cid) }))
                }
                for (name, read) in pages { page = name; _ = try read(); reads += 1 }
            } catch {
                stops.append("\(page) after an odd \(ev["event_type"].stringValue): \(error) | \(ev.dumps().prefix(220))")
            }
        }
        print("SIM fuzzed pages: \(runs) case histories with one odd line, \(reads) page reads, \(stops.count) stops")
        for s in stops.prefix(8) { print("SIM fuzzed page stop: \(s)") }
        XCTAssertTrue(stops.isEmpty, "\(stops.prefix(5))")
    }

    /// The events of a short session through the real commands, for the kinds of line the contract
    /// cases do not hold (a match started and canceled, deadlines edited and done, quests edited
    /// and reopened, a Clash, wishes, a week of shifts, busy days, the Checkup).
    static func sessionEvents() throws -> [JSON] {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("seed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        var now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T17:00:00Z")!)
        let a = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo), clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
        func at(_ minutes: Int) { now = now.adding(seconds: minutes * 60); a.clock = EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4) }
        let cid = a.performResponse("/api/champions", ["name": "Deep Learning", "default_duration": 25]).body["champion"]["id"]
        _ = a.performResponse("/api/champions/update", ["id": cid, "weekly_goal": 5, "name": "Deep Learning 2"])
        _ = a.performResponse("/api/matches/start", ["champion_id": cid, "planned_minutes": 25]); at(3)
        _ = a.performResponse("/api/matches/cancel"); at(5)
        _ = a.performResponse("/api/matches/start", ["champion_id": cid, "planned_minutes": 25]); at(10)
        _ = a.performResponse("/api/matches/pause"); at(5)
        _ = a.performResponse("/api/matches/resume"); at(20)
        _ = a.performResponse("/api/matches/finish", ["outcome": "shipped", "note": "done"]); at(5)
        let t = a.performResponse("/api/tasks", ["title": "Read", "champion_id": cid]).body["task"]["id"]
        _ = a.performResponse("/api/tasks/update", ["id": t, "title": "Read the paper"])
        _ = a.performResponse("/api/tasks/complete", ["id": t])
        _ = a.performResponse("/api/tasks/reopen", ["id": t])
        let d = a.performResponse("/api/deadlines", ["title": "Essay", "champion_id": cid, "due_date": "2026-11-30", "estimate_matches": 4]).body["deadline_id"]
        _ = a.performResponse("/api/deadlines/update", ["id": d, "due_date": "2026-12-02"])
        _ = a.performResponse("/api/deadlines/steps", ["id": d, "steps": ["Outline", "Draft"]])
        _ = a.performResponse("/api/clash/start", ["deadline_id": d])
        _ = a.performResponse("/api/clash/finish", ["is_victorious": true])
        _ = a.performResponse("/api/deadlines/complete", ["id": d])
        let w = a.performResponse("/api/shop/wish", ["name": "Tea", "price": 20]).body
        _ = a.performResponse("/api/shop/wish/update", ["id": w["wish"]["id"], "price": 25])
        _ = a.performResponse("/api/busy-days/toggle", ["date": "2026-11-25", "reason": "Exam"])
        _ = a.performResponse("/api/busy-days/toggle", ["date": "2026-11-25"])
        _ = a.performResponse("/api/rest-day/set", ["date": "2026-11-26"])
        _ = a.performResponse("/api/schedule/week", ["week": "2026-11-23", "days": [["date": "2026-11-23", "type": "am"], ["date": "2026-11-24", "type": "pm"]]])
        _ = a.performResponse("/api/mood", ["value": 4])
        _ = a.performResponse("/api/checkup/submit", ["plans": []])
        _ = a.performResponse("/api/backup/confirm")
        var out: [JSON] = []
        for n in ((try? FileManager.default.contentsOfDirectory(atPath: a.folders.events.path)) ?? []) where n.hasSuffix(".jsonl") {
            if let data = try? Data(contentsOf: a.folders.events.appendingPathComponent(n)) {
                out += EventLogReader.lines(data).compactMap { try? JSON.parse($0) }.filter { $0.object != nil }
            }
        }
        return out
    }
}
