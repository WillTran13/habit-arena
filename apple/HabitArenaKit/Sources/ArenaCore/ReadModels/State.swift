// Ported from core/queries.py, core/undo.py (today_actions), core/vitality.py
// (overload check) and core/sync.py (summary) at commit a39408a.
// The live state for every screen. Same keys and values as Python's /api/state.

import Foundation

extension Arena {
    func settingsMap() throws -> [String: JSON] {
        var out: [String: JSON] = [:]
        for r in try db.rows("SELECT key, value FROM settings") { out[pyStr(r.v("key"))] = r.v("value") }
        return out
    }

    func boolSetting(_ v: JSON?) -> Bool { ["1", "true", "yes"].contains(pyStrip(pyStr(v ?? .null)).lowercased()) }

    func checkOverloadCondition(_ past: [(lp: Int, cp: Int)]) -> Bool {
        if past.count < 2 { return false }
        let threshold = rules.get("balance", [:]).get("overload_warning_cp_percent", 15.0).double ?? 15
        for w in past.suffix(2) {
            let total = w.lp + w.cp
            if total == 0 { return false }
            if Double(w.cp) * 100.0 / Double(total) >= threshold { return false }
        }
        return true
    }

    func bestRankEver(_ cid: String, _ currentLP: Int, _ currentStreak: Int, _ skey: String, _ today: LocalDay) throws -> JSON {
        var bestLP = currentLP, bestStreak = currentStreak
        var bestKey: JSON = .null
        for r in try db.rows("SELECT season_key, final_lp, end_streak FROM season_results WHERE champion_id = ?", [.string(cid)]) {
            if (r.v("final_lp").int ?? 0) > bestLP {
                bestLP = r.v("final_lp").int ?? 0
                bestStreak = r.v("end_streak").int ?? 0
                bestKey = r.v("season_key")
            }
        }
        let rp = try seasonRank(cid, bestLP, bestStreak, bestKey.string ?? skey, today)
        return ["display_name": rp["display_name"], "tier": rp["crest_tier"], "lp": .int(bestLP), "season_key": bestKey]
    }

    /// retired_on() in core/queries.py: the last time is_retired turned on (its logical day, and the
    /// local time to sort by). No such change (an old record): today.
    func retiredOn(_ cid: String, today: LocalDay) throws -> (LocalDay, WallTime?) {
        var best: WallTime? = nil
        for r in try db.rows("SELECT value, effective_at FROM champion_history WHERE champion_id = ? AND key = 'is_retired' ORDER BY id",
                             [.string(cid)]) {
            guard truthyValue(r.v("value")) else { continue }
            if let at = parseLocal(r.v("effective_at")), best == nil || at >= best! { best = at }
        }
        guard let b = best else { return (today, nil) }
        return (min(logicalDayOf(b), today), b)
    }

    func accountWeeklyRecords() throws -> [WeekRec] {
        var byWeek: [String: WeekRec] = [:]
        for r in try db.rows("SELECT w.* FROM weeks w JOIN champions c ON c.id = w.champion_id WHERE c.is_vitality = 0 ORDER BY w.week_start ASC") {
            let k = r.v("week_start").stringValue
            guard let ws = LocalDay(iso: k) else { continue }
            var rec = byWeek[k] ?? WeekRec(weekStart: ws, goalMet: false, frozen: true)
            if !r.v("frozen").truthy {
                rec.frozen = false
                if r.v("goal_met").truthy { rec.goalMet = true }
            }
            byWeek[k] = rec
        }
        return byWeek.keys.sorted().compactMap { byWeek[$0] }
    }

    func rowToAction(_ row: Row, _ names: [String: JSON]) -> JSON {
        var vars = ((try? JSON.parse(row.v("vars").truthy ? row.v("vars").stringValue : "{}")) ?? [:])
        let cid = vars["champion_id"]
        if cid.truthy, !vars.has("champion"), let n = names[pyStr(cid)] { vars["champion"] = n }
        let when = Timestamps.parse(row.v("created_at"))
        return ["id": row.v("id"), "kind": row.v("kind"), "vars": vars,
                "time": .string(when.map { clock.toLocal($0).hhmm } ?? ""), "created_at": row.v("created_at"),
                "device": row.v("device"), "undone": .bool(row.v("undone").truthy), "undone_at": row.v("undone_at")]
    }

    public func todayActions(_ day: String? = nil, limit: Int = 50) throws -> [JSON] {
        var names: [String: JSON] = [:]
        for r in try db.rows("SELECT id, name FROM champions") { names[pyStr(r.v("id"))] = r.v("name") }
        return try db.rows("SELECT * FROM actions WHERE local_day = ? ORDER BY created_at DESC LIMIT ?",
                           [.string(day ?? today.iso), .int(limit)]).map { rowToAction($0, names) }
    }

