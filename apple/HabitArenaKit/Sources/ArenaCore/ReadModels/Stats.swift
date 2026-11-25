// Ported from core/stats.py at commit a39408a: the Stats page, the Weekly Recap,
// play style, Checkup hints and status. Every number comes from raw tables.

import Foundation

/// collections.Counter(items).most_common(n): count order, ties in first-seen order.
func mostCommon(_ items: [String], _ n: Int) -> [String] {
    var order: [String] = []
    var counts: [String: Int] = [:]
    for i in items {
        if counts[i] == nil { order.append(i) }
        counts[i, default: 0] += 1
    }
    let ranked = order.enumerated().sorted { a, b in
        let ca = counts[a.element] ?? 0, cb = counts[b.element] ?? 0
        return ca != cb ? ca > cb : a.offset < b.offset
    }
    return ranked.prefix(n).map(\.element)
}

let MONTH_ABBR = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

struct MatchRow {
    var row: Row
    var local: WallTime
    var day: LocalDay
    var week: LocalDay
    var isWin: Bool { row.v("is_win").truthy }
    var duration: Int { row.v("duration_minutes").int ?? 0 }
    var outcome: String { row.v("outcome").stringValue }
    var championID: String { pyStr(row.v("champion_id")) }
}

final class StatsHistory {
    let values = ValueHistory()
    let schedule: ScheduleHistory
    init(_ arena: Arena) throws {
        for r in try arena.db.rows("SELECT key, value, effective_at FROM settings_history ORDER BY id") {
            if let at = arena.parseLocal(r.v("effective_at")) { values.add(pyStr(r.v("key")), at, r.v("value")) }
        }
        values.finish()
        schedule = try ScheduleHistory(arena)
    }
}

extension Arena {
    func determinePlayStyle(weeksActive: Int, weeksGoalMet: Int, balancedWeeks: Int, early: Int, late: Int,
                            total: Int, championHours: [Double]) -> String {
        if weeksActive > 0 && Double(weeksGoalMet) / Double(weeksActive) >= 0.80 { return "The Marathoner" }
        if weeksActive > 0 && Double(balancedWeeks) / Double(weeksActive) >= 0.60 { return "The Balanced Monk" }
        if total > 0 && Double(early) / Double(total) >= 0.50 { return "The Early Riser" }
        if total > 0 && Double(late) / Double(total) >= 0.50 { return "The Night Owl" }
        let totalH = championHours.reduce(0, +)
        if totalH > 0 {
            if championHours.contains(where: { $0 / totalH >= 0.60 }) { return "The Specialist" }
            if championHours.filter({ $0 / totalH >= 0.10 }).count >= 4 { return "The Explorer" }
        }
        return "The Sprinter"
    }

    public func isCheckupOpen(_ nowIn: WallTime? = nil) -> Bool {
        let now = nowIn ?? nowLocal()
        let cfg = rules.get("checkup", [:])
        let wd = now.day.pythonWeekday, h = now.hour, m = now.minute
        if wd == (cfg.get("open_weekday", 6).int ?? 6) { return h >= (cfg.get("open_hour", 16).int ?? 16) }
        if wd == (cfg.get("close_weekday", 0).int ?? 0) {
            let ch = cfg.get("close_hour", 23).int ?? 23, cm = cfg.get("close_minute", 59).int ?? 59
            return h < ch || (h == ch && m <= cm)
        }
        return false
    }

    func reviewWeekFor(_ today: LocalDay) -> LocalDay {
        today.pythonWeekday == 6 ? today.weekStart : today.weekStart - 7
    }

    func matchRows(_ championID: String? = nil) throws -> [MatchRow] {
        var q = "SELECT m.*, c.name AS champion_name, c.color AS champion_color FROM matches m JOIN champions c ON c.id = m.champion_id"
        var params: [JSON] = []
        if let championID, !championID.isEmpty { q += " WHERE m.champion_id = ?"; params.append(.string(championID)) }
        var out: [MatchRow] = []
        for r in try db.rows(q + " ORDER BY m.start_time ASC", params) {
            guard let st = parseLocal(r.v("start_time")) else { continue }
            let d = logicalDayOf(st)
            out.append(MatchRow(row: r, local: st, day: d, week: d.weekStart))
        }
        return out
    }

