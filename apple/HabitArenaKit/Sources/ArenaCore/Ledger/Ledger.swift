// Ported from core/ledger.py at commit a39408a (rank revamp: commit 71d8969). The highest-risk file of the port:
// every LP and CP point is derived here from facts in the event log. One timeline in
// local wall-clock time; ties keep the same order as Python (time, then kind, then the
// order the rows were read).

import Foundation

let VITALITY_ID = "vitality"
let LEGACY_BONUS_PREFIXES = ["node_bonus_", "balanced_bonus_", "clash_bonus_"]

final class WeekRecord {
    let championID: String
    let weekStart: LocalDay
    let goal: Int
    let frozen: Bool
    var wins = 0
    var goalMet = false
    var metAt: JSON = .null
    let retiredInWeek: Bool
    init(_ cid: String, _ week: LocalDay, goal: Int, frozen: Bool, retiredInWeek: Bool = false) {
        championID = cid; weekStart = week; self.goal = goal; self.frozen = frozen; self.retiredInWeek = retiredInWeek
    }
    /// Skipped by the streak, activity and decay: a frozen week, or the week the Champion retired in
    /// when its goal was not met (November 30, 2026). A goal met before retiring keeps its bonus.
    var sitsOut: Bool { frozen || (retiredInWeek && !goalMet) }
}

/// Values of a key over time, for example a Champion's weekly goal.
final class ValueHistory {
    private(set) var items: [String: [(WallTime, Int, JSON)]] = [:]
    private var n = 0

    func add(_ key: String, _ at: WallTime, _ value: JSON) {
        n += 1
        items[key, default: []].append((at, n, value))
    }
    func has(_ key: String) -> Bool { items[key] != nil }
    func finish() {
        for k in items.keys { items[k]?.sort { ($0.0, $0.1) < ($1.0, $1.1) } }
    }
    func valueAt(_ key: String, _ at: WallTime, _ fallback: JSON = .null, beforeFirst: String = "first") -> JSON {
        guard let entries = items[key], let first = entries.first else { return fallback }
        if at < first.0 && beforeFirst == "default" { return fallback }
        var value = first.2
        for (when, _, v) in entries {
            if when <= at { value = v } else { break }
        }
        return value
    }
    func anyBetween(_ key: String, _ start: WallTime, _ end: WallTime, _ pred: (JSON) -> Bool) -> Bool {
        if pred(valueAt(key, start)) { return true }
        for (when, _, v) in items[key] ?? [] where start <= when && when < end && pred(v) { return true }
        return false
    }
}

struct LedgerResult {
    var rows: [[JSON]] = []
    var matchUpdates: [[JSON]] = []
    var careUpdates: [[JSON]] = []
    var weekOrder: [String] = []
    var weeks: [String: WeekRecord] = [:]
    var seasonResults: [(String, String, JSON)] = []
    var createdWeeks: [String: LocalDay] = [:]
}

private enum TimelineItem {
    case match(Row), care(Row), node(Row), clash(Row), weekClose(LocalDay), seasonStart(LocalDay)
}

