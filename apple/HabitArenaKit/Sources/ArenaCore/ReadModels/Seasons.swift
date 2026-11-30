// Ported from core/seasons.py, core/profile.py and core/codex.py at commit a39408a:
// Season Recap, Year Wrapped, the season change, unlocks, Champion profiles,
// season history, and the Codex numbers.

import Foundation

/// Python str.format(**values) for templates with {name} and {name:spec}; a missing
/// name returns the template unchanged (Python raises KeyError and the caller keeps the text).
func pyFormat(_ template: String, _ values: [String: JSON]) -> String {
    var out = ""
    var i = template.startIndex
    while i < template.endIndex {
        let c = template[i]
        if c == "{" {
            let n = template.index(after: i)
            if n < template.endIndex, template[n] == "{" { out.append("{"); i = template.index(after: n); continue }
            guard let close = template[n...].firstIndex(of: "}") else { return template }
            let field = String(template[n..<close])
            let parts = field.split(separator: ":", maxSplits: 1).map(String.init)
            guard let name = parts.first, let v = values[name] else { return template }
            let spec = parts.count > 1 ? parts[1] : ""
            out += pyFormatValue(v, spec)
            i = template.index(after: close)
            continue
        }
        if c == "}" {
            let n = template.index(after: i)
            if n < template.endIndex, template[n] == "}" { out.append("}"); i = template.index(after: n); continue }
        }
        out.append(c)
        i = template.index(after: i)
    }
    return out
}

/// format(value, spec) for the few specs the app uses: "", "g", ",", "02d".
func pyFormatValue(_ v: JSON, _ spec: String) -> String {
    switch spec {
    case "": return pyStr(v)
    case "g": return String(format: "%g", v.double ?? 0)
    case ",":
        let n = v.int ?? 0
        let s = String(abs(n))
        var out = ""
        for (k, ch) in s.reversed().enumerated() { if k > 0 && k % 3 == 0 { out.append(",") }; out.append(ch) }
        return (n < 0 ? "-" : "") + String(out.reversed())
    case "02d": return String(format: "%02d", v.int ?? 0)
    default: return pyStr(v)
    }
}

/// Python's f"{x:g}"
func pyG(_ v: JSON) -> String { String(format: "%g", v.double ?? 0) }

extension Arena {
    var recapTexts: JSON { words.value("recaps") }

    func recapText(_ key: String, _ fallback: String, _ kw: [String: JSON] = [:]) -> String {
        let template = recapTexts.get(key).flatMap(\.string) ?? fallback
        return pyFormat(template, kw)
    }

    struct RangeData {
        var champs: [String: Row]
        var champOrder: [String]
        var matches: [MatchRow]
        var care: [Row]
        var nodes: Int
        var quests: Int
        var weeks: [Row]
    }

    func rangeData(_ start: LocalDay, _ end: LocalDay) throws -> RangeData {
        var champs: [String: Row] = [:]
        var order: [String] = []
        for r in try db.rows("SELECT * FROM champions") {
            let id = pyStr(r.v("id"))
            if champs[id] == nil { order.append(id) }
            champs[id] = r
        }
        var matches: [MatchRow] = []
        for r in try db.rows("SELECT * FROM matches WHERE is_win = 1") {
            guard let st = parseLocal(r.v("start_time")) else { continue }
            let d = logicalDayOf(st)
            let cid = pyStr(r.v("champion_id"))
            if start <= d && d <= end, let c = champs[cid], !c.v("is_vitality").truthy {
                matches.append(MatchRow(row: r, local: st, day: d, week: d.weekStart))
            }
        }
        let ledger = try db.rows("SELECT * FROM lp_ledger WHERE local_day >= ? AND local_day <= ?", [.string(start.iso), .string(end.iso)])
        let care = ledger.filter { $0.v("champion_id") == "vitality" && $0.v("source") == "care" }
        func countDone(_ sql: String) throws -> Int {
            var n = 0
            for r in try db.rows(sql) {
                if let at = parseLocal(r.v("done_at")) {
                    let d = logicalDayOf(at)
                    if start <= d && d <= end { n += 1 }
                }
            }
            return n
        }
        let nodes = try countDone("SELECT done_at FROM tree_nodes WHERE state = 'done' AND done_at IS NOT NULL")
        let quests = try countDone("SELECT done_at FROM tasks WHERE is_done = 1 AND done_at IS NOT NULL")
        let weeks = try db.rows("SELECT w.*, c.is_vitality FROM weeks w JOIN champions c ON c.id = w.champion_id WHERE w.week_start >= ? AND w.week_start <= ?",
                                [.string(start.weekStart.iso), .string(end.iso)])
        return RangeData(champs: champs, champOrder: order, matches: matches, care: care, nodes: nodes, quests: quests, weeks: weeks)
    }

    func hoursOf(_ minutes: Int) -> Double { pyRound(Double(minutes) / 60.0, 1) }

    func bestHours(_ matches: [MatchRow]) -> (Int?, [Int]) {
        var tod = [Int](repeating: 0, count: 24)
        for m in matches { tod[m.local.hour] += m.duration }
        if !tod.contains(where: { $0 != 0 }) { return (nil, tod) }
        var best = 0, bestV = Int.min
        for h in 0..<24 where tod[h] + tod[(h + 1) % 24] > bestV { bestV = tod[h] + tod[(h + 1) % 24]; best = h }
        return (best, tod)
    }

    func longestWeeklyStreak(_ weeks: [Row], _ ids: [String]) -> Int {
        var best = 0
        let sorted = weeks.enumerated().sorted { a, b in
            let x = a.element.v("week_start").stringValue, y = b.element.v("week_start").stringValue
            return x != y ? x < y : a.offset < b.offset
        }.map(\.element)
        for cid in ids {
            let recs = sorted.filter { pyStr($0.v("champion_id")) == cid && !$0.v("in_progress").truthy }.compactMap { w -> WeekRec? in
                guard let ws = LocalDay(iso: w.v("week_start").stringValue) else { return nil }
                return WeekRec(weekStart: ws, goalMet: w.v("goal_met").truthy, frozen: w.v("frozen").truthy)
            }
            best = max(best, computeWeeklyStreaks(recs, currentWeek: nil).best)
        }
        return best
    }