    func primeHit(_ m: MatchRow, _ hist: StatsHistory) -> Bool {
        let at = m.local
        let prefs = prefsFrom { k in
            let v = hist.values.valueAt(k, at, .null, beforeFirst: "default")
            return v.isNull ? nil : v
        }
        let plan = planDay(m.day, hist.schedule.entriesAround(m.day, at), prefs)
        let prime = plan["prime"]
        guard prime.truthy else { return false }
        return isInPrimeHours(at, (prime["start"].stringValue, prime["end"].stringValue))
    }

    func periodStart(_ period: String, _ today: LocalDay) -> LocalDay? {
        switch period {
        case "week": return today.weekStart
        case "month": return today - 29
        case "season": return seasonBounds(today).0
        case "year": return LocalDay(year: today.year, month: 1, day: 1)
        default: return nil
        }
    }

    func ledgerByDay(_ start: LocalDay?, _ end: LocalDay, _ championID: String? = nil) throws -> [Row] {
        var q = "SELECT * FROM lp_ledger WHERE local_day <= ?"
        var params: [JSON] = [.string(end.iso)]
        if let start { q += " AND local_day >= ?"; params.append(.string(start.iso)) }
        if let championID, !championID.isEmpty { q += " AND champion_id = ?"; params.append(.string(championID)) }
        return try db.rows(q + " ORDER BY local_day ASC", params)
    }

    func playStyleForRange(_ start: LocalDay?, _ end: LocalDay, _ championID: String? = nil) throws -> JSON {
        let matches = try matchRows(championID).filter { $0.isWin && (start == nil || $0.day >= (start ?? $0.day)) && $0.day <= end }
        let early = matches.filter { $0.local.hour < 10 }.count
        let late = matches.filter { $0.local.hour >= 20 }.count
        var hourOrder: [String] = []
        var hours: [String: Double] = [:]
        for m in matches {
            if hours[m.championID] == nil { hourOrder.append(m.championID) }
            hours[m.championID, default: 0] += Double(m.duration) / 60.0
        }
        let endWeek = end.weekStart
        var goalWeeks = 0, goalMet = 0, balanced = 0
        var calendarWeeks = Set<LocalDay>()
        for w in try db.rows("SELECT w.*, c.is_vitality FROM weeks w JOIN champions c ON c.id = w.champion_id ORDER BY w.week_start") {
            guard let ws = LocalDay(iso: w.v("week_start").stringValue) else { continue }
            if let s = start, ws < s.weekStart { continue }
            if ws > endWeek || w.v("in_progress").truthy { continue }
            if let cid = championID, !cid.isEmpty, pyStr(w.v("champion_id")) != cid, !w.v("is_vitality").truthy { continue }
            if w.v("is_vitality").truthy {
                calendarWeeks.insert(ws)
                balanced += w.v("goal_met").int ?? 0
            } else if !w.v("frozen").truthy {
                calendarWeeks.insert(ws)
                goalWeeks += 1
                goalMet += w.v("goal_met").int ?? 0
            }
        }
        let n = calendarWeeks.count
        let metEquiv = goalWeeks > 0 ? pyRound(Double(n * goalMet) / Double(goalWeeks)) : 0
        let label = determinePlayStyle(weeksActive: n, weeksGoalMet: metEquiv, balancedWeeks: balanced, early: early, late: late,
                                       total: matches.count, championHours: hourOrder.map { hours[$0] ?? 0 })
        return [
            "label": .string(label), "weeks": .int(n), "weeks_met": .int(metEquiv), "balanced_weeks": .int(balanced),
            "early_share": matches.isEmpty ? 0.0 : .double(pyRound(Double(early) / Double(matches.count), 2)),
            "late_share": matches.isEmpty ? 0.0 : .double(pyRound(Double(late) / Double(matches.count), 2)),
        ]
    }

