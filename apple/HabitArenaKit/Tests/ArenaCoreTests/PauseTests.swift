// Pause during a match (asked for on November 22, 2026): paused time is never match time.
// A match can pause and resume many times; finishing or canceling while paused ends the pause
// at that moment. The log is the source of truth, so a full replay gives the same numbers.
import XCTest
@testable import ArenaCore

final class PauseTests: XCTestCase {
    var home: URL!
    var arena: Arena!
    let zone = TimeZone(identifier: "America/Los_Angeles")!
    /// Monday November 23, 2026, 10:00 in Los Angeles.
    let start = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T18:00:00Z")!)

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-pause-\(UUID().uuidString)", isDirectory: true)
        arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                          clock: EngineClock(timeZone: zone, fixedNow: start, dayStartHour: 4))
    }

    override func tearDown() { try? FileManager.default.removeItem(at: home) }

    /// Moves the clock to `minutes` after 10:00.
    func at(_ minutes: Int) { arena.clock = EngineClock(timeZone: zone, fixedNow: start.adding(seconds: minutes * 60), dayStartHour: 4) }

    func active() throws -> JSON { try arena.currentAppState()["active_match"] }

    /// A Champion and a 50-minute match started at 10:00.
    func startMatch() throws {
        let c = try arena.perform("/api/champions", ["name": "Deep Learning", "default_duration": 50])
        let cid = c["champion"]["id"]
        XCTAssertTrue(cid.truthy)
        _ = try arena.perform("/api/matches/start", ["champion_id": cid, "planned_minutes": 50])
    }

    func testPausedTimeDoesNotCount() throws {
        try startMatch()
        at(10)
        _ = try arena.perform("/api/matches/pause")
        var m = try active()
        XCTAssertTrue(m["paused"].truthy)
        XCTAssertEqual(m["elapsed_seconds"].int, 600)
        at(40)
        m = try active()
        XCTAssertEqual(m["elapsed_seconds"].int, 600, "the clock stops while paused")
        XCTAssertEqual(m["pause_seconds"].int, 1800, "this pause has lasted 30 minutes")
        _ = try arena.perform("/api/matches/resume")
        m = try active()
        XCTAssertFalse(m["paused"].truthy)
        XCTAssertEqual(m["elapsed_seconds"].int, 600)
        at(55)
        XCTAssertEqual(try active()["elapsed_seconds"].int, 1500)
        let r = try arena.perform("/api/matches/finish", ["outcome": "progress"])
        XCTAssertEqual(r["match"]["duration_minutes"].int, 25, "10 + 15 minutes of play")
        XCTAssertEqual(r["match"]["paused_minutes"].int, 30)
        let row = try XCTUnwrap(try arena.db.row("SELECT duration_minutes FROM matches"))
        XCTAssertEqual(row.v("duration_minutes").int, 25)
    }

    func testTwoPausesAddUp() throws {
        try startMatch()
        at(10); _ = try arena.perform("/api/matches/pause")
        at(20); _ = try arena.perform("/api/matches/resume")
        at(30); _ = try arena.perform("/api/matches/pause")
        at(45); _ = try arena.perform("/api/matches/resume")
        at(50)
        XCTAssertEqual(try active()["elapsed_seconds"].int, 25 * 60)
        XCTAssertEqual(try active()["paused_seconds"].int, 25 * 60, "two pauses: 10 + 15 minutes")
        let r = try arena.perform("/api/matches/finish", ["outcome": "shipped"])
        XCTAssertEqual(r["match"]["duration_minutes"].int, 25)
        let p = try XCTUnwrap(try arena.db.row("SELECT pauses, paused_seconds, paused_at FROM match_pauses"))
        XCTAssertEqual(p.v("pauses").int, 2)
        XCTAssertEqual(p.v("paused_seconds").int, 25 * 60)
        XCTAssertTrue(p.v("paused_at").isNull)
    }

    func testPauseTwiceAndResumeTwiceChangeNothing() throws {
        try startMatch()
        at(10); _ = try arena.perform("/api/matches/pause")
        at(20); _ = try arena.perform("/api/matches/pause")   // already paused: the first pause stays
        at(30)
        XCTAssertEqual(try active()["pause_seconds"].int, 20 * 60)
        _ = try arena.perform("/api/matches/resume")
        at(35); _ = try arena.perform("/api/matches/resume")  // not paused: nothing happens
        XCTAssertEqual(try active()["elapsed_seconds"].int, 15 * 60)
        XCTAssertEqual(try arena.db.row("SELECT pauses FROM match_pauses")?.v("pauses").int, 1)
    }

    func testFinishWhilePausedCountsOnlyThePlay() throws {
        try startMatch()
        at(12); _ = try arena.perform("/api/matches/pause")
        at(70)
        let r = try arena.perform("/api/matches/finish", ["outcome": "progress"])
        XCTAssertEqual(r["match"]["duration_minutes"].int, 12)
        XCTAssertEqual(r["match"]["paused_minutes"].int, 58)
        XCTAssertFalse(try active().truthy)
        let p = try XCTUnwrap(try arena.db.row("SELECT paused_seconds, paused_at FROM match_pauses"))
        XCTAssertEqual(p.v("paused_seconds").int, 58 * 60, "the open pause ends when the match ends")
        XCTAssertTrue(p.v("paused_at").isNull)
    }

    func testCancelWhilePausedUsesPlayTime() throws {
        try startMatch()
        at(5); _ = try arena.perform("/api/matches/pause")
        at(50)
        // 5 minutes of play is under the 10-minute win line, so the match can still be canceled.
        let r = try arena.perform("/api/matches/cancel")
        XCTAssertEqual(r["elapsed_minutes"].int, 5)
        XCTAssertFalse(try active().truthy)
    }

    func testAMatchWithoutPauseWritesNoPauseField() throws {
        try startMatch()
        at(20)
        let r = try arena.perform("/api/matches/finish", ["outcome": "progress"])
        XCTAssertEqual(r["match"]["duration_minutes"].int, 20)
        XCTAssertNil(r["match"].get("paused_minutes"), "the log stays as it was before pauses existed")
    }

    func testNoMatchNoPause() throws {
        XCTAssertThrowsError(try arena.perform("/api/matches/pause"))
        XCTAssertThrowsError(try arena.perform("/api/matches/resume"))
    }

    func testReplayGivesTheSameNumbers() throws {
        try startMatch()
        at(10); _ = try arena.perform("/api/matches/pause")
        at(30); _ = try arena.perform("/api/matches/resume")
        at(40); _ = try arena.perform("/api/matches/pause")
        at(45)
        let before = try active()
        try arena.db.transaction { try arena.resetDerived() }
        try arena.db.run("DELETE FROM meta WHERE key = 'voided_events'")
        try arena.db.run("DELETE FROM processed_events")
        try arena.rebuildDatabase(forceLedger: true)
        let after = try active()
        XCTAssertEqual(after["elapsed_seconds"].int, 20 * 60)
        XCTAssertEqual(after["elapsed_seconds"], before["elapsed_seconds"])
        XCTAssertEqual(after["paused_seconds"], before["paused_seconds"])
        XCTAssertTrue(after["paused"].truthy)
    }
}