    private func maxByValue(_ order: [String], _ values: [String: Int]) -> (String, Int)? {
        var best: (String, Int)?
        for k in order { if let v = values[k], best == nil || v > (best?.1 ?? Int.min) { best = (k, v) } }
        return best
    }

    /// generate_season_recap(): 8 story cards with real numbers.
    public func seasonRecap(_ seasonNum: Int, _ year: Int) throws -> JSON {
        let cfg = rules.seasons.first { $0["season"].int == seasonNum } ?? rules.seasons.first ?? [:]
        guard let start = LocalDay(year: year, month: cfg["start_month"].int ?? 1, day: cfg["start_day"].int ?? 1),
              let end = LocalDay(year: year, month: cfg["end_month"].int ?? 12, day: cfg["end_day"].int ?? 31) else { return [:] }
        let skey = "\(year)-S\(seasonNum)"
        let data = try rangeData(start, end)
        let matches = data.matches, champs = data.champs
        let totalMin = matches.reduce(0) { $0 + $1.duration }
        var byOrder: [String] = [], byChamp: [String: Int] = [:]
        for m in matches { if byChamp[m.championID] == nil { byOrder.append(m.championID) }; byChamp[m.championID, default: 0] += m.duration }
        let top = maxByValue(byOrder, byChamp)
        var ranks: [JSON] = []
        for r in try db.rows("SELECT * FROM season_results WHERE season_key = ?", [.string(skey)]) {
            guard let c = champs[pyStr(r.v("champion_id"))], !c.v("is_vitality").truthy else { continue }
            let rp = try seasonRank(pyStr(r.v("champion_id")), r.v("final_lp").int ?? 0, r.v("end_streak").isNull ? nil : (r.v("end_streak").int ?? 6), skey)
            ranks.append(["champion_id": c.v("id"), "name": c.v("name"), "color": c.v("color"), "rank": rp["display_name"],
                          "tier": rp["crest_tier"], "lp": r.v("final_lp")])
        }
        ranks = ranks.enumerated().sorted { a, b in
            let x = -(a.element["lp"].int ?? 0), y = -(b.element["lp"].int ?? 0)
            return x != y ? x < y : a.offset < b.offset
        }.map(\.element)
        var weekOrder: [LocalDay] = [], weekMin: [LocalDay: Int] = [:]
        for m in matches { if weekMin[m.week] == nil { weekOrder.append(m.week) }; weekMin[m.week, default: 0] += m.duration }
        var bestWeek: (LocalDay, Int)?
        for w in weekOrder { if let v = weekMin[w], bestWeek == nil || v > (bestWeek?.1 ?? Int.min) { bestWeek = (w, v) } }
        let longest = longestWeeklyStreak(data.weeks, data.champOrder.filter { !(champs[$0]?.v("is_vitality").truthy ?? false) })
        let cp = data.care.reduce(0) { $0 + ($1.v("points").int ?? 0) }
        let balanced = data.weeks.filter { $0.v("is_vitality").truthy && $0.v("goal_met").truthy && !$0.v("in_progress").truthy }.count
        let restDays = data.care.filter { $0.v("note") == "planned_rest_day" }.count
        let (bestH, tod) = bestHours(matches)
        let style = try playStyleForRange(start, min(end, today))["label"]
        let theme = cfg["theme"].stringValue
        let topName = top.flatMap { champs[$0.0]?.v("name") } ?? "None"
        let cards: [JSON] = [
            ["card_number": 1, "title": .string(recapText("season_1_title", "Season Summary")), "stat": .string("\(pyRepr(hoursOf(totalMin)))h"),
             "subtitle": .string(recapText("season_1_sub", "{matches} matches won in Season {n}: {theme}",
                                           ["matches": .int(matches.count), "n": .int(seasonNum), "theme": .string(theme)])), "visual": "trophy"],
            ["card_number": 2, "title": .string(recapText("season_2_title", "Top Champion")), "stat": topName,
             "subtitle": .string(recapText("season_2_sub", "{hours} hours on {name}",
                                           ["hours": top.map { .double(hoursOf($0.1)) } ?? .int(0), "name": top.flatMap { champs[$0.0]?.v("name") } ?? "no Champion"])),
             "visual": "champion", "color": top.flatMap { champs[$0.0]?.v("color") } ?? .null],
            ["card_number": 3, "title": .string(recapText("season_3_title", "Final Ranks")), "stat": ranks.first?["rank"] ?? "Iron IV",
             "subtitle": .string(recapText("season_3_sub", "Your final rank for each Champion")), "visual": "crest",
             "ranks": .array(ranks), "tier": ranks.first?["tier"] ?? "Iron"],
            ["card_number": 4, "title": .string(recapText("season_4_title", "Best Week & Streak")),
             "stat": .string("\(bestWeek.map { pyRepr(hoursOf($0.1)) } ?? "0")h"),
             "subtitle": .string(recapText("season_4_sub", "Best week: {week}. Longest weekly streak: {streak} weeks.",
                                           ["week": .string(bestWeek.map { String(format: "%@ %02d", MONTH_ABBR[$0.0.month - 1], $0.0.day) } ?? "none"),
                                            "streak": .int(longest)])), "visual": "flame"],
            ["card_number": 5, "title": .string(recapText("season_5_title", "Skill Tree Progress")), "stat": .string("\(data.nodes) nodes"),
             "subtitle": .string(recapText("season_5_sub", "{quests} quests done", ["quests": .int(data.quests)])), "visual": "tree"],
            ["card_number": 6, "title": .string(recapText("season_6_title", "Vitality & Self-Care")), "stat": .string("\(cp) CP"),
             "subtitle": .string(recapText("season_6_sub", "{balanced} Balanced Weeks, {rest} rest days", ["balanced": .int(balanced), "rest": .int(restDays)])),
             "visual": "vitality"],
            ["card_number": 7, "title": .string(recapText("season_7_title", "Best Working Hours")),
             "stat": .string(bestH.map { String(format: "%02d:00–%02d:00", $0, ($0 + 2) % 24) } ?? "—"),
             "subtitle": .string(recapText("season_7_sub", "Your most focused 2 hours")), "visual": "clock",
             "time_of_day": .array(tod.map { .int($0) })],
            ["card_number": 8, "title": .string(recapText("season_8_title", "Play Style & Roster Plan")), "stat": style,
             "subtitle": .string(recapText("season_8_sub", "Keep, bench, or retire each Champion for next season?")), "visual": "summary"],
        ]
        return ["season_number": .int(seasonNum), "year": .int(year), "season_key": .string(skey), "theme": .string(theme),
                "start_date": .string(start.iso), "end_date": .string(end.iso), "cards": .array(cards)]
    }

