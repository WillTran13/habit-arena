// Ported from core/scoring.py, core/seasons_calc.py, core/streaks.py and core/guards.py
// at commit a39408a. Every number comes from config/rules.json.

import Foundation

public struct RankInfo: Sendable, Equatable {
    public var tier: String
    public var division: String?
    public var marks: Int
    public var marksTotal: Int
    public var lpInTier: Int
    public var lpInDivision: Int
    public var lpAboveTier: Int
    public var isApex: Bool
    public var isMasterReady: Bool
    public var displayName: String
    public var subLabel: String
    public var crestTier: String
}

extension Arena {
    // MARK: scoring.py

    func calculateRank(_ seasonLP: Int, currentWeeklyStreak: Int = 6) -> RankInfo {
        let tiers = rules.tiers
        let divisions = rules["divisions"].arrayValue.map { $0.stringValue }
        let marksPerDivision = rules["marks_per_division"].int ?? 4
        let apexReq = rules["apex_weekly_streak_requirement"].int ?? 6

        var selected = tiers.first ?? [:]
        for t in tiers {
            if Double(seasonLP) >= (t["start_lp"].double ?? 0) { selected = t } else { break }
        }
        let tierName = selected["name"].stringValue
        let startLP = selected["start_lp"].int ?? 0
        let hasDivisions = selected["has_divisions"].truthy
        let lpInTier = seasonLP - startLP

        if ["Master", "Grandmaster", "Challenger"].contains(tierName) && currentWeeklyStreak < apexReq {
            let diamond = tiers.first { $0["name"] == "Diamond" } ?? [:]
            let divSize = diamond["division_size"].double ?? 0
            return RankInfo(tier: "Diamond", division: "I", marks: marksPerDivision - 1, marksTotal: marksPerDivision,
                            lpInTier: (diamond["gap"].int ?? 1) - 1, lpInDivision: Int(divSize - 1), lpAboveTier: 0,
                            isApex: false, isMasterReady: true, displayName: "Diamond I",
                            subLabel: "Master ready: keep your weekly streak", crestTier: "Diamond")
        }
        if !hasDivisions {
            return RankInfo(tier: tierName, division: nil, marks: 0, marksTotal: 0, lpInTier: lpInTier, lpInDivision: 0,
                            lpAboveTier: lpInTier, isApex: true, isMasterReady: false,
                            displayName: "\(tierName) \(lpInTier) LP", subLabel: "\(lpInTier) LP in \(tierName)",
                            crestTier: tierName)
        }
        let divisionSize = selected["division_size"].double ?? 1
        var divIndex = Int(floorDiv(Double(lpInTier), divisionSize))
        if divIndex > 3 { divIndex = 3 }
        let divisionName = divIndex >= 0 && divIndex < divisions.count ? divisions[divIndex] : (divisions.first ?? "IV")
        let lpInDivision = Int(Double(lpInTier) - Double(divIndex) * divisionSize)
        let markSize = divisionSize / Double(marksPerDivision)
        var marks = Int(floorDiv(Double(lpInDivision), markSize))
        if marks > marksPerDivision - 1 { marks = marksPerDivision - 1 }
        return RankInfo(tier: tierName, division: divisionName, marks: marks, marksTotal: marksPerDivision,
                        lpInTier: lpInTier, lpInDivision: lpInDivision, lpAboveTier: 0, isApex: false,
                        isMasterReady: false, displayName: "\(tierName) \(divisionName)",
                        subLabel: "\(marks)/\(marksPerDivision) marks", crestTier: tierName)
    }

    func calculateMastery(_ totalMinutes: Int) -> Int {
        let hours = Double(totalMinutes) / 60.0
        var level = 0
        for m in rules["mastery_levels"].arrayValue {
            if hours >= (m["hours"].double ?? 0) { level = m["level"].int ?? 0 } else { break }
        }
        return level
    }

    /// match_minutes(): how long a match runs for an energy level.
    public func matchMinutes(_ defaultMinutes: Int?, _ energy: String?) -> Int {
        let m = rules.match
        let base = (defaultMinutes ?? 0) != 0 ? (defaultMinutes ?? 0) : (m["default_duration_minutes"].int ?? 25)
        let factor = m["energy_length"].get(energy ?? "", 1)
        if factor == .int(1) { return base }
        let f = factor.double ?? 1
        let longer = pyRound(Double(base) * f / 5.0) * 5
        let cap = m["long_match_max_minutes"].int ?? longer
        return max(base, min(longer, cap))
    }

