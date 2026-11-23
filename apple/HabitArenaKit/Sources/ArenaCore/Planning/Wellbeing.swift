// The weekly wellbeing check (asked for on November 22, 2026): is this a healthy week? Four
// parts, each rated good (0), watch (1) or strained (2) from the app's own data, with the
// reasons and what to do next. The week is healthy when no part needs watching; one strained
// part makes it a strained week.
//
//   Sleep     the planned sleep the night before each day (from the shifts): short nights,
//             very short nights, quick turnarounds after a late shift.
//   Load      shift hours plus match hours, with the rest of this week at the usual pace;
//             long days; the jump against the usual week (the last 4 weeks with data).
//   Recovery  days in a row with matches (no rest day), late finishes; Recall breaks per win
//             (a small thing to try, never the status).
//   Mood      the evening mood (1 to 5): low days, a drop from last week; low energy at match
//             start. Low on most days for two weeks: a calm note to talk to someone.
//
// Research behind the lines (the numbers live in rules.json "wellbeing"):
//  - Adults need 7 or more hours of sleep a night; 6 or fewer does not sustain health
//    (AASM and Sleep Research Society consensus, Watson et al. 2015).
//  - Less than 11 hours between shifts ("quick returns") cuts sleep and raises fatigue
//    (Vedaa et al. 2016); risk grows over successive and long shifts (Folkard and Tucker 2003).
//  - More than 55 hours of work a week: 1.66 times the risk of depressive symptoms and 1.74
//    times the risk of anxiety symptoms against 35 to 40 hours (Virtanen et al. 2011, Whitehall
//    II), and more stroke and heart disease (WHO and ILO, 2021). 50 hours is the early line.
//  - A sudden jump in load against the usual is what breaks people down; 0.8 to 1.3 times the
//    usual is the safe band (Gabbett 2016, the acute to chronic workload ratio).
//  - Recovery needs time off and distance from work: detachment goes with less exhaustion and
//    better sleep (Sonnentag and Fritz 2007; Wendsche and Lohmann-Haislah 2017, 91 samples).
//  - Short breaks raise vigor and lower fatigue (Albulescu et al. 2022).
//  - A low mood that lasts more than 2 weeks is a reason to talk to a doctor (NHS guidance).
// It is a mirror, not a diagnosis: it only sees what the app sees.

import Foundation

/// The lines of the check: rules.json "wellbeing" (these are the defaults).
struct WellbeingSettings {
    var veryShortSleep = 6.0
    var shortNightsWatch = 2, shortNightsStrained = 4, veryShortStrained = 2
    var quickWatch = 2, quickStrained = 3
    var hoursWatch = 50.0, hoursStrained = 55.0
    var longDayHours = 10.0, longDaysWatch = 2, longDaysStrained = 4
    var chronicWeeks = 4, minChronicHours = 10.0, jumpWatch = 1.3, jumpStrained = 1.5
    var noRestWatch = 7, noRestStrained = 12
    var lateHour = 22, lateWatch = 3
    var breakShareWatch = 0.5, breakMinWins = 4
    var moodLowMax = 2, moodLowWatch = 2, moodLowStrained = 4, moodDropWatch = 1.0
    var energyLowShareWatch = 0.5, energyMinMatches = 4
    var supportDays = 14, supportLowDays = 8, supportMinLogs = 7, supportLowShare = 0.7
    var historyWeeks = 8
    var projectMinDays = 3       // with no usual pace yet, this week's own pace counts from this many days
}

/// What happened, or is planned, on one day.
struct WellbeingDay {
    var date: LocalDay
    var shift = false
    var workHours = 0.0          // the shift (at least the minimum shift), without travel
    var travelHours = 0.0
    var focusHours = 0.0         // match time played
    var matches = 0, wins = 0, breaks = 0, lateFinishes = 0
    var sleepBefore = 7.5        // planned sleep the night before, from the shifts
    var shortBefore = false
    var quickReturn = false      // a short night after a late shift
    var bedtimeBefore: String? = nil
    var sleepLogged = false, workout = false, outside = false
    var careCP = 0
    var mood: Int? = nil         // 1 to 5, from the evening check
    var energyLow = 0, energyAll = 0
    var restPlanned = false

    init(date: LocalDay) { self.date = date }
}

