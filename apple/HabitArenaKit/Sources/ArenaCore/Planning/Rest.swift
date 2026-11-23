// The rest day planner (asked for on November 22, 2026): one rest day a week, placed where it
// helps most, and never on a day a deadline needs. A rest day is a day with no matches; work
// shifts still happen. Swift only: Python's health check picks a day by its shift type alone.
//
// The model (every number is in rules.json → rest_planner):
//  1. Strain of a day, in hours: work (a shift counts at least min_shift_hours, plus travel both
//     ways), matches, and a sleep penalty. Each hour of sleep under the target the night before
//     counts sleep_debt_weight hours; a quick return (under 11 h between a late shift and the
//     next one) adds quick_return_hours. Quick returns cut sleep and raise fatigue (Vedaa et al.
//     2017; 2025), and fatigue builds over shifts in a row and with shifts over 8 h (Folkard &
//     Tucker 2003).
//  2. Fatigue is a running average of strain: F = carry × F(yesterday) + (1 − carry) × strain. It
//     builds over hard days in a row and fades on light ones (effort-recovery model, Meijman &
//     Mulder 1998). A day with no matches recovers more: it keeps only rest_carry of
//     yesterday's fatigue (detachment helps recovery; Sonnentag & Fritz 2007).
//  3. The week's matches still have to happen. Resting on a day moves its share to the other
//     free days, in proportion to their free time, never above the daily focus limit.
//  4. Each day is scored as the rest day: the highest fatigue left in the week, plus the time
//     above the comfort line, plus any work that no longer fits. Spikes in load matter more than
//     steady load (Gabbett 2016), so the score watches the peak. The lowest score wins.
//  5. A day is blocked when resting there puts a deadline out of reach. The check is the deadline
//     forecast's own (DeadlinePlan.swift: every open deadline, earliest due first, the due day
//     counts), so the rest day picker and the what-if check always agree (fixed November 23,
//     2026: the picker counted only the days before the due date, one deadline at a time).

import Foundation

struct RestSettings {
    var minShiftHours = 8.0
    var wakingHours = 16.5
    var overheadHours = 2.0
    var focusLimit = 4.0
    var carry = 0.6
    var restCarry = 0.4
    var sleepDebtWeight = 2.0
    var quickReturnHours = 1.0
    var comfortHours = 10.0
    var excessWeight = 0.5
    var shortfallWeight = 2.0
    var loadedDayHours = 6.0
    var goodMargin = 0.25
    var okMargin = 0.75
}

struct RestDayInput {
    var date: LocalDay
    var type: String          // am, pm, full, off
    var workHours: Double     // shift and travel; 0 on a day off
    var sleepHours: Double    // sleep the night before
    var sleepDebt: Double     // hours under the sleep target the night before
    var quickReturn: Bool
    var doneHours: Double     // matches already played that day
    var fixed: Bool           // past, or today with a match played: it cannot become the rest day
    var busy: String?         // a Busy day reason; "rest" is a planned rest day

    var plannedRest: Bool { busy?.lowercased() == "rest" }
}

/// The open deadlines and the room for them each day (the deadline forecast's numbers).
struct DeadlineCheck {
    var loads: [DeadlineLoad]
    var room: [LocalDay: Double]
}

struct RestOption {
    var date: LocalDay
    var score: Double
    var peak: Double
    var blocked: String?      // the deadline this rest day would put out of reach
    var why: [JSON]
    var rating = "ok"
}

struct RestPlanResult {
    var best: LocalDay?
    var options: [RestOption]
    var peakWithoutRest: Double
    var shortfall: Double
    var strain: [LocalDay: Double]   // each day's strain with no new rest day
}

enum RestPlanner {
    /// Time left in a day for matches: waking hours minus work and daily overhead.
    static func freeHours(_ d: RestDayInput, _ s: RestSettings) -> Double {
        max(0, s.wakingHours - d.workHours - s.overheadHours)
    }

    /// Spreads `need` hours over `open` days in proportion to their free time, each day at most
    /// the focus limit (water filling). Returns hours per day, and the hours that did not fit.
    static func spread(_ need: Double, over open: [RestDayInput], _ s: RestSettings) -> ([LocalDay: Double], Double) {
        var alloc: [LocalDay: Double] = [:], room: [LocalDay: Double] = [:], weight: [LocalDay: Double] = [:]
        for d in open {
            let free = freeHours(d, s)
            room[d.date] = min(s.focusLimit, free)
            weight[d.date] = free
            alloc[d.date] = 0
        }
        var left = max(0, need)
        var active = open.map(\.date).filter { (room[$0] ?? 0) > 1e-9 }
        while left > 1e-9 && !active.isEmpty {
            let total = active.reduce(0.0) { $0 + (weight[$1] ?? 0) }
            guard total > 1e-9 else { break }
            let full = active.filter { left * (weight[$0] ?? 0) / total >= (room[$0] ?? 0) - (alloc[$0] ?? 0) - 1e-9 }
            if full.isEmpty {
                for d in active { alloc[d, default: 0] += left * (weight[d] ?? 0) / total }
                left = 0
            } else {
                for d in full {
                    left -= (room[d] ?? 0) - (alloc[d] ?? 0)
                    alloc[d] = room[d]
                }
                active.removeAll { full.contains($0) }
            }
        }
        return (alloc, max(0, left))
    }