    func campaignBrief() -> JSON {
        guard let c = try? campaign(campaignToday), c["available"].truthy else { return .null }
        let cur = c["current"], tz = c["teaser"]
        return [
            "current": cur.truthy ? [
                "key": cur["key"], "name": cur["name"], "saga": cur["saga"], "kind": cur["kind"], "theme": cur["theme"],
                "week": cur["week"], "tagline": cur["tagline"], "whisper": cur.get("whisper") ?? .null,
                "chapters": .array(cur["chapters"].arrayValue.map { ["n": $0["n"], "title": $0["title"], "unlock_week": $0["unlock_week"]] }),
                "chapters_locked": cur["chapters_locked"],
            ] : .null,
            "ended": c["past"].truthy ? ["key": c["past"].arrayValue.last?["key"] ?? .null, "name": c["past"].arrayValue.last?["name"] ?? .null] : .null,
            "teaser": tz.truthy ? .object(JSONObject(["key", "name", "tagline", "hook", "kind", "days_left", "starts", "theme"].map { ($0, tz.get($0) ?? .null) })) : .null,
            "saga": c.get("saga") ?? .null,
        ]
    }

    func dayBrief(_ p: JSON) -> JSON {
        .object(JSONObject(["date", "type", "is_set", "start", "end", "custom", "bedtime", "sleep_after", "short_after",
                            "turnaround_after", "prime"].map { ($0, p[$0]) }))
    }

    func scheduleSettings(_ prefs: SchedulePrefs) -> [(String, JSON)] {
        var out: [(String, JSON)] = [("get_ready_minutes", .int(prefs.getReady)), ("wind_down_minutes", .int(prefs.windDown)),
                                     ("travel_minutes", .int(prefs.travel)), ("regular_bedtime", .string(prefs.regularBedtime)),
                                     ("sleep_target_hours", .double(prefs.sleepTarget))]
        for t in WORK_TYPES {
            out.append(("day_\(t)_start", .string(prefs.types[t]?.start ?? "")))
            out.append(("day_\(t)_end", .string(prefs.types[t]?.end ?? "")))
        }
        for t in DAY_TYPES {
            let w = prefs.prime[t] ?? nil
            out.append(("prime_\(t)_start", .string(w?.0 ?? "")))
            out.append(("prime_\(t)_end", .string(w?.1 ?? "")))
        }
        return out
    }

    /// get_current_app_state()
    public func currentAppState() throws -> JSON {
        try rebuildDatabase()
        return try buildState()
    }