    /// rank_progress(): everything the screens need to draw a rank.
    func rankProgress(_ seasonLP: Int, _ streak: Int = 0) -> JSON {
        let tiers = rules.tiers
        let mpd = rules["marks_per_division"].int ?? 4
        let lp = max(0, seasonLP)
        let info = calculateRank(lp, currentWeeklyStreak: streak)
        let tierIndex = tiers.firstIndex { $0["name"].string == info.tier } ?? 0
        let tier = tiers.indices.contains(tierIndex) ? tiers[tierIndex] : [:]
        var out: JSON = [
            "lp": .int(lp), "tier": .string(info.tier), "tier_index": .int(tierIndex), "division": JSON(info.division),
            "marks": .int(info.marks), "marks_total": .int(info.marksTotal), "display_name": .string(info.displayName),
            "sub_label": .string(info.subLabel), "is_apex": .bool(info.isApex), "is_master_ready": .bool(info.isMasterReady),
            "lp_above_tier": .int(info.lpAboveTier), "crest_tier": .string(info.crestTier),
        ]
        func put(_ pairs: [(String, JSON)]) { for (k, v) in pairs { out[k] = v } }
        if info.isMasterReady {
            put([("mark_size", 0), ("lp_in_mark", 0), ("lp_to_next_mark", 0), ("mark_progress", 1.0),
                 ("next_name", "Master"), ("lp_to_next", 0)])
            return out
        }
        if tier["has_divisions"].truthy {
            let divSize = tier["division_size"].double ?? 1
            let markSize = divSize / Double(mpd)
            let lpInTier = Double(lp) - (tier["start_lp"].double ?? 0)
            let divIndex = min(Int(floorDiv(lpInTier, divSize)), 3)
            let lpInDiv = lpInTier - Double(divIndex) * divSize
            let lpInMark = lpInDiv - Double(info.marks) * markSize
            let toNextMark = max(1, pyCeil(markSize - lpInMark))
            let toNextDiv = max(1, pyCeil(divSize - lpInDiv))
            let divs = rules["divisions"].arrayValue
            let nextName: JSON
            if divIndex < 3 { nextName = .string("\(info.tier) \(divs[divIndex + 1].stringValue)") }
            else { nextName = tierIndex + 1 < tiers.count ? tiers[tierIndex + 1]["name"] : .string(info.tier) }
            put([("mark_size", .int(pyRound(markSize))), ("lp_in_mark", .int(Int(lpInMark))),
                 ("lp_to_next_mark", .int(toNextMark)),
                 ("mark_progress", markSize != 0 ? .double(pyRound(min(1.0, lpInMark / markSize), 3)) : 0.0),
                 ("next_name", nextName), ("lp_to_next", .int(toNextDiv))])
        } else if tierIndex + 1 < tiers.count {
            let nxt = tiers[tierIndex + 1]
            let nStart = nxt["start_lp"].int ?? 0
            let tStart = tier["start_lp"].int ?? 0
            let progress = Double(lp - tStart) / Double(max(1, nStart - tStart))
            put([("mark_size", 0), ("lp_in_mark", 0), ("lp_to_next_mark", 0),
                 ("mark_progress", .double(pyRound(min(1.0, progress), 3))), ("next_name", nxt["name"]),
                 ("lp_to_next", .int(max(1, nStart - lp)))])
        } else {
            put([("mark_size", 0), ("lp_in_mark", 0), ("lp_to_next_mark", 0), ("mark_progress", 1.0),
                 ("next_name", .null), ("lp_to_next", 0)])
        }
        return out
    }

    // MARK: seasons_calc.py

    func seasonCfg(_ d: LocalDay) -> JSON {
        for cfg in rules.seasons {
            guard let s = LocalDay(year: d.year, month: cfg["start_month"].int ?? 1, day: cfg["start_day"].int ?? 1),
                  let e = LocalDay(year: d.year, month: cfg["end_month"].int ?? 12, day: cfg["end_day"].int ?? 31) else { continue }
            if s <= d && d <= e { return cfg }
        }
        return rules.seasons.last ?? [:]
    }