    /// Strain and fatigue of each day if `rest` becomes the rest day (nil: no new rest day).
    static func simulate(_ days: [RestDayInput], rest: LocalDay?, need: Double, carryIn: Double, _ s: RestSettings)
        -> (fatigue: [Double], strain: [Double], shortfall: Double) {
        let open = days.filter { !$0.fixed && $0.date != rest && $0.busy == nil }
        let (alloc, short) = spread(need, over: open, s)
        var f = carryIn
        var fatigue: [Double] = [], strain: [Double] = []
        for d in days {
            let sleep = d.sleepDebt * s.sleepDebtWeight + (d.quickReturn ? s.quickReturnHours : 0)
            let matches = d.doneHours + (alloc[d.date] ?? 0)
            let load = d.workHours + matches + sleep
            // A day with no matches recovers more: less of yesterday's fatigue carries over.
            let resting = d.date == rest || matches < 1e-9
            f = (resting ? s.restCarry : s.carry) * f + (1 - s.carry) * load
            fatigue.append(f)
            strain.append(load)
        }
        return (fatigue, strain, short)
    }

    /// The score of a week (lower is better) and its peak, counted from day `start` on.
    static func score(_ fatigue: [Double], from start: Int, shortfall: Double, _ s: RestSettings) -> (score: Double, peak: Double) {
        let window = fatigue[start...]
        let peak = window.max() ?? 0
        let excess = window.reduce(0.0) { $0 + max(0, $1 - s.comfortHours) }
        return (peak + s.excessWeight * excess + s.shortfallWeight * shortfall, peak)
    }

    /// `blocks`: the days a rest day would put a deadline out of reach, with that deadline's title
    /// (DeadlinePlanner.restBlocks).
    static func plan(_ days: [RestDayInput], need: Double, blocks: [LocalDay: String] = [:], carryIn: Double,
                     _ s: RestSettings) -> RestPlanResult {
        let base = simulate(days, rest: nil, need: need, carryIn: carryIn, s)
        var strain: [LocalDay: Double] = [:]
        for (i, d) in days.enumerated() { strain[d.date] = base.strain[i] }
        guard let start = days.firstIndex(where: { !$0.fixed }) else {
            return RestPlanResult(best: nil, options: [], peakWithoutRest: base.fatigue.max() ?? 0, shortfall: base.shortfall, strain: strain)
        }
        let basePeak = score(base.fatigue, from: start, shortfall: base.shortfall, s).peak

        let openStrain = days.filter { !$0.fixed }.map { strain[$0.date] ?? 0 }
        let heaviest = openStrain.max() ?? 0

        var options: [RestOption] = []
        for (i, d) in days.enumerated() where !d.fixed {
            let sim = simulate(days, rest: d.date, need: need, carryIn: carryIn, s)
            let (sc, pk) = score(sim.fatigue, from: start, shortfall: sim.shortfall, s)
            let blocked = blocks[d.date]
            // Why this day: the strongest reasons first, at most two.
            var why: [JSON] = []
            if let b = blocked { why.append(["code": "deadline", "title": .string(b)]) }
            if d.quickReturn { why.append(["code": "quick_return", "hours": .double(round1(d.sleepHours))]) }
            else if d.sleepDebt > 0.25 { why.append(["code": "short_night", "hours": .double(round1(d.sleepHours))]) }
            var streak = 0
            var j = i - 1
            while j >= 0 && base.strain[j] >= s.loadedDayHours { streak += 1; j -= 1 }
            if streak >= 3 { why.append(["code": "streak", "n": .int(streak)]) }
            if abs((strain[d.date] ?? 0) - heaviest) < 1e-9 && heaviest >= s.loadedDayHours {
                why.append(["code": "heaviest", "hours": .double(round1(heaviest))])
            }
            if pk < basePeak - 0.05 { why.append(["code": "peak", "from": .double(round1(basePeak)), "to": .double(round1(pk))]) }
            if d.type == "full" { why.append(["code": "full_day"]) }
            if d.type == "off" && d.workHours == 0 { why.append(["code": "day_off"]) }
            options.append(RestOption(date: d.date, score: sc, peak: pk, blocked: blocked, why: Array(why.prefix(2))))
        }

        let open = options.filter { $0.blocked == nil }
        var best: LocalDay?
        if let low = open.map(\.score).min() {
            // Ties: the heavier day, then the earlier one.
            best = open.filter { $0.score - low < 1e-9 }
                .sorted { a, b in
                    let sa = strain[a.date] ?? 0, sb = strain[b.date] ?? 0
                    return abs(sa - sb) > 1e-9 ? sa > sb : a.date < b.date
                }.first?.date
            for k in options.indices {
                let o = options[k]
                if o.blocked != nil { options[k].rating = "blocked" }
                else if o.date == best { options[k].rating = "best" }
                else if o.score <= low + s.goodMargin { options[k].rating = "good" }
                else if o.score <= low + s.okMargin { options[k].rating = "ok" }
                else { options[k].rating = "costly" }
            }
        } else {
            for k in options.indices { options[k].rating = "blocked" }
        }
        return RestPlanResult(best: best, options: options, peakWithoutRest: basePeak, shortfall: base.shortfall, strain: strain)
    }