    func buildState() throws -> JSON {
        let localNow = nowLocal()
        let t = today
        let week = t.weekStart
        let skey = seasonKey(t)
        let (sStart, sEnd) = seasonBounds(t)
        let settings = try settingsMap()

        // schedule
        let prefs = prefsFrom { settings[$0] }
        let entries = try loadEntries(week - 1, week + 15)
        let todayPlan = planDay(t, entries, prefs)
        let prime = todayPlan["prime"]
        let bedtime = todayPlan["bedtime"].stringValue
        var schedule: JSON = [
            "today": todayPlan, "tomorrow": planDay(t + 1, entries, prefs),
            "this_week": .array(planDays((0..<7).map { week + $0 }, entries, prefs).map(dayBrief)),
            "next_week_set": .int((7..<14).filter { entries[week + $0] != nil }.count),
            "this_week_set": .int((0..<7).filter { entries[week + $0] != nil }.count),
        ]
        let health = try checkWeeks([week, week + 7], entries, prefs, today: t)
        schedule["health"] = ["this_week": health.first ?? .null, "next_week": health.count > 1 ? health[1] : .null]
        schedule["today_rest"] = .bool(try db.rows("SELECT date, reason FROM busy_days WHERE date = ?", [.string(t.iso)])
            .contains { $0.v("date").string == t.iso && pyStr($0.v("reason").or("")).lowercased() == "rest" })
        // The CP today's rest day gave (it counts by itself; 0 after a match today). Python: queries.py.
        let careAlias = rules.get("care_aliases", [:])
        var restCP = 0
        for r in try db.rows("SELECT action_type, cp_earned, created_at FROM care_actions") {
            let kind = pyStr(r.v("action_type").or(""))
            guard (careAlias[kind].string ?? kind) == "planned_rest_day", let at = parseLocal(r.v("created_at")),
                  logicalDayOf(at) == t else { continue }
            restCP += r.v("cp_earned").int ?? 0
        }
        schedule["today_rest_cp"] = .int(restCP)

        // matches
        let matches = try db.rows("SELECT * FROM matches ORDER BY start_time DESC")
        var winDays = Set<LocalDay>()
        var focusToday = 0
        var todayWins: [String: Int] = [:]
        var lastMatch: [String: WallTime] = [:]
        var minutesBy: [String: Int] = [:]
        var todayMatches: [(Row, WallTime)] = []
        for m in matches {
            guard let st = parseLocal(m.v("start_time")) else { continue }
            let d = logicalDayOf(st)
            let cid = pyStr(m.v("champion_id"))
            if lastMatch[cid] == nil { lastMatch[cid] = st }
            if m.v("is_win").truthy {
                winDays.insert(d)
                minutesBy[cid, default: 0] += m.v("duration_minutes").int ?? 0
                if d == t {
                    focusToday += m.v("duration_minutes").int ?? 0
                    todayWins[cid, default: 0] += 1
                    todayMatches.append((m, st))
                }
            }
        }
        let busyRows = try db.rows("SELECT date, reason FROM busy_days ORDER BY date")
        let busy = Set(busyRows.compactMap { LocalDay(iso: $0.v("date").stringValue) })
        var shieldDays: [LocalDay] = []
        for r in try db.rows("SELECT granted_at FROM shield_grants") {
            if let at = parseLocal(r.v("granted_at")) { shieldDays.append(logicalDayOf(at)) }
        }
        let daily = computeDailyStreaks(winDays, busy: busy, today: t, bonusShieldDates: shieldDays)
        let accWeeks = try accountWeeklyRecords()
        let accStreak = computeWeeklyStreaks(accWeeks, currentWeek: week)

        var inRow = 0
        let gapLimit = Double(rules.match.get("in_row_gap_minutes", 45).int ?? 45)
        var prevEnd: WallTime?
        for (m, st) in todayMatches.enumerated().sorted(by: { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }).map(\.element) {
            let end = parseLocal(m.v("end_time")) ?? st
            if let p = prevEnd, (st - p) / 60 <= gapLimit { inRow += 1 } else { inRow = 1 }
            prevEnd = end
        }
        if let p = prevEnd, (localNow - p) / 60 > gapLimit { inRow = 0 }

        // balance
        let weekEnd = week + 6
        var lpWeek = 0, cpWeek = 0, cpToday = 0
        // The Balance meter uses reward points (today's values), so the 70/30 rule keeps its meaning.
        for r in try db.rows("SELECT l.champion_id, l.source, l.reward_points AS points, l.local_day FROM lp_ledger l WHERE l.local_day >= ? AND l.local_day <= ?",
                             [.string(week.iso), .string(weekEnd.iso)]) {
            if r.v("champion_id") == "vitality" {
                cpWeek += r.v("points").int ?? 0
                if r.v("local_day").string == t.iso { cpToday += r.v("points").int ?? 0 }
            } else if !["season_carry", "balanced_week"].contains(r.v("source").stringValue) {
                lpWeek += r.v("points").int ?? 0
            }
        }
        let total = lpWeek + cpWeek
        let cpPercent = total > 0 ? Double(cpWeek) * 100.0 / Double(total) : 0.0
        let balancedMin = rules["balance"]["balanced_week_min_cp_percent"].double ?? 25
        let isBalanced = total > 0 && cpPercent >= balancedMin
        var past: [(lp: Int, cp: Int)] = []
        for i in [2, 1] {
            let w0 = week - 7 * i
            var lp = 0, cp = 0
            for r in try db.rows("SELECT champion_id, source, reward_points AS points FROM lp_ledger WHERE local_day >= ? AND local_day <= ?",
                                 [.string(w0.iso), .string((w0 + 6).iso)]) {
                if r.v("champion_id") == "vitality" { cp += r.v("points").int ?? 0 }
                else if !["season_carry", "balanced_week"].contains(r.v("source").stringValue) { lp += r.v("points").int ?? 0 }
            }
            past.append((lp, cp))
        }
        var overload = checkOverloadCondition(past) && !busy.contains(t)
        if settings["overload_dismissed_week"]?.string == week.iso { overload = false }

        // Clash
        let clash = try activeClashInfo()
        let recovery = try recoveryInfo()
        let limitH = (clash != nil ? rules.limits["daily_focus_hours_limit_clash"] : rules.limits["daily_focus_hours_limit"])

        // champions
        var weeksBy: [String: [Row]] = [:]
        for r in try db.rows("SELECT * FROM weeks ORDER BY week_start ASC") { weeksBy[pyStr(r.v("champion_id")), default: []].append(r) }
        var seasonLP: [String: Int] = [:]
        for r in try db.rows("SELECT champion_id, SUM(points) AS p FROM lp_ledger WHERE season_key = ? GROUP BY champion_id", [.string(skey)]) {
            seasonLP[pyStr(r.v("champion_id"))] = r.v("p").int ?? 0
        }
        var placements: [String: JSON] = [:], carry: [String: JSON] = [:]
        for r in try db.rows("SELECT champion_id, placements_left, carry_lp FROM season_results WHERE season_key = ?", [.string(skey)]) {
            placements[pyStr(r.v("champion_id"))] = r.v("placements_left")
            carry[pyStr(r.v("champion_id"))] = r.v("carry_lp")
        }
        // Rank revamp: LP lost to decay this season and not yet won back (the rested pool).
        var restedPool: [String: Int] = [:]
        for r in try db.rows("""
            SELECT champion_id, SUM(CASE WHEN source = 'decay' THEN points ELSE 0 END) AS d,
            SUM(CASE WHEN source = 'rested' THEN points ELSE 0 END) AS b FROM lp_ledger WHERE season_key = ?
            GROUP BY champion_id
            """, [.string(skey)]) {
            restedPool[pyStr(r.v("champion_id"))] = max(0, -(r.v("d").int ?? 0) - (r.v("b").int ?? 0))
        }
        let lifetime = try db.scalar("SELECT COALESCE(SUM(reward_points),0) AS p FROM lp_ledger WHERE source != 'season_carry'").int ?? 0
        var nodesBy: [String: [JSON]] = [:]
        for n in try db.rows("SELECT * FROM tree_nodes ORDER BY branch_name, order_index ASC, created_at ASC") {
            nodesBy[pyStr(n.v("champion_id")), default: []].append(.object(n))
        }
        let openTasks = try db.rows("""
            SELECT t.*, c.name AS champion_name, c.color AS champion_color, c.icon AS champion_icon
            FROM tasks t JOIN champions c ON c.id = t.champion_id
            WHERE t.is_done = 0 AND t.is_archived = 0
            ORDER BY t.is_main_quest DESC, CASE WHEN t.due_date IS NULL OR t.due_date = '' THEN 1 ELSE 0 END,
                     t.due_date ASC, t.priority DESC, t.created_at ASC
            """).map { JSON.object($0) }
        var tasksBy: [String: Int] = [:]
        for task in openTasks { tasksBy[pyStr(task["champion_id"]), default: 0] += 1 }

        var activeCount = 0
        var champions: [JSON] = []
        let maxWins = rules.limits["max_daily_lp_wins_per_champion"].int ?? 3
        for c in try db.rows("SELECT * FROM champions WHERE is_retired = 0 ORDER BY is_vitality DESC, is_benched ASC, created_at ASC") {
            let cid = pyStr(c.v("id"))
            let isVit = c.v("is_vitality").truthy, benched = c.v("is_benched").truthy
            if !isVit && !benched { activeCount += 1 }
            let recs = (weeksBy[cid] ?? []).compactMap { w -> (WeekRec, Row)? in
                guard let ws = LocalDay(iso: w.v("week_start").stringValue) else { return nil }
                return (WeekRec(weekStart: ws, goalMet: w.v("goal_met").truthy, frozen: w.v("frozen").truthy), w)
            }
            let streak = computeWeeklyStreaks(recs.map(\.0), currentWeek: week)
            let cur = recs.first { $0.0.weekStart == week }?.1
            let lp = seasonLP[cid] ?? 0
            let rp = try seasonRank(cid, lp, streak.current, skey, t)
            let minutes = minutesBy[cid] ?? 0
            let mastery = calculateMastery(minutes)
            let nextMastery = rules["mastery_levels"].arrayValue.first { $0["level"].int == mastery + 1 }?["hours"] ?? .null
            let last = lastMatch[cid]
            let nodes = nodesBy[cid] ?? []
            var branches = JSONObject()
            for n in nodes {
                let b = pyStr(n["branch_name"])
                var arr = branches[b]?.array ?? []
                arr.append(n)
                branches[b] = .array(arr)
            }
            let isClash = clash.map { $0["champion_id"].string == cid } ?? false
            let curFrozen = cur?.v("frozen").truthy ?? false
            champions.append([
                "id": c.v("id"), "name": c.v("name"), "role": c.v("role"), "mode": c.v("mode"), "icon": c.v("icon"),
                "color": c.v("color"), "banked_section": c.v("banked_section"), "default_duration": c.v("default_duration"),
                "weekly_goal": c.v("weekly_goal"), "is_vitality": .bool(isVit), "is_benched": .bool(benched),
                "is_clash": .bool(isClash), "is_frozen": .bool(cur != nil && curFrozen && !isVit),
                "is_inactive_10d": .bool(isVit ? false : isChampionInactive10d(last, localNow)),
                "created_at": c.v("created_at"), "season_lp": .int(lp), "carry_lp": carry[cid] ?? .int(0),
                "placements_left": placements[cid] ?? .int(0), "rank": rp,
                "rank_preset": c.v("rank_preset"), "rested_lp": .int(restedPool[cid] ?? 0),
                "parallel_branches": .bool(c.v("parallel_branches").truthy),
                "end_date": pyStr(c.v("end_date")).isEmpty ? .null : c.v("end_date"),
                "horizon": isVit ? .null : horizonInfo(c.v("created_at"), c.v("end_date"), today: t),
                "best_rank": try bestRankEver(cid, lp, streak.current, skey, t),
                "weekly": ["goal": cur?.v("goal") ?? .int(0), "wins": cur?.v("wins") ?? .int(0),
                           "met": .bool(cur?.v("goal_met").truthy ?? false), "frozen": .bool(curFrozen)],
                "effective_weekly_goal": cur?.v("goal") ?? c.v("weekly_goal"),
                "wins_this_week": cur?.v("wins") ?? .int(0),
                "weekly_streak": ["current": .int(streak.current), "best": .int(streak.best), "status_message": .string(streak.status)],
                "today_wins": .int(todayWins[cid] ?? 0), "lp_wins_left_today": .int(max(0, maxWins - (todayWins[cid] ?? 0))),
                "total_hours": .double(pyRound(Double(minutes) / 60.0, 1)), "mastery_level": .int(mastery),
                "mastery_next_hours": nextMastery, "last_match_at": JSON(last?.iso),
                "open_quests": .int(tasksBy[cid] ?? 0), "nodes_total": .int(nodes.count),
                "nodes_done": .int(nodes.filter { $0["state"] == "done" }.count), "branches": .object(branches),
                "tree_nodes": .array(nodes),
            ])
        }
        if clash != nil {
            champions = champions.enumerated().sorted { a, b in
                func k(_ ch: JSON) -> Int { ch["is_clash"].truthy ? 0 : ch["is_vitality"].truthy ? 1 : !ch["is_benched"].truthy ? 2 : 3 }
                let x = k(a.element), y = k(b.element)
                return x != y ? x < y : a.offset < b.offset
            }.map(\.element)
        }
        var careDays = Set<LocalDay>()
        for r in try db.rows("SELECT local_day FROM lp_ledger WHERE champion_id = 'vitality' AND source = 'care' AND points >= 0") {
            if let d = LocalDay(iso: r.v("local_day").stringValue) { careDays.insert(d) }
        }
        let vitDaily = computeDailyStreaks(careDays, busy: busy, today: t)
        if let i = champions.firstIndex(where: { $0["is_vitality"].truthy }) {
            champions[i]["daily_streak"] = ["current": .int(vitDaily.current), "best": .int(vitDaily.best), "active_today": .bool(vitDaily.activeToday)]
            champions[i]["today_cp"] = .int(cpToday)
        }

        // retired champions: read only (November 30, 2026). Each keeps the rank it had on the day it
        // retired (the LP of that day's season, the streak of that week), its hours, Mastery, tree and
        // dates. Newest first. (queries.py, the same.)
        var retired: [(key: (Int, Int, Int, String, String), value: JSON)] = []
        for c in try db.rows("SELECT * FROM champions WHERE is_retired = 1 AND is_vitality = 0") {
            let cid = pyStr(c.v("id"))
            let (day, at) = try retiredOn(cid, today: t)
            let rKey = seasonKey(day)
            let rWeek = day.weekStart
            let recs = (weeksBy[cid] ?? []).compactMap { w -> WeekRec? in
                guard let ws = LocalDay(iso: w.v("week_start").stringValue), ws <= rWeek else { return nil }
                return WeekRec(weekStart: ws, goalMet: w.v("goal_met").truthy, frozen: w.v("frozen").truthy)
            }
            let streak = computeWeeklyStreaks(recs, currentWeek: rWeek)
            let lp = try db.scalar("SELECT COALESCE(SUM(points), 0) AS p FROM lp_ledger WHERE champion_id = ? AND season_key = ?",
                                   [.string(cid), .string(rKey)]).int ?? 0
            let minutes = minutesBy[cid] ?? 0
            let nodes = nodesBy[cid] ?? []
            var branches = JSONObject()
            for n in nodes {
                let b = pyStr(n["branch_name"])
                var arr = branches[b]?.array ?? []
                arr.append(n)
                branches[b] = .array(arr)
            }
            let key = (at?.day.days ?? Int.min, at?.seconds ?? 0, at?.micro ?? 0, pyStr(c.v("created_at")), cid)
            retired.append((key, [
                "id": c.v("id"), "name": c.v("name"), "role": c.v("role"), "icon": c.v("icon"), "color": c.v("color"),
                "is_retired": .bool(true), "is_vitality": .bool(false), "created_at": c.v("created_at"),
                "retired_on": .string(day.iso), "season_key": .string(rKey),
                "end_date": pyStr(c.v("end_date")).isEmpty ? .null : c.v("end_date"),
                "horizon": horizonInfo(c.v("created_at"), c.v("end_date"), today: day),
                "rank_preset": c.v("rank_preset"), "final_lp": .int(lp),
                "rank": try seasonRank(cid, lp, streak.current, rKey, day),
                "best_rank": try bestRankEver(cid, lp, streak.current, rKey, day),
                "weekly_streak": ["current": .int(streak.current), "best": .int(streak.best)],
                "total_hours": .double(pyRound(Double(minutes) / 60.0, 1)), "mastery_level": .int(calculateMastery(minutes)),
                "nodes_total": .int(nodes.count), "nodes_done": .int(nodes.filter { $0["state"] == "done" }.count),
                "branches": .object(branches), "tree_nodes": .array(nodes),
            ]))
        }
        retired.sort { $0.key > $1.key }

        // quests
        let main = openTasks.first { $0["is_main_quest"].truthy }
        let others = openTasks.filter { !$0["is_main_quest"].truthy }
        let lowDecision = boolSetting(settings["low_decision_mode"] ?? "false")
        let visible: [JSON], othersVisible: [JSON]
        if lowDecision {
            visible = main.map { [$0] } ?? Array(others.prefix(1))
            othersVisible = main != nil ? [] : Array(others.prefix(1))
        } else {
            visible = (main.map { [$0] } ?? []) + Array(others.prefix(3))
            othersVisible = Array(others.prefix(3))
        }

        // active match
        var active: JSON = .null
        if let row = try db.row("""
            SELECT a.*, c.name AS champion_name, c.color AS champion_color, c.icon AS champion_icon,
                   t.title AS task_title, t.physical_action AS task_action, d.title AS deadline_title,
                   d.next_action AS deadline_action,
                   p.paused_at AS paused_at, p.paused_seconds AS pause_done_seconds, p.pauses AS pauses
            FROM active_matches a
            JOIN champions c ON c.id = a.champion_id
            LEFT JOIN tasks t ON t.id = a.task_id
            LEFT JOIN deadlines d ON d.id = a.deadline_id
            LEFT JOIN match_pauses p ON p.match_id = a.id
            ORDER BY a.start_time DESC LIMIT 1
            """) {
            let st = parseLocal(row.v("start_time"))
            // Paused time is not match time: finished pauses, plus the one still open.
            let pauseNow = parseLocal(row.v("paused_at")).map { max(0, Int(localNow - $0)) }
            let pausedTotal = (row.v("pause_done_seconds").int ?? 0) + (pauseNow ?? 0)
            let elapsed = (st.map { Int(localNow - $0) } ?? 0) - pausedTotal
            active = [
                "id": row.v("id"), "champion_id": row.v("champion_id"), "champion_name": row.v("champion_name"),
                "champion_color": row.v("champion_color"), "champion_icon": row.v("champion_icon"),
                "task_id": row.v("task_id"), "task_title": row.v("task_title"), "deadline_id": row.v("deadline_id"),
                "deadline_title": row.v("deadline_title"),
                "next_action": row.v("task_action").or(row.v("deadline_action").or(settings["last_shutdown_note"] ?? "")),
                "start_time": row.v("start_time"), "planned_minutes": row.v("planned_minutes"),
                "elapsed_seconds": .int(max(0, elapsed)), "is_warmup": .bool(row.v("is_warmup").truthy), "device": row.v("device"),
                "stretch": .bool(row.v("stretch").truthy), "stretch_goal": row.v("stretch_goal"),
                "paused": .bool(pauseNow != nil), "paused_at": row.v("paused_at"), "pause_seconds": .int(pauseNow ?? 0),
                "paused_seconds": .int(pausedTotal), "pauses": .int(row.v("pauses").int ?? 0),
            ]
        }

        let checkup = try checkupStatus(t, week)
        var recent: [JSON] = []
        let names = Dictionary(champions.map { (pyStr($0["id"]), $0) }, uniquingKeysWith: { a, _ in a })
        for m in matches.prefix(20) {
            let ch = names[pyStr(m.v("champion_id"))]
            recent.append([
                "id": m.v("id"), "champion_id": m.v("champion_id"), "champion_name": ch?["name"] ?? "Champion",
                "champion_color": ch?["color"] ?? "#C8AA6E", "start_time": m.v("start_time"), "end_time": m.v("end_time"),
                "duration_minutes": m.v("duration_minutes"), "outcome": m.v("outcome"), "lp_earned": m.v("lp_earned"),
                "is_win": .bool(m.v("is_win").truthy), "guard": m.v("guard"), "note": m.v("note").or(""),
                "blocker_note": m.v("blocker_note").or(""),
            ])
        }
        let lastNoteAt = (settings["last_shutdown_at"]?.truthy ?? false) ? parseLocal(settings["last_shutdown_at"] ?? .null) : nil
        let shutdownToday = lastNoteAt.map { logicalDayOf($0) == t } ?? false
        let deadlines = try deadlinesSummary()
        let seasonWeek = seasonWeekNumber(t)
        let totalWeeks = floorDiv(sEnd - sStart, 7) + 1
        let sNum = seasonNumber(t)
        let sCfg = rules.seasons.first { $0["season"].int == sNum }
        let limitMinutes = Int((limitH.double ?? 4) * 60)
        var stateSettings = JSONObject([
            // int(...) like Python. Python crashes on a capacity that is not a whole number
            // (a known Python bug, apple/STATUS.md); Swift shows the default instead.
            ("capacity", .int((try? pyInt(settings["capacity"] ?? rules.get("capacity", [:]).get("default_weekly_matches", 10))) ?? 10)),
            ("obsidian_vault", settings["obsidian_vault"] ?? ""), ("icloud_folder", settings["icloud_folder"] ?? ""),
            ("trello_configured", .bool((settings["trello_list_id"] ?? .null).truthy)),
            ("focus_mode", .bool(boolSetting(settings["focus_mode"] ?? "false"))), ("sound", .bool(boolSetting(settings["sound"] ?? "false"))),
        ])
        for (k, v) in scheduleSettings(prefs) { stateSettings[k] = v }
        stateSettings["year_goal"] = settings["year_goal"] ?? ""
        // The evening mood check (Wellbeing.swift): today's face, or null. Swift only.
        let moodToday = try db.row("SELECT value FROM moods WHERE date = ?", [.string(t.iso)])?.v("value") ?? .null

        return [
            "now": ["local": .string(localNow.isoSeconds), "logical_day": .string(t.iso), "week_start": .string(week.iso),
                    "weekday": .string(t.weekdayName)],
            "account_level": .int(floorDiv(lifetime, 100) + 1), "account_points": .int(lifetime),
            "account_level_progress": .double(Double(floorMod(lifetime, 100)) / 100.0),
            "is_prime_hours": .bool(prime.truthy && isInPrimeHours(localNow, (prime["start"].stringValue, prime["end"].stringValue))),
            "prime": prime, "shift": todayPlan["type"], "bedtime": .string(bedtime),
            "in_sleep_window": .bool(isInSleepWindow(localNow, bedtime: bedtime)), "schedule": schedule,
            "low_decision_mode": .bool(lowDecision), "settings": .object(stateSettings),
            "last_shutdown_note": settings["last_shutdown_note"] ?? "", "last_shutdown_at": settings["last_shutdown_at"] ?? .null,
            "pending_recap": (settings["pending_recap"]?.truthy ?? false) ? (settings["pending_recap"] ?? .null) : .null,
            "reduce_motion": .bool(boolSetting(settings["reduce_motion"] ?? "false")), "shutdown_done_today": .bool(shutdownToday),
            "mood_today": moodToday,
            "pinned_checkup": checkup.get("pinned") ?? .null,
            "rank_recalibration": try rankRecalibration(),
            "is_checkup_ready": .bool(checkup["is_open"].truthy && !checkup["done"].truthy), "checkup": checkup,
            "clash": clash ?? .null, "is_recovery_week": recovery["active"], "recovery": recovery,
            "deadlines": .array(deadlines), "busy_days": .array(busyRows.map { $0.v("date") }),
            "busy_days_detail": .array(busyRows.map { ["date": $0.v("date"), "reason": $0.v("reason").or("")] }),
            "today_is_busy": .bool(busy.contains(t)), "campaign": campaignBrief(),
            "embers": try embersBrief(), "backup_reminder": try backupReminder(settings, today: t, detected: detectedBackup),
            "season": [
                "key": .string(skey), "number": .int(sNum), "year": .int(t.year), "theme": sCfg?["theme"] ?? "",
                "accent": sCfg?["accent"] ?? "", "start_date": .string(sStart.iso), "end_date": .string(sEnd.iso),
                "week_number": .int(seasonWeek), "total_weeks": .int(totalWeeks), "days_left": .int(sEnd - t),
                "is_finals": .bool(seasonWeek >= 15),
            ],
            "daily_streak": ["current": .int(daily.current), "best": .int(daily.best), "total_wins": .int(daily.totalWins),
                             "shields_available": .int(daily.shieldsAvailable), "shields_used": .int(daily.shieldsUsed),
                             "is_active_today": .bool(daily.activeToday), "status_message": .string(daily.status)],
            "weekly_streak": ["current": .int(accStreak.current), "best": .int(accStreak.best), "status_message": .string(accStreak.status)],
            "weekly_history": .array(accWeeks.suffix(8).map { ["week_start": .string($0.weekStart.iso), "met": .bool($0.goalMet),
                                                                "frozen": .bool($0.frozen), "open": .bool($0.weekStart == week)] }),
            "balance": ["weekly_lp": .int(lpWeek), "weekly_cp": .int(cpWeek), "cp_percent": .double(pyRound(cpPercent, 1)),
                        "target_cp_percent": rules["balance"]["target_cp_percent"], "balanced_min_percent": rules["balance"]["balanced_week_min_cp_percent"],
                        "is_balanced_week": .bool(isBalanced), "today_cp": .int(cpToday), "daily_cp_cap": rules.limits["max_daily_cp"],
                        "overload_warning": .bool(overload)],
            "focus": ["today_minutes": .int(focusToday), "daily_limit_hours": limitH, "daily_limit_minutes": .int(limitMinutes),
                      "limit_reached": .bool(focusToday >= limitMinutes)],
            "matches_in_row": .int(inRow), "active_match": active, "active_champions_count": .int(activeCount),
            "max_active_champions": rules.limits["max_active_champions"], "champions": .array(champions),
            "retired_champions": .array(retired.map(\.value)),
            "main_quest": main ?? .null, "today_quests": .array(visible), "other_quests": .array(othersVisible),
            "open_tasks": .array(openTasks), "recent_matches": .array(recent), "today_actions": .array(try todayActions(t.iso)),
        ]
    }