    /// compute_stats_summary(): the Stats page.
    public func statsSummary(period: String = "season", championID: String? = nil) throws -> JSON {
        let t = today
        let start = periodStart(period, t)
        let hist = try StatsHistory(self)
        let all = try matchRows(championID)
        let matches = all.filter { start == nil || $0.day >= (start ?? $0.day) }
        let wins = matches.filter(\.isWin)
        let minutes = wins.reduce(0) { $0 + $1.duration }
        let shipped = wins.filter { $0.outcome == "shipped" }.count
        let stuck = wins.filter { $0.outcome == "stuck" }.count
        let progress = wins.filter { $0.outcome == "progress" }.count
        let primeHits = wins.filter { primeHit($0, hist) }.count
        let ledger = try ledgerByDay(start, t)
        let totalLP = ledger.filter { $0.v("champion_id") != "vitality" && $0.v("source") != "season_carry"
            && (championID == nil || pyStr($0.v("champion_id")) == championID) }.reduce(0) { $0 + ($1.v("points").int ?? 0) }
        // The CP share uses reward points (today's values), so the 70/30 rule keeps its meaning (rank revamp).
        let balanceLP = ledger.filter { $0.v("champion_id") != "vitality" && $0.v("source") != "season_carry"
            && (championID == nil || pyStr($0.v("champion_id")) == championID) }.reduce(0) { $0 + ($1.v("reward_points").int ?? 0) }
        let totalCP = ledger.filter { $0.v("champion_id") == "vitality" }.reduce(0) { $0 + ($1.v("points").int ?? 0) }

        let curWeek = t.weekStart
        var weekMinutes: [LocalDay: Int] = [:]
        for m in all where m.isWin { weekMinutes[m.week, default: 0] += m.duration }
        var weeklyBars: [JSON] = []
        for i in stride(from: 11, through: 0, by: -1) {
            let wk = curWeek - 7 * i
            weeklyBars.append(["week_start": .string(wk.iso), "label": .string("\(MONTH_ABBR[wk.month - 1]) \(wk.day)"),
                               "hours": .double(pyRound(Double(weekMinutes[wk] ?? 0) / 60.0, 1))])
        }
        var hmStart = start ?? (t - (7 * 52 + t.pythonWeekday))
        hmStart = min(hmStart, curWeek - 7 * 11)
        hmStart = max(hmStart, curWeek - 7 * 52)
        hmStart = hmStart.weekStart
        var dayMinutes: [LocalDay: Int] = [:]
        for m in all where m.isWin { dayMinutes[m.day, default: 0] += m.duration }
        var heatmap: [JSON] = []
        var d = hmStart
        while d <= t {
            heatmap.append(["date": .string(d.iso), "minutes": .int(dayMinutes[d] ?? 0)])
            d = d + 1
        }
        var tod = [Int](repeating: 0, count: 24)
        for m in wins { tod[m.local.hour] += m.duration }

        var champs: [String: Row] = [:]
        for r in try db.rows("SELECT id, name, color, is_vitality FROM champions WHERE is_retired = 0") { champs[pyStr(r.v("id"))] = r }
        var seriesOrder: [String] = []
        var series: [String: [LocalDay: Int]] = [:]
        for r in ledger {
            let cid = pyStr(r.v("champion_id"))
            guard let c = champs[cid], !c.v("is_vitality").truthy, r.v("source") != "season_carry" else { continue }
            if championID != nil && cid != championID { continue }
            guard let day = LocalDay(iso: r.v("local_day").stringValue) else { continue }
            if series[cid] == nil { seriesOrder.append(cid); series[cid] = [:] }
            series[cid]?[day, default: 0] += r.v("points").int ?? 0
        }
        let lineStart = start ?? (seriesOrder.compactMap { series[$0]?.keys.min() }.min() ?? t)
        var lpLines: [JSON] = []
        for cid in seriesOrder {
            let byDay = series[cid] ?? [:]
            var total = 0
            var pts: [JSON] = []
            var dd = lineStart
            while dd <= t {
                total += byDay[dd] ?? 0
                pts.append(["date": .string(dd.iso), "lp": .int(total)])
                dd = dd + 1
            }
            lpLines.append(["champion_id": .string(cid), "name": champs[cid]?.v("name") ?? .null,
                            "color": champs[cid]?.v("color") ?? .null, "points": .array(pts)])
        }
        lpLines = lpLines.enumerated().sorted { a, b in
            func key(_ s: JSON) -> Int { s["points"].arrayValue.last.map { -($0["lp"].int ?? 0) } ?? 0 }
            let ka = key(a.element), kb = key(b.element)
            return ka != kb ? ka < kb : a.offset < b.offset
        }.map(\.element)

        var weekLP: [LocalDay: Int] = [:], weekCP: [LocalDay: Int] = [:]
        for r in try ledgerByDay(curWeek - 7 * 11, t) {
            guard let day = LocalDay(iso: r.v("local_day").stringValue) else { continue }
            let wk = day.weekStart
            if r.v("champion_id") == "vitality" { weekCP[wk, default: 0] += r.v("points").int ?? 0 }
            else if !["season_carry", "balanced_week"].contains(r.v("source").stringValue) { weekLP[wk, default: 0] += r.v("reward_points").int ?? 0 }
        }
        var balanceLine: [JSON] = []
        for i in stride(from: 11, through: 0, by: -1) {
            let wk = curWeek - 7 * i
            let tot = (weekLP[wk] ?? 0) + (weekCP[wk] ?? 0)
            balanceLine.append(["week_start": .string(wk.iso),
                                "cp_percent": tot > 0 ? .double(pyRound(Double(weekCP[wk] ?? 0) * 100.0 / Double(tot), 1)) : .null])
        }
        let blockers = wins.filter { $0.outcome == "stuck" }.map { pyStrip($0.row.v("blocker_note").stringValue) }.filter { !$0.isEmpty }
        var hoursOrder: [String] = []
        var champHours: [String: Double] = [:]
        for m in wins {
            if champHours[m.championID] == nil { hoursOrder.append(m.championID) }
            champHours[m.championID, default: 0] += Double(m.duration) / 60.0
        }
        let style = try playStyleForRange(start, t, championID)
        var weekdayMinutes = [Int](repeating: 0, count: 7)
        for m in wins { weekdayMinutes[m.day.pythonWeekday] += m.duration }
        let totalPts = balanceLP + totalCP
        let balancedMin = rules["balance"]["balanced_week_min_cp_percent"].double ?? 25
        return [
            "period": .string(period), "champion_id": JSON(championID), "start": JSON(start?.iso),
            "total_focus_hours": .double(pyRound(Double(minutes) / 60.0, 1)), "total_matches": .int(wins.count),
            "wins_count": .int(wins.count), "abandoned_count": .int(matches.filter { !$0.isWin }.count),
            "shipped_count": .int(shipped), "progress_count": .int(progress), "stuck_count": .int(stuck),
            "ship_rate": wins.isEmpty ? 0.0 : .double(pyRound(Double(shipped) * 100.0 / Double(wins.count), 1)),
            "prime_time_hit_rate": wins.isEmpty ? 0.0 : .double(pyRound(Double(primeHits) * 100.0 / Double(wins.count), 1)),
            "total_lp": .int(totalLP), "total_cp": .int(totalCP),
            "cp_percent": totalPts > 0 ? .double(pyRound(Double(totalCP) * 100.0 / Double(totalPts), 1)) : 0.0,
            "is_balanced_week": .bool(totalPts > 0 && Double(totalCP) * 100.0 / Double(totalPts) >= balancedMin),
            "top_blockers": JSON(strings: mostCommon(blockers, 5)),
            "calendar_heatmap": .array(heatmap), "weekly_bars": .array(weeklyBars),
            "time_of_day": .array(tod.map { .int($0) }), "weekday_minutes": .array(weekdayMinutes.map { .int($0) }),
            "lp_lines": .array(lpLines), "balance_line": .array(balanceLine),
            "play_style": style["label"], "play_style_detail": style,
            "champion_hours": .object(JSONObject(hoursOrder.map { ($0, .double(pyRound(champHours[$0] ?? 0, 1))) })),
        ]
    }

