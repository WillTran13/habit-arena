// Ported from core/clock.py and the date helpers in core/streaks.py and core/ledger.py.
// Three kinds of time, never mixed (docs/SWIFT_TRANSITION.md, section 6):
//   LocalDay  a habit day (Python `date`)
//   WallTime  a local clock reading with no zone (Python naive `datetime`)
//   Instant   an absolute moment in UTC (Python aware `datetime`), microsecond exact
// Wall-clock arithmetic works on the clock reading, as Python's naive datetimes do,
// so "04:30 minus 4 hours" never lands on the wrong day on a DST night (trap 1).

import Foundation

// MARK: - LocalDay

public struct LocalDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    /// Days since 1970-01-01.
    public let days: Int

    public init(days: Int) { self.days = days }

    public init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month), day >= 1,
              day <= LocalDay.daysInMonth(year, month) else { return nil }
        days = LocalDay.daysFromCivil(year, month, day)
    }

    /// Python date.fromisoformat: YYYY-MM-DD (or YYYYMMDD).
    public init?(iso text: String) {
        let t = Array(text.utf8)
        func num(_ a: Int, _ n: Int) -> Int? {
            guard a + n <= t.count else { return nil }
            var v = 0
            for i in a..<(a + n) {
                guard t[i] >= 0x30, t[i] <= 0x39 else { return nil }
                v = v * 10 + Int(t[i] - 0x30)
            }
            return v
        }
        if t.count == 10, t[4] == UInt8(ascii: "-"), t[7] == UInt8(ascii: "-"),
           let y = num(0, 4), let m = num(5, 2), let d = num(8, 2) {
            self.init(year: y, month: m, day: d)
        } else if t.count == 8, let y = num(0, 4), let m = num(4, 2), let d = num(6, 2) {
            self.init(year: y, month: m, day: d)
        } else {
            return nil
        }
    }

    public var civil: (year: Int, month: Int, day: Int) { LocalDay.civilFromDays(days) }
    public var year: Int { civil.year }
    public var month: Int { civil.month }
    public var day: Int { civil.day }

    /// Python date.weekday(): Monday = 0 ... Sunday = 6 (trap 2).
    public var pythonWeekday: Int { floorMod(days + 3, 7) }

    public var iso: String {
        let c = civil
        return String(format: "%04d-%02d-%02d", c.year, c.month, c.day)
    }
    public var description: String { iso }

    public func adding(days n: Int) -> LocalDay { LocalDay(days: days + n) }
    public static func + (d: LocalDay, n: Int) -> LocalDay { d.adding(days: n) }
    public static func - (d: LocalDay, n: Int) -> LocalDay { d.adding(days: -n) }
    public static func - (a: LocalDay, b: LocalDay) -> Int { a.days - b.days }
    public static func < (a: LocalDay, b: LocalDay) -> Bool { a.days < b.days }

    /// Monday of this day's week.
    public var weekStart: LocalDay { adding(days: -pythonWeekday) }

    static let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    static let monthNames = ["January", "February", "March", "April", "May", "June", "July", "August",
                             "September", "October", "November", "December"]
    /// strftime("%A")
    public var weekdayName: String { LocalDay.weekdayNames[pythonWeekday] }
    public var weekdayShort: String { String(weekdayName.prefix(3)) }
    public var monthName: String { LocalDay.monthNames[month - 1] }

    // Howard Hinnant's civil calendar algorithms (proleptic Gregorian, like Python).
    static func daysFromCivil(_ y0: Int, _ m: Int, _ d: Int) -> Int {
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = m > 2 ? m - 3 : m + 9
        let doy = (153 * mp + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }
    static func civilFromDays(_ z0: Int) -> (year: Int, month: Int, day: Int) {
        let z = z0 + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (m <= 2 ? y + 1 : y, m, d)
    }
    static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
    static func daysInMonth(_ y: Int, _ m: Int) -> Int {
        switch m {
        case 2: return isLeap(y) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }
}

// MARK: - WallTime (naive local datetime)

public struct WallTime: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let day: LocalDay
    /// Seconds since midnight, 0..<86400.
    public let seconds: Int
    public let micro: Int

    public init(day: LocalDay, seconds: Int = 0, micro: Int = 0) {
        var s = seconds, m = micro, d = day.days
        s += floorDiv(m, 1_000_000); m = floorMod(m, 1_000_000)
        d += floorDiv(s, 86400); s = floorMod(s, 86400)
        self.day = LocalDay(days: d)
        self.seconds = s
        self.micro = m
    }
    public init(day: LocalDay, hour: Int, minute: Int, second: Int = 0, micro: Int = 0) {
        self.init(day: day, seconds: hour * 3600 + minute * 60 + second, micro: micro)
    }

    public var hour: Int { seconds / 3600 }
    public var minute: Int { (seconds % 3600) / 60 }
    public var second: Int { seconds % 60 }

    /// Total microseconds since 1970-01-01 00:00 on this clock (for arithmetic only).
    public var totalMicros: Int { (day.days * 86400 + seconds) * 1_000_000 + micro }

    public func adding(seconds n: Int) -> WallTime { WallTime(day: day, seconds: seconds + n, micro: micro) }
    public func adding(minutes n: Int) -> WallTime { adding(seconds: n * 60) }
    public func adding(hours n: Int) -> WallTime { adding(seconds: n * 3600) }
    public func adding(days n: Int) -> WallTime { WallTime(day: day.adding(days: n), seconds: seconds, micro: micro) }
    /// Python (a - b).total_seconds()
    public static func - (a: WallTime, b: WallTime) -> Double { Double(a.totalMicros - b.totalMicros) / 1_000_000 }
    public static func < (a: WallTime, b: WallTime) -> Bool {
        (a.day, a.seconds, a.micro) < (b.day, b.seconds, b.micro)
    }

    /// datetime.isoformat() for a naive value.
    public var iso: String {
        let base = day.iso + "T" + String(format: "%02d:%02d:%02d", hour, minute, second)
        return micro == 0 ? base : base + String(format: ".%06d", micro)
    }
    /// isoformat(timespec="seconds")
    public var isoSeconds: String { day.iso + "T" + String(format: "%02d:%02d:%02d", hour, minute, second) }
    /// strftime("%H:%M")
    public var hhmm: String { String(format: "%02d:%02d", hour, minute) }
    /// strftime("%Y-%m-%d %H:%M")
    public var strftimeMinutes: String { day.iso + " " + hhmm }
    public var description: String { iso }

    /// The habit day: before day_start_hour it is still the previous day.
    public func logicalDay(dayStartHour: Int) -> LocalDay { adding(hours: -dayStartHour).day }
}