extension Arena {
    func computeLedger(today todayIn: LocalDay? = nil, now nowIn: WallTime? = nil) throws -> LedgerResult {
        let now = nowIn ?? nowLocal()
        let today = todayIn ?? logicalDayOf(now)
        let currentWeek = today.weekStart

        let scoring = rules.scoring, limits = rules.limits
        let rk = rules["rank"]
        let decayCfg = rk["decay"]
        let careCfg = rules["care_points"]
        let careAlias = rules.get("care_aliases", [:])
        let capExempt = Set(rules.get("care_cap_exempt", ["weekly_checkup"]).arrayValue.map { pyStr($0) })
        let minWin = rules.match["min_win_minutes"].int ?? 10
        let balancedMin = rules["balance"]["balanced_week_min_cp_percent"].double ?? 25
        let dlCfg = rules.get("deadlines", [:])

        var res = LedgerResult()

        // ------------------------------------------------------------ facts
        let champRows = try db.rows("SELECT * FROM champions")
        if champRows.isEmpty { return res }
        var champOrder: [String] = []
        var champs: [String: Row] = [:]
        var created: [String: WallTime] = [:]
        for r in champRows {
            let id = pyStr(r.v("id"))
            if champs[id] == nil { champOrder.append(id) }
            champs[id] = r
        }
        var hist: [String: ValueHistory] = [:]
        func h(_ cid: String) -> ValueHistory {
            if let x = hist[cid] { return x }
            let x = ValueHistory(); hist[cid] = x; return x
        }
        for r in try db.rows("SELECT champion_id, key, value, effective_at FROM champion_history ORDER BY id") {
            if let at = parseLocal(r.v("effective_at")) { h(pyStr(r.v("champion_id"))).add(pyStr(r.v("key")), at, r.v("value")) }
        }
        for cid in champOrder {
            guard let c = champs[cid] else { continue }
            let hh = h(cid)
            let cr = parseLocal(c.v("created_at")) ?? now
            created[cid] = cr
            for key in ["weekly_goal", "mode", "is_benched", "is_retired", "rank_preset", "end_date"] where !hh.has(key) {
                hh.add(key, cr, key == "rank_preset" ? c.v(key).or("standard") : c.v(key))
            }
            hh.finish()
        }

        let settingsHist = ValueHistory()
        for r in try db.rows("SELECT key, value, effective_at FROM settings_history ORDER BY id") {
            if let at = parseLocal(r.v("effective_at")) { settingsHist.add(pyStr(r.v("key")), at, r.v("value")) }
        }
        settingsHist.finish()

        var busy = Set<LocalDay>()
        for r in try db.rows("SELECT date FROM busy_days") {
            if let d = LocalDay(iso: r.v("date").stringValue) { busy.insert(d) }
        }

        var clashPeriods: [(String, LocalDay, LocalDay)] = []
        var recoveryDays = Set<LocalDay>()
        var clashFinishes: [(WallTime, Row)] = []
        for r in try db.rows("SELECT * FROM clashes") {
            guard let start = LocalDay(iso: String(r.v("start_date").stringValue.prefix(10))) else { continue }
            let fin = r.v("finished_at").truthy ? parseLocal(r.v("finished_at")) : nil
            let end: LocalDay
            if let fin { end = logicalDayOf(fin) }
            else if let e = LocalDay(iso: String(r.v("end_date").stringValue.prefix(10))) { end = min(e, today) }
            else { end = today }
            clashPeriods.append((pyStr(r.v("champion_id")), start, end))
            if let fin {
                let finDay = logicalDayOf(fin)
                for i in 0..<7 { recoveryDays.insert(finDay + i) }
                if r.v("is_victorious").truthy { clashFinishes.append((fin, r)) }
            }
        }
        func clashOn(_ d: LocalDay) -> Bool { clashPeriods.contains { $0.1 <= d && d <= $0.2 } }
        func frozenByClash(_ cid: String, _ week: LocalDay) -> Bool {
            let wkEnd = week + 6
            return clashPeriods.contains { $0.0 != cid && $0.1 <= wkEnd && $0.2 >= week }
        }
        func isRecoveryWeek(_ week: LocalDay) -> Bool { (0..<7).contains { recoveryDays.contains(week + $0) } }

        // ------------------------------------------------------- week goals
        func weekRecord(_ cid: String, _ week: LocalDay) -> WeekRecord {
            let key = cid + "|" + week.iso
            if let r = res.weeks[key] { return r }
            let c = champs[cid] ?? Row()
            let hh = h(cid)
            let ws = dayStart(week), we = ws.adding(days: 7)
            let cr = created[cid] ?? now
            let createdDay = logicalDayOf(cr)
            let rec: WeekRecord
            if week + 6 < createdDay {
                rec = WeekRecord(cid, week, goal: 0, frozen: true)
            } else if cid == VITALITY_ID || c.v("is_vitality").truthy {
                rec = WeekRecord(cid, week, goal: 1, frozen: false)
            } else {
                // Retired at the week's start: frozen. Retired during the week: the week keeps its goal,
                // so retiring never takes back a bonus it earned (WeekRecord.sitsOut).
                let retiredAtStart = truthyValue(hh.valueAt("is_retired", ws, .int(0)))
                let retiredInWeek = !retiredAtStart && hh.anyBetween("is_retired", ws, we, { truthyValue($0) })
                let frozen = hh.anyBetween("mode", ws, we, { pyStr($0).lowercased() == "normal" })
                    || hh.anyBetween("is_benched", ws, we, { truthyValue($0) })
                    || retiredAtStart
                    || frozenByClash(cid, week)
                let goalRaw = hh.valueAt("weekly_goal", max(ws, cr), c.v("weekly_goal"))
                let baseGoal = (try? pyInt(goalRaw.or(.int(0)))) ?? 0
                let free = (0..<7).filter { !busy.contains(week + $0) }.count
                let goal = frozen ? 0 : calculateEffectiveWeeklyGoal(baseGoal, freeDays: free, recovery: isRecoveryWeek(week))
                rec = WeekRecord(cid, week, goal: goal, frozen: frozen || goal <= 0, retiredInWeek: retiredInWeek)
            }
            res.weeks[key] = rec
            res.weekOrder.append(key)
            return rec
        }

        // --------------------------------------------------------- timeline
        var timeline: [(WallTime, Int, Int, TimelineItem)] = []
        var seq = 0
        func push(_ at: WallTime, _ order: Int, _ item: TimelineItem) { seq += 1; timeline.append((at, order, seq, item)) }

        for m in try db.rows("SELECT * FROM matches") {
            if let st = parseLocal(m.v("start_time")) { push(st, 2, .match(m)) }
        }
        for c in try db.rows("SELECT * FROM care_actions") {
            if let at = parseLocal(c.v("created_at")) { push(at, 2, .care(c)) }
        }
        for n in try db.rows("SELECT * FROM tree_nodes WHERE state = 'done' AND done_at IS NOT NULL") {
            if let at = parseLocal(n.v("done_at")) { push(at, 2, .node(n)) }
        }
        for (fin, clash) in clashFinishes { push(fin, 2, .clash(clash)) }

        let starts = champOrder.compactMap { created[$0] } + timeline.map { $0.0 }
        let firstMoment = starts.min() ?? now
        let firstDay = logicalDayOf(firstMoment)
        let firstWeek = firstDay.weekStart

        var wk = firstWeek
        while wk < currentWeek {
            push(dayStart(wk + 7), 0, .weekClose(wk))
            wk = wk + 7
        }
        let (sStart, _) = seasonBounds(firstDay)
        var (_, sEnd) = seasonBounds(sStart)
        var nxt = sEnd + 1
        while nxt <= today {
            push(dayStart(nxt), 1, .seasonStart(nxt))
            (_, sEnd) = seasonBounds(nxt)
            nxt = sEnd + 1
        }
        timeline.sort { ($0.0, $0.1, $0.2) < ($1.0, $1.1, $1.2) }

        // ------------------------------------------------------------ state
        var earned: [String: Int] = [:]
        var earnedOrder: [String] = []
        var carry: [String: Int] = [:]
        var carryOrder: [String] = []
        var activity: [String: String] = [:]
        var placementsLeft: [String: Int] = [:]
        var placementsLeftReward: [String: Int] = [:]
        var rested: [String: Int] = [:]
        var idleCount: [String: Int] = [:]
        var decayChecked: [String: LocalDay] = [:]
        var benchedAtChange: [String: Bool] = [:]
        var winsDay: [String: Int] = [:]
        var focusDay: [LocalDay: Int] = [:]
        var cpDay: [LocalDay: Int] = [:]
        var lpWeek: [LocalDay: Int] = [:]
        var cpWeek: [LocalDay: Int] = [:]
        var endStreak: [String: Int] = [:]
        var rowN = 0

        func ck(_ cid: String, _ skey: String) -> String { cid + "|" + skey }

        func addRow(_ cid: String, _ source: String, _ points: Int, _ day: LocalDay, _ ref: JSON, _ note: String = "",
                    countsAsEarned: Bool = true, reward: Int = 0) {
            rowN += 1
            let skey = seasonKey(day)
            if countsAsEarned {
                let k = ck(cid, skey)
                if earned[k] == nil { earnedOrder.append(k) }
                earned[k, default: 0] += points
            }
            res.rows.append([.string(String(format: "L%07d", rowN)), .string(cid), .string(source), .int(points),
                             .string(day.iso), .string(skey), ref, .string(note), .int(reward)])
        }

        func presetAt(_ cid: String, _ at: WallTime) -> String {
            let c = champs[cid] ?? Row()
            if cid == VITALITY_ID || c.v("is_vitality").truthy { return Arena.vitalityPreset }
            let base = presetName(pyStr(h(cid).valueAt("rank_preset", at, c.v("rank_preset").or("standard"))))
            // A horizon (Horizon.swift): the preset's ladder scaled to the days from start to end.
            guard let end = parseEndDate(h(cid).valueAt("end_date", at, c.v("end_date").or(""))),
                  let cr = created[cid] else { return base }
            return presetName("\(base)@\(horizonDays(logicalDayOf(cr), end))")
        }
        func line(_ preset: String, _ tier: String) -> Int {
            tierTable(preset).first { $0["name"].string == tier }?["start_lp"].int ?? 0
        }
        /// Not an idle day for decay: a busy day, or a frozen week (Normal, Bench, retired, Clash).
        func pausedDay(_ cid: String, _ d: LocalDay) -> Bool {
            if busy.contains(d) { return true }
            let rec = weekRecord(cid, d.weekStart)
            return rec.frozen || rec.retiredInWeek
        }
        /// Idle days after the grace remove LP at Diamond and up, into the rested pool.
        func applyDecay(_ cid: String, _ through: LocalDay) {
            guard let last = decayChecked[cid], through > last else { return }
            var d = last + 1
            while d <= through {
                if !pausedDay(cid, d) {
                    idleCount[cid, default: 0] += 1
                    if (idleCount[cid] ?? 0) > (decayCfg["grace_days"].int ?? 14) {
                        let k = ck(cid, seasonKey(d))
                        let lpNow = (carry[k] ?? 0) + (earned[k] ?? 0)
                        let floor = line(presetAt(cid, dayStart(d)), decayCfg["from_tier"].stringValue)
                        if lpNow > floor {
                            let amount = min(decayCfg["lp_per_day"].int ?? 0, lpNow - floor)
                            addRow(cid, "decay", -amount, d, .null, "Decay")
                            rested[cid, default: 0] += amount
                        }
                    }
                }
                d = d + 1
            }
            decayChecked[cid] = through
        }

        func settingAt(_ key: String, _ at: WallTime) -> JSON? {
            let v = settingsHist.valueAt(key, at, .null, beforeFirst: "default")
            return (v.isNull || v == "") ? nil : v
        }
        let schedHist = try ScheduleHistory(self)
        func bedtimeOn(_ day: LocalDay, _ at: WallTime) -> String {
            let prefs = prefsFrom { settingAt($0, at) }
            return planDay(day, schedHist.entriesAround(day, at), prefs)["bedtime"].stringValue
        }

        func streakBefore(_ cid: String, _ beforeWeek: LocalDay) -> Int {
            var n = 0
            var w = beforeWeek - 7
            var guardN = 0
            while guardN < 400 {
                guardN += 1
                let rec: WeekRecord
                if let r = res.weeks[cid + "|" + w.iso] { rec = r }
                else {
                    if w < firstWeek { break }
                    rec = weekRecord(cid, w)
                }
                if rec.sitsOut { w = w - 7; continue }
                if rec.goalMet { n += 1; w = w - 7 } else { break }
            }
            return n
        }

        func balanced(_ week: LocalDay) -> Bool {
            let tot = (lpWeek[week] ?? 0) + (cpWeek[week] ?? 0)
            return tot > 0 && Double(cpWeek[week] ?? 0) * 100.0 / Double(tot) >= balancedMin
        }

        for (at, _, _, item) in timeline {
            switch item {
            case let .weekClose(week):
                let isBal = balanced(week)
                if champs[VITALITY_ID] != nil { weekRecord(VITALITY_ID, week).goalMet = isBal }
                if isBal {
                    let bonus = rk["balanced_week_bonus_lp"].int ?? 0
                    let rewardBonus = scoring["balanced_week_bonus_lp"].int ?? 0
                    for cid in champOrder where cid != VITALITY_ID {
                        if let rec = res.weeks[cid + "|" + week.iso], rec.goalMet {
                            addRow(cid, "balanced_week", bonus, week + 6, .null, "Balanced Week", reward: rewardBonus)
                        }
                    }
                }

            case let .seasonStart(newDay):
                let newKey = seasonKey(newDay)
                let prevKey = seasonKey(newDay - 1)
                let isYearly = newDay.month == 1 && newDay.day == 1
                for cid in champOrder {
                    guard let cr = created[cid], !(cr >= at) else { continue }
                    let hh = h(cid)
                    if truthyValue(hh.valueAt("is_retired", at, .int(0))) { continue }
                    applyDecay(cid, newDay - 1)
                    rested[cid] = 0
                    let finalPrev = (carry[ck(cid, prevKey)] ?? 0) + (earned[ck(cid, prevKey)] ?? 0)
                    let lastWeek = (newDay - 1).weekStart
                    var met = 0, counted = 0, guardN = 0
                    var w = lastWeek
                    while counted < 8 && w >= firstWeek && guardN < 60 {
                        guardN += 1
                        let rec = weekRecord(cid, w)
                        if !rec.sitsOut {
                            counted += 1
                            if rec.goalMet { met += 1 }
                        }
                        w = w - 7
                    }
                    var hadWin = false
                    for i in 0..<8 where lastWeek - 7 * i >= firstWeek {
                        if weekRecord(cid, lastWeek - 7 * i).wins > 0 { hadWin = true; break }
                    }
                    endStreak[ck(cid, prevKey)] = streakBefore(cid, newDay.weekStart + 7)
                    let benchedNow = truthyValue(hh.valueAt("is_benched", at, .int(0)))
                    let isNormal = pyStr(hh.valueAt("mode", at, "ranked")).lowercased() == "normal"
                    let newLP: Int, act: String, placements: Int
                    if presetAt(cid, at).contains("@") {
                        // A horizon has no season reset: its rank runs to its end date.
                        newLP = finalPrev; act = "horizon"; placements = 0
                    } else if benchedNow && !(benchedAtChange[cid] ?? false) {
                        newLP = finalPrev; act = "bench_freeze"; placements = 0
                    } else {
                        let r = calculateSeasonReset(finalPrev, weeksMet: met, isNormal: isNormal, hadWin: hadWin, yearly: isYearly,
                                                     preset: presetAt(cid, at))
                        newLP = r.newLP; act = r.activity; placements = cid != VITALITY_ID ? r.placements : 0
                    }
                    benchedAtChange[cid] = benchedNow
                    let k = ck(cid, newKey)
                    if carry[k] == nil { carryOrder.append(k) }
                    carry[k] = newLP
                    activity[k] = act
                    placementsLeft[cid] = placements
                    placementsLeftReward[cid] = placements
                    if newLP != 0 {
                        addRow(cid, "season_carry", newLP, newDay, .null, "Carry-over from \(prevKey)", countsAsEarned: false)
                    }
                }

            case let .match(m):
                let day = logicalDayOf(at), week = day.weekStart
                let cid = pyStr(m.v("champion_id"))
                let mid = pyStr(m.v("id"))
                if champs[cid] == nil || (champs[cid]?.v("is_vitality").truthy ?? false) || LEGACY_BONUS_PREFIXES.contains(where: { mid.hasPrefix($0) }) {
                    res.matchUpdates.append([0, 0, .string((["skipped": true] as JSON).dumps()), "not_counted", m.v("id")])
                    continue
                }
                let duration = (try? pyInt(m.v("duration_minutes").or(.int(0)))) ?? 0
                let outcome = m.v("outcome").truthy ? pyStr(m.v("outcome")).lowercased() : "progress"
                let isWin = duration >= minWin && outcome != "abandoned"
                if !isWin {
                    res.matchUpdates.append([0, 0, .string((["abandoned": true] as JSON).dumps()), "abandoned", m.v("id")])
                    continue
                }
                applyDecay(cid, day - 1)

                let nBefore = winsDay[cid + "|" + day.iso] ?? 0
                let limitH = (clashOn(day) ? limits["daily_focus_hours_limit_clash"] : limits["daily_focus_hours_limit"]).double ?? 4
                let limitMin = Int(limitH * 60)
                let bedtime = bedtimeOn(day, at)
                let asleep = isInSleepWindow(at, bedtime: bedtime)

                // Reward points: today's rules, unchanged (Embers, account level, Balance meter).
                var rewardGuard: String?
                var reward = 0
                if nBefore >= (limits["max_daily_lp_wins_per_champion"].int ?? 3) { rewardGuard = "daily_cap" }
                else if (focusDay[day] ?? 0) >= limitMin { rewardGuard = "focus_limit" }
                else if asleep { rewardGuard = "sleep_window" }
                if rewardGuard == nil {
                    let outcomeLP = scoring["outcome_lp"]
                    reward = (outcomeLP.get(outcome) ?? outcomeLP["progress"]).int ?? 0
                    reward += nBefore == 0 ? (scoring["first_win_of_day_bonus_lp"].int ?? 0) : 0
                    if (placementsLeftReward[cid] ?? 0) > 0 {
                        reward = Int(Double(reward) * (scoring["placements_multiplier"].double ?? 1))
                        placementsLeftReward[cid, default: 0] -= 1
                    }
                }

                // Rank LP: focused minutes up to the daily limit, the knee, result and stretch. A
                // horizon counts up to its preset's Challenger hours a day (Embers keep the limit above).
                var rankLimit = limitMin
                if let hz = horizonFocusLimitMinutes(presetAt(cid, at)) { rankLimit = max(limitMin, hz) }
                let left = rankLimit - (focusDay[day] ?? 0)
                var guardName: String?
                if left <= 0 { guardName = "focus_limit" }
                else if asleep { guardName = "sleep_window" }
                let stretch = m.v("stretch").truthy
                var lp = 0
                var breakdown = JSONObject()
                if guardName == nil {
                    let counted = min(duration, left)
                    let base = sessionLP(counted, outcome, stretch)
                    let firstBonus = nBefore == 0 ? (rk["first_win_of_day_bonus_lp"].int ?? 0) : 0
                    lp = base + firstBonus
                    breakdown["base"] = .int(base)
                    breakdown["first_win"] = .int(firstBonus)
                    breakdown["minutes"] = .int(counted)
                    if counted < duration { breakdown["over_limit_minutes"] = .int(duration - counted) }
                    if stretch { breakdown["stretch"] = m.v("stretch_result").truthy ? m.v("stretch_result") : "set" }
                    if (placementsLeft[cid] ?? 0) > 0 {
                        let mult = scoring["placements_multiplier"].double ?? 1
                        let extra = Int(Double(lp) * mult) - lp
                        lp += extra
                        placementsLeft[cid, default: 0] -= 1
                        breakdown["placement"] = .int(extra)
                    }
                } else {
                    breakdown["guard"] = .string(guardName ?? "")
                }
                if let rg = rewardGuard { breakdown["reward_guard"] = .string(rg) }
                winsDay[cid + "|" + day.iso, default: 0] += 1
                focusDay[day, default: 0] += duration
                addRow(cid, "match", lp, day, m.v("id"), outcome, reward: reward)
                lpWeek[week, default: 0] += reward
                if lp > 0 && (rested[cid] ?? 0) > 0 {
                    let back = min(lp, rested[cid] ?? 0)
                    rested[cid, default: 0] -= back
                    addRow(cid, "rested", back, day, m.v("id"), "Rested")
                    breakdown["rested"] = .int(back)
                }
                if cid != VITALITY_ID {
                    idleCount[cid] = 0
                    decayChecked[cid] = max(day, decayChecked[cid] ?? day)
                }

                let rec = weekRecord(cid, week)
                rec.wins += 1
                if !rec.frozen && !rec.goalMet && rec.goal > 0 && rec.wins >= rec.goal {
                    rec.goalMet = true
                    rec.metAt = m.v("id")
                    let bonus = rk["weekly_goal_met_bonus_lp"].int ?? 0
                    let rewardBonus = scoring["weekly_goal_met_bonus_lp"].int ?? 0
                    addRow(cid, "weekly_goal", bonus, day, m.v("id"), "Weekly goal met", reward: rewardBonus)
                    lpWeek[week, default: 0] += rewardBonus
                    breakdown["weekly_goal"] = .int(bonus)
                }
                res.matchUpdates.append([.int(lp), 1, .string(JSON.object(breakdown).dumps()), JSON(guardName), m.v("id")])

            case let .care(c):
                let day = logicalDayOf(at), week = day.weekStart
                let action = pyStr(c.v("action_type"))
                let key = careAlias.get(action).map { pyStr($0) } ?? action
                var baseCP: Int
                if let v = careCfg.get(key) { baseCP = (try? pyInt(v)) ?? 0 }
                else { baseCP = (try? pyInt(c.v("base_cp").or(.int(0)))) ?? 0 }
                if key == "shutdown_note" {
                    let (bh, bm) = Arena.parseHHMMGuard(.string(bedtimeOn(day, at)), (23, 0))
                    let t = floorMod(at.hour * 60 + at.minute - dsh * 60, 1440)
                    let b = floorMod(bh * 60 + bm - dsh * 60, 1440)
                    if t > b { baseCP = 0 }
                }
                let mult = recoveryDays.contains(day) ? (dlCfg.get("recovery_cp_multiplier", 2.0).double ?? 2.0) : 1.0
                let pts = pyRound(Double(baseCP) * mult)
                let award: Int
                if capExempt.contains(key) { award = pts }
                else {
                    award = max(0, min(pts, (limits["max_daily_cp"].int ?? 0) - (cpDay[day] ?? 0)))
                    cpDay[day, default: 0] += award
                }
                cpWeek[week, default: 0] += award
                if champs[VITALITY_ID] != nil {
                    addRow(VITALITY_ID, "care", award, day, c.v("id"), key, reward: award)
                    weekRecord(VITALITY_ID, week).wins += 1
                }
                res.careUpdates.append([.int(award), c.v("id")])

            case let .node(n):
                let day = logicalDayOf(at), week = day.weekStart
                let cid = pyStr(n.v("champion_id"))
                if champs[cid] != nil {
                    let b = scoring["node_completed_bonus_lp"].int ?? 0
                    addRow(cid, "node", nodeBonus(n.v("size").string), day, n.v("id"), pyStr(n.v("title")), reward: b)
                    lpWeek[week, default: 0] += b
                }

            case let .clash(clash):
                let day = logicalDayOf(at), week = day.weekStart
                let cid = pyStr(clash.v("champion_id"))
                if champs[cid] != nil {
                    let b = scoring["clash_victory_bonus_lp"].int ?? 0
                    addRow(cid, "clash_victory", rk["clash_victory_bonus_lp"].int ?? 0, day, clash.v("id"), "Clash Victory",
                           reward: b)
                    lpWeek[week, default: 0] += b
                }
            }
        }

        // Decay up to yesterday: the day that is still running never decays.
        for cid in champOrder where cid != VITALITY_ID && !(champs[cid]?.v("is_vitality").truthy ?? false) {
            applyDecay(cid, today - 1)
        }

        // --------------------------------------------- weeks up to this week
        for cid in champOrder {
            let createdWeek = logicalDayOf(created[cid] ?? now).weekStart
            res.createdWeeks[cid] = createdWeek
            var w = max(createdWeek, firstWeek)
            while w <= currentWeek {
                let rec = weekRecord(cid, w)
                if cid == VITALITY_ID && w == currentWeek { rec.goalMet = balanced(w) }
                w = w + 7
            }
        }

        // Season results for the current season and every season with data.
        let curKey = seasonKey(today)
        var keys: [String] = []
        var seen = Set<String>()
        for k in earnedOrder + carryOrder {
            let s = String(k.split(separator: "|").last ?? "")
            if seen.insert(s).inserted { keys.append(s) }
        }
        if seen.insert(curKey).inserted { keys.append(curKey) }
        for cid in champOrder {
            for skey in keys {
                let c = carry[ck(cid, skey)] ?? 0, e = earned[ck(cid, skey)] ?? 0
                if skey != curKey && c == 0 && e == 0 { continue }
                res.seasonResults.append((cid, skey, [
                    "carry_lp": .int(c), "earned_lp": .int(e), "final_lp": .int(c + e),
                    "activity": JSON(activity[ck(cid, skey)]),
                    "placements_left": .int(skey == curKey ? (placementsLeft[cid] ?? 0) : 0),
                    "end_streak": JSON(endStreak[ck(cid, skey)]),
                ]))
            }
        }
        return res
    }