    // MARK: Weekly Recap

    func weekMetrics(_ week: LocalDay, _ matches: [MatchRow], _ hist: StatsHistory) throws -> JSON {
        let wins = matches.filter { $0.isWin && $0.week == week }
        let minutes = wins.reduce(0) { $0 + $1.duration }
        let shipped = wins.filter { $0.outcome == "shipped" }.count
        var lp = 0, cp = 0, bal = 0
        for r in try db.rows("SELECT champion_id, source, points, reward_points FROM lp_ledger WHERE local_day >= ? AND local_day <= ?", [.string(week.iso), .string((week + 6).iso)]) {
            if r.v("champion_id") == "vitality" { cp += r.v("points").int ?? 0 }
            else if !["season_carry", "balanced_week"].contains(r.v("source").stringValue) {
                lp += r.v("points").int ?? 0
                bal += r.v("reward_points").int ?? 0
            }
        }
        let goals = try db.rows("""
            SELECT w.goal_met, w.frozen FROM weeks w JOIN champions c ON c.id = w.champion_id
            WHERE w.week_start = ? AND c.is_vitality = 0 AND c.is_retired = 0
            """, [.string(week.iso)])
        let active = goals.filter { !$0.v("frozen").truthy }
        let met = active.filter { $0.v("goal_met").truthy }.count
        var dayOrder: [LocalDay] = []
        var dayMinutes: [LocalDay: Int] = [:]
        for m in wins {
            if dayMinutes[m.day] == nil { dayOrder.append(m.day) }
            dayMinutes[m.day, default: 0] += m.duration
        }
        var bestDay: LocalDay?
        var bestVal = Int.min
        for d in dayOrder where (dayMinutes[d] ?? 0) > bestVal { bestVal = dayMinutes[d] ?? 0; bestDay = d }
        var questsDone = 0
        for r in try db.rows("SELECT done_at FROM tasks WHERE is_done = 1 AND done_at IS NOT NULL") {
            if let at = parseLocal(r.v("done_at")), logicalDayOf(at).weekStart == week { questsDone += 1 }
        }
        let blockers = wins.filter { $0.outcome == "stuck" }.map { pyStrip($0.row.v("blocker_note").stringValue) }.filter { !$0.isEmpty }
        let tot = bal + cp
        let balancedMin = rules["balance"]["balanced_week_min_cp_percent"].double ?? 25
        return [
            "focus_minutes": .int(minutes), "focus_hours": .double(pyRound(Double(minutes) / 60.0, 1)),
            "matches_won": .int(wins.count), "shipped_count": .int(shipped),
            "ship_rate": wins.isEmpty ? 0.0 : .double(pyRound(Double(shipped) * 100.0 / Double(wins.count), 1)),
            "goals_met": .int(met), "goals_total": .int(active.count), "lp": .int(lp), "cp": .int(cp),
            "cp_percent": tot > 0 ? .double(pyRound(Double(cp) * 100.0 / Double(tot), 1)) : 0.0,
            "is_balanced": .bool(tot > 0 && Double(cp) * 100.0 / Double(tot) >= balancedMin),
            "best_day": JSON(bestDay?.weekdayName),
            "prime_rate": wins.isEmpty ? 0.0 : .double(pyRound(Double(wins.filter { primeHit($0, hist) }.count) * 100.0 / Double(wins.count), 1)),
            "quests_done": .int(questsDone),
            "top_blocker": JSON(mostCommon(blockers, 1).first),
        ]
    }