    func embersBrief() throws -> JSON {
        let w = try wishlist()
        return ["balance": w["embers"]["balance"], "claimable": .int(w["wishes"].arrayValue.filter { $0["can_claim"].truthy }.count)]
    }

    /// generate_summary_json(): the read-only summary for the iPhone and widgets.
    public func summaryJSON(state stateIn: JSON? = nil) throws -> JSON {
        let state = try stateIn ?? currentAppState()
        func quest(_ q: JSON) -> JSON {
            ["id": q["id"], "champion_id": q["champion_id"], "champion_name": q.get("champion_name", ""),
             "champion_color": q.get("champion_color", "#C8AA6E"), "title": q["title"], "physical_action": q.get("physical_action", ""),
             "due_date": q.get("due_date") ?? .null, "size": q.get("size", 1)]
        }
        let tq = state.get("today_quests", []).arrayValue
        let main: JSON = tq.first { $0["is_main_quest"].truthy }.map(quest) ?? tq.first.map(quest) ?? .null
        let champs: [JSON] = state.get("champions", []).arrayValue.map { c in
            ["id": c["id"], "name": c["name"], "role": c["role"], "mode": c["mode"], "color": c["color"], "icon": c["icon"],
             "is_benched": c["is_benched"], "is_vitality": c["is_vitality"], "season_lp": c["season_lp"], "total_hours": c["total_hours"],
             "mastery_level": c["mastery_level"], "weekly_goal": c["weekly_goal"], "default_duration": c.get("default_duration") ?? .null,
             "effective_weekly_goal": c.get("effective_weekly_goal", c["weekly_goal"]), "wins_this_week": c["wins_this_week"],
             "rank": .object(JSONObject(["tier", "division", "marks", "marks_total", "display_name", "sub_label", "crest_tier", "is_apex"].map { ($0, c["rank"][$0]) })),
             "weekly_streak": ["current": c["weekly_streak"]["current"], "best": c["weekly_streak"]["best"], "status_message": c["weekly_streak"]["status_message"]]]
        }
        let streak = state.get("daily_streak", [:]).get("current", 0).int ?? 0
        let flame = streak >= 28 ? "flame-blaze" : streak >= 14 ? "flame-lg" : streak >= 7 ? "flame-md" : "flame-sm"
        let active = state["active_match"]
        var daily = state.get("daily_streak", [:]).objectValue
        daily["flame_level"] = .string(flame)
        return [
            "app_version": "2.0.0", "weekly_streak": state.get("weekly_streak", [:]),
            "active_match": active.truthy ? ["champion_id": active["champion_id"], "champion_name": active["champion_name"],
                                             "start_time": active["start_time"], "planned_minutes": active["planned_minutes"],
                                             // The phone (Scriptable, phone/) finishes a match the Mac started by its id.
                                             "id": active["id"], "task_id": active.get("task_id") ?? .null, "device": active.get("device") ?? .null] : .null,
            // Today's quests for the phone to check off (Scriptable, phone/).
            "today_quests": .array(tq.prefix(12).map { q in
                ["id": q["id"], "title": q["title"], "champion_id": q["champion_id"],
                 "champion_name": q.get("champion_name", ""), "is_main_quest": .bool(q["is_main_quest"].truthy)] }),
            "app_name": "Habit Arena", "generated_at": .string(nowUTC().iso), "season": state.get("season", [:]),
            "daily_streak": .object(daily), "balance": state.get("balance", [:]), "focus": state.get("focus", [:]),
            "main_quest": main, "champions": .array(champs), "active_clash": state.get("clash") ?? .null,
            "is_recovery_week": state.get("is_recovery_week", false), "account_level": state.get("account_level", 1),
            "account_points": state.get("account_points", 0), "shift": state.get("shift", "off"),
            "bedtime": state.get("bedtime") ?? .null, "is_prime_hours": state.get("is_prime_hours", false),
        ]
    }

    /// The other read endpoints, for the parity tool (same shape as parity.py python_reads()).
    public func parityReads() throws -> JSON {
        var out = JSONObject()
        for p in ["week", "month", "season", "year", "all"] { out["stats_\(p)"] = try statsSummary(period: p) }
        out["weekly_recap"] = try weeklyRecap()
        out["wishlist"] = try wishlist()
        out["deadlines"] = .array(try deadlinesSummary())
        let state = try buildState()
        var profiles = JSONObject()
        for c in state["champions"].arrayValue {
            profiles[pyStr(c["id"])] = try championProfile(pyStr(c["id"]), state: state) ?? .null
        }
        out["profiles"] = .object(profiles)
        out["season_history"] = try seasonHistory()
        out["unlocks"] = try unlocksStatus()
        out["summary"] = try summaryJSON(state: state)
        return .object(out)
    }
}