    static let autoRestPrefix = "care_rest_auto_"

    /// refresh_auto_rest_days() (core/ledger.py): a planned rest day counts by itself (rules.json
    /// care_auto, from November 25, 2026). A day marked as rest on or before the day, with no match
    /// that day, gets one planned_rest_day care action at the day's start; it replaces the button.
    /// A match that day ends the rest day and its CP. A day that already has one (the old button,
    /// the overload card) gets no second. Derived, like the ledger: never an event.
    func refreshAutoRestDays(today: LocalDay) throws {
        try db.run("DELETE FROM care_actions WHERE id LIKE ?", [.string(Self.autoRestPrefix + "%")])
        guard let firstText = rules.get("care_auto", [:])["planned_rest_day_from"].string,
              let first = LocalDay(iso: firstText) else { return }
        let alias = rules.get("care_aliases", [:])
        var played = Set<LocalDay>()
        for r in try db.rows("SELECT start_time FROM matches UNION ALL SELECT start_time FROM active_matches") {
            if let st = parseLocal(r.v("start_time")) { played.insert(logicalDayOf(st)) }
        }
        var tapped = Set<LocalDay>()
        for r in try db.rows("SELECT action_type, created_at FROM care_actions") {
            let kind = pyStr(r.v("action_type").or(""))
            if (alias[kind].string ?? kind) == "planned_rest_day", let at = parseLocal(r.v("created_at")) {
                tapped.insert(logicalDayOf(at))
            }
        }
        let base = rules["care_points"]["planned_rest_day"].int ?? 10
        for r in try db.rows("SELECT date, reason, created_at FROM busy_days ORDER BY date") {
            guard pyStr(r.v("reason").or("")).lowercased() == "rest",   // the Schedule's own test (today_rest)
                  let day = LocalDay(iso: String(pyStr(r.v("date")).prefix(10))),
                  let marked = parseLocal(r.v("created_at")) else { continue }
            if day < first || today < day || played.contains(day) || tapped.contains(day) { continue }
            if day < logicalDayOf(marked) { continue }   // marked after the day: not planned
            try db.run("INSERT OR REPLACE INTO care_actions (id, action_type, base_cp, cp_earned, device, created_at) VALUES (?, 'planned_rest_day', ?, 0, 'auto', ?)",
                       [.string(Self.autoRestPrefix + day.iso), .int(base), .string(clock.utcISO(.naive(dayStart(day))))])
        }
    }