    func trend(_ value: Double, _ history: [Double]) -> String {
        let avg = history.isEmpty ? 0 : history.reduce(0, +) / Double(history.count)
        if avg == 0 { return value > 0 ? "up" : "steady" }
        if value > avg * 1.10 { return "up" }
        if value < avg * 0.90 { return "down" }
        return "steady"
    }

    /// compute_weekly_recap(): the Weekly Recap (step 1 of the Checkup).
    public func weeklyRecap(targetWeek targetIn: LocalDay? = nil) throws -> JSON {
        let t = today
        let target = targetIn ?? reviewWeekFor(t)
        let hist = try StatsHistory(self)
        let matches = try matchRows()
        let cur = try weekMetrics(target, matches, hist)
        var past: [JSON] = []
        for i in 1...4 { past.append(try weekMetrics(target - 7 * i, matches, hist)) }
        var trends = JSONObject()
        for k in ["focus_hours", "matches_won", "ship_rate", "cp_percent", "prime_rate", "quests_done"] {
            trends[k] = .string(trend(cur[k].double ?? 0, past.map { $0[k].double ?? 0 }))
        }
        func ratio(_ j: JSON) -> Double {
            let tot = j["goals_total"].int ?? 0
            return tot > 0 ? Double(j["goals_met"].int ?? 0) / Double(tot) : 0
        }
        trends["goals"] = .string(trend(ratio(cur), past.map(ratio)))
        var bars: [JSON] = []
        for i in stride(from: 4, through: 0, by: -1) {
            let wk = target - 7 * i
            let mins = matches.filter { $0.isWin && $0.week == wk }.reduce(0) { $0 + $1.duration }
            bars.append(["week_start": .string(wk.iso), "week": .string(String(format: "%@ %02d", MONTH_ABBR[wk.month - 1], wk.day)),
                         "hours": .double(pyRound(Double(mins) / 60.0, 1)), "is_target": .bool(wk == target)])
        }
        let hints = try checkupHints(target, matches)
        return [
            "week_start": .string(target.iso), "week_end": .string((target + 6).iso),
            "focus_hours": cur["focus_hours"], "matches_won": cur["matches_won"], "shipped_count": cur["shipped_count"],
            "ship_rate": cur["ship_rate"], "weekly_goals_met": .string("\(cur["goals_met"].int ?? 0)/\(cur["goals_total"].int ?? 0)"),
            "goals_met": cur["goals_met"], "goals_total": cur["goals_total"], "balance_cp_percent": cur["cp_percent"],
            "is_balanced_week": cur["is_balanced"], "best_day": cur["best_day"].truthy ? cur["best_day"] : "None",
            "prime_time_hit_rate": cur["prime_rate"], "quests_done": cur["quests_done"],
            "top_blocker": cur["top_blocker"].truthy ? cur["top_blocker"] : "No blockers reported",
            "has_blocker": .bool(cur["top_blocker"].truthy), "trend": trends["focus_hours"] ?? "steady",
            "trends": .object(trends), "four_week_bars": .array(bars), "hints": .array(hints),
        ]
    }