/// One week to check, with what the weeks before it say.
struct WellbeingWeek {
    var weekStart: LocalDay
    var today: LocalDay
    var days: [WellbeingDay]             // Monday to Sunday
    var usualHours: Double? = nil        // the average week of the last weeks with data
    var usualFocusPerDay: Double? = nil
    var daysWithoutRest = 0              // days in a row with matches, up to today or the week's end
    var lastWeekMood: Double? = nil
    var recentMoods: [Int] = []          // the last 14 days, for the two-week rule
    var restBest: LocalDay? = nil        // the rest planner's day (this week only)
}

enum Wellbeing {
    /// Suggestions of the same level come in this order: the most useful first.
    static let order = ["support", "hours_high_work", "hours_high", "no_rest", "load_jump", "short_night_ahead", "short_nights",
                        "quick_returns", "mood_low", "long_days", "mood_drop", "few_breaks", "late_finishes", "energy_low"]

    static func r1(_ x: Double) -> Double { (x * 10).rounded() / 10 }
    static func r2(_ x: Double) -> Double { (x * 100).rounded() / 100 }

    static func evaluate(_ w: WellbeingWeek, _ s: WellbeingSettings) -> JSON {
        let eps = 1e-9
        let days = w.days
        let done = days.filter { $0.date <= w.today }
        let ahead = days.filter { $0.date > w.today }
        var tips: [(level: Int, code: String, pillar: String, vars: JSON)] = []
        func tip(_ code: String, _ pillar: String, _ level: Int, _ vars: JSON = [:]) { tips.append((level, code, pillar, vars)) }

        // Sleep: the night before each day, planned from the shifts.
        let short = days.filter(\.shortBefore)
        let veryShort = short.filter { $0.sleepBefore <= s.veryShortSleep + eps }.count
        let quick = days.filter(\.quickReturn).count
        var sleep = 0
        if short.count >= s.shortNightsStrained || veryShort >= s.veryShortStrained || quick >= s.quickStrained { sleep = 2 }
        else if short.count >= s.shortNightsWatch || veryShort > 0 || quick >= s.quickWatch { sleep = 1 }
        if sleep > 0 {
            if let next = short.first(where: { $0.date > w.today }) {
                var v: JSON = ["n": .int(short.count), "date": .string(next.date.iso), "hours": .double(r1(next.sleepBefore))]
                if let b = next.bedtimeBefore { v["bedtime"] = .string(b) }
                tip("short_night_ahead", "sleep", sleep, v)
            } else if !short.isEmpty {
                tip("short_nights", "sleep", sleep, ["n": .int(short.count)])
            }
            if quick >= s.quickWatch { tip("quick_returns", "sleep", quick >= s.quickStrained ? 2 : 1, ["n": .int(quick)]) }
        }

        // Load: shifts and matches; the days still ahead at the usual pace.
        let work = days.reduce(0) { $0 + $1.workHours }
        let travel = days.reduce(0) { $0 + $1.travelHours }
        let played = done.reduce(0) { $0 + $1.focusHours }
        // With no usual pace yet (the first weeks), this week's own pace stands in for it, but only
        // once a few days are known: one heavy Monday is not the whole week (simulated November 23).
        let pace = w.usualFocusPerDay ?? (done.count >= s.projectMinDays ? played / Double(done.count) : 0)
        let focus = r1(played + Double(ahead.count) * pace)
        let hours = r1(work + focus)
        let soFar = r1(done.reduce(0) { $0 + $1.workHours + $1.focusHours })
        let longDays = days.filter { $0.workHours + ($0.date <= w.today ? $0.focusHours : 0) >= s.longDayHours - eps }.count
        let usual = w.usualHours.flatMap { $0 >= s.minChronicHours ? $0 : nil }
        let ratio = usual.map { r2(hours / $0) }
        var load = 0
        if hours >= s.hoursStrained - eps || (ratio ?? 0) >= s.jumpStrained - eps || longDays >= s.longDaysStrained { load = 2 }
        else if hours >= s.hoursWatch - eps || (ratio ?? 0) >= s.jumpWatch - eps || longDays >= s.longDaysWatch { load = 1 }
        if hours >= s.hoursWatch - eps {
            // The main load message carries the load part's level.
            if work >= s.hoursWatch - eps {
                tip("hours_high_work", "load", load, ["hours": .double(hours), "work": .double(r1(work)), "line": .double(s.hoursStrained)])
            } else {
                let cut = max(1, wholeNumber(min(focus, (hours - s.hoursWatch).rounded(.up))) ?? 1)
                tip("hours_high", "load", load, ["hours": .double(hours), "cut": .int(cut), "line": .double(s.hoursStrained),
                                                 "under": .double(s.hoursWatch)])
            }
        }
        if let r = ratio, let u = usual, r >= s.jumpWatch - eps {
            tip("load_jump", "load", r >= s.jumpStrained - eps ? 2 : 1,
                ["pct": .int(wholeNumber(((r - 1) * 100).rounded()) ?? 0), "usual": .double(r1(u)), "hours": .double(hours)])
        }
        if longDays >= s.longDaysWatch {
            tip("long_days", "load", longDays >= s.longDaysStrained ? 2 : 1, ["n": .int(longDays), "limit": .double(s.longDayHours)])
        }

        // Recovery: rest days, breaks, late finishes.
        let wins = done.reduce(0) { $0 + $1.wins }
        let breaks = done.reduce(0) { $0 + $1.breaks }
        let late = done.reduce(0) { $0 + $1.lateFinishes }
        let rested = days.filter { ($0.date < w.today && $0.matches == 0) || ($0.date >= w.today && $0.restPlanned && $0.matches == 0) }
        let fewBreaks = wins >= s.breakMinWins && Double(breaks) < Double(wins) * s.breakShareWatch - eps
        var recovery = 0
        if w.daysWithoutRest >= s.noRestStrained { recovery = 2 }
        else if w.daysWithoutRest >= s.noRestWatch || late >= s.lateWatch { recovery = 1 }
        if w.daysWithoutRest >= s.noRestWatch {
            var v: JSON = ["n": .int(w.daysWithoutRest)]
            if let b = w.restBest { v["date"] = .string(b.iso) }
            tip("no_rest", "recovery", w.daysWithoutRest >= s.noRestStrained ? 2 : 1, v)
        }
        // Few breaks is a small thing to try, not a reason to watch the week: the effect of short
        // breaks is real but small (Albulescu et al. 2022), so it never changes the status.
        if fewBreaks { tip("few_breaks", "recovery", 0, ["breaks": .int(breaks), "wins": .int(wins)]) }
        if late >= s.lateWatch { tip("late_finishes", "recovery", 1, ["n": .int(late), "hour": .int(s.lateHour), "stop": .int(s.lateHour - 1)]) }

        // Mood and energy.
        let moods = done.compactMap(\.mood)
        let average = moods.isEmpty ? nil : r1(Double(moods.reduce(0, +)) / Double(moods.count))
        let low = moods.filter { $0 <= s.moodLowMax }.count
        let eLow = done.reduce(0) { $0 + $1.energyLow }
        let eAll = done.reduce(0) { $0 + $1.energyAll }
        let recentLow = w.recentMoods.filter { $0 <= s.moodLowMax }.count
        let support = recentLow >= s.supportLowDays
            || (w.recentMoods.count >= s.supportMinLogs && Double(recentLow) >= Double(w.recentMoods.count) * s.supportLowShare - eps)
        let lowEnergy = eAll >= s.energyMinMatches && Double(eLow) >= Double(eAll) * s.energyLowShareWatch - eps
        var drop: Double?
        if let a = average, let b = w.lastWeekMood, moods.count >= 2 { drop = b - a }
        var mood: Int?
        if !moods.isEmpty || eAll >= s.energyMinMatches || support {
            if low >= s.moodLowStrained || support { mood = 2 }
            else if low >= s.moodLowWatch || (drop ?? 0) >= s.moodDropWatch - eps || lowEnergy { mood = 1 }
            else { mood = 0 }
        }
        if support { tip("support", "mood", 3) }
        if low >= s.moodLowWatch { tip("mood_low", "mood", low >= s.moodLowStrained ? 2 : 1, ["n": .int(low)]) }
        if let d = drop, d >= s.moodDropWatch - eps, let a = average, let b = w.lastWeekMood {
            tip("mood_drop", "mood", 1, ["now": .double(a), "before": .double(r1(b))])
        }
        if lowEnergy { tip("energy_low", "mood", 1, ["n": .int(eLow), "m": .int(eAll)]) }

        // The week.
        let level = max(sleep, load, recovery, mood ?? 0)
        let workouts = done.filter(\.workout).count
        var good: [JSON] = []
        if sleep == 0 { good.append("sleep_ok") }
        if load == 0 && hours > 0 { good.append("load_ok") }
        if !rested.isEmpty { good.append("rest_ok") }
        if wins >= 2 && Double(breaks) >= Double(wins) * s.breakShareWatch - eps { good.append("breaks_ok") }
        if workouts >= 2 { good.append("workouts") }
        if mood == 0 && !moods.isEmpty { good.append("mood_ok") }
        let hasData = days.contains { $0.shift || $0.matches > 0 || $0.mood != nil || $0.careCP > 0 }
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        let sorted = tips.enumerated().sorted { a, b in
            if a.element.level != b.element.level { return a.element.level > b.element.level }
            let ra = rank[a.element.code] ?? 99, rb = rank[b.element.code] ?? 99
            return ra != rb ? ra < rb : a.offset < b.offset
        }.map(\.element)

        let nights: [JSON] = days.map {
            ["date": .string($0.date.iso), "hours": .double(r1($0.sleepBefore)), "short": .bool($0.shortBefore), "quick": .bool($0.quickReturn)]
        }
        let sleepPart: JSON = ["level": .int(sleep), "short_nights": .int(short.count), "very_short": .int(veryShort),
                               "quick_returns": .int(quick), "logged": .int(done.filter(\.sleepLogged).count), "nights": .array(nights)]
        let loadPart: JSON = ["level": .int(load), "hours": .double(hours), "hours_so_far": .double(soFar), "work_hours": .double(r1(work)),
                              "focus_hours": .double(focus), "travel_hours": .double(r1(travel)),
                              "usual": usual.map { .double(r1($0)) } ?? .null, "ratio": ratio.map { .double($0) } ?? .null,
                              "long_days": .int(longDays)]
        let recoveryPart: JSON = ["level": .int(recovery), "rest_days": .int(rested.count), "days_without_rest": .int(w.daysWithoutRest),
                                  "wins": .int(wins), "breaks": .int(breaks), "late_finishes": .int(late), "workouts": .int(workouts),
                                  "outside": .int(done.filter(\.outside).count), "care_cp": .int(done.reduce(0) { $0 + $1.careCP })]
        let moodPart: JSON = ["level": mood.map { .int($0) } ?? .null, "logged": .int(moods.count), "average": average.map { .double($0) } ?? .null,
                              "low_days": .int(low), "last_week": w.lastWeekMood.map { .double(r1($0)) } ?? .null,
                              "energy_low": .int(eLow), "energy_all": .int(eAll), "support": .bool(support),
                              "days": .array(days.map { d -> JSON in d.mood.map { JSON.int($0) } ?? .null })]
        let list: [JSON] = sorted.map { ["code": .string($0.code), "pillar": .string($0.pillar), "level": .int($0.level), "vars": $0.vars] }
        return [
            "week_start": .string(w.weekStart.iso), "status": .string(["healthy", "watch", "strained"][level]), "level": .int(level),
            "has_data": .bool(hasData), "days_counted": .int(done.count),
            "pillars": ["sleep": sleepPart, "load": loadPart, "recovery": recoveryPart, "mood": moodPart],
            "suggestions": .array(list), "good": .array(good),
        ]
    }
}

