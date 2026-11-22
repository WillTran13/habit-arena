// Small helpers so views read the engine's JSON the way the web views read their objects,
// and format dates, durations and numbers exactly like static/js/core.js.

import ArenaCore
import Foundation

extension JSON {
    /// The value as text, like a template literal would show it ("" for null).
    var str: String {
        switch self {
        case let .string(s): return s
        case let .int(i): return String(i)
        case let .double(d): return jsNumber(d)
        case let .bool(b): return b ? "true" : "false"
        default: return ""
        }
    }
    var n: Double { double ?? Double(string ?? "") ?? 0 }
    var i: Int { int ?? Int((double ?? 0).rounded(.towardZero)) }
    var on: Bool { truthy }
    var list: [JSON] { arrayValue }
    /// A dotted path: "season.week_number", "champions.0.name".
    func at(_ path: String) -> JSON {
        var cur = self
        for part in path.split(separator: ".") {
            if let n = Int(part), cur.array != nil { cur = cur[n] } else { cur = cur[String(part)] }
        }
        return cur
    }
}

/// Number#toString in JavaScript, for display: whole numbers without ".0".
func jsNumber(_ d: Double) -> String {
    if d.isNaN { return "NaN" }
    if d.isInfinite { return d > 0 ? "Infinity" : "-Infinity" }
    if d == d.rounded() && abs(d) < 1e15 { return String(Int(d)) }
    var s = String(format: "%.12g", d)
    if s.contains("e") { s = String(d) }
    return s
}

/// toLocaleString("en-US") for whole numbers: 12,480.
func grouped(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    return f.string(from: NSNumber(value: n)) ?? String(n)
}

enum Fmt {
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func day(_ iso: String) -> LocalDay? { LocalDay(iso: String(iso.prefix(10))) }
    static func shortDate(_ iso: String) -> String {
        guard let d = day(iso) else { return iso }
        return "\(months[d.month - 1]) \(d.day)"
    }
    static func longDate(_ iso: String) -> String {
        guard let d = day(iso) else { return iso }
        return "\(months[d.month - 1]) \(d.day), \(d.year)"
    }
    static func weekdayName(_ iso: String) -> String {
        guard let d = day(iso) else { return "" }
        return weekdays[d.pythonWeekday]
    }
    static func dayDiff(_ a: String, _ b: String) -> Int {
        guard let x = day(a), let y = day(b) else { return 0 }
        return x - y
    }
    static func addDays(_ iso: String, _ n: Int) -> String { day(iso).map { ($0 + n).iso } ?? iso }
    /// hours(mins) in core.js: 2.5, or 12 once it is ten or more.
    static func hours(_ mins: Double) -> String {
        let h = mins / 60
        return h >= 10 ? String(Int(h.rounded())) : jsNumber((h * 10).rounded() / 10)
    }
    /// clock(seconds): "MM:SS", minutes can pass 59.
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

/// Timestamps from the engine: Python isoformat ("2026-11-21T23:51:02.123456+00:00").
enum ISODate {
    private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    static func parse(_ s: String) -> Date? {
        if s.isEmpty { return nil }
        if let d = withFraction.date(from: s) ?? plain.date(from: s) { return d }
        if case let .aware(i)? = Timestamps.parse(s) { return i.date }
        return nil
    }
}