    /// generate_year_wrapped(): 12 story cards across the 3 seasons.
    public func yearWrapped(_ year: Int) throws -> JSON {
        guard let start = LocalDay(year: year, month: 1, day: 1), let end = LocalDay(year: year, month: 12, day: 31) else { return [:] }
        let data = try rangeData(start, end)
        let matches = data.matches, champs = data.champs
        let totalMin = matches.reduce(0) { $0 + $1.duration }
        let hours = hoursOf(totalMin)
        let books = max(0, pyRound(hours / 6.0))
        let weeksActive = Set(matches.map(\.week)).count
        var byOrder: [String] = [], byChamp: [String: Int] = [:]
        for m in matches { if byChamp[m.championID] == nil { byOrder.append(m.championID) }; byChamp[m.championID, default: 0] += m.duration }
        let top3 = byOrder.enumerated().sorted { a, b in
            let x = -(byChamp[a.element] ?? 0), y = -(byChamp[b.element] ?? 0)
            return x != y ? x < y : a.offset < b.offset
        }.prefix(3).map { ($0.element, byChamp[$0.element] ?? 0) }
        var journey: [JSON] = []
        var peak: JSON?
        for cid in data.champOrder {
            guard let c = champs[cid], !c.v("is_vitality").truthy else { continue }
            var steps: [JSON] = []
            for n in 1...3 {
                if let r = try db.row("SELECT final_lp, end_streak FROM season_results WHERE champion_id = ? AND season_key = ?",
                                      [.string(cid), .string("\(year)-S\(n)")]) {
                    let rp = try seasonRank(cid, r.v("final_lp").int ?? 0, r.v("end_streak").isNull ? nil : (r.v("end_streak").int ?? 6), "\(year)-S\(n)")
                    steps.append(["season": .int(n), "rank": rp["display_name"], "tier": rp["crest_tier"]])
                    if peak == nil || (r.v("final_lp").int ?? 0) > (peak?["lp"].int ?? 0) {
                        peak = ["name": c.v("name"), "rank": rp["display_name"], "tier": rp["crest_tier"], "lp": r.v("final_lp"), "season": .int(n)]
                    }
                } else {
                    steps.append(["season": .int(n), "rank": .null, "tier": .null])
                }
            }
            if steps.contains(where: { $0["rank"].truthy }) {
                journey.append(["champion_id": .string(cid), "name": c.v("name"), "color": c.v("color"), "steps": .array(steps)])
            }
        }
        let winDays = Set(matches.map(\.day))
        var busy = Set<LocalDay>()
        for r in try db.rows("SELECT date FROM busy_days") { if let d = LocalDay(iso: r.v("date").stringValue) { busy.insert(d) } }
        let t = today
        let longestDaily = winDays.isEmpty ? 0 : computeDailyStreaks(winDays, busy: busy, today: min(end, t)).best
        let longestWeekly = longestWeeklyStreak(data.weeks, data.champOrder.filter { !(champs[$0]?.v("is_vitality").truthy ?? false) })
        var monthOrder: [Int] = [], monthMin: [Int: Int] = [:]
        for m in matches { if monthMin[m.day.month] == nil { monthOrder.append(m.day.month) }; monthMin[m.day.month, default: 0] += m.duration }
        var busiest: Int?
        var bv = Int.min
        for mo in monthOrder where (monthMin[mo] ?? 0) > bv { bv = monthMin[mo] ?? 0; busiest = mo }
        let lastMonth = year == t.year ? min(12, t.month) : 12
        var quietest: Int?
        var qv = Int.max
        for mo in 1...max(1, lastMonth) where (monthMin[mo] ?? 0) < qv { qv = monthMin[mo] ?? 0; quietest = mo }
        let (bestH, tod) = bestHours(matches)
        var weekdayMin = [Int](repeating: 0, count: 7)
        for m in matches { weekdayMin[m.day.pythonWeekday] += m.duration }
        var bestWeekday: Int?
        if weekdayMin.contains(where: { $0 != 0 }) {
            var b = 0
            for i in 0..<7 where weekdayMin[i] > weekdayMin[b] { b = i }
            bestWeekday = b
        }
        let cp = data.care.reduce(0) { $0 + ($1.v("points").int ?? 0) }
        let runs = data.care.filter { $0.v("note") == "workout_or_run" }.count
        let restDays = data.care.filter { $0.v("note") == "planned_rest_day" }.count
        let balanced = data.weeks.filter { $0.v("is_vitality").truthy && $0.v("goal_met").truthy && !$0.v("in_progress").truthy }.count
        var banked: [String: Int] = [:]
        for m in matches where m.outcome == "shipped" {
            banked[pyStr(champs[m.championID]?.v("banked_section") ?? .null), default: 0] += 1
        }
        let style = try playStyleForRange(start, min(end, t))["label"]
        let goal = try db.row("SELECT value FROM settings WHERE key = 'year_goal'")
        func monthName(_ mo: Int?) -> String { mo.map { LocalDay.monthNames[$0 - 1] } ?? "none" }
        let weekdays = LocalDay.weekdayNames
        let none = recapText("none", "No matches yet")
        let cards: [JSON] = [
            ["card_number": 1, "title": .string(recapText("year_1_title", "A Year of Focus")), "stat": .string("\(pyRepr(hours))h"),
             "subtitle": .string(recapText("year_1_sub", "= {books} books' worth of reading time", ["books": .int(books)])), "visual": "books"],
            ["card_number": 2, "title": .string(recapText("year_2_title", "Weeks Active")), "stat": .string("\(weeksActive)/52"),
             "subtitle": .string(recapText("year_2_sub", "Weeks with at least one win")), "visual": "calendar"],
            ["card_number": 3, "title": .string(recapText("year_3_title", "Top Champions")),
             "stat": top3.first.flatMap { champs[$0.0]?.v("name") } ?? "None",
             "subtitle": .string(top3.isEmpty ? none : top3.map { "\(champs[$0.0]?.v("name").stringValue ?? "") \(pyRepr(hoursOf($0.1)))h" }.joined(separator: ", ")),
             "visual": "champion",
             "top": .array(top3.map { ["name": champs[$0.0]?.v("name") ?? .null, "color": champs[$0.0]?.v("color") ?? .null, "hours": .double(hoursOf($0.1))] })],
            ["card_number": 4, "title": .string(recapText("year_4_title", "Rank Journey")), "stat": .string("\(journey.count) Champions"),
             "subtitle": .string(recapText("year_4_sub", "Final rank in Seasons 1, 2, and 3")), "visual": "journey", "journey": .array(journey)],
            ["card_number": 5, "title": .string(recapText("year_5_title", "Peak Moment")), "stat": peak?["rank"] ?? "Iron IV",
             "subtitle": .string(peak.map { recapText("year_5_sub", "{name}, Season {season}", ["name": $0["name"], "season": $0["season"]]) } ?? none),
             "visual": "apex", "tier": peak?["tier"] ?? "Iron"],
            ["card_number": 6, "title": .string(recapText("year_6_title", "Longest Streaks")), "stat": .string("\(longestWeekly) weeks"),
             "subtitle": .string(recapText("year_6_sub", "Longest daily streak: {days} days", ["days": .int(longestDaily)])), "visual": "flame"],
            ["card_number": 7, "title": .string(recapText("year_7_title", "Busiest & Quietest Months")), "stat": .string(monthName(busiest)),
             "subtitle": .string(recapText("year_7_sub", "Quietest month: {month}", ["month": .string(monthName(quietest))])), "visual": "seasons"],
            ["card_number": 8, "title": .string(recapText("year_8_title", "Best Time")),
             "stat": .string(bestH.map { String(format: "%02d:00–%02d:00", $0, ($0 + 2) % 24) } ?? "—"),
             "subtitle": .string(recapText("year_8_sub", "Best weekday: {day}", ["day": .string(bestWeekday.map { weekdays[$0] } ?? "none")])),
             "visual": "clock", "time_of_day": .array(tod.map { .int($0) })],
            ["card_number": 9, "title": .string(recapText("year_9_title", "Vitality Year")), "stat": .string("\(cp) CP"),
             "subtitle": .string(recapText("year_9_sub", "{runs} runs, {rest} rest days, {balanced} Balanced Weeks",
                                           ["runs": .int(runs), "rest": .int(restDays), "balanced": .int(balanced)])), "visual": "vitality"],
            ["card_number": 10, "title": .string(recapText("year_10_title", "Banked in Obsidian")), "stat": .string("\(banked.values.reduce(0, +)) lines"),
             "subtitle": .string(banked.isEmpty ? recapText("none", "No lines yet") : banked.keys.sorted().map { "\($0) \(banked[$0] ?? 0)" }.joined(separator: " · ")),
             "visual": "banked"],
            ["card_number": 11, "title": .string(recapText("year_11_title", "Year Play Style")), "stat": style,
             "subtitle": .string(recapText("year_11_sub", "Your play style this year")), "visual": "style"],
            ["card_number": 12, "title": .string(recapText("year_12_title", "One Goal for Next Year")),
             "stat": (goal?.v("value").truthy ?? false) ? (goal?.v("value") ?? "") : .string(recapText("year_12_stat", "Your goal")),
             "subtitle": .string(recapText("year_12_sub", "Write one line. It shows on Home all January.")), "visual": "goal", "input": "year_goal"],
        ]
        return ["year": .int(year), "total_focus_hours": .double(hours), "cards": .array(cards)]
    }

