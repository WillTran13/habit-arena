// Tests for the translation traps in docs/SWIFT_TRANSITION.md, section 6.
// The expected strings are what Python 3 prints for the same input.
import XCTest
@testable import ArenaCore

final class FoundationTests: XCTestCase {
    func testPyReprMatchesPython() {
        let cases: [(Double, String)] = [
            (5.0, "5.0"), (0.1, "0.1"), (1e-05, "1e-05"), (1e16, "1e+16"), (1e15, "1000000000000000.0"),
            (123456.789, "123456.789"), (0.0001, "0.0001"), (2.5, "2.5"), (-3.25, "-3.25"), (47.52, "47.52"),
            (1.2345678901234568e+17, "1.2345678901234568e+17"), (0.3333333333333333, "0.3333333333333333"),
        ]
        for (x, want) in cases { XCTAssertEqual(pyRepr(x), want, "\(x)") }
    }

    func testJSONDumpsMatchesPython() throws {
        let v: JSON = ["a": 1, "b": [true, .null, 2.5], "c": "đơn ư \"q\"\n"]
        XCTAssertEqual(v.dumps(ensureASCII: false), #"{"a": 1, "b": [true, null, 2.5], "c": "đơn ư \"q\"\n"}"#)
        XCTAssertEqual(v.dumps(), "{\"a\": 1, \"b\": [true, null, 2.5], \"c\": \"\\u0111\\u01a1n \\u01b0 \\\"q\\\"\\n\"}")
        let parsed = try JSON.parse(#"{"z": 1, "a": {"y": [1, 2.0, "x"]}, "m": null}"#)
        XCTAssertEqual(parsed.object?.keys, ["z", "a", "m"])
        XCTAssertEqual(parsed["a"]["y"][1], .double(2.0))
        XCTAssertThrowsError(try JSON.parse(#"{"a": 1} x"#))
        XCTAssertEqual(try JSON.parse("\"\\ud83d\\ude00\"").string, "😀")
    }

    func testFloorDivAndRound() {
        XCTAssertEqual(floorDiv(-7, 2), -4)
        XCTAssertEqual(floorMod(-7, 2), 1)
        XCTAssertEqual(floorDiv(95.04, 47.52), 2.0)
        XCTAssertEqual(floorDiv(7.0, 0.5), 14.0)
        XCTAssertEqual(pyRound(2.5), 2)
        XCTAssertEqual(pyRound(3.5), 4)
        XCTAssertEqual(pyRound(-2.5), -2)
        XCTAssertEqual(pyRound(2.675, 2), 2.67)
        XCTAssertEqual(pyRound(0.125, 2), 0.12)
    }

    func testLocalDayWeekdaysAndISO() {
        let d = LocalDay(iso: "2026-11-22")
        XCTAssertEqual(d?.pythonWeekday, 6)       // Sunday
        XCTAssertEqual(d?.weekStart.iso, "2026-11-16")
        XCTAssertEqual(LocalDay(iso: "2024-02-29")?.iso, "2024-02-29")
        XCTAssertNil(LocalDay(iso: "2026-02-29"))
        XCTAssertEqual((LocalDay(iso: "2026-03-01")! - 1).iso, "2026-02-28")
    }

    func testTimestampShapes() {
        let tz = TimeZone(identifier: "America/Los_Angeles")!
        let clock = EngineClock(timeZone: tz, fixedNow: nil, dayStartHour: 4)
        // All five shapes from trap 11.
        let a = Timestamps.parse("2026-11-21T23:51:02.123456+00:00")
        let b = Timestamps.parse("2026-11-21T23:51:02Z")
        let c = Timestamps.parse("2026-11-21T23:51:02.123+00:00")
        let d = Timestamps.parse("2026-11-21")
        let e = Timestamps.parse("2026-11-21T15:00:00")
        if case let .aware(i)? = a { XCTAssertEqual(i.iso, "2026-11-21T23:51:02.123456+00:00") } else { XCTFail() }
        if case let .aware(i)? = b { XCTAssertEqual(i.iso, "2026-11-21T23:51:02+00:00") } else { XCTFail() }
        if case let .aware(i)? = c { XCTAssertEqual(i.micro, 123000) } else { XCTFail() }
        if case let .naive(w)? = d { XCTAssertEqual(w.iso, "2026-11-21T00:00:00") } else { XCTFail() }
        if case let .naive(w)? = e { XCTAssertEqual(w.hour, 15) } else { XCTFail() }
        XCTAssertNil(Timestamps.parse("not a time"))
        // 23:51 UTC is 15:51 in Los Angeles (PST), still the same habit day.
        XCTAssertEqual(clock.logicalDay(a!).iso, "2026-11-21")
    }

    func testDSTNightsUseTheClockReading() {
        let tz = TimeZone(identifier: "America/Los_Angeles")!
        let clock = EngineClock(timeZone: tz, fixedNow: nil, dayStartHour: 4)
        // Fall back, November 1, 2026: 01:30 happens twice; both belong to October 31.
        let first = Timestamps.parse("2026-11-01T08:30:00+00:00")!   // 01:30 PDT
        let second = Timestamps.parse("2026-11-01T09:30:00+00:00")!  // 01:30 PST
        XCTAssertEqual(clock.toLocal(first).hhmm, "01:30")
        XCTAssertEqual(clock.toLocal(second).hhmm, "01:30")
        XCTAssertEqual(clock.logicalDay(first).iso, "2026-10-31")
        XCTAssertEqual(clock.logicalDay(second).iso, "2026-10-31")
        // 04:30 local on the spring-forward day belongs to that day (clock reading minus 4 hours).
        let spring = Timestamps.parse("2026-03-08T11:30:00+00:00")!  // 04:30 PDT
        XCTAssertEqual(clock.logicalDay(spring).iso, "2026-03-08")
        // A naive 01:30 on the fall-back night means the first one (fold 0), like zoneinfo.
        let w = WallTime(day: LocalDay(iso: "2026-11-01")!, hour: 1, minute: 30)
        XCTAssertEqual(clock.instant(from: w).iso, "2026-11-01T08:30:00+00:00")
    }

    func testPythonCoercions() throws {
        XCTAssertEqual(looseInt(.string("high")), 2)
        XCTAssertEqual(looseInt(.string("3.7")), 3)
        XCTAssertEqual(looseInt(.string(""), 4), 4)
        XCTAssertEqual(looseInt(nil, 4), 4)
        XCTAssertEqual(looseSize(.string("m")), "medium")
        XCTAssertEqual(looseSize(.int(5)), "large")
        XCTAssertEqual(boolInt(.string("Yes")), 1)
        XCTAssertEqual(boolInt(.int(0)), 0)
        XCTAssertEqual(pyStr(.bool(true)), "True")
        XCTAssertEqual(pyStr(.double(5)), "5.0")
        XCTAssertEqual(try pyInt(.string(" 42 ")), 42)
        XCTAssertThrowsError(try pyInt(.string("4.0")))
    }

    func testWordsFillPlaceholders() {
        let w = Words(json: ["match": ["counts_in": "Counts as a win in {time}"]])
        XCTAssertEqual(w.t("match.counts_in", ["time": "3:48"]), "Counts as a win in 3:48")
        XCTAssertEqual(w.t("missing.key"), "missing.key")
        XCTAssertEqual(Words.fill("{a} and {b}", ["a": "x"]), "x and {b}")
    }
}