// MARK: - Instant (aware UTC datetime)

public struct Instant: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let epoch: Int
    public let micro: Int

    public init(epoch: Int, micro: Int = 0) {
        self.epoch = epoch + floorDiv(micro, 1_000_000)
        self.micro = floorMod(micro, 1_000_000)
    }
    public init(date: Date) {
        let t = date.timeIntervalSince1970
        let s = Int(t.rounded(.down))
        self.init(epoch: s, micro: Int(((t - Double(s)) * 1_000_000).rounded()))
    }
    public static func now() -> Instant { Instant(date: Date()) }

    public var date: Date { Date(timeIntervalSince1970: Double(epoch) + Double(micro) / 1_000_000) }
    public static func < (a: Instant, b: Instant) -> Bool { (a.epoch, a.micro) < (b.epoch, b.micro) }
    public static func - (a: Instant, b: Instant) -> Double {
        Double(a.epoch - b.epoch) + Double(a.micro - b.micro) / 1_000_000
    }
    public func adding(seconds n: Int) -> Instant { Instant(epoch: epoch + n, micro: micro) }
    public func adding(micros n: Int) -> Instant { Instant(epoch: epoch, micro: micro + n) }

    /// The UTC clock reading.
    public var utcWall: WallTime { WallTime(day: LocalDay(days: floorDiv(epoch, 86400)), seconds: floorMod(epoch, 86400), micro: micro) }

    /// isoformat() of an aware UTC datetime: 2026-11-21T23:51:02.123456+00:00 (trap 11).
    public var iso: String { utcWall.iso + "+00:00" }
    public var description: String { iso }

    public func local(_ tz: TimeZone) -> WallTime {
        let off = tz.secondsFromGMT(for: Date(timeIntervalSince1970: Double(epoch)))
        return WallTime(day: LocalDay(days: 0), seconds: epoch + off, micro: micro)
    }
}

// MARK: - Parsing timestamps (Python parse_ts)

public enum Stamp: Sendable, Equatable {
    case aware(Instant)
    case naive(WallTime)
}

public enum Timestamps {
    /// datetime.fromisoformat after "Z" becomes "+00:00", falling back to the date part.
    public static func parse(_ value: JSON) -> Stamp? {
        let text: String
        switch value {
        case .null: return nil
        case let .string(s): text = s
        default: text = pyStr(value)
        }
        return parse(text)
    }