    static func round1(_ x: Double) -> Double { (x * 10).rounded() / 10 }
}

extension Arena {
    func restSettings(_ prefs: SchedulePrefs) -> RestSettings {
        let r = rules.get("rest_planner", [:])
        var s = RestSettings()
        func num(_ k: String, _ d: Double) -> Double { r[k].double ?? r[k].int.map(Double.init) ?? d }
        s.minShiftHours = num("min_shift_hours", s.minShiftHours)
        s.wakingHours = max(0, 24 - prefs.sleepTarget)
        s.overheadHours = num("daily_overhead_hours", s.overheadHours)
        s.focusLimit = rules.limits["daily_focus_hours_limit"].double ?? s.focusLimit
        s.carry = num("fatigue_carry", s.carry)
        s.restCarry = num("rest_day_carry", s.restCarry)
        s.sleepDebtWeight = num("sleep_debt_weight", s.sleepDebtWeight)
        s.quickReturnHours = num("quick_return_hours", s.quickReturnHours)
        s.comfortHours = num("comfort_hours", s.comfortHours)
        s.excessWeight = num("excess_weight", s.excessWeight)
        s.shortfallWeight = num("shortfall_weight", s.shortfallWeight)
        s.loadedDayHours = num("loaded_day_hours", s.loadedDayHours)
        s.goodMargin = num("good_margin_hours", s.goodMargin)
        s.okMargin = num("ok_margin_hours", s.okMargin)
        return s
    }

    /// Hours of work on a planned day: the shift (at least the minimum) plus travel both ways.
    func workHours(_ p: JSON, _ prefs: SchedulePrefs, _ s: RestSettings) -> Double {
        guard p["is_set"].truthy, p["type"].stringValue != "off",
              let (sh, sm) = parseHHMM(p["start"]), let (eh, em) = parseHHMM(p["end"]) else { return 0 }
        var minutes = (eh * 60 + em) - (sh * 60 + sm)
        if minutes <= 0 { minutes += 24 * 60 }
        return max(s.minShiftHours, Double(minutes) / 60) + Double(prefs.travel * 2) / 60
    }

    /// Match hours per logical day, from `start` to `end`.
    func matchHoursByDay(_ start: LocalDay, _ end: LocalDay) throws -> [LocalDay: Double] {
        var out: [LocalDay: Double] = [:]
        for r in try db.rows("SELECT start_time, duration_minutes FROM matches WHERE start_time BETWEEN ? AND ?",
                             [.string((start - 1).iso), .string((end + 2).iso)]) {
            guard let st = parseLocal(r.v("start_time")) else { continue }
            let d = logicalDayOf(st)
            if start <= d && d <= end { out[d, default: 0] += Double(r.v("duration_minutes").int ?? 0) / 60 }
        }
        return out
    }

    /// The match hours a week still needs: each active Champion's goal left (or its deadlines'
    /// pace this week, if more), at the Champion's own match length.
    func restNeed(_ weekStart: LocalDay, deadlines: [JSON], today: LocalDay) throws -> Double {
        let thisWeek = weekStart == today.weekStart
        var deadlineWeek: [String: Int] = [:]
        if thisWeek {
            for d in deadlines where !d["is_done"].truthy {
                deadlineWeek[pyStr(d["champion_id"]), default: 0] += d["pace"]["matches_this_week"].int ?? 0
            }
        }
        var hours = 0.0
        for c in try db.rows("SELECT id, weekly_goal, default_duration, mode FROM champions WHERE is_vitality = 0 AND is_benched = 0 AND is_retired = 0") {
            let id = pyStr(c.v("id"))
            let length = Double(c.v("default_duration").int ?? 25) / 60
            var left = 0
            if thisWeek, let w = try db.row("SELECT goal, wins, frozen FROM weeks WHERE champion_id = ? AND week_start = ?",
                                            [c.v("id"), .string(weekStart.iso)]) {
                if w.v("frozen").truthy { continue }
                left = max(0, (w.v("goal").int ?? 0) - (w.v("wins").int ?? 0))
            } else if pyStr(c.v("mode")) != "normal" {
                left = c.v("weekly_goal").int ?? 0
            }
            hours += Double(max(left, deadlineWeek[id] ?? 0)) * length
        }
        return hours
    }