extension Arena {
    func wellbeingSettings() -> WellbeingSettings {
        let r = rules.get("wellbeing", [:])
        var s = WellbeingSettings()
        func d(_ k: String, _ v: Double) -> Double { r[k].double ?? v }
        func i(_ k: String, _ v: Int) -> Int { r[k].int ?? r[k].double.map { Int($0) } ?? v }
        s.veryShortSleep = d("very_short_sleep_hours", s.veryShortSleep)
        s.shortNightsWatch = i("short_nights_watch", s.shortNightsWatch)
        s.shortNightsStrained = i("short_nights_strained", s.shortNightsStrained)
        s.veryShortStrained = i("very_short_nights_strained", s.veryShortStrained)
        s.quickWatch = i("quick_returns_watch", s.quickWatch)
        s.quickStrained = i("quick_returns_strained", s.quickStrained)
        s.hoursWatch = d("week_hours_watch", s.hoursWatch)
        s.hoursStrained = d("week_hours_strained", s.hoursStrained)
        s.longDayHours = d("long_day_hours", s.longDayHours)
        s.longDaysWatch = i("long_days_watch", s.longDaysWatch)
        s.longDaysStrained = i("long_days_strained", s.longDaysStrained)
        s.chronicWeeks = max(1, i("usual_weeks", s.chronicWeeks))
        s.minChronicHours = d("usual_min_hours", s.minChronicHours)
        s.jumpWatch = d("jump_watch", s.jumpWatch)
        s.jumpStrained = d("jump_strained", s.jumpStrained)
        s.noRestWatch = i("days_without_rest_watch", s.noRestWatch)
        s.noRestStrained = i("days_without_rest_strained", s.noRestStrained)
        s.lateHour = i("late_hour", s.lateHour)
        s.lateWatch = i("late_finishes_watch", s.lateWatch)
        s.breakShareWatch = d("break_share_watch", s.breakShareWatch)
        s.breakMinWins = i("break_min_wins", s.breakMinWins)
        s.moodLowMax = i("mood_low_max", s.moodLowMax)
        s.moodLowWatch = i("mood_low_days_watch", s.moodLowWatch)
        s.moodLowStrained = i("mood_low_days_strained", s.moodLowStrained)
        s.moodDropWatch = d("mood_drop_watch", s.moodDropWatch)
        s.energyLowShareWatch = d("energy_low_share_watch", s.energyLowShareWatch)
        s.energyMinMatches = i("energy_min_matches", s.energyMinMatches)
        s.supportDays = max(1, i("support_window_days", s.supportDays))
        s.supportLowDays = i("support_low_days", s.supportLowDays)
        s.supportMinLogs = i("support_min_logs", s.supportMinLogs)
        s.supportLowShare = d("support_low_share", s.supportLowShare)
        s.historyWeeks = max(0, i("history_weeks", s.historyWeeks))
        s.projectMinDays = max(1, i("projection_min_days", s.projectMinDays))
        return s
    }