    /// get_unlocks_status(): calendar unlocks in the season and lifetime milestones.
    public func unlocksStatus() throws -> JSON {
        let t = today
        let (sStart, sEnd) = seasonBounds(t)
        let weekNo = seasonWeekNumber(t)
        var totalMin = 0, seasonWins = 0
        for r in try db.rows("SELECT duration_minutes, start_time FROM matches WHERE is_win = 1") {
            totalMin += r.v("duration_minutes").int ?? 0
            if let st = parseLocal(r.v("start_time")) {
                let d = logicalDayOf(st)
                if sStart <= d && d <= sEnd { seasonWins += 1 }
            }
        }
        var eventNodes = 0
        let ucfg = rules.get("unlocks", [:])
        if let event = ucfg.get("season_weeks", []).arrayValue.first(where: { $0["kind"] == "event" }) {
            let evStart = sStart + 7 * ((event["week"].int ?? 1) - 1)
            let evEnd = evStart + (7 * (event.get("length_weeks", 2).int ?? 2) - 1)
            for r in try db.rows("SELECT done_at FROM tree_nodes WHERE state = 'done' AND done_at IS NOT NULL") {
                if let at = parseLocal(r.v("done_at")) {
                    let d = logicalDayOf(at)
                    if evStart <= d && d <= evEnd { eventNodes += 1 }
                }
            }
        }
        let totalHours = hoursOf(totalMin)
        let needsWin = ucfg.get("requires_win_in_season", true).truthy
        var calendar: [JSON] = []
        for w in ucfg.get("season_weeks", []).arrayValue {
            let opens = sStart + 7 * ((w["week"].int ?? 1) - 1)
            let reached = weekNo >= (w["week"].int ?? 1)
            var item = w.objectValue
            item["date"] = .string(opens.iso)
            item["reached"] = .bool(reached)
            item["unlocked"] = .bool(reached && (seasonWins > 0 || !needsWin))
            calendar.append(.object(item))
        }
        var ms = ucfg.get("milestones", []).arrayValue
        if ms.isEmpty {
            ms = rules.get("milestone_unlock_hours", []).arrayValue.map { h in
                ["hours": h, "id": .string("gem_\(pyStr(h))"), "kind": "crest_gem"]
            }
        }
        var milestones: [JSON] = []
        for m in ms {
            let h = m["hours"].double ?? 0
            var item = m.objectValue
            item["unlocked"] = .bool(totalHours >= h)
            item["progress_pct"] = .int(h != 0 ? min(100, pyRound(totalHours / h * 100)) : 100)
            item["title"] = .string("\(pyStr(m["hours"]))h")
            milestones.append(.object(item))
        }
        return [
            "lifetime_hours": .double(totalHours), "season_week": .int(weekNo), "season_wins": .int(seasonWins),
            "season_start": .string(sStart.iso), "season_end": .string(sEnd.iso), "calendar": .array(calendar),
            "event_badges": .int(eventNodes), "milestones": .array(milestones), "themes": rules.get("seasons", []),
        ]
    }