    func checkupHints(_ week: LocalDay, _ matches: [MatchRow]) throws -> [JSON] {
        var hints: [JSON] = []
        for c in try db.rows("SELECT id, name, weekly_goal FROM champions WHERE is_vitality = 0 AND is_retired = 0 AND is_benched = 0") {
            let rows = try db.rows("SELECT goal_met, frozen FROM weeks WHERE champion_id = ? AND week_start <= ? ORDER BY week_start DESC LIMIT 3",
                                   [c.v("id"), .string(week.iso)])
            let goal = c.v("weekly_goal").int ?? 0
            if rows.count == 3 && rows.allSatisfy({ !$0.v("goal_met").truthy && !$0.v("frozen").truthy }) && goal > 1 {
                let newGoal = max(1, goal - 1)
                hints.append(["kind": "lower_goal", "champion_id": c.v("id"), "value": .int(newGoal),
                              "text": .string("\(c.v("name").stringValue) missed its goal 3 weeks in a row. Lower the goal to \(newGoal)?")])
                break
            }
        }
        let recent = matches.filter { $0.isWin && $0.week >= week - 21 && $0.week <= week }
        let shipped = recent.filter { $0.outcome == "shipped" }
        if shipped.count >= 3 {
            let early = shipped.filter { $0.local.hour < 12 }.count
            if early * 2 > shipped.count { hints.append(["kind": "info", "text": "Most Shipped matches started before 12:00."]) }
            else if (shipped.count - early) * 2 > shipped.count { hints.append(["kind": "info", "text": "Most Shipped matches started after 12:00."]) }
        }
        return Array(hints.prefix(2))
    }

    func checkupStatus(_ today: LocalDay, _ week: LocalDay) throws -> JSON {
        let review = reviewWeekFor(today)
        let done = try db.row("SELECT id FROM checkups WHERE week_start = ?", [.string(review.iso)]) != nil
        var pinned: JSON = .null
        var prevChange: JSON = .null
        let rows = try db.rows("SELECT * FROM checkups ORDER BY created_at DESC LIMIT 2")
        if let latest = rows.first {
            if let ws = LocalDay(iso: latest.v("week_start").stringValue) {
                let planWeek = ws + 7
                if planWeek >= week {
                    let plans = (try? JSON.parse(latest.v("plan_json").truthy ? latest.v("plan_json").stringValue : "[]"))?.arrayValue ?? []
                    var names: [String: JSON] = [:]
                    for r in try db.rows("SELECT id, name FROM champions") { names[pyStr(r.v("id"))] = r.v("name") }
                    var mq: JSON = latest.v("main_quest_title").truthy ? latest.v("main_quest_title") : .null
                    if latest.v("main_quest_id").truthy {
                        let tRow = try db.row("SELECT title FROM tasks WHERE id = ?", [latest.v("main_quest_id")])
                        if let tRow { mq = tRow.v("title") }
                    }
                    pinned = [
                        "plan_week": .string(planWeek.iso), "is_next_week": .bool(planWeek > week),
                        "change_note": latest.v("change_note").or(""), "main_quest_title": mq,
                        "goals": .array(plans.map { p in
                            ["champion_id": p["champion_id"], "name": names[pyStr(p["champion_id"])] ?? "",
                             "weekly_goal": p["weekly_goal"], "mode": p.get("mode", "ranked")]
                        }),
                    ]
                }
            }
            let source: Row? = !done ? latest : (rows.count > 1 ? rows[1] : nil)
            if let s = source, !pyStrip(s.v("change_note").stringValue).isEmpty {
                prevChange = ["text": s.v("change_note"), "week_start": s.v("week_start")]
            }
        }
        return ["is_open": .bool(isCheckupOpen()), "done": .bool(done), "review_week": .string(review.iso),
                "pinned": pinned, "prev_change": prevChange]
    }
}
