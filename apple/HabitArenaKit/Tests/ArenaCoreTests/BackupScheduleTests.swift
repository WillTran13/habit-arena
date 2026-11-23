// The backup schedule, ported from tests/test_backup_schedule.py (November 23, 2026).
// A backup is due when the newest is backup.every_minutes old and the event log changed.
// Old backups thin out by age. A backup is read back and checked before it takes its place.
import XCTest
@testable import ArenaCore

final class BackupScheduleTests: XCTestCase {
    static let repo = SwitchTests.repo

    /// Monday, November 23, 2026, 12:00 local time.
    static let now = at(2026, 11, 23, 12)

    static func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    static func name(_ at: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        return "backup_\(f.string(from: at))_000000.json"
    }

    func plan(_ stamps: [Date]) -> [Bool] {
        BackupPlan.keep(stamps, now: Self.now, allHours: 24, dailyDays: 30, weeklyWeeks: 12)
    }

    func hoursAgo(_ h: Double) -> Date { Self.now.addingTimeInterval(-h * 3600) }

    // MARK: keep_plan

    func testEverythingFromTheLast24HoursStays() {
        let stamps = (0..<24).map { hoursAgo(Double($0)) }
        XCTAssertEqual(plan(stamps), [Bool](repeating: true, count: 24))
    }

    func testOlderThanADayKeepsTheNewestOfEachDay() {
        let stamps = [Self.at(2026, 11, 20, 9), Self.at(2026, 11, 20, 14), Self.at(2026, 11, 20, 22)]
        XCTAssertEqual(plan(stamps), [false, false, true])
    }

    func testOlderThan30DaysKeepsTheNewestOfEachWeek() {
        // Monday September 14, Wednesday, Sunday, then the Monday of the next week.
        let stamps = [Self.at(2026, 9, 14, 10), Self.at(2026, 9, 16, 10), Self.at(2026, 9, 20, 13), Self.at(2026, 9, 21, 10)]
        XCTAssertEqual(plan(stamps), [false, false, true, true])
    }

    func testOlderThan12WeeksGoes() {
        XCTAssertEqual(plan([hoursAgo(24 * 85), hoursAgo(1)]), [false, true])
    }

    func testTheNewestAlwaysStays() {
        XCTAssertEqual(plan([hoursAgo(24 * 400)]), [true])
        XCTAssertEqual(plan([hoursAgo(24 * 500), hoursAgo(24 * 400)]), [false, true])
    }

    func testAClockSetBackRemovesNothing() {
        XCTAssertEqual(plan([hoursAgo(-48), hoursAgo(-1)]), [true, true])
    }

    func testOrderOfTheListDoesNotMatter() {
        XCTAssertEqual(plan([Self.at(2026, 11, 18, 8), hoursAgo(2), Self.at(2026, 11, 18, 20)]), [false, true, true])
    }

    func testAtMostOnePerStepOverALongTime() {
        let stamps = (0..<(24 * 120)).map { hoursAgo(Double($0)) }   // hourly for 120 days
        let kept = plan(stamps).filter { $0 }.count
        XCTAssertLessThanOrEqual(kept, 24 + 30 + 12 + 2)
        XCTAssertGreaterThanOrEqual(kept, 24 + 29 + 6)
    }

    func testNames() {
        XCTAssertNotNil(BackupPlan.stamp("backup_2026-11-23_101500_123456.json"))
        XCTAssertNil(BackupPlan.stamp("backup_from_a_friend.json"))
        XCTAssertNil(BackupPlan.stamp("notes.txt"))
        XCTAssertNil(BackupPlan.stamp(".backup_2026-11-23_101500_123456.json.tmp"))
        let a = BackupPlan.stamp("backup_2026-11-23_101500_000000.json")
        XCTAssertEqual(a, Self.at(2026, 11, 23, 10, 15))
    }

    // MARK: on disk

    func makeArena() throws -> (Arena, URL) {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-bk-\(UUID().uuidString)", isDirectory: true)
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(Self.repo))
        _ = try arena.perform("/api/champions", ["name": "Deep Learning", "default_duration": 25])
        return (arena, home)
    }

    func backupNames(_ arena: Arena) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: arena.folders.backups.path)) ?? [])
            .filter { $0.hasPrefix("backup_") && $0.hasSuffix(".json") }.sorted()
    }

    func testFirstRunMakesOneAndNothingNewMakesNone() throws {
        let (arena, home) = try makeArena()
        defer { try? FileManager.default.removeItem(at: home) }
        let made = try XCTUnwrap(arena.ensureBackup())
        XCTAssertEqual(made["checked"], true)
        XCTAssertGreaterThanOrEqual(made["events_count"].int ?? 0, 1)
        XCTAssertNil(arena.ensureBackup(), "the newest backup is only seconds old")
        XCTAssertEqual(backupNames(arena).count, 1)
        let hidden = ((try? FileManager.default.contentsOfDirectory(atPath: arena.folders.backups.path)) ?? []).filter { $0.hasPrefix(".") }
        XCTAssertEqual(hidden, [], "no temporary file stays")
    }

    func testAnOldBackupAndNoChangeMakesNone() throws {
        let (arena, home) = try makeArena()
        defer { try? FileManager.default.removeItem(at: home) }
        let made = try XCTUnwrap(arena.ensureBackup())
        let dir = arena.folders.backups
        let old = dir.appendingPathComponent(Self.name(Date().addingTimeInterval(-3 * 86_400)))
        try FileManager.default.moveItem(at: dir.appendingPathComponent(made["file_name"].stringValue), to: old)
        XCTAssertNil(arena.ensureBackup(), "the log did not change")
        _ = try arena.perform("/api/champions", ["name": "Reading", "default_duration": 25])
        XCTAssertNotNil(arena.ensureBackup(), "the log changed and the newest backup is old")
        XCTAssertEqual(backupNames(arena).count, 2)
    }

    func testFourteenInARowAllStay() throws {
        let (arena, home) = try makeArena()
        defer { try? FileManager.default.removeItem(at: home) }
        for _ in 0..<14 { try arena.createBackup() }
        XCTAssertEqual(backupNames(arena).count, 14)
    }

    func testOldCopiesThinOutAndOtherFilesStay() throws {
        let (arena, home) = try makeArena()
        defer { try? FileManager.default.removeItem(at: home) }
        let dir = try arena.folders.ensure(arena.folders.backups)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let day = cal.startOfDay(for: Date().addingTimeInterval(-4 * 86_400))
        let old = [8, 12, 20].map { Self.name(day.addingTimeInterval(Double($0) * 3600)) }
        for n in old + ["backup_from_a_friend.json", "notes.txt"] {
            try Data("{}".utf8).write(to: dir.appendingPathComponent(n))
        }
        let made = try arena.createBackup()
        XCTAssertEqual(made["removed"].int, 2)
        let left = backupNames(arena)
        XCTAssertTrue(left.contains(old[2]), "the newest of that day stays")
        XCTAssertFalse(left.contains(old[0]))
        XCTAssertFalse(left.contains(old[1]))
        XCTAssertTrue(left.contains("backup_from_a_friend.json"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("notes.txt").path))
    }
}