    // MARK: profile.py

    /// champion_profile()
    public func championProfile(_ championID: String, state stateIn: JSON? = nil) throws -> JSON? {
        let state = try stateIn ?? currentAppState()
        var champ = state["champions"].arrayValue.first { $0["id"].string == championID }
        // A retired Champion: read only, with the rank it had on the day it retired.
        if champ == nil { champ = state["retired_champions"].arrayValue.first { $0["id"].string == championID } }
        if champ == nil {
            guard let row = try db.row("SELECT * FROM champions WHERE id = ?", [.string(championID)]) else { return nil }
            champ = ["id": row.v("id"), "name": row.v("name"), "color": row.v("color"), "icon": row.v("icon"), "role": row.v("role"),
                     "is_retired": .bool(row.v("is_retired").truthy), "is_vitality": .bool(row.v("is_vitality").truthy),
                     "rank": rankProgress(0), "tree_nodes": [], "branches": [:]]
        }
        let t = today
        let curWeek = t.weekStart
        let skey = seasonKey(t)
        var matches: [JSON] = []
        var dayMinutes: [LocalDay: Int] = [:]
        var weekMinutes: [LocalDay: Int] = [:]
        var blockers: [JSON] = []
        for r in try db.rows("SELECT m.*, t.title AS task_title FROM matches m LEFT JOIN tasks t ON t.id = m.task_id WHERE m.champion_id = ? ORDER BY m.start_time DESC", [.string(championID)]) {
            guard let st = parseLocal(r.v("start_time")) else { continue }
            let d = logicalDayOf(st)
            let dur = r.v("duration_minutes").int ?? 0
            if r.v("is_win").truthy {
                dayMinutes[d, default: 0] += dur
                weekMinutes[d.weekStart, default: 0] += dur
            }
            let note = pyStrip(r.v("blocker_note").stringValue)
            if r.v("outcome") == "stuck" && !note.isEmpty { blockers.append(["date": .string(d.iso), "note": .string(note)]) }
            if matches.count < 60 {
                let bd = (try? JSON.parse(r.v("lp_breakdown").truthy ? r.v("lp_breakdown").stringValue : "{}")) ?? [:]
                matches.append(["id": r.v("id"), "date": .string(d.iso),
                                "start": .string(String(st.iso.prefix(16))),
                                "duration_minutes": r.v("duration_minutes"), "outcome": r.v("outcome"), "lp": r.v("lp_earned"),
                                "is_win": .bool(r.v("is_win").truthy), "guard": r.v("guard"), "note": r.v("note").or(""),
                                "task_title": r.v("task_title"), "breakdown": bd])
            }
        }
        let ledger = try db.rows("SELECT source, points, local_day, note, ref_id FROM lp_ledger WHERE champion_id = ? AND season_key = ? ORDER BY local_day DESC, id DESC",
                                 [.string(championID), .string(skey)])
        var bySourceOrder: [String] = [], bySource: [String: Int] = [:]
        for r in ledger {
            let s = pyStr(r.v("source"))
            if bySource[s] == nil { bySourceOrder.append(s) }
            bySource[s, default: 0] += r.v("points").int ?? 0
        }
        let weeks = try db.rows("SELECT week_start, goal, wins, goal_met, frozen, in_progress FROM weeks WHERE champion_id = ? ORDER BY week_start DESC LIMIT 16",
                                [.string(championID)]).reversed().map { JSON.object($0) }
        let start = (t - 7 * 25).weekStart
        var heatmap: [JSON] = []
        var d = start
        while d <= t { heatmap.append(["date": .string(d.iso), "minutes": .int(dayMinutes[d] ?? 0)]); d = d + 1 }
        var bars: [JSON] = []
        for i in stride(from: 11, through: 0, by: -1) {
            let wk = curWeek - 7 * i
            bars.append(["week_start": .string(wk.iso), "label": .string("\(MONTH_ABBR[wk.month - 1]) \(wk.day)"),
                         "hours": .double(pyRound(Double(weekMinutes[wk] ?? 0) / 60.0, 1))])
        }
        var seasons: [JSON] = []
        for r in try db.rows("SELECT * FROM season_results WHERE champion_id = ? ORDER BY season_key DESC", [.string(championID)]) {
            let rp = try seasonRank(championID, r.v("final_lp").int ?? 0, r.v("end_streak").isNull ? nil : (r.v("end_streak").int ?? 6), pyStr(r.v("season_key")))
            seasons.append(["season_key": r.v("season_key"), "final_lp": r.v("final_lp"), "carry_lp": r.v("carry_lp"),
                            "rank": rp["display_name"], "tier": rp["crest_tier"], "activity": r.v("activity"),
                            "is_current": .bool(r.v("season_key").string == skey)])
        }
        let hours = dayMinutes.isEmpty ? 0.0 : Double(dayMinutes.values.reduce(0, +)) / 60.0
        let path: [JSON] = rules["mastery_levels"].arrayValue.map {
            ["level": $0["level"], "hours": $0["hours"], "reached": .bool(hours >= ($0["hours"].double ?? 0))]
        }
        let tasks = try db.rows("SELECT * FROM tasks WHERE champion_id = ? AND is_archived = 0 ORDER BY is_done ASC, is_main_quest DESC, CASE WHEN due_date IS NULL OR due_date = '' THEN 1 ELSE 0 END, due_date, created_at",
                                [.string(championID)])
        let done = tasks.filter { $0.v("is_done").truthy }
        return [
            "champion": champ ?? .null, "matches": .array(matches), "ledger": .array(ledger.prefix(80).map { .object($0) }),
            "lp_by_source": .object(JSONObject(bySourceOrder.map { ($0, .int(bySource[$0] ?? 0)) })),
            "weeks": .array(Array(weeks)), "heatmap": .array(heatmap), "weekly_bars": .array(bars),
            "blockers": .array(Array(blockers.prefix(30))), "seasons": .array(seasons), "mastery_path": .array(path),
            "lifetime_hours": .double(pyRound(hours, 1)),
            "open_quests": .array(tasks.filter { !$0.v("is_done").truthy }.map { .object($0) }),
            "done_quests": .array(done.prefix(20).map { .object($0) }), "quests_done": .int(done.count),
            "deadlines": .array(state["deadlines"].arrayValue.filter { $0["champion_id"].string == championID }),
        ]
    }