    /// The facts of each day from `from` to `to`: the planned shifts and nights, the matches,
    /// the care actions, the evening moods and the planned rest days.
    func wellbeingDays(_ from: LocalDay, _ to: LocalDay, _ prefs: SchedulePrefs, _ s: WellbeingSettings) throws -> [LocalDay: WellbeingDay] {
        let rs = restSettings(prefs)
        let entries = try loadEntries(from - 2, to + 1)
        let travel = Double(prefs.travel * 2) / 60
        var out: [LocalDay: WellbeingDay] = [:]
        var d = from
        while d <= to {
            let p = planDay(d, entries, prefs)
            var x = WellbeingDay(date: d)
            let hours = workHours(p, prefs, rs)
            if hours > 0 { x.shift = true; x.workHours = max(0, hours - travel); x.travelHours = travel }
            x.sleepBefore = p["sleep_before"].double ?? prefs.sleepTarget
            x.shortBefore = p["short_before"].truthy
            x.quickReturn = p["turnaround_before"].truthy
            x.bedtimeBefore = planDay(d - 1, entries, prefs)["bedtime"].string
            out[d] = x
            d = d + 1
        }
        let window: [JSON] = [.string((from - 1).iso), .string((to + 2).iso)]
        for r in try db.rows("SELECT start_time, end_time, duration_minutes, is_win, energy FROM matches WHERE start_time BETWEEN ? AND ?", window) {
            guard let st = parseLocal(r.v("start_time")) else { continue }
            let day = logicalDayOf(st)
            guard var x = out[day] else { continue }
            x.matches += 1
            x.focusHours += Double(r.v("duration_minutes").int ?? 0) / 60
            if r.v("is_win").truthy { x.wins += 1 }
            let e = r.v("energy").string ?? ""
            if !e.isEmpty { x.energyAll += 1; if e == "low" { x.energyLow += 1 } }
            if let end = parseLocal(r.v("end_time")), end.day > day || end.hour >= s.lateHour { x.lateFinishes += 1 }
            out[day] = x
        }
        for r in try db.rows("SELECT action_type, cp_earned, created_at FROM care_actions WHERE created_at BETWEEN ? AND ?", window) {
            guard let at = parseLocal(r.v("created_at")) else { continue }
            let day = logicalDayOf(at)
            guard var x = out[day] else { continue }
            switch r.v("action_type").stringValue {
            case "recall_break_finished": x.breaks += 1
            case "sleep_in_window": x.sleepLogged = true
            case "workout_or_run": x.workout = true
            case "meal_outside_people": x.outside = true
            default: break
            }
            x.careCP += r.v("cp_earned").int ?? 0
            out[day] = x
        }
        for r in try db.rows("SELECT date, value FROM moods WHERE date BETWEEN ? AND ?", [.string(from.iso), .string(to.iso)]) {
            if let day = LocalDay(iso: r.v("date").stringValue), let v = r.v("value").int { out[day]?.mood = v }
        }
        for (day, reason) in try busyMap(from, to) where reason.lowercased() == "rest" { out[day]?.restPlanned = true }
        return out
    }

