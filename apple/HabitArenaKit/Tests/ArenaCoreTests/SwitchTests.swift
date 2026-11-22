// The switch-over pieces that only the real Mac exercises: Python's frozen snapshots come in
// once, read-only; the writer lock decides who writes; summary.json is Python's format.
import XCTest
@testable import ArenaCore

final class SwitchTests: XCTestCase {
    /// The repo root, from this file's place (apple/HabitArenaKit/Tests/ArenaCoreTests).
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func makeHome() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ha-switch-\(UUID().uuidString)", isDirectory: true)
    }

    func testPythonSnapshotsComeInOnceAndPythonsFileStaysTheSame() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(Self.repo))
        let py = try SQLiteDB(path: arena.pythonDatabase.path)
        try py.exec("""
            CREATE TABLE season_snapshots (id TEXT PRIMARY KEY, season_number INTEGER NOT NULL, year INTEGER NOT NULL,
                theme TEXT NOT NULL, snapshot_data TEXT NOT NULL, created_at TEXT NOT NULL);
            CREATE TABLE year_snapshots (id TEXT PRIMARY KEY, year INTEGER NOT NULL, snapshot_data TEXT NOT NULL, created_at TEXT NOT NULL);
            INSERT INTO season_snapshots VALUES ('2026-S2', 2, 2026, 'Ember', '{"lp": 1200}', '2026-09-01T11:00:00+00:00');
            INSERT INTO year_snapshots VALUES ('2025', 2025, '{"hours": 40}', '2026-01-01T12:00:00+00:00');
            """)
        let before = try Data(contentsOf: arena.pythonDatabase)

        XCTAssertEqual(try arena.importPythonSnapshots(), 2)
        XCTAssertEqual(try arena.importPythonSnapshots(), 0, "only once")
        let row = try XCTUnwrap(try arena.db.row("SELECT * FROM season_snapshots WHERE id = '2026-S2'"))
        XCTAssertEqual(row.v("snapshot_data").string, #"{"lp": 1200}"#)
        XCTAssertEqual(row.v("theme").string, "Ember")
        XCTAssertEqual(try Data(contentsOf: arena.pythonDatabase), before, "Python's file is only read")
    }

    func testNoPythonFileIsFine() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(Self.repo))
        XCTAssertEqual(try arena.importPythonSnapshots(), 0)
    }

    func testWriterLockOnRealFolders() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        var f = Folders.sandbox(home: home)
        f.sandboxed = false   // as your real folders: the lock decides
        let arena = try Arena(folders: f, resources: .repo(Self.repo))
        XCTAssertFalse(arena.canWrite, "no lock: Python writes, this app reads")
        XCTAssertNil(arena.pullIfChanged())
        XCTAssertNil(arena.ensureWeeklyBackup())
        XCTAssertThrowsError(try arena.createBackup())
        XCTAssertThrowsError(try arena.exportSummary())
        try Data(#"{"app": "python"}"#.utf8).write(to: f.writerLock)
        XCTAssertFalse(arena.canWrite)
        try Data(#"{"app": "swift", "since": "2026-11-22T15:00:00+00:00"}"#.utf8).write(to: f.writerLock)
        XCTAssertTrue(arena.canWrite)
        XCTAssertEqual(arena.performResponse("/api/sync/export").status, 200)
    }

    func testIndentedJSONMatchesPython() {
        // json.dumps({"a": [1, {"b": []}], "c": {}, "d": "ư"}, indent=2, ensure_ascii=False)
        let v: JSON = ["a": [1, ["b": []]], "c": [:], "d": "ư"]
        XCTAssertEqual(v.dumps(indent: 2, ensureASCII: false), """
            {
              "a": [
                1,
                {
                  "b": []
                }
              ],
              "c": {},
              "d": "ư"
            }
            """)
    }
}
