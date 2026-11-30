// The All-Being Insider (asked for on November 30, 2026): the facts it reads. The app counts the
// last few weeks here; Apple's on-device model (the Mac app, InsiderModel.swift) only names the
// patterns and writes next steps from these facts, each by its id, so every number on screen
// comes from here, never from the model. Swift only, like the wellbeing check: Python has no
// on-device model. Settings: rules.json "insider". Words: locales/en.json "insider.facts".

import Foundation

public struct InsiderSettings: Sendable {
    public var weeks = 4
    public var spanHours = 3
    public var lateHour = 23
    public var maxFacts = 12
    public var noteChars = 80
    public var titleChars = 60
    public var minWins = 5
    public var lateStartHours = 2.0
    public var minStartDays = 3
    public var lowEnergyShare = 0.3
    public init() {}
}

public struct InsiderMatch: Sendable {
    public var day: LocalDay          // its logical day
    public var start: WallTime        // local time
    public var minutes: Int
    public var outcome: String
    public var win: Bool
    public var champion: String
    public var energy = ""
    public var blocker = ""
    public init(day: LocalDay, start: WallTime, minutes: Int, outcome: String = "progress", win: Bool = true, champion: String = "") {
        self.day = day; self.start = start; self.minutes = minutes; self.outcome = outcome; self.win = win; self.champion = champion
    }
    public var end: WallTime { WallTime(day: start.day, seconds: start.seconds + minutes * 60) }
    /// Minutes since the logical day's midnight (01:00 after midnight is 25:00).
    var startMinute: Int { (start.day - day) * 1440 + start.hour * 60 + start.minute }
}

public struct InsiderDay: Sendable {
    public var date: LocalDay
    public var type = ""
    public var isSet = false
    public var work = false
    public var primeStart: Int? = nil   // minutes since midnight
    public var primeEnd: Int? = nil
    public init(date: LocalDay) { self.date = date }
}

public struct InsiderWeek: Sendable {
    public var champion: String
    public var weekStart: LocalDay
    public var goal: Int
    public var wins: Int
    public var met: Bool
    public var frozen = false
    public init(champion: String, weekStart: LocalDay, goal: Int, wins: Int, met: Bool, frozen: Bool = false) {
        self.champion = champion; self.weekStart = weekStart; self.goal = goal; self.wins = wins; self.met = met; self.frozen = frozen
    }
}

public struct InsiderQuest: Sendable {
    public var title: String
    public var champion = ""
    public var due: LocalDay? = nil
    public var done: LocalDay? = nil
    public init(title: String, champion: String = "", due: LocalDay? = nil, done: LocalDay? = nil) {
        self.title = title; self.champion = champion; self.due = due; self.done = done
    }
}

public struct InsiderInput: Sendable {
    public var today: LocalDay
    public var from: LocalDay
    public var matches: [InsiderMatch] = []
    public var cancels: [(day: LocalDay, at: WallTime)] = []
    public var days: [LocalDay: InsiderDay] = [:]
    public var weeks: [InsiderWeek] = []
    public var quests: [InsiderQuest] = []
    public var deadlines: [(title: String, status: String)] = []
    public init(today: LocalDay, from: LocalDay) { self.today = today; self.from = from }
}

public struct InsiderFact: Sendable {
    public var id = ""
    public var code: String
    public var tone: String          // good, watch, threat, info
    public var weight: Double
    public var vars: [String: String]
}

public struct InsiderResult: Sendable {
    public var facts: [InsiderFact]
    public var heat: [[Int]]         // 7 rows (Monday first) x 24 hours: focused minutes
    public var enough: Bool
}

