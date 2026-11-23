// The deadline forecast and the what-if check (asked for on November 22, 2026): will every
// deadline make it, and what happens if I rest on a day or move a due date?
//
// Each day has room for deadline matches: the free hours left after the shift, sleep and the
// day's overhead (the same numbers as the rest planner, Rest.swift), at most the daily focus
// limit; today only the hours left before bedtime count, and a Busy day or a rest day has none.
// The room goes to the open deadline due soonest. That order (earliest deadline first) finishes
// every deadline on time whenever any order can. A deadline is
//   ok     finished by its plan end (the due date minus the buffer days),
//   tight  finished only in the buffer, by the due date,
//   late   not finished by the due date: short by some matches.
// The latest start runs the other way: as late as possible, from the plan end back. The what-if
// check runs it again with one more rest day, for each of the next 14 days, and says which days
// are safe to rest. It assumes deadline work comes first; weekly goals come after.

import Foundation

struct DeadlineLoad {
    var id: String
    var title: String
    var due: LocalDay
    var planEnd: LocalDay
    var hours: Double          // match hours still needed
    var matchHours: Double     // one match of this Champion
}

struct DeadlineForecast {
    var status: String         // ok, tight, late
    var finish: LocalDay?
    var shortHours: Double
}

enum DeadlinePlanner {
    static func allocate(_ loads: [DeadlineLoad], room: [LocalDay: Double], from start: LocalDay) -> [String: DeadlineForecast] {
        let eps = 1e-9
        var left: [String: Double] = [:]
        var finish: [String: LocalDay] = [:]
        for l in loads {
            left[l.id] = max(0, l.hours)
            if l.hours <= eps { finish[l.id] = start }
        }
        let order = loads.sorted { ($0.due, $0.id) < ($1.due, $1.id) }
        if let last = loads.map(\.due).max(), last >= start {
            var d = start
            while d <= last {
                var r = room[d] ?? 0
                for l in order where r > eps && d <= l.due {
                    let need = left[l.id] ?? 0
                    guard need > eps else { continue }
                    let take = min(r, need)
                    left[l.id] = need - take
                    r -= take
                    if need - take <= eps { finish[l.id] = d }
                }
                d = d + 1
            }
        }
        var out: [String: DeadlineForecast] = [:]
        for l in loads {
            if let f = finish[l.id] {
                out[l.id] = DeadlineForecast(status: f <= l.planEnd ? "ok" : "tight", finish: f, shortHours: 0)
            } else {
                out[l.id] = DeadlineForecast(status: "late", finish: nil, shortHours: max(0, left[l.id] ?? 0))
            }
        }
        return out
    }

    /// As late as possible: walking back from the last plan end, each day's room goes to the
    /// deadline whose plan end is latest. A deadline's first day in that schedule is the latest
    /// day it can start and still be done by its plan end (nil: it cannot, or needs nothing).
    static func latestStarts(_ loads: [DeadlineLoad], room: [LocalDay: Double], from start: LocalDay) -> [String: LocalDay] {
        let eps = 1e-9
        var left: [String: Double] = [:]
        for l in loads { left[l.id] = max(0, l.hours) }
        var first: [String: LocalDay] = [:]
        let order = loads.sorted { ($0.planEnd, $0.id) > ($1.planEnd, $1.id) }
        guard let last = loads.map(\.planEnd).max(), last >= start else { return [:] }
        var d = last
        while d >= start {
            var r = room[d] ?? 0
            for l in order where r > eps && d <= l.planEnd {
                let need = left[l.id] ?? 0
                guard need > eps else { continue }
                let take = min(r, need)
                left[l.id] = need - take
                r -= take
                first[l.id] = d
            }
            d = d - 1
        }
        return first.filter { (left[$0.key] ?? 0) <= eps }
    }

    static func rank(_ status: String) -> Int { ["ok": 0, "tight": 1, "late": 2][status] ?? 0 }