    public static func parse(_ raw: String) -> Stamp? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        if let s = parseISO(text) { return s }
        if text.count >= 10, let d = LocalDay(iso: String(text.prefix(10))) { return .naive(WallTime(day: d)) }
        return nil
    }

    private static func parseISO(_ text: String) -> Stamp? {
        let b = Array(text.utf8)
        var i = 0
        func digits(_ n: Int) -> Int? {
            guard i + n <= b.count else { return nil }
            var v = 0
            for k in i..<(i + n) {
                guard b[k] >= 0x30, b[k] <= 0x39 else { return nil }
                v = v * 10 + Int(b[k] - 0x30)
            }
            i += n
            return v
        }
        guard let y = digits(4) else { return nil }
        let dashed = i < b.count && b[i] == UInt8(ascii: "-")
        if dashed { i += 1 }
        guard let mo = digits(2) else { return nil }
        if dashed { guard i < b.count, b[i] == UInt8(ascii: "-") else { return nil }; i += 1 }
        guard let d = digits(2), let day = LocalDay(year: y, month: mo, day: d) else { return nil }
        if i == b.count { return .naive(WallTime(day: day)) }
        guard b[i] == UInt8(ascii: "T") || b[i] == UInt8(ascii: " ") || b[i] == UInt8(ascii: "t") else { return nil }
        i += 1
        guard let hh = digits(2), hh < 24 else { return nil }
        var mm = 0, ss = 0, us = 0
        let colon = i < b.count && b[i] == UInt8(ascii: ":")
        func sep() -> Bool {
            if colon { if i < b.count, b[i] == UInt8(ascii: ":") { i += 1; return true }; return false }
            return i < b.count && b[i] >= 0x30 && b[i] <= 0x39
        }
        if sep() {
            guard let m = digits(2), m < 60 else { return nil }
            mm = m
            if sep() {
                guard let s = digits(2), s < 60 else { return nil }
                ss = s
                if i < b.count, b[i] == UInt8(ascii: ".") || b[i] == UInt8(ascii: ",") {
                    i += 1
                    var n = 0, v = 0
                    while i < b.count, b[i] >= 0x30, b[i] <= 0x39 {
                        if n < 6 { v = v * 10 + Int(b[i] - 0x30) }
                        n += 1
                        i += 1
                    }
                    guard n > 0 else { return nil }
                    for _ in min(n, 6)..<6 { v *= 10 }
                    us = v
                }
            }
        }
        let wall = WallTime(day: day, hour: hh, minute: mm, second: ss, micro: us)
        if i == b.count { return .naive(wall) }
        // Offset: Z, +HH, +HHMM, +HH:MM, +HH:MM:SS
        if b[i] == UInt8(ascii: "Z") || b[i] == UInt8(ascii: "z") {
            guard i + 1 == b.count else { return nil }
            return .aware(Instant(epoch: (wall.day.days * 86400 + wall.seconds), micro: us))
        }
        guard b[i] == UInt8(ascii: "+") || b[i] == UInt8(ascii: "-") else { return nil }
        let neg = b[i] == UInt8(ascii: "-")
        i += 1
        guard let oh = digits(2) else { return nil }
        var om = 0, os = 0
        if i < b.count {
            if b[i] == UInt8(ascii: ":") { i += 1 }
            guard let m = digits(2) else { return nil }
            om = m
            if i < b.count {
                if b[i] == UInt8(ascii: ":") { i += 1 }
                guard let s = digits(2) else { return nil }
                os = s
                if i < b.count, b[i] == UInt8(ascii: ".") {
                    while i < b.count { i += 1 }
                }
            }
        }
        guard i == b.count, oh < 24 else { return nil }
        let offset = (oh * 3600 + om * 60 + os) * (neg ? -1 : 1)
        return .aware(Instant(epoch: wall.day.days * 86400 + wall.seconds - offset, micro: us))
    }
}

// MARK: - The engine clock (core/clock.py)

/// Time zone and "now" for the engine. Tests and the parity tool pass a fixed now and
/// a zone (Python's HABIT_ARENA_NOW and HABIT_ARENA_TZ); the app uses the system clock.
public struct EngineClock: Sendable {
    public let timeZone: TimeZone
    public let fixedNow: Instant?
    public let dayStartHour: Int

    public init(timeZone: TimeZone = .current, fixedNow: Instant? = nil, dayStartHour: Int = 4) {
        self.timeZone = timeZone
        self.fixedNow = fixedNow
        self.dayStartHour = dayStartHour
    }

    public func nowUTC() -> Instant { fixedNow ?? Instant.now() }
    public func nowLocal() -> WallTime { nowUTC().local(timeZone) }

    /// to_local(): an aware time in this zone's wall clock; a naive time stays as it is.
    public func toLocal(_ s: Stamp) -> WallTime {
        switch s {
        case let .aware(i): return i.local(timeZone)
        case let .naive(w): return w
        }
    }
    public func parseLocal(_ v: JSON) -> WallTime? { Timestamps.parse(v).map(toLocal) }
    public func parseLocal(_ s: String?) -> WallTime? { s.flatMap(Timestamps.parse).map(toLocal) }

    /// A naive local time as an absolute moment (Python dt.replace(tzinfo=zone), fold=0).
    public func instant(from wall: WallTime) -> Instant {
        let w = wall.day.days * 86400 + wall.seconds
        let before = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(w - 86400)))
        let after = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(w + 86400)))
        let valid = [before, after].filter { off in
            timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(w - off))) == off
        }
        let off = valid.first ?? before
        return Instant(epoch: w - off, micro: wall.micro)
    }

    /// utc_iso(): the storage format for event timestamps.
    public func utcISO(_ s: Stamp) -> String {
        switch s {
        case let .aware(i): return i.iso
        case let .naive(w): return instant(from: w).iso
        }
    }

    /// to_logical_day(dt)
    public func logicalDay(_ s: Stamp) -> LocalDay { toLocal(s).logicalDay(dayStartHour: dayStartHour) }
    public func logicalDay(_ i: Instant) -> LocalDay { i.local(timeZone).logicalDay(dayStartHour: dayStartHour) }
    public var today: LocalDay { logicalDay(nowUTC()) }
}