    /// The open deadlines and the room for them each day from today, as the deadline forecast
    /// sees them (DeadlinePlan.swift), up to `end` or the last due date.
    func deadlineCheck(_ deadlines: [JSON], through end: LocalDay, _ prefs: SchedulePrefs, today: LocalDay) throws -> DeadlineCheck {
        let loads = try deadlineLoads(deadlines, due: [:])
        guard !loads.isEmpty else { return DeadlineCheck(loads: [], room: [:]) }
        let last = max(end, loads.map(\.due).max() ?? today, today)
        return DeadlineCheck(loads: loads, room: try deadlineRoom(today, last, prefs, busy: try busyMap(today, last), rest: []))
    }

    /// The rest plan of one week: each day rated as the rest day, and the best one. `check`: the
    /// deadlines and their room, when the caller has them already (checkWeeks does, for two weeks).
    func restPlan(_ weekStart: LocalDay, _ entries: [LocalDay: JSON], _ prefs: SchedulePrefs, busy: [LocalDay: String],
                  deadlines: [JSON], today: LocalDay, check: DeadlineCheck? = nil) throws -> JSON {
        let s = restSettings(prefs)
        var all = entries
        for (d, e) in try loadEntries(weekStart - 8, weekStart - 1) where all[d] == nil { all[d] = e }
        let played = try matchHoursByDay(weekStart - 7, weekStart + 6)
        func input(_ d: LocalDay) -> RestDayInput {
            let p = planDay(d, all, prefs)
            let sleep = p["sleep_before"].double ?? prefs.sleepTarget
            let done = d <= today ? (played[d] ?? 0) : 0
            return RestDayInput(date: d, type: p["type"].stringValue, workHours: workHours(p, prefs, s), sleepHours: sleep,
                                sleepDebt: p["short_before"].truthy ? max(0, prefs.sleepTarget - sleep) : 0,
                                quickReturn: p["turnaround_before"].truthy, doneHours: done,
                                fixed: d < today || (d == today && done > 0), busy: busy[d])
        }
        // Fatigue coming into the week, from the week before.
        let before = (1...7).reversed().map { input(weekStart - $0) }.map { d -> RestDayInput in var x = d; x.fixed = true; return x }
        let carryIn = RestPlanner.simulate(before, rest: nil, need: 0, carryIn: 0, s).fatigue.last ?? 0
        let days = (0..<7).map { input(weekStart + $0) }
        // The days a rest day would put a deadline out of reach: the deadline forecast's own check,
        // over every open deadline (also those due after this week) and the same room each day.
        var blocks: [LocalDay: String] = [:]
        let open = days.filter { !$0.fixed }.map(\.date)
        if !open.isEmpty {
            let c = try check ?? deadlineCheck(deadlines, through: weekStart + 6, prefs, today: today)
            if !c.loads.isEmpty { blocks = DeadlinePlanner.restBlocks(c.loads, room: c.room, from: today, days: open) }
        }
        let need = try restNeed(weekStart, deadlines: deadlines, today: today)
        let r = RestPlanner.plan(days, need: need, blocks: blocks, carryIn: carryIn, s)
        let byDate = Dictionary(r.options.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        let out: [JSON] = days.map { d in
            let o = byDate[d.date]
            return [
                "date": .string(d.date.iso), "rating": .string(o?.rating ?? (d.date == today ? "played" : "past")),
                "can_rest": .bool(o != nil && o?.blocked == nil), "planned": .bool(d.plannedRest),
                "rested": .bool(d.date < today && d.doneHours == 0),
                "strain": .double(RestPlanner.round1(r.strain[d.date] ?? 0)), "peak": o.map { .double(RestPlanner.round1($0.peak)) } ?? .null,
                "blocked": o?.blocked.map { .string($0) } ?? .null, "why": .array(o?.why ?? []),
            ]
        }
        return ["best": r.best.map { .string($0.iso) } ?? .null, "need_hours": .double(RestPlanner.round1(need)),
                "peak_without_rest": .double(RestPlanner.round1(r.peakWithoutRest)), "shortfall": .double(RestPlanner.round1(r.shortfall)),
                "days": .array(out)]
    }
}
