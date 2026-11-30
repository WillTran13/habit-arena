// The Codex chapter on Target End Dates (November 30, 2026): its numbers are live from rules.json
// in Swift too (codexValues), the same as core/codex.py (tests/test_horizon.py).
import XCTest
@testable import ArenaCore

final class HorizonCodexTests: XCTestCase {
    func testTheChapterHasItsLiveNumbers() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-horizon-codex-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: TimeZone(identifier: "America/Los_Angeles")!, fixedNow: nil, dayStartHour: 4))
        let ch = try XCTUnwrap(arena.codexChapters().first { $0["id"] == "target-end-dates" })
        let texts = [ch["one_line"], ch["example"]] + ch["how_it_works"].arrayValue + ch["numbers"].arrayValue.map { $0["value"] }
        XCTAssertFalse(texts.contains { $0.stringValue.contains("{") }, "\(texts)")
        XCTAssertTrue(ch["how_it_works"][4].stringValue.contains("Light 2.5 / 3.25 / 4, Standard 3 / 4 / 5, Intense 4 / 5 / 6 hours a day"))
        XCTAssertTrue(ch["how_it_works"][4].stringValue.contains("at least 40 / 60 / 80 hours"))
        XCTAssertTrue(ch["example"].stringValue.contains("needs 150 focused hours"))
        XCTAssertTrue(ch["example"].stringValue.contains("give only 35 in a week"))
    }

    /// The Insider's chapter (November 30, 2026), the same numbers as core/codex.py.
    func testTheInsiderChapterHasItsLiveNumbers() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-insider-codex-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: TimeZone(identifier: "America/Los_Angeles")!, fixedNow: nil, dayStartHour: 4))
        let ch = try XCTUnwrap(arena.codexChapters().first { $0["id"] == "all-being-insider" })
        let texts = [ch["one_line"], ch["example"]] + ch["how_it_works"].arrayValue + ch["numbers"].arrayValue.map { $0["value"] }
        XCTAssertFalse(texts.contains { $0.stringValue.contains("{") }, "\(texts)")
        XCTAssertTrue(ch["how_it_works"][1].stringValue.contains("at most 12 facts"))
        XCTAssertTrue(ch["how_it_works"][7].stringValue.contains("3 to 5 first steps"))
        XCTAssertTrue(ch["example"].stringValue.contains("after 23:00"))
    }
}