    public func seasonBounds(_ d: LocalDay) -> (LocalDay, LocalDay) {
        let c = seasonCfg(d)
        let s = LocalDay(year: d.year, month: c["start_month"].int ?? 1, day: c["start_day"].int ?? 1) ?? d
        let e = LocalDay(year: d.year, month: c["end_month"].int ?? 12, day: c["end_day"].int ?? 31) ?? d
        return (s, e)
    }
    public func seasonNumber(_ d: LocalDay) -> Int { seasonCfg(d)["season"].int ?? 1 }
    public func seasonKey(_ d: LocalDay) -> String { "\(d.year)-S\(seasonNumber(d))" }

    public static func parseSeasonKey(_ key: String) -> (Int, Int)? {
        let parts = key.components(separatedBy: "-S")
        guard parts.count == 2, let y = Int(parts[0]), let s = Int(parts[1]) else { return nil }
        return (y, s)
    }
    func seasonStart(forKey key: String) -> LocalDay? {
        guard let (y, n) = Arena.parseSeasonKey(key),
              let cfg = rules.seasons.first(where: { $0["season"].int == n }) else { return nil }
        return LocalDay(year: y, month: cfg["start_month"].int ?? 1, day: cfg["start_day"].int ?? 1)
    }
    func previousSeasonKey(_ key: String) -> String? {
        guard let s = seasonStart(forKey: key) else { return nil }
        return seasonKey(s - 1)
    }
    public func seasonWeekNumber(_ d: LocalDay) -> Int {
        let (s, _) = seasonBounds(d)
        return floorDiv(d - s, 7) + 1
    }

    struct SeasonReset { var newLP: Int; var placements: Int; var activity: String }

    func calculateSeasonReset(_ finalLP: Int, weeksMet: Int, isNormal: Bool = false, hadWin: Bool = false,
                              yearly: Bool = false) -> SeasonReset {
        let cfg = rules["season_reset"]
        let activity: String
        if isNormal { activity = hadWin ? "light" : "inactive" }
        else if weeksMet >= (cfg["active_min_weeks"].int ?? 4) { activity = "active" }
        else if weeksMet >= (cfg["light_min_weeks"].int ?? 1) { activity = "light" }
        else { activity = "inactive" }
        var newLP: Int
        switch activity {
        case "active": newLP = min(Int(Double(finalLP) * (cfg["active_lp_multiplier"].double ?? 0.6)), cfg["active_max_lp"].int ?? 0)
        case "light": newLP = Int(Double(finalLP) * (cfg["light_lp_multiplier"].double ?? 0.3))
        default: newLP = cfg["inactive_lp"].int ?? 0
        }
        if yearly {
            let cap = min(Int(Double(finalLP) * (cfg["yearly_reset_multiplier"].double ?? 0.25)), cfg["yearly_reset_max_lp"].int ?? 0)
            newLP = min(newLP, cap)
        }
        return SeasonReset(newLP: newLP, placements: rules.scoring["placements_win_count"].int ?? 0, activity: activity)
    }

    // MARK: streaks.py

    struct DailyStreak {
        var current: Int; var best: Int; var totalWins: Int; var shieldsAvailable: Int; var shieldsUsed: Int
        var activeToday: Bool; var status: String
    }

    func computeDailyStreaks(_ winDates: Set<LocalDay>, busy: Set<LocalDay> = [], today: LocalDay?,
                             bonusShieldDates: [LocalDay] = []) -> DailyStreak {
        let maxShields = rules.limits["max_shields"].int ?? 3
        let winsPerShield = rules.limits["wins_per_shield"].int ?? 7
        let wins = winDates.sorted()
        let bonus = Set(bonusShieldDates).sorted()
        let total = wins.count
        let todayL = today ?? wins.last ?? toLogicalDay(nowUTC())
        if total == 0 {
            let free = min(bonus.filter { $0 <= todayL }.count, maxShields)
            return DailyStreak(current: 0, best: 0, totalWins: 0, shieldsAvailable: free, shieldsUsed: 0, activeToday: false,
                               status: "Ready when you are")
        }
        let winSet = Set(wins), bonusSet = Set(bonus)
        var streak = 0, best = 0, shields = 0, used = 0, winCount = 0
        var day = bonus.isEmpty ? wins[0] : min(wins[0], bonus[0])
        while day <= todayL {
            if bonusSet.contains(day) && shields < maxShields { shields += 1 }
            if winSet.contains(day) {
                winCount += 1
                streak += 1
                if winCount % winsPerShield == 0 && shields < maxShields { shields += 1 }
            } else if busy.contains(day) {
                if streak > 0 { streak += 1 }
            } else if day == todayL {
            } else if streak > 0 && shields > 0 {
                shields -= 1; used += 1; streak += 1
            } else {
                streak = 0
            }
            best = max(best, streak)
            day = day + 1
        }
        let status: String
        if streak == 0 { status = "New streak starts today." + (best > 0 ? " Best: \(best) \(best == 1 ? "day" : "days")." : "") }
        else { status = "\(streak)-day streak" }
        return DailyStreak(current: streak, best: best, totalWins: total, shieldsAvailable: shields, shieldsUsed: used,
                           activeToday: winSet.contains(todayL), status: status)
    }

