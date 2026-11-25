// Rank revamp (docs/RANK_REVAMP.md, November 2026): session LP, the preset ladders, the
// stretch goal at match start, and a schema change that keeps the frozen recaps.
// The numbers match tests/test_rank_revamp.py (Python is the answer key).
import XCTest
@testable import ArenaCore

final class RankRevampTests: XCTestCase {
    var home: URL!
    var arena: Arena!
    let zone = TimeZone(identifier: "America/Los_Angeles")!
    /// Monday November 23, 2026, 10:00 in Los Angeles.
    let start = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T18:00:00Z")!)

    func make() throws -> Arena {
        try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                  clock: EngineClock(timeZone: zone, fixedNow: start, dayStartHour: 4))
    }

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-rank-\(UUID().uuidString)", isDirectory: true)
        arena = try make()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: home) }

    func testSessionLPTable() {
        let cases: [(Int, String, Bool, Int)] = [
            (25, "progress", false, 25), (50, "progress", false, 50), (90, "progress", true, 113),
            (90, "shipped", false, 158), (120, "progress", false, 105), (180, "progress", false, 135),
            (240, "progress", false, 135), (25, "stuck", false, 13), (91, "progress", false, 91),
            (10, "progress", false, 10), (90, "shipped", true, 197), (60, "stuck", true, 38),
            (40, "odd", false, 40),
        ]
        for (m, outcome, stretch, want) in cases {
            XCTAssertEqual(arena.sessionLP(m, outcome, stretch), want, "\(m) min \(outcome) stretch=\(stretch)")
        }
        var prev = 0
        for m in 0..<400 {
            let lp = arena.sessionLP(m, "progress", false)
            XCTAssertGreaterThanOrEqual(lp, prev)
            prev = lp
        }
    }

    func testLaddersFollowTheRules() {
        let rk = arena.rules["rank"]
        for p in ["light", "standard", "intense"] {
            let lines = arena.tierTable(p).map { $0["start_lp"].int ?? -1 }
            XCTAssertEqual(lines, rk["presets"][p]["start_lp"].arrayValue.map { $0.int ?? -2 }, p)
            XCTAssertEqual(arena.tierTable(p).first?["name"].stringValue, "Iron")
        }
        XCTAssertEqual(arena.tierTable("vitality"), arena.rules["tiers"].arrayValue)
        XCTAssertEqual(arena.tierTable("odd"), arena.tierTable("standard"))
        XCTAssertEqual(arena.nodeBonus("small"), 30)
        XCTAssertEqual(arena.nodeBonus(nil), 90)
        XCTAssertEqual(arena.nodeBonus("large"), 240)
    }

    func testEveryLineOnEveryScale() {
        let full = TreeProof(branchesTotal: 3, branchesDone: 3, nodesTotal: 10, nodesDone: 10, freshNodes: 1)
        for p in ["light", "standard", "intense", "vitality"] {
            let table = arena.tierTable(p)
            for i in 1..<table.count {
                let t = table[i], prev = table[i - 1]
                let line = t["start_lp"].int ?? 0
                let at = arena.calculateRank(line, currentWeeklyStreak: 6, preset: p, proof: full)
                let below = arena.calculateRank(line - 1, currentWeeklyStreak: 6, preset: p, proof: full)
                XCTAssertEqual(at.tier, t["name"].stringValue, "\(p) \(t["name"])")
                XCTAssertEqual(below.tier, prev["name"].stringValue, "\(p) below \(t["name"])")
                if prev["has_divisions"].truthy { XCTAssertEqual(below.division, "I"); XCTAssertEqual(below.marks, 3) }
                if t["has_divisions"].truthy { XCTAssertEqual(at.division, "IV"); XCTAssertEqual(at.marks, 0) }
            }
        }
        let master = arena.tierTable("standard").first { $0["name"] == "Master" }!["start_lp"].int!
        let half = TreeProof(branchesTotal: 3, branchesDone: 2, nodesTotal: 10, nodesDone: 5, freshNodes: 1)
        let ready = arena.calculateRank(master + 100, currentWeeklyStreak: 3, preset: "standard", proof: full)
        XCTAssertTrue(ready.isMasterReady)
        XCTAssertEqual(ready.displayName, "Diamond I")
        let held = arena.calculateRank(master + 100, currentWeeklyStreak: 6, preset: "standard", proof: half)
        XCTAssertEqual(held.tier, "Diamond")
        XCTAssertEqual(held.gateNeed, "tree75")
        XCTAssertEqual(held.bankedLP, 100)
        XCTAssertEqual(arena.calculateRank(master + 100, currentWeeklyStreak: 3, preset: "standard", proof: half).gateNeed, "tree75")
    }

    func testGatesHoldTheTierAndBankTheLP() {
        let plat = arena.tierTable("standard").first { $0["name"] == "Platinum" }!["start_lp"].int!
        let none = TreeProof()
        let held = arena.rankProgress(plat + 500, 6, preset: "standard", proof: none)
        XCTAssertEqual(held["tier"], "Gold")
        XCTAssertEqual(held["division"], "I")
        XCTAssertEqual(held["gate"]["tier"], "Platinum")
        XCTAssertEqual(held["gate"]["need"], "tree")
        let full = TreeProof(branchesTotal: 3, branchesDone: 3, nodesTotal: 10, nodesDone: 10, freshNodes: 1)
        XCTAssertEqual(arena.rankProgress(plat + 500, 6, preset: "standard", proof: full)["tier"], "Platinum")
        XCTAssertEqual(arena.rankProgress(plat + 500, 6, preset: "standard", proof: nil)["tier"], "Platinum",
                       "no proof means no gate check")
    }

    func testAStretchMatchNeedsAGoal() throws {
        let c = try arena.perform("/api/champions", ["name": "Deep Learning", "default_duration": 25])
        let cid = c["champion"]["id"]
        let bad = arena.performResponse("/api/matches/start", ["champion_id": cid, "stretch": true, "stretch_goal": "  "])
        XCTAssertEqual(bad.body["code"], "stretch_goal_required")
        XCTAssertFalse(try arena.currentAppState()["active_match"].truthy, "nothing starts without the goal")
        _ = try arena.perform("/api/matches/start", ["champion_id": cid, "stretch": true, "stretch_goal": "Finish   the GRU quiz"])
        let m = try arena.currentAppState()["active_match"]
        XCTAssertTrue(m["stretch"].truthy)
        XCTAssertEqual(m["stretch_goal"], "Finish the GRU quiz")
        arena.clock = EngineClock(timeZone: zone, fixedNow: start.adding(seconds: 25 * 60), dayStartHour: 4)
        _ = try arena.perform("/api/matches/finish", ["outcome": "progress", "stretch_result": "hit"])
        let row = try XCTUnwrap(try arena.db.row("SELECT stretch, stretch_goal, stretch_result FROM matches"))
        XCTAssertEqual(row.v("stretch").int, 1)
        XCTAssertEqual(row.v("stretch_goal").string, "Finish the GRU quiz")
        XCTAssertEqual(row.v("stretch_result").string, "hit")
    }

    func testASchemaChangeKeepsTheFrozenRecaps() throws {
        try arena.db.run("INSERT INTO season_snapshots VALUES ('s1', 1, 2026, 'Ember', '{}', '2026-09-01T00:00:00Z')")
        try arena.db.run("INSERT INTO year_snapshots VALUES ('y1', 2025, '{}', '2026-01-01T00:00:00Z')")
        try arena.db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('kept_key', 'x')")
        try arena.db.run("UPDATE meta SET value = 'swift-1' WHERE key = 'schema_version'")
        arena = nil
        arena = try make()
        XCTAssertEqual(try arena.db.row("SELECT value FROM meta WHERE key='schema_version'")?.v("value").string, Schema.version)
        XCTAssertEqual(try arena.db.row("SELECT value FROM meta WHERE key='kept_key'")?.v("value").string, "x")
        XCTAssertEqual(try arena.db.row("SELECT COUNT(*) AS n FROM season_snapshots")?.v("n").int, 1)
        XCTAssertEqual(try arena.db.row("SELECT COUNT(*) AS n FROM year_snapshots")?.v("n").int, 1)
        XCTAssertTrue(try arena.currentAppState()["rank_recalibration"].isNull, "no old ranks to show")
    }

    func testAPreRevampCacheLeavesAOneTimeNote() throws {
        try arena.db.run("UPDATE meta SET value = 'swift-1' WHERE key = 'schema_version'")
        for (cid, name, vit) in [("c1", "Deep Learning", 0), ("c2", "Piano", 0), ("cv", "Vitality", 1)] {
            try arena.db.run("INSERT INTO champions (id, name, role, created_at, is_vitality) VALUES (?, ?, 'Work', '2026-01-01T00:00:00Z', ?)",
                             [.string(cid), .string(name), .int(vit)])
        }
        for (lid, cid, pts, skey) in [("l1", "c1", 1400, "2026-S3"), ("l2", "c1", 100, "2026-S2"), ("l3", "c2", 300, "2026-S3")] {
            try arena.db.run("INSERT INTO lp_ledger (id, champion_id, source, points, local_day, season_key) VALUES (?, ?, 'match', ?, '2026-10-01', ?)",
                             [.string(lid), .string(cid), .int(pts), .string(skey)])
        }
        arena = nil
        arena = try make()
        let note = try arena.currentAppState()["rank_recalibration"]
        XCTAssertEqual(note["season_key"], "2026-S3")
        let byID = Dictionary(uniqueKeysWithValues: note["champions"].arrayValue.map { ($0["id"].stringValue, $0) })
        XCTAssertEqual(byID["c1"]?["lp"].int, 1400)
        XCTAssertTrue(byID["c1"]?["rank"].stringValue.hasPrefix("Gold") ?? false, "1320 <= 1400 < 1980 on the old table")
        XCTAssertTrue(byID["c2"]?["rank"].stringValue.hasPrefix("Bronze") ?? false)
        XCTAssertNil(byID["cv"])
        _ = try arena.perform("/api/rank-recalibration/seen")
        XCTAssertTrue(try arena.currentAppState()["rank_recalibration"].isNull)
    }
}