    /// season_history(): every past season with each Champion's final rank.
    public func seasonHistory() throws -> JSON {
        let t = today
        let cur = seasonKey(t)
        var names: [String: Row] = [:]
        for r in try db.rows("SELECT id, name, color, is_vitality, is_retired FROM champions") { names[pyStr(r.v("id"))] = r }
        var results: [String: [JSON]] = [:]
        for r in try db.rows("SELECT * FROM season_results ORDER BY season_key DESC") {
            guard let c = names[pyStr(r.v("champion_id"))], !c.v("is_vitality").truthy else { continue }
            let rp = try seasonRank(pyStr(r.v("champion_id")), r.v("final_lp").int ?? 0, r.v("end_streak").isNull ? nil : (r.v("end_streak").int ?? 6), pyStr(r.v("season_key")))
            results[pyStr(r.v("season_key")), default: []].append(["champion_id": c.v("id"), "name": c.v("name"), "color": c.v("color"),
                "final_lp": r.v("final_lp"), "rank": rp["display_name"], "tier": rp["crest_tier"], "carry_lp": r.v("carry_lp"),
                "activity": r.v("activity")])
        }
        var snaps: [String: JSON] = [:]
        for r in try db.rows("SELECT season_number, year, theme FROM season_snapshots") {
            snaps["\(pyStr(r.v("year")))-S\(pyStr(r.v("season_number")))"] = r.v("theme")
        }
        let wrapped = try db.rows("SELECT year FROM year_snapshots ORDER BY year DESC").map { $0.v("year") }
        let pending = try db.row("SELECT value FROM settings WHERE key = 'pending_recap'")
        let keys = Set(results.keys).union(snaps.keys).sorted(by: >)
        var seasons: [JSON] = []
        for key in keys {
            guard let (year, num) = Arena.parseSeasonKey(key) else { continue }
            let theme = rules.seasons.first { $0["season"].int == num }?["theme"] ?? ""
            let champs = (results[key] ?? []).enumerated().sorted { a, b in
                let x = -(a.element["final_lp"].int ?? 0), y = -(b.element["final_lp"].int ?? 0)
                return x != y ? x < y : a.offset < b.offset
            }.map(\.element)
            seasons.append(["key": .string(key), "year": .int(year), "number": .int(num), "theme": theme,
                            "is_current": .bool(key == cur), "has_recap": .bool(snaps[key] != nil || key != cur),
                            "champions": .array(champs)])
        }
        return ["current": .string(cur), "seasons": .array(seasons), "wrapped_years": .array(wrapped),
                "pending_recap": (pending?.v("value").truthy ?? false) ? (pending?.v("value") ?? .null) : .null]
    }

    // MARK: codex.py