    func calculateEffectiveWeeklyGoal(_ base: Int, freeDays: Int = 7, recovery: Bool = false) -> Int {
        if base <= 0 { return 0 }
        if freeDays <= 0 { return 1 }
        var scaled = pyCeil(Double(base) * Double(freeDays) / 7.0)
        if recovery {
            let f = rules.get("deadlines", [:]).get("recovery_goal_factor", 0.5).double ?? 0.5
            scaled = pyCeil(Double(scaled) * f)
        }
        return max(1, scaled)
    }

    struct WeekRec { var weekStart: LocalDay; var goalMet: Bool; var frozen: Bool }
    struct WeeklyStreak { var current: Int; var best: Int; var status: String }

    func computeWeeklyStreaks(_ records: [WeekRec], currentWeek: LocalDay?) -> WeeklyStreak {
        if records.isEmpty { return WeeklyStreak(current: 0, best: 0, status: "Ready when you are") }
        var recs = records
        if let cw = currentWeek, let last = recs.last, last.weekStart == cw, !last.goalMet { recs.removeLast() }
        var best = 0, running = 0
        for r in recs where !r.frozen {
            if r.goalMet { running += 1; best = max(best, running) } else { running = 0 }
        }
        var current = 0
        for r in recs.reversed() where !r.frozen {
            if r.goalMet { current += 1 } else { break }
        }
        let status = current == 0
            ? "New streak starts this week." + (best > 0 ? " Best: \(best) \(best == 1 ? "week" : "weeks")." : "")
            : "\(current)-week streak"
        return WeeklyStreak(current: current, best: best, status: status)
    }

    // MARK: guards.py

    static func parseHHMMGuard(_ text: JSON, _ fallback: (Int, Int) = (0, 0)) -> (Int, Int) {
        let parts = pyStr(text).trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 2, let h = Int(parts[0].trimmingCharacters(in: .whitespaces)),
              let m = Int(parts[1].trimmingCharacters(in: .whitespaces)) else { return fallback }
        return (max(0, min(23, h)), max(0, min(59, m)))
    }

    func isInPrimeHours(_ dt: WallTime, _ window: (String, String)?) -> Bool {
        guard let w = window, !w.0.isEmpty, !w.1.isEmpty else { return false }
        let s = Arena.parseHHMMGuard(.string(w.0)), e = Arena.parseHHMMGuard(.string(w.1))
        let sm = s.0 * 60 + s.1, em = e.0 * 60 + e.1
        let t = dt.hour * 60 + dt.minute
        if sm == em { return false }
        if sm < em { return sm <= t && t < em }
        return t >= sm || t < em
    }

    func isInSleepWindow(_ local: WallTime, bedtime: String) -> Bool {
        let dayStart = dsh * 60
        let guardMin = Int((rules.limits.get("bedtime_cutoff_hours", 1.0).double ?? 1.0) * 60)
        let t = floorMod(local.hour * 60 + local.minute - dayStart, 1440)
        let bt = Arena.parseHHMMGuard(.string(bedtime), (23, 0))
        var b = floorMod(bt.0 * 60 + bt.1 - dayStart, 1440)
        b = max(b, guardMin)
        return t >= b - guardMin
    }

    func isChampionInactive10d(_ last: WallTime?, _ now: WallTime) -> Bool {
        guard let last else { return false }
        let limit = rules.get("balance", [:]).get("inactive_champion_days_hint", 10).double ?? 10
        return (now - last) >= limit * 86400
    }
}