    /// recompute_ledger(): compute, then write the derived tables.
    @discardableResult
    func recomputeLedger(today todayIn: LocalDay? = nil, now nowIn: WallTime? = nil) throws -> LedgerResult {
        let now = nowIn ?? nowLocal()
        let today = todayIn ?? logicalDayOf(now)
        try db.transaction { try refreshAutoRestDays(today: today) }
        let result = try computeLedger(today: today, now: now)
        let currentWeek = today.weekStart
        try db.transaction {
            try db.run("DELETE FROM lp_ledger")
            try db.run("DELETE FROM weeks")
            try db.run("DELETE FROM season_results")
            for r in result.rows {
                try db.run("INSERT INTO lp_ledger (id, champion_id, source, points, local_day, season_key, ref_id, note, reward_points) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", r)
            }
            for u in result.matchUpdates {
                try db.run("UPDATE matches SET lp_earned = ?, is_win = ?, lp_breakdown = ?, guard = ? WHERE id = ?", u)
            }
            for u in result.careUpdates {
                try db.run("UPDATE care_actions SET cp_earned = ? WHERE id = ?", u)
            }
            for key in result.weekOrder {
                guard let r = result.weeks[key] else { continue }
                if r.goal == 0 && r.frozen && r.wins == 0 && r.weekStart < currentWeek,
                   let cw = result.createdWeeks[r.championID], r.weekStart < cw { continue }
                try db.run("INSERT INTO weeks (champion_id, week_start, goal, wins, goal_met, frozen, in_progress) VALUES (?, ?, ?, ?, ?, ?, ?)",
                           [.string(r.championID), .string(r.weekStart.iso), .int(r.goal), .int(r.wins), .int(r.goalMet ? 1 : 0),
                            .int(r.sitsOut ? 1 : 0), .int(r.weekStart == currentWeek ? 1 : 0)])
            }
            for (cid, skey, v) in result.seasonResults {
                try db.run("INSERT INTO season_results (champion_id, season_key, carry_lp, earned_lp, final_lp, activity, placements_left, end_streak) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                           [.string(cid), .string(skey), v["carry_lp"], v["earned_lp"], v["final_lp"], v["activity"],
                            v["placements_left"], v["end_streak"]])
            }
            try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('ledger_day', ?)", [.string(today.iso)])
        }
        return result
    }
}