public enum Insider {
    static func hhmm(_ m: Int) -> String { String(format: "%02d:%02d", (m / 60) % 24, m % 60) }
    static func one(_ x: Double) -> String { String(format: "%.1f", x) }
    static func pct(_ a: Int, _ b: Int) -> Int { b > 0 ? Int((Double(a) * 100 / Double(b)).rounded()) : 0 }
    static func trim(_ s: String, _ n: Int) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        return t.count <= n ? t : String(t.prefix(max(1, n - 1))).trimmingCharacters(in: .whitespaces) + "…"
    }

    public static func evaluate(_ x: InsiderInput, _ s: InsiderSettings) -> InsiderResult {
        let inWindow = x.matches.filter { $0.day >= x.from && $0.day <= x.today }
        let wins = inWindow.filter(\.win)
        var heat = Array(repeating: Array(repeating: 0, count: 24), count: 7)
        for m in wins {
            var left = m.minutes, hour = m.start.hour, inHour = m.start.minute
            let row = m.day.pythonWeekday
            while left > 0 {
                let take = min(left, 60 - inHour)
                heat[row][hour] += take
                left -= take; inHour = 0; hour = (hour + 1) % 24
            }
        }
        let total = wins.reduce(0) { $0 + $1.minutes }
        let shipped = wins.filter { $0.outcome == "shipped" }.count
        let span = x.today - x.from + 1
        var facts: [InsiderFact] = []
        func add(_ code: String, _ tone: String, _ weight: Double, _ vars: [String: String]) {
            var v = vars
            v["weeks"] = v["weeks"] ?? "\(s.weeks)"
            facts.append(InsiderFact(code: code, tone: tone, weight: weight, vars: v))
        }
        add("total", "info", 100, ["hours": one(Double(total) / 60), "matches": "\(wins.count)", "shipped": "\(pct(shipped, wins.count))",
                                   "active": "\(Set(wins.map(\.day)).count)", "days": "\(span)"])
        let enough = wins.count >= s.minWins
        if !enough {
            add("not_enough", "info", 99, ["need": "\(s.minWins)"])
            return finish(facts, heat, enough, s)
        }

        // Peak window: the span of hours with the most focus (all days together).
        let n = max(1, min(12, s.spanHours))
        let hours = (0..<24).map { h in heat.reduce(0) { $0 + $1[h] } }
        func sum(_ h: Int) -> Int { (0..<n).reduce(0) { $0 + hours[(h + $1) % 24] } }
        let best = (0..<24).map(sum).max() ?? 0
        if best > 0 {
            let ties = (0..<24).filter { sum($0) == best }
            let h = ties.first { hours[$0] > 0 } ?? ties[0]
            var len = n
            while len > 1 && hours[(h + len - 1) % 24] == 0 { len -= 1 }
            let inSpan = wins.filter { (($0.start.hour - h) % 24 + 24) % 24 < len }
            add("peak_span", "good", 0.9, ["start": hhmm(h * 60), "end": hhmm(((h + len) % 24) * 60), "hours": one(Double(best) / 60),
                                           "share": "\(pct(best, total))",
                                           "shipped": "\(pct(inSpan.filter { $0.outcome == "shipped" }.count, inSpan.count))"])
        }

        // Strongest and weakest days of the week.
        let dayTotals = heat.map { $0.reduce(0, +) }
        let ranked = (0..<7).filter { dayTotals[$0] > 0 }.sorted { dayTotals[$0] != dayTotals[$1] ? dayTotals[$0] > dayTotals[$1] : $0 < $1 }
        let names = LocalDay.weekdayNames
        if ranked.count >= 2 {
            add("best_days", "good", 0.6, ["day1": names[ranked[0]], "h1": one(Double(dayTotals[ranked[0]]) / 60),
                                           "day2": names[ranked[1]], "h2": one(Double(dayTotals[ranked[1]]) / 60)])
        } else if let r = ranked.first {
            add("best_day", "good", 0.6, ["day1": names[r], "h1": one(Double(dayTotals[r]) / 60)])
        }
        let past = (0..<span).map { x.from + $0 }.filter { $0 < x.today }
        var free = Array(repeating: 0, count: 7)
        for d in past where !(x.days[d]?.work ?? false) { free[d.pythonWeekday] += 1 }
        let avg = Double(total) / 7
        if let weak = (0..<7).filter({ free[$0] >= 2 && Double(dayTotals[$0]) < avg * 0.25 })
            .min(by: { dayTotals[$0] != dayTotals[$1] ? dayTotals[$0] < dayTotals[$1] : $0 < $1 }) {
            add("weak_day", "watch", 0.5, ["day": names[weak], "hours": one(Double(dayTotals[weak]) / 60), "free": "\(free[weak])"])
        }

        // Prime hours: how much focus falls inside them, and the days they went unused.
        func inPrime(_ m: InsiderMatch) -> Bool {
            guard let d = x.days[m.day], let ps = d.primeStart, let pe = d.primeEnd else { return false }
            return m.startMinute >= ps && m.startMinute < pe
        }
        var primeDays = 0, unused = 0
        for d in past {
            guard let info = x.days[d], info.primeStart != nil, info.primeEnd != nil else { continue }
            primeDays += 1
            if !wins.contains(where: { $0.day == d && inPrime($0) }) { unused += 1 }
        }
        if primeDays >= 3 {
            let inside = wins.filter(inPrime).reduce(0) { $0 + $1.minutes }
            let p = pct(inside, total)
            add("prime_use", p >= 50 ? "good" : "watch", p >= 50 ? 0.55 : 0.75,
                ["pct": "\(p)", "used": "\(primeDays - unused)", "unused": "\(unused)", "days": "\(primeDays)"])
        }

        // A late start: the first match of the day, hours after prime hours begin (by day type).
        var byType: [String: [(first: Int, prime: Int)]] = [:]
        for d in past {
            guard let info = x.days[d], let ps = info.primeStart,
                  let first = wins.filter({ $0.day == d }).map(\.startMinute).min() else { continue }
            byType[info.type, default: []].append((first, ps))
        }
        var lateStart: (type: String, first: Int, prime: Int, gap: Int, days: Int)? = nil
        for (type, list) in byType.sorted(by: { $0.key < $1.key }) where list.count >= s.minStartDays {
            let first = list.reduce(0) { $0 + $1.first } / list.count
            let prime = list.reduce(0) { $0 + $1.prime } / list.count
            let gap = first - prime
            if Double(gap) >= s.lateStartHours * 60, gap > (lateStart?.gap ?? Int.min) { lateStart = (type, first, prime, gap, list.count) }
        }
        if let l = lateStart {
            add("late_start", "threat", 0.8, ["type": l.type, "avg": hhmm(l.first), "prime": hhmm(l.prime), "hours": one(Double(l.gap) / 60), "days": "\(l.days)"])
        }

        // Weekly goals per Champion (finished weeks only).
        var goals: [String: [InsiderWeek]] = [:]
        for w in x.weeks where !w.frozen && w.goal > 0 { goals[w.champion, default: []].append(w) }
        let missed = goals.compactMap { name, ws -> (String, [InsiderWeek], Int)? in
            let misses = ws.filter { !$0.met }.count
            return ws.count >= 2 && misses * 2 >= ws.count ? (name, ws, misses) : nil
        }.sorted { $0.2 != $1.2 ? $0.2 > $1.2 : $0.0 < $1.0 }
        for (name, ws, misses) in missed.prefix(2) {
            let last = ws.max { $0.weekStart < $1.weekStart }!
            add("goal_missed", "threat", 0.6 + 0.05 * Double(misses),
                ["name": name, "met": "\(ws.count - misses)", "of": "\(ws.count)",
                 "avg": one(Double(ws.reduce(0) { $0 + $1.wins }) / Double(ws.count)), "goal": "\(last.goal)"])
        }
        if let steady = goals.filter({ $0.value.count >= 3 && $0.value.allSatisfy(\.met) })
            .max(by: { $0.value.count != $1.value.count ? $0.value.count < $1.value.count : $0.key > $1.key }) {
            add("goal_steady", "good", 0.4, ["name": steady.key, "of": "\(steady.value.count)"])
        }

        // Matches canceled or ended early.
        let early = x.cancels.filter { $0.day >= x.from && $0.day <= x.today }.map(\.at.hour)
            + inWindow.filter { $0.outcome == "abandoned" }.map(\.start.hour)
        if early.count >= 2 {
            var blocks = Array(repeating: 0, count: 8)
            for h in early { blocks[h / 3] += 1 }
            let b = (0..<8).max { blocks[$0] != blocks[$1] ? blocks[$0] < blocks[$1] : $0 > $1 }!
            let late = early.filter { $0 >= s.lateHour || $0 < 4 }.count
            add("canceled", "threat", 0.7, ["n": "\(early.count)", "start": hhmm(b * 180), "end": hhmm(((b + 1) * 180) % 1440), "late": "\(late)"])
        }

        // Stuck results, with the latest blocker in your words.
        let stuck = inWindow.filter { $0.outcome == "stuck" }
        if stuck.count >= 2 {
            var by: [String: Int] = [:]
            for m in stuck { by[m.champion, default: 0] += 1 }
            let name = by.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }!.key
            let note = stuck.filter { !$0.blocker.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.max { $0.start < $1.start }?.blocker
            if let note {
                add("stuck", "threat", 0.65, ["n": "\(stuck.count)", "name": name, "note": trim(note, s.noteChars)])
            } else {
                add("stuck_plain", "threat", 0.65, ["n": "\(stuck.count)", "name": name])
            }
        }

        // Quests: open ones past their due date, and ones finished late.
        let overdue = x.quests.filter { $0.done == nil && $0.due != nil && $0.due! < x.today }.sorted { $0.due! < $1.due! }
        if let oldest = overdue.first {
            add(overdue.count == 1 ? "overdue_one" : "overdue", "threat", 0.75,
                ["n": "\(overdue.count)", "title": trim(oldest.title, s.titleChars), "days": "\(x.today - oldest.due!)"])
        }
        let dueDone = x.quests.filter { $0.due != nil && $0.done != nil && $0.done! >= x.from && $0.done! <= x.today }
        let doneLate = dueDone.filter { $0.done! > $0.due! }.count
        if doneLate >= 2 { add("done_late", "watch", 0.45, ["n": "\(doneLate)", "of": "\(dueDone.count)"]) }

        // Deadlines behind pace.
        for d in x.deadlines.filter({ $0.status == "late" || $0.status == "tight" }).prefix(2) {
            add(d.status == "late" ? "deadline_late" : "deadline_tight", "threat", d.status == "late" ? 0.85 : 0.7, ["title": trim(d.title, s.titleChars)])
        }

        // Late nights, idle days off, low energy.
        let late = wins.filter { $0.end.day > $0.day || $0.end.hour >= s.lateHour }
        if late.count >= 2 {
            add("late_nights", "watch", 0.55, ["n": "\(late.count)", "days": "\(Set(late.map(\.day)).count)", "hour": hhmm(s.lateHour * 60)])
        }
        let offDays = past.filter { x.days[$0]?.isSet == true && x.days[$0]?.type == "off" }
        let idle = offDays.filter { d in !wins.contains { $0.day == d } }.count
        if offDays.count >= 3 && idle >= 2 { add("idle_off_days", "watch", 0.5, ["n": "\(idle)", "of": "\(offDays.count)"]) }
        let rated = inWindow.filter { !$0.energy.isEmpty }
        let low = rated.filter { $0.energy == "low" }.count
        if rated.count >= s.minWins, Double(low) >= Double(rated.count) * s.lowEnergyShare {
            add("low_energy", "watch", 0.4, ["pct": "\(pct(low, rated.count))"])
        }
        return finish(facts, heat, enough, s)
    }

    /// Strongest first (the totals stay first), at most maxFacts, numbered F1, F2, ...
    static func finish(_ facts: [InsiderFact], _ heat: [[Int]], _ enough: Bool, _ s: InsiderSettings) -> InsiderResult {
        let order = facts.enumerated().sorted { $0.element.weight != $1.element.weight ? $0.element.weight > $1.element.weight : $0.offset < $1.offset }
        var out = order.prefix(max(1, s.maxFacts)).map(\.element)
        for i in out.indices { out[i].id = "F\(i + 1)" }
        return InsiderResult(facts: out, heat: heat, enough: enough)
    }
}

