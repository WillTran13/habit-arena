// Ported from core/schedule.py at commit a39408a: day types (AM, PM, Full day, Off),
// prime hours, bedtime and sleep for each night. All times are local wall-clock times
// (WallTime), like Python's naive datetimes.

import Foundation

let DAY_TYPES = ["am", "pm", "full", "off"]
let WORK_TYPES = ["am", "pm", "full"]

/// parse_hhmm() in core/schedule.py: nil unless a real 24-hour time.
func parseHHMM(_ value: JSON?) -> (Int, Int)? {
    guard let value, !value.isNull else { return nil }
    let parts = pyStr(value).trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count >= 2, let h = Int(parts[0].trimmingCharacters(in: .whitespaces)),
          let m = Int(parts[1].trimmingCharacters(in: .whitespaces)) else { return nil }
    return (0..<24).contains(h) && (0..<60).contains(m) ? (h, m) : nil
}
func validHHMM(_ v: JSON?) -> Bool { parseHHMM(v) != nil }

/// Schedule preferences (prefs_from): Settings over rules.json.
struct SchedulePrefs {
    var types: [String: (start: String, end: String)]
    var prime: [String: (String, String)?]
    var getReady: Int
    var windDown: Int
    var travel: Int
    var regularBedtime: String
    var sleepTarget: Double
    var lateEndHour: Int
    var dayStartHour: Int
}

/// A resolved day: type, start and end ("HH:MM" or nil).
struct ResolvedDay {
    var type: String
    var isSet: Bool
    var start: String?
    var end: String?
    var custom: Bool
}

struct Night {
    var bedtime: WallTime
    var wake: WallTime
    var sleepHours: Double
    var short: Bool
    var turnaround: Bool
}

extension Arena {
    func prefsFrom(_ get: (String) -> JSON?) -> SchedulePrefs {
        let sc = rules["schedule"]
        let primeCfg = rules.get("prime_hours", [:])
        func setting(_ key: String, _ d: JSON) -> JSON {
            let v = get(key) ?? .null
            if v.isNull || v == "" { return d }
            return v
        }
        var types: [String: (start: String, end: String)] = [:]
        for t in WORK_TYPES {
            let cfg = sc["day_types"][t]
            let s = setting("day_\(t)_start", cfg["start"]), e = setting("day_\(t)_end", cfg["end"])
            types[t] = (validHHMM(s) ? pyStr(s) : cfg["start"].stringValue, validHHMM(e) ? pyStr(e) : cfg["end"].stringValue)
        }
        func primeSetting(_ key: String, _ d: String) -> JSON {
            guard let v = get(key), !v.isNull else { return .string(d) }
            return v
        }
        var prime: [String: (String, String)?] = [:]
        for t in DAY_TYPES {
            let cfg = primeCfg[t]
            let s = primeSetting("prime_\(t)_start", cfg["start"].truthy ? pyStr(cfg["start"]) : "")
            let e = primeSetting("prime_\(t)_end", cfg["end"].truthy ? pyStr(cfg["end"]) : "")
            prime[t] = (validHHMM(s) && validHHMM(e)) ? (pyStr(s), pyStr(e)) : nil
        }
        let bedtime = setting("regular_bedtime", sc["regular_bedtime"])
        func minutes(_ key: String, _ d: JSON) -> Int {
            if let f = try? pyFloat(setting(key, d)), f.isFinite { return max(0, min(240, Int(f.rounded(.towardZero)))) }
            return (try? pyInt(d)) ?? 0
        }
        return SchedulePrefs(
            types: types, prime: prime,
            getReady: minutes("get_ready_minutes", sc["get_ready_minutes"]),
            windDown: minutes("wind_down_minutes", sc["wind_down_minutes"]),
            travel: minutes("travel_minutes", sc.get("travel_minutes", 0)),
            regularBedtime: validHHMM(bedtime) ? pyStr(bedtime) : sc["regular_bedtime"].stringValue,
            sleepTarget: sc["sleep_target_hours"].double ?? 7.5,
            lateEndHour: sc.get("late_end_hour", 20).int ?? 20,
            dayStartHour: rules.get("day_start_hour", 4).int ?? 4)
    }

    func resolveDay(_ entry: JSON?, _ prefs: SchedulePrefs) -> ResolvedDay {
        guard let entry, entry.truthy, let t = entry["type"].string, DAY_TYPES.contains(t) else {
            return ResolvedDay(type: "off", isSet: false, start: nil, end: nil, custom: false)
        }
        if t == "off" { return ResolvedDay(type: "off", isSet: true, start: nil, end: nil, custom: false) }
        let d = prefs.types[t] ?? ("09:00", "17:00")
        let s = validHHMM(entry["start"]) ? pyStr(entry["start"]) : d.start
        let e = validHHMM(entry["end"]) ? pyStr(entry["end"]) : d.end
        return ResolvedDay(type: t, isSet: true, start: s, end: e, custom: !(s == d.start && e == d.end))
    }

    private func clockOn(_ d: LocalDay, _ hhmm: String, afterMidnightBefore: Int = 0) -> WallTime {
        let (h, m) = parseHHMM(.string(hhmm)) ?? (0, 0)
        var dt = WallTime(day: d, hour: h, minute: m)
        if h < afterMidnightBefore { dt = dt.adding(days: 1) }
        return dt
    }

    func workSpan(_ d: LocalDay, _ day: ResolvedDay) -> (WallTime, WallTime)? {
        guard day.type != "off", let s = day.start, !s.isEmpty else { return nil }
        let start = clockOn(d, s)
        var end = clockOn(d, day.end ?? s)
        if end <= start { end = end.adding(days: 1) }
        return (start, end)
    }