    /// The wellbeing check of the week holding `week` (default: this week), with the weeks
    /// before it as a history: which weeks were healthy.
    public func wellbeing(_ week: String?) throws -> JSON {
        _ = try rebuildDatabase()
        let t = today
        var base = t
        if let w = week, !w.isEmpty {
            guard let d = LocalDay(iso: String(w.prefix(10))) else { throw APIError("Unknown week", status: 400, code: "bad_request") }
            base = d
        }
        let start = base.weekStart
        let s = wellbeingSettings()
        let settings = try settingsMap()
        let prefs = prefsFrom { settings[$0] }
        let first = start - 7 * (s.historyWeeks + s.chronicWeeks + 1) - s.supportDays
        let facts = try wellbeingDays(first, start + 6, prefs, s)
        func days(_ ws: LocalDay) -> [WellbeingDay] { (0..<7).map { facts[ws + $0] ?? WellbeingDay(date: ws + $0) } }
        func actual(_ ws: LocalDay) -> (hours: Double, focus: Double, data: Bool) {
            let ds = days(ws)
            let data = ds.contains { $0.shift || $0.matches > 0 || $0.mood != nil || $0.careCP > 0 }
            return (ds.reduce(0) { $0 + $1.workHours + $1.focusHours }, ds.reduce(0) { $0 + $1.focusHours }, data)
        }
        func input(_ ws: LocalDay) -> WellbeingWeek {
            let end = min(t, ws + 6)
            var w = WellbeingWeek(weekStart: ws, today: end, days: days(ws))
            let past = (1...s.chronicWeeks).map { actual(ws - 7 * $0) }.filter(\.data)
            if past.count >= 2 {
                w.usualHours = past.reduce(0) { $0 + $1.hours } / Double(past.count)
                w.usualFocusPerDay = past.reduce(0) { $0 + $1.focus } / Double(past.count * 7)
            }
            // Days in a row with matches. Today counts once it has a match.
            var d = end
            if d == t && (facts[d]?.matches ?? 0) == 0 { d = d - 1 }
            var n = 0
            while let x = facts[d], x.matches > 0 { n += 1; d = d - 1 }
            w.daysWithoutRest = n
            let last = days(ws - 7).compactMap(\.mood)
            if !last.isEmpty { w.lastWeekMood = Double(last.reduce(0, +)) / Double(last.count) }
            w.recentMoods = (0..<s.supportDays).compactMap { facts[end - $0]?.mood }
            return w
        }
        var main = input(start)
        if start == t.weekStart {
            let entries = try loadEntries(start - 8, start + 7)
            let plan = try restPlan(start, entries, prefs, busy: try busyMap(start, start + 6), deadlines: try deadlinesSummary(), today: t)
            main.restBest = plan["best"].string.flatMap { LocalDay(iso: $0) }
        }
        var out = Wellbeing.evaluate(main, s)
        var history: [JSON] = []
        for k in stride(from: s.historyWeeks, through: 1, by: -1) {
            let ws = start - 7 * k
            let e = Wellbeing.evaluate(input(ws), s)
            history.append(["week_start": .string(ws.iso), "status": e["has_data"].truthy ? e["status"] : "none",
                            "hours": e["pillars"]["load"]["hours"], "current": .bool(false)])
        }
        history.append(["week_start": .string(start.iso), "status": out["has_data"].truthy ? out["status"] : "none",
                        "hours": out["pillars"]["load"]["hours"], "current": .bool(start == t.weekStart)])
        out["history"] = .array(history)
        out["today"] = .string(t.iso)
        return out
    }
}