extension Arena {
    func insiderSettings() -> InsiderSettings {
        let r = rules.get("insider", [:])
        var s = InsiderSettings()
        func d(_ k: String, _ v: Double) -> Double { r[k].double ?? v }
        func i(_ k: String, _ v: Int) -> Int { r[k].int ?? r[k].double.map { Int($0) } ?? v }
        s.weeks = max(1, i("weeks", s.weeks))
        s.spanHours = i("span_hours", s.spanHours)
        s.lateHour = i("late_hour", s.lateHour)
        s.maxFacts = i("max_facts", s.maxFacts)
        s.noteChars = i("note_chars", s.noteChars)
        s.titleChars = i("title_chars", s.titleChars)
        s.minWins = i("min_wins", s.minWins)
        s.lateStartHours = d("late_start_hours", s.lateStartHours)
        s.minStartDays = i("min_start_days", s.minStartDays)
        s.lowEnergyShare = d("low_energy_share", s.lowEnergyShare)
        return s
    }

    /// The facts of the last weeks, gathered from the database.
    func insiderInput(_ s: InsiderSettings) throws -> InsiderInput {
        let t = today
        var x = InsiderInput(today: t, from: t - (s.weeks * 7 - 1))
        let settings = try settingsMap()
        let prefs = prefsFrom { settings[$0] }
        let entries = try loadEntries(x.from - 1, t + 1)
        func minutes(_ v: JSON) -> Int? {
            let p = v.stringValue.split(separator: ":")
            guard p.count >= 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
            return h * 60 + m
        }
        var d = x.from
        while d <= t {
            let p = planDay(d, entries, prefs)
            var info = InsiderDay(date: d)
            info.type = p["type"].stringValue
            info.isSet = p["is_set"].truthy
            info.work = ["am", "pm", "full"].contains(info.type) && info.isSet
            info.primeStart = minutes(p["prime"]["start"])
            info.primeEnd = minutes(p["prime"]["end"])
            x.days[d] = info
            d = d + 1
        }
        let window: [JSON] = [.string((x.from - 1).iso), .string((t + 2).iso)]
        for r in try db.rows("""
            SELECT m.start_time, m.duration_minutes, m.outcome, m.is_win, m.energy, m.blocker_note, c.name
            FROM matches m JOIN champions c ON c.id = m.champion_id
            WHERE m.start_time BETWEEN ? AND ? AND c.is_vitality = 0
            """, window) {
            guard let st = parseLocal(r.v("start_time")) else { continue }
            var m = InsiderMatch(day: logicalDayOf(st), start: st, minutes: r.v("duration_minutes").int ?? 0,
                                 outcome: r.v("outcome").stringValue, win: r.v("is_win").truthy, champion: r.v("name").stringValue)
            m.energy = r.v("energy").string ?? ""
            m.blocker = r.v("blocker_note").string ?? ""
            x.matches.append(m)
        }
        for r in try db.rows("SELECT created_at FROM actions WHERE kind = 'match_canceled' AND undone = 0 AND created_at BETWEEN ? AND ?", window) {
            if let at = parseLocal(r.v("created_at")) { x.cancels.append((logicalDayOf(at), at)) }
        }
        let firstWeek = x.from.weekStart
        for r in try db.rows("""
            SELECT w.week_start, w.goal, w.wins, w.goal_met, w.frozen, c.name FROM weeks w JOIN champions c ON c.id = w.champion_id
            WHERE c.is_vitality = 0 AND c.is_retired = 0 AND w.week_start >= ? AND w.week_start < ?
            """, [.string(firstWeek.iso), .string(t.weekStart.iso)]) {
            guard let ws = LocalDay(iso: r.v("week_start").stringValue) else { continue }
            x.weeks.append(InsiderWeek(champion: r.v("name").stringValue, weekStart: ws, goal: r.v("goal").int ?? 0,
                                       wins: r.v("wins").int ?? 0, met: r.v("goal_met").truthy, frozen: r.v("frozen").truthy))
        }
        for r in try db.rows("""
            SELECT t.title, t.due_date, t.is_done, t.done_at, c.name FROM tasks t JOIN champions c ON c.id = t.champion_id
            WHERE t.is_archived = 0 AND c.is_retired = 0
            """) {
            let due = r.v("due_date").string.flatMap { LocalDay(iso: String($0.prefix(10))) }
            let done = r.v("is_done").truthy ? (parseLocal(r.v("done_at")).map { logicalDayOf($0) } ?? t) : nil
            x.quests.append(InsiderQuest(title: r.v("title").stringValue, champion: r.v("name").stringValue, due: due, done: done))
        }
        for dl in try deadlinePlan()["deadlines"].arrayValue {
            x.deadlines.append((dl["title"].stringValue, dl["status"].stringValue))
        }
        return x
    }