    /// The days where a rest day puts a deadline out of reach: with no room that day, a deadline
    /// that can be done by its due date no longer can (the what-if check rates the day late).
    /// The deadline named is the one due soonest. Used by the rest day planner (Rest.swift).
    static func restBlocks(_ loads: [DeadlineLoad], room: [LocalDay: Double], from start: LocalDay, days: [LocalDay]) -> [LocalDay: String] {
        let now = allocate(loads, room: room, from: start)
        let order = loads.sorted { ($0.due, $0.id) < ($1.due, $1.id) }
        var out: [LocalDay: String] = [:]
        for d in days where d >= start && (room[d] ?? 0) > 1e-9 {
            var r = room
            r[d] = 0
            let alt = allocate(loads, room: r, from: start)
            if let l = order.first(where: { now[$0.id]?.status != "late" && alt[$0.id]?.status == "late" }) { out[d] = l.title }
        }
        return out
    }
}

extension Arena {
    /// Room for deadline matches on each day from `start` to `end` (hours).
    func deadlineRoom(_ start: LocalDay, _ end: LocalDay, _ prefs: SchedulePrefs, busy: [LocalDay: String],
                      rest: Set<LocalDay>) throws -> [LocalDay: Double] {
        let s = restSettings(prefs)
        let entries = try loadEntries(start - 1, end + 1)
        var room: [LocalDay: Double] = [:]
        var d = start
        while d <= end {
            if busy[d] != nil || rest.contains(d) {
                room[d] = 0
            } else {
                let work = workHours(planDay(d, entries, prefs), prefs, s)
                room[d] = min(s.focusLimit, max(0, s.wakingHours - work - s.overheadHours))
            }
            d = d + 1
        }
        // Today: only the hours left before bedtime, less the wind-down (rules: deadlines.wind_down_hours).
        if let r = room[start], r > 0, let (bh, bm) = parseHHMM(planDay(start, entries, prefs)["bedtime"]) {
            var bed = WallTime(day: start, hour: bh, minute: bm)
            if bh < 12 { bed = bed.adding(days: 1) }
            let windDown = rules.get("deadlines", [:]).get("wind_down_hours", 0.5).double ?? 0.5
            room[start] = min(r, max(0, (bed - nowLocal()) / 3600 - windDown))
        }
        return room
    }

    /// The open deadlines as loads: match hours still needed, at the Champion's match length.
    func deadlineLoads(_ summary: [JSON], due overrides: [String: LocalDay]) throws -> [DeadlineLoad] {
        let buffer = rules.get("deadlines", [:]).get("buffer_days", 1).int ?? 1
        var out: [DeadlineLoad] = []
        for d in summary where !d["is_done"].truthy {
            let id = pyStr(d["id"])
            guard var due = LocalDay(iso: String(d["due_date"].stringValue.prefix(10))) else { continue }
            if let o = overrides[id] { due = o }
            let minutes = try db.row("SELECT default_duration FROM champions WHERE id = ?", [d["champion_id"]])?.v("default_duration").int ?? 25
            let length = Double(max(1, minutes)) / 60
            let needed = max(0, (d["estimate_matches"].int ?? 0) - (d["matches_done"].int ?? 0))
            out.append(DeadlineLoad(id: id, title: d["title"].stringValue, due: due, planEnd: due - buffer,
                                    hours: Double(needed) * length, matchHours: length))
        }
        return out
    }