    public func codexValues() -> [String: JSON] {
        let r = rules.json
        let s = r["scoring"], lim = r["limits"], care = r["care_points"], m = r["match"]
        let reset = r["season_reset"], dl = r["deadlines"], bal = r["balance"]
        let rk = r["rank"]
        var stdLines: [String: JSON] = [:]
        for t in tierTable("standard") { stdLines[t["name"].stringValue.lowercased()] = t["start_lp"] }
        var v: [String: JSON] = [
            "day_start": .string(String(format: "%02d:00", r["day_start_hour"].int ?? 4)),
            "match_default": m["default_duration_minutes"], "min_win": m["min_win_minutes"],
            "long_factor": .string(pyG(m["energy_length"].get("high", 1))), "long_max": m.get("long_match_max_minutes", 90),
            "warmup": m["warmup_minutes"], "recall": m["recall_break_minutes"], "long_break": m["long_break_minutes"],
            "long_break_after": m["long_break_threshold_matches"],
            "lp_shipped": s["outcome_lp"]["shipped"], "lp_progress": s["outcome_lp"]["progress"], "lp_stuck": s["outcome_lp"]["stuck"],
            "shipped_bonus": s["shipped_bonus_lp"], "first_win": s["first_win_of_day_bonus_lp"],
            "weekly_goal_bonus": s["weekly_goal_met_bonus_lp"], "balanced_bonus": s["balanced_week_bonus_lp"],
            "node_bonus": s["node_completed_bonus_lp"], "clash_bonus": s["clash_victory_bonus_lp"],
            "placements": s["placements_win_count"], "placements_mult": .string(pyG(s["placements_multiplier"])),
            "max_active": lim["max_active_champions"], "daily_cap": lim["max_daily_lp_wins_per_champion"],
            "focus_limit": .string(pyG(lim["daily_focus_hours_limit"])), "focus_limit_clash": .string(pyG(lim["daily_focus_hours_limit_clash"])),
            "bedtime_guard": .string(pyG(lim["bedtime_cutoff_hours"])), "max_shields": lim["max_shields"],
            "wins_per_shield": lim["wins_per_shield"], "max_cp": lim["max_daily_cp"],
            "cp_recall": care["recall_break_finished"], "cp_sleep": care["sleep_in_window"], "cp_workout": care["workout_or_run"],
            "cp_rest": care["planned_rest_day"], "cp_meal": care["meal_outside_people"], "cp_shutdown": care["shutdown_note"],
            "cp_checkup": care["weekly_checkup"],
            "target_cp": .string(pyG(bal["target_cp_percent"])), "balanced_min": .string(pyG(bal["balanced_week_min_cp_percent"])),
            "overload_cp": .string(pyG(bal["overload_warning_cp_percent"])), "overload_weeks": bal["overload_consecutive_weeks"],
            "inactive_days": bal["inactive_champion_days_hint"], "apex_streak": r["apex_weekly_streak_requirement"],
            "active_pct": .int(Int((reset["active_lp_multiplier"].double ?? 0) * 100)),
            "active_max": stdLines[reset["active_max_tier"].stringValue.lowercased()] ?? .null,
            "active_max_tier": reset["active_max_tier"], "yearly_max_tier": reset["yearly_reset_max_tier"],
            "light_pct": .int(Int((reset["light_lp_multiplier"].double ?? 0) * 100)), "active_min_weeks": reset["active_min_weeks"],
            "yearly_pct": .int(Int((reset["yearly_reset_multiplier"].double ?? 0) * 100)),
            "yearly_max": stdLines[reset["yearly_reset_max_tier"].stringValue.lowercased()] ?? .null,
            "buffer_days": dl["buffer_days"], "size_small": dl["sizes"]["small"], "size_medium": dl["sizes"]["medium"],
            "size_large": dl["sizes"]["large"], "clash_days": dl["clash_max_duration_days"], "clash_trigger": dl["clash_trigger_days_before"],
            "clash_cooldown": dl["clash_recovery_cooldown_days"], "recovery_cp": .string(pyG(dl["recovery_cp_multiplier"])),
            "recovery_goal": .int(Int((dl["recovery_goal_factor"].double ?? 0) * 100)),
            "checkup_window": "Sunday 16:00 – Monday 23:59",
            "max_branches": r["tree"]["max_branches"], "min_branches": r["tree"]["min_branches"],
            "tier_scale": .string(pyG(r.get("tier_scale", 1.0))),
            // Rank revamp (docs/RANK_REVAMP.md)
            "knee_full": rk["knee_full_minutes"], "knee_half": rk["knee_half_minutes"],
            "pct_shipped": .string(pyG(.double(Double(rk["result_pct"]["shipped"].int ?? 0) / 100))),
            "pct_progress": .string(pyG(.double(Double(rk["result_pct"]["progress"].int ?? 0) / 100))),
            "pct_stuck": .string(pyG(.double(Double(rk["result_pct"]["stuck"].int ?? 0) / 100))),
            "pct_stretch": .string(pyG(.double(Double(rk["stretch_pct"].int ?? 0) / 100))),
            "rank_first_win": rk["first_win_of_day_bonus_lp"], "rank_weekly_goal": rk["weekly_goal_met_bonus_lp"],
            "rank_balanced": rk["balanced_week_bonus_lp"], "rank_clash": rk["clash_victory_bonus_lp"],
            "node_small": rk["node_bonus_lp"]["small"], "node_medium": rk["node_bonus_lp"]["medium"],
            "node_large": rk["node_bonus_lp"]["large"], "ladder_weeks": rk["ladder_weeks"],
            "decay_grace": rk["decay"]["grace_days"], "decay_per_day": rk["decay"]["lp_per_day"],
            "decay_from": rk["decay"]["from_tier"],
        ]
        let tierNames = r["tiers"].arrayValue.map { $0["name"].stringValue.lowercased() }
        for (p, cfg) in rk["presets"].objectValue.pairs {
            for (name, h) in zip(tierNames, cfg["hours_per_week"].arrayValue) { v["h_\(p)_\(name)"] = .string(pyG(h)) }
        }
        // Examples for the LP chapter, and the tree gates for the ranks chapter (rank revamp).
        let exMin = m["default_duration_minutes"].int ?? 25
        v["ex_min"] = .int(exMin)
        v["ex_shipped"] = .int(sessionLP(exMin, "shipped", false))
        v["ex_progress"] = .int(sessionLP(exMin, "progress", false))
        v["ex_stuck"] = .int(sessionLP(exMin, "stuck", false))
        v["ex_stretch"] = .int(sessionLP(exMin, "progress", true))
        var fresh = 0
        for g in rk["gates"].arrayValue {
            v["gate_\(g["tier"].stringValue.lowercased())"] = g.has("branches") ? g["branches"] : g["tree_pct"]
            fresh = max(fresh, g["fresh_nodes"].int ?? 0)
        }
        v["gate_fresh"] = .int(fresh)
        let sc = r.get("schedule", [:])
        v["sleep_target"] = .string(pyG(sc.get("sleep_target_hours", 7.5)))
        v["travel"] = sc.get("travel_minutes", 0)
        v["wind_down"] = sc.get("wind_down_minutes", 60)
        v["get_ready"] = sc.get("get_ready_minutes", 60)
        v["regular_bedtime"] = sc.get("regular_bedtime", "23:30")
        for (key, w) in r.get("prime_hours", [:]).objectValue.pairs where w.object != nil && w["start"].truthy {
            v["prime_\(key)"] = .string("\(w["start"].stringValue)–\(w["end"].stringValue)")
        }
        for (name, lp) in stdLines { v["t_\(name)"] = lp }   // the Standard ladder (rank revamp)
        for x in r["seasons"].arrayValue {
            let key = "s\(pyStr(x["season"]))"
            v["\(key)_theme"] = x["theme"]
            let ms = MONTH_ABBR
            v["\(key)_dates"] = .string("\(ms[(x["start_month"].int ?? 1) - 1]) \(pyStr(x["start_day"])) – \(ms[(x["end_month"].int ?? 1) - 1]) \(pyStr(x["end_day"]))")
        }
        let shop = r["shop"]
        v["embers_per_point"] = shop["embers_per_point"]
        v["price_min"] = shop["price_min"]
        v["price_max"] = .string(pyFormatValue(shop["price_max"], ","))
        for (k, n) in shop["project_costs"].objectValue.pairs { v["cost_\(k)"] = .string(pyFormatValue(n, ",")) }
        let tm = r.get("backup", [:]).get("time_machine", [:])
        v["tm_reward"] = tm.get("reward_embers", 0)
        v["tm_every"] = tm.get("reward_every_days", 90)
        v["mastery_list"] = .string(r["mastery_levels"].arrayValue.map { "M\(pyStr($0["level"])) \(pyStr($0["hours"]))h" }.joined(separator: ", "))
        v["milestones"] = .string(r.get("unlocks", [:]).get("milestones", []).arrayValue.map { "\(pyStr($0["hours"]))h" }.joined(separator: ", "))
        // Target End Dates (SPEC 4w, rules rank.horizon): the horizon chapter (codex.py, the same).
        let hz = rk.get("horizon", [:])
        if hz.object != nil, !hz.objectValue.isEmpty {
            func slash(_ xs: [JSON]) -> String { xs.map { pyG($0) }.joined(separator: " / ") }
            for (p, xs) in hz["top_hours_per_day"].objectValue.pairs {
                v["hz_\(p)"] = .string(slash(xs.arrayValue))
                v["hz_limit_\(p)"] = .string(pyG(xs.arrayValue.last ?? 0))
            }
            v["hz_floor"] = .string(slash(hz["floor_hours"].arrayValue))
            let tops = hz["top_tiers"].arrayValue.map(\.stringValue)
            v["hz_top"] = .string(tops.dropLast().joined(separator: ", ") + " and " + (tops.last ?? ""))
            let std = hz["top_hours_per_day"]["standard"].arrayValue.last?.double ?? 0
            let topFloor = hz["floor_hours"].arrayValue.last?.double ?? 0
            v["hz_ex30"] = .string(pyG(.double(max(std * 30, topFloor))))
            v["hz_ex7"] = .string(pyG(.double(max(std * 7, topFloor))))
            v["hz_ex7_week"] = .string(pyG(.double(std * 7)))
        }
        // The All-Being Insider (Insider.swift): its sizes, for its chapter (codex.py, the same).
        let ins = r.get("insider", [:])
        if ins.object != nil, !ins.objectValue.isEmpty {
            for (k, key) in [("in_weeks", "weeks"), ("in_span", "span_hours"), ("in_facts", "max_facts"), ("in_min", "min_wins"),
                             ("in_threats", "max_threats"), ("in_lanterns", "max_lanterns"), ("in_orders", "orders"),
                             ("in_steps_min", "idea_steps_min"), ("in_steps_max", "idea_steps_max")] {
                v[k] = ins[key]
            }
            v["in_late"] = .string(String(format: "%02d:00", ins["late_hour"].int ?? 23))
        }
        // The wellbeing check (Wellbeing.swift): its lines, for the Wellbeing chapter.
        for (k, x) in r.get("wellbeing", [:]).objectValue.pairs where !k.hasPrefix("_") {
            if case .double = x { v["wb_\(k)"] = .string(pyG(x)) } else { v["wb_\(k)"] = x }
        }
        return v
    }

    /// get_codex_chapters(): the rulebook with live numbers.
    public func codexChapters() -> [JSON] {
        let values = codexValues()
        return words.value("codex")["chapters"].arrayValue.map { ch in
            [
                "id": ch["id"], "title": ch["title"], "one_line": .string(pyFormat(ch["one_line"].stringValue, values)),
                "how_it_works": .array(ch.get("how_it_works", []).arrayValue.map { .string(pyFormat($0.stringValue, values)) }),
                "numbers": .array(ch.get("numbers", []).arrayValue.map { ["item": $0["item"], "value": .string(pyFormat($0["value"].stringValue, values))] }),
                "example": .string(pyFormat(ch.get("example", "").stringValue, values)),
                "related": ch.get("related", []),
            ]
        }
    }

    public func changelog() throws -> [JSON] {
        try db.rows("SELECT date, rule_name, reason FROM changelog ORDER BY created_at DESC").map { .object($0) }
    }
}