    /// The Insider's fact sheet: each fact in plain words (locales/en.json "insider.facts"), the
    /// heat grid for the dossier, and the lines the on-device model reads.
    public func insiderFacts() throws -> JSON {
        _ = try rebuildDatabase()
        let s = insiderSettings()
        let x = try insiderInput(s)
        let r = Insider.evaluate(x, s)
        let facts: [JSON] = r.facts.map { f in
            var vars = f.vars
            if let type = vars["type"] { vars["type_name"] = words.t("insider.day_types.\(type)") }
            let text = words.t("insider.facts.\(f.code)", vars)
            return ["id": .string(f.id), "code": .string(f.code), "tone": .string(f.tone), "text": .string(text),
                    "vars": .object(JSONObject(vars.sorted { $0.key < $1.key }.map { ($0.key, JSON.string($0.value)) }))]
        }
        let champions = try db.rows("SELECT name FROM champions WHERE is_retired = 0 AND is_vitality = 0 AND is_benched = 0 ORDER BY created_at")
            .map { $0.v("name") }
        return [
            "from": .string(x.from.iso), "to": .string(x.today.iso), "weeks": .int(s.weeks), "enough": .bool(r.enough),
            "facts": .array(facts), "heat": .array(r.heat.map { .array($0.map { .int($0) }) }),
            "lines": .string(facts.map { "\($0["id"].stringValue): \($0["text"].stringValue)" }.joined(separator: "\n")),
            "champions": .array(champions),
        ]
    }
}