    func nightAfter(_ d: LocalDay, _ day: ResolvedDay, _ next: ResolvedDay, _ prefs: SchedulePrefs) -> Night {
        let target = Int((prefs.sleepTarget * 3600).rounded())
        let preferred = clockOn(d, prefs.regularBedtime, afterMidnightBefore: 12)
        let span = workSpan(d, day)
        let nextSpan = workSpan(d + 1, next)
        let travel = prefs.travel * 60
        let earliest = span.map { $0.1.adding(seconds: travel + prefs.windDown * 60) }
        let wakeBy = nextSpan.map { $0.0.adding(seconds: -travel - prefs.getReady * 60) }
        let latest = wakeBy.map { $0.adding(seconds: -target) }
        var bed = preferred
        if let latest, latest < bed { bed = latest }
        if let earliest, earliest > bed { bed = earliest }
        var wake = bed.adding(seconds: target)
        if let wakeBy { wake = min(wake, wakeBy) }
        let hours = (wake - bed) / 3600
        let short = nextSpan != nil && hours < prefs.sleepTarget - 1e-6
        let lateEnd = span.map { $0.1.hour >= prefs.lateEndHour || $0.1.day > d } ?? false
        return Night(bedtime: bed, wake: wake, sleepHours: pyRound(hours, 2), short: short, turnaround: short && lateEnd)
    }

    /// plan_day(): everything the app needs to know about one date.
    func planDay(_ d: LocalDay, _ entries: [LocalDay: JSON], _ prefs: SchedulePrefs) -> JSON {
        let prev = resolveDay(entries[d - 1], prefs), day = resolveDay(entries[d], prefs), nxt = resolveDay(entries[d + 1], prefs)
        let before = nightAfter(d - 1, prev, day, prefs)
        let after = nightAfter(d, day, nxt, prefs)
        let prime = prefs.prime[day.type] ?? nil
        return [
            "date": .string(d.iso), "type": .string(day.type), "is_set": .bool(day.isSet), "start": JSON(day.start),
            "end": JSON(day.end), "custom": .bool(day.custom),
            "prime": prime.map { ["start": .string($0.0), "end": .string($0.1)] } ?? .null,
            "wake": .string(before.wake.hhmm), "sleep_before": .double(before.sleepHours),
            "short_before": .bool(before.short), "turnaround_before": .bool(before.turnaround),
            "bedtime": .string(after.bedtime.hhmm), "bedtime_at": .string(after.bedtime.iso),
            "next_wake": .string(after.wake.hhmm), "sleep_after": .double(after.sleepHours),
            "short_after": .bool(after.short), "turnaround_after": .bool(after.turnaround),
        ]
    }

    func planDays(_ days: [LocalDay], _ entries: [LocalDay: JSON], _ prefs: SchedulePrefs) -> [JSON] {
        days.map { planDay($0, entries, prefs) }
    }

    /// load_entries(): the current schedule from start to end (inclusive).
    func loadEntries(_ start: LocalDay, _ end: LocalDay) throws -> [LocalDay: JSON] {
        var out: [LocalDay: JSON] = [:]
        for r in try db.rows("SELECT date, type, start, end FROM schedule_days WHERE date BETWEEN ? AND ?", [.string(start.iso), .string(end.iso)]) {
            if let d = LocalDay(iso: r.v("date").stringValue) {
                out[d] = ["type": r.v("type"), "start": r.v("start"), "end": r.v("end")]
            }
        }
        return out
    }
}

/// Each date's entry as it was at a given moment (the ledger never rewrites the past).
struct ScheduleHistory {
    var items: [LocalDay: [(WallTime, JSON)]] = [:]

    init(_ arena: Arena) throws {
        var seq: [LocalDay: [(Int, WallTime, JSON)]] = [:]
        var n = 0
        for r in try arena.db.rows("SELECT date, type, start, end, effective_at FROM schedule_history ORDER BY id") {
            guard let at = arena.parseLocal(r.v("effective_at")), let d = LocalDay(iso: r.v("date").stringValue) else { continue }
            n += 1
            seq[d, default: []].append((n, at, ["type": r.v("type"), "start": r.v("start"), "end": r.v("end")]))
        }
        for (d, list) in seq {
            items[d] = list.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map { ($0.1, $0.2) }
        }
    }

    func entry(_ d: LocalDay, _ at: WallTime) -> JSON? {
        var found: JSON?
        for (when, e) in items[d] ?? [] {
            if when <= at { found = e } else { break }
        }
        return found
    }

    func entriesAround(_ d: LocalDay, _ at: WallTime) -> [LocalDay: JSON] {
        var out: [LocalDay: JSON] = [:]
        for x in [d - 1, d, d + 1] {
            if let e = entry(x, at) { out[x] = e }
        }
        return out
    }
}

/// clean_day(): check one day from a request or event.
func cleanDay(_ item: JSON) -> JSON? {
    guard let d = LocalDay(iso: String(pyStr(item.get("date", "")).prefix(10))) else { return nil }
    let t = pyStr(item.get("type", "")).lowercased()
    guard DAY_TYPES.contains(t) || t == "unset" else { return nil }
    var out: JSON = ["date": .string(d.iso), "type": .string(t), "start": .null, "end": .null]
    if WORK_TYPES.contains(t) {
        out["start"] = validHHMM(item["start"]) ? item["start"] : .null
        out["end"] = validHHMM(item["end"]) ? item["end"] : .null
    }
    return out
}