    /// The deadline forecast, and the what-if check for each of the next 14 days.
    /// `rest`: rest days to try; `due`: due dates to try (deadline id to date). Nothing is saved.
    public func deadlinePlan(rest: [String] = [], due: [String: String] = [:]) throws -> JSON {
        _ = try rebuildDatabase()
        let t = today
        let settings = try settingsMap()
        let prefs = prefsFrom { settings[$0] }
        let overrides = due.compactMapValues { LocalDay(iso: String($0.prefix(10))) }
        let loads = try deadlineLoads(try deadlinesSummary(), due: overrides)
        let scan = 14
        let end = max(t + scan - 1, loads.map(\.due).max() ?? t)
        let busy = try busyMap(t, end)
        let tried = Set(rest.compactMap { LocalDay(iso: String($0.prefix(10))) })
        let base = try deadlineRoom(t, end, prefs, busy: busy, rest: tried)
        let now = DeadlinePlanner.allocate(loads, room: base, from: t)
        let latest = DeadlinePlanner.latestStarts(loads, room: base, from: t)
        let playedToday = try matchDays(t, t).contains(t)
        func r1(_ x: Double) -> Double { (x * 10).rounded() / 10 }

        var days: [JSON] = []
        for i in 0..<scan {
            let d = t + i
            if let reason = busy[d] {
                days.append(["date": .string(d.iso), "rating": "busy", "reason": .string(reason)])
                continue
            }
            if tried.contains(d) { days.append(["date": .string(d.iso), "rating": "tried"]); continue }
            if d == t && playedToday { days.append(["date": .string(d.iso), "rating": "played"]); continue }
            var room = base
            room[d] = 0
            let alt = DeadlinePlanner.allocate(loads, room: room, from: t)
            var worst: (rank: Int, item: JSON)?
            for l in loads {
                guard let a = now[l.id], let b = alt[l.id] else { continue }
                let rb = DeadlinePlanner.rank(b.status)
                let worse = rb > DeadlinePlanner.rank(a.status) || (b.status == "late" && b.shortHours > a.shortHours + 1e-9)
                if worse, worst == nil || rb > worst!.rank {
                    worst = (rb, ["id": .string(l.id), "title": .string(l.title), "from": .string(a.status), "to": .string(b.status),
                                  "short_matches": .int(Int((b.shortHours / l.matchHours - 1e-9).rounded(.up)))])
                }
            }
            days.append(["date": .string(d.iso), "rating": .string(worst == nil ? "safe" : worst!.rank >= 2 ? "late" : "tight"),
                         "room": .double(r1(base[d] ?? 0)), "worst": worst?.item ?? .null])
        }
        let list: [JSON] = loads.map { l in
            let f = now[l.id] ?? DeadlineForecast(status: "late", finish: nil, shortHours: l.hours)
            return ["id": .string(l.id), "title": .string(l.title), "due": .string(l.due.iso), "plan_end": .string(l.planEnd.iso),
                    "status": .string(f.status), "finish": f.finish.map { .string($0.iso) } ?? .null,
                    "spare_days": f.finish.map { .int(l.due - $0) } ?? .null,
                    "latest_start": latest[l.id].map { .string($0.iso) } ?? .null,
                    "short_matches": .int(Int((f.shortHours / l.matchHours - 1e-9).rounded(.up))), "hours": .double(r1(l.hours))]
        }
        var dueOut = JSONObject()
        for (k, v) in overrides { dueOut[k] = .string(v.iso) }
        return ["today": .string(t.iso), "deadlines": .array(list), "days": .array(days),
                "rest": JSON(strings: tried.sorted().map(\.iso)), "due": .object(dueOut)]
    }

    /// Split a deadline into steps: one quest each for the deadline's Champion, due at even
    /// points up to the plan end. One action, so one undo removes them all.
    func deadlineSteps(_ b: JSON) throws -> JSON {
        guard let row = try db.row("SELECT id, champion_id, title, due_date, is_done FROM deadlines WHERE id = ?", [b["id"]]) else {
            throw APIError("This deadline is gone.", code: "not_found")
        }
        if row.v("is_done").truthy { throw APIError("This deadline is done already.", code: "done") }
        let titles = b["steps"].arrayValue.map { pyPrefix(pyStrip(pyStr($0)), 140) }.filter { !$0.isEmpty }
        let most = rules.get("deadlines", [:]).get("max_steps", 12).int ?? 12
        if titles.isEmpty { throw APIError("Write at least one step.", code: "empty") }
        if titles.count > most { throw APIError("At most \(most) steps at a time.", code: "too_many") }
        guard let due = LocalDay(iso: String(row.v("due_date").stringValue.prefix(10))) else { throw APIError("This deadline has no due date.", code: "no_due_date") }
        let t = today
        let buffer = rules.get("deadlines", [:]).get("buffer_days", 1).int ?? 1
        let end = max(t, due - buffer)
        let before = try db.row("SELECT COUNT(*) AS n FROM deadline_steps WHERE deadline_id = ?", [row.v("id")])?.v("n").int ?? 0
        var made: [JSON] = []
        for (k, title) in titles.enumerated() {
            let day = t + Int((Double(end - t) * Double(k + 1) / Double(titles.count)).rounded())
            let data: JSON = [
                "id": .string(newID("t")), "champion_id": row.v("champion_id"), "title": .string(title), "size": "small",
                "is_main_quest": false, "physical_action": "", "due_date": .string(day.iso), "node_id": .null,
                "deadline_id": row.v("id"), "step": .int(before + k + 1),
            ]
            try event("task_created", data)
            made.append(data)
        }
        return ["deadline_id": row.v("id"), "title": row.v("title"), "tasks": .array(made)]
    }
}
