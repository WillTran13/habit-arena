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
    public var gateTier: String? = nil   // the tier the skill tree still holds back (rank revamp)
    public var gateNeed: String? = nil   // tree, branch, branch2, tree75, tree90, tree100, fresh_node
    public var bankedLP: Int = 0         // LP above the held line, kept for when the proof lands
}

/// What a Champion's skill tree proves at one moment (rank revamp, section 5).
public struct TreeProof: Sendable, Equatable {
    public var branchesTotal = 0
    public var branchesDone = 0
    public var nodesTotal = 0
    public var nodesDone = 0
    public var freshNodes = 0   // nodes finished in the current season
    public init(branchesTotal: Int = 0, branchesDone: Int = 0, nodesTotal: Int = 0, nodesDone: Int = 0, freshNodes: Int = 0) {
        self.branchesTotal = branchesTotal; self.branchesDone = branchesDone
        self.nodesTotal = nodesTotal; self.nodesDone = nodesDone; self.freshNodes = freshNodes
    }
}

/// The rank revamp's session math, shared by the engine and the app's screens, so the LP a
/// screen shows before a match ends is the LP the ledger gives. `rank` is rules["rank"].
public enum RankMath {
    public static func countedHalfMinutes(_ minutes: Int, _ rank: JSON) -> Int {
        let full = rank["knee_full_minutes"].int ?? 90, half = rank["knee_half_minutes"].int ?? 180
        let m = max(0, minutes)
        return 2 * min(m, full) + max(0, min(m, half) - full)
    }

    public static func sessionLP(_ minutes: Int, _ outcome: String, _ stretch: Bool, _ rank: JSON) -> Int {
        let pct = rank["result_pct"]
        let res = pct[outcome.lowercased()].int ?? (pct["progress"].int ?? 100)
        let st = stretch ? (rank["stretch_pct"].int ?? 100) : 100
        return (countedHalfMinutes(minutes, rank) * res * st + 10000) / 20000
    }
}

extension Arena {
    // MARK: scoring.py

    static let vitalityPreset = "vitality"
    var rankCfg: JSON { rules["rank"] }

    /// preset_name(): a known preset; anything else is the default (Standard).
    /// A Champion with a horizon (Horizon.swift) climbs "<preset>@<days>": its preset's ladder
    /// scaled to the horizon's days.
    func presetName(_ preset: String?) -> String {
        let p = (preset ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let at = p.firstIndex(of: "@") {
            let base = String(p[..<at]), days = String(p[p.index(after: at)...])
            if rankCfg["presets"].has(base), !days.isEmpty, days.unicodeScalars.allSatisfy({ (48...57).contains($0.value) }),
               let n = Int(days), n >= 1 {
                return "\(base)@\(n)"
            }
            return rankCfg["default_preset"].string ?? "standard"
        }
        if p == Arena.vitalityPreset || rankCfg["presets"].has(p) { return p }
        return rankCfg["default_preset"].string ?? "standard"
    }

    /// horizon_parts(): ("standard", 30) for "standard@30"; (the preset, nil) with no horizon.
    func horizonParts(_ preset: String?) -> (base: String, days: Int?) {
        let p = presetName(preset)
        guard let at = p.firstIndex(of: "@") else { return (p, nil) }
        return (String(p[..<at]), Int(p[p.index(after: at)...]))
    }

    /// apex_requirement(): the weekly streak Master and up need: a horizon's whole weeks minus 1,
    /// from 1 to the usual 6.
    func apexRequirement(_ preset: String?) -> Int {
        let need = rules["apex_weekly_streak_requirement"].int ?? 6
        guard let days = horizonParts(preset).days else { return need }
        return min(need, max(1, days / 7 - 1))
    }

    /// horizon_focus_limit_minutes(): a horizon's daily focus limit for rank LP (its preset's
    /// Challenger hours a day); nil with no horizon.
    func horizonFocusLimitMinutes(_ preset: String?) -> Int? {
        let (base, days) = horizonParts(preset)
        guard days != nil else { return nil }
        return Int((rankCfg["horizon"]["top_hours_per_day"][base].arrayValue.last?.double ?? 4) * 60)
    }

    /// tier_table(): the tier lines for a preset. Vitality keeps today's table (CP did not
    /// change size). Other presets use the curve check's start_lp, else hours x weeks x 60 x scale.
    func tierTable(_ preset: String?) -> [JSON] {
        let p = presetName(preset)
        if p == Arena.vitalityPreset { return rules.tiers }
        if p.contains("@") { return horizonTable(p) }
        let cfg = rankCfg["presets"][p]
        let k = Double(rankCfg["ladder_weeks"].int ?? 17) * 60 * (rankCfg["ladder_scale"].double ?? 1)
        let fixed = cfg["start_lp"].arrayValue
        let starts: [Int] = !fixed.isEmpty ? fixed.map { $0.int ?? 0 }
            : cfg["hours_per_week"].arrayValue.map { Int(($0.double ?? 0) * k + 0.5) }
        return tierRows(starts)
    }

    /// _horizon_table(): Bronze to Diamond keep the preset's season pace (hours a week / 7 x
    /// days); Master, Grandmaster and Challenger need their hours a day x days, and at least the
    /// floor. Each tier turns hours into LP at its own rate in the preset's season ladder.
    func horizonTable(_ p: String) -> [JSON] {
        let (base, d) = horizonParts(p)
        let days = Double(d ?? 1)
        let hz = rankCfg["horizon"], cfg = rankCfg["presets"][base]
        let weeks = Double(rankCfg["ladder_weeks"].int ?? 17)
        let k = weeks * 60 * (rankCfg["ladder_scale"].double ?? 1)
        let hours = cfg["hours_per_week"].arrayValue.map { $0.double ?? 0 }
        let fixed = cfg["start_lp"].arrayValue
        let season: [Int] = !fixed.isEmpty ? fixed.map { $0.int ?? 0 } : hours.map { Int($0 * k + 0.5) }
        let top = hz["top_tiers"].arrayValue.map { $0.stringValue }
        let perDay = hz["top_hours_per_day"][base].arrayValue.map { $0.double ?? 0 }
        let floors = hz["floor_hours"].arrayValue.map { $0.double ?? 0 }
        var starts: [Int] = []
        for (i, tier) in rules.tiers.enumerated() {
            let h0 = i < hours.count ? hours[i] : 0
            if i == 0 || h0 <= 0 {
                starts.append(i == 0 ? 0 : starts[i - 1] + 1)
                continue
            }
            let rate = Double(season[i]) / (h0 * weeks * 60)
            let h: Double
            if let j = top.firstIndex(of: tier["name"].stringValue), j < perDay.count, j < floors.count {
                h = max(perDay[j] * days, floors[j])
            } else {
                h = h0 / 7 * days
            }
            starts.append(max(Int(h * 60 * rate + 0.5), starts[i - 1] + 1))
        }
        return tierRows(starts)
    }

    /// _table(): tier rows from their start lines; divisions split each tier gap in 4 equal parts.
    func tierRows(_ starts: [Int]) -> [JSON] {
        var out: [JSON] = []
        for (i, base) in rules.tiers.enumerated() {
            let start = i < starts.count ? starts[i] : (starts.last ?? 0)
            let gap = i + 1 < starts.count ? starts[i + 1] - start : 0
            let hasDiv = base["has_divisions"].truthy
            out.append(["name": base["name"], "start_lp": .int(start), "gap": .int(gap),
                        "division_size": hasDiv ? .double(Double(gap) / 4.0) : .int(0), "has_divisions": .bool(hasDiv)])
        }
        return out
    }

    /// Focused minutes after the knee, times 2: full value to 90, half value to 180, then none.
    func countedHalfMinutes(_ minutes: Int) -> Int { RankMath.countedHalfMinutes(minutes, rankCfg) }

    /// session_lp(): rank LP for one match's counted minutes, knee x result x stretch, rounded half up.
    func sessionLP(_ minutes: Int, _ outcome: String, _ stretch: Bool) -> Int {
        RankMath.sessionLP(minutes, outcome, stretch, rankCfg)
    }

    func nodeBonus(_ size: String?) -> Int {
        let table = rankCfg["node_bonus_lp"]
        let s = (size ?? "").lowercased()
        return table[s].int ?? (table[rankCfg["default_node_size"].string ?? "medium"].int ?? 0)
    }

    /// Why a gate is not met yet, or nil when it is.
    func gateFailure(_ gate: JSON, _ proof: TreeProof) -> String? {
        if proof.nodesTotal <= 0 { return "tree" }
        if gate.has("branches"), proof.branchesDone < (gate["branches"].int ?? 0) { return gate["need"].stringValue }
        if gate.has("tree_pct"), proof.nodesDone * 100 < (gate["tree_pct"].int ?? 0) * proof.nodesTotal {
            return gate["need"].stringValue
        }
        if proof.freshNodes < (gate["fresh_nodes"].int ?? 0) { return "fresh_node" }
        return nil
    }

    func calculateRank(_ seasonLP: Int, currentWeeklyStreak: Int = 6, preset: String? = "standard",
                       proof: TreeProof? = nil) -> RankInfo {
        let p = presetName(preset)
        let tiers = tierTable(p)
        let divisions = rules["divisions"].arrayValue.map { $0.stringValue }
        let marksPerDivision = rules["marks_per_division"].int ?? 4
        let apexReq = apexRequirement(p)

        var index = 0
        for (i, t) in tiers.enumerated() {
            if Double(seasonLP) >= (t["start_lp"].double ?? 0) { index = i } else { break }
        }
        // Skill-tree gates: the first unmet gate at or below this tier holds the rank
        // at the top of the tier below it. The LP keeps banking.
        var gateTier: String? = nil, gateNeed: String? = nil, banked = 0
        if let proof = proof, p != Arena.vitalityPreset {
            let names = tiers.map { $0["name"].stringValue }
            for gate in rankCfg["gates"].arrayValue {
                guard let gi = names.firstIndex(of: gate["tier"].stringValue) else { continue }
                if gi > index { break }
                if let why = gateFailure(gate, proof) {
                    gateTier = gate["tier"].stringValue; gateNeed = why
                    banked = seasonLP - (tiers[gi]["start_lp"].int ?? 0)
                    index = gi - 1
                    break
                }
            }
        }
        let selected = tiers.indices.contains(index) ? tiers[index] : (tiers.first ?? [:])
        let tierName = selected["name"].stringValue
        let startLP = selected["start_lp"].int ?? 0
        let gap = selected["gap"].int ?? 0
        let hasDivisions = selected["has_divisions"].truthy
        let shownLP = gateTier == nil ? seasonLP : min(seasonLP, startLP + gap - 1)
        let lpInTier = shownLP - startLP

        if ["Master", "Grandmaster", "Challenger"].contains(tierName) && currentWeeklyStreak < apexReq {
            let diamond = tiers.first { $0["name"] == "Diamond" } ?? [:]
            let divSize = diamond["division_size"].double ?? 0
            return RankInfo(tier: "Diamond", division: "I", marks: marksPerDivision - 1, marksTotal: marksPerDivision,
                            lpInTier: (diamond["gap"].int ?? 1) - 1, lpInDivision: Int(divSize - 1), lpAboveTier: 0,
                            isApex: false, isMasterReady: true, displayName: "Diamond I",
                            subLabel: "Master ready: keep your weekly streak", crestTier: "Diamond",
                            gateTier: gateTier, gateNeed: gateNeed, bankedLP: banked)
        }
        if let gt = gateTier, hasDivisions {
            let divSize = selected["division_size"].double ?? 0
            return RankInfo(tier: tierName, division: "I", marks: marksPerDivision - 1, marksTotal: marksPerDivision,
                            lpInTier: gap - 1, lpInDivision: Int(divSize - 1), lpAboveTier: 0, isApex: false,
                            isMasterReady: false, displayName: "\(tierName) I", subLabel: "\(gt) ready",
                            crestTier: tierName, gateTier: gt, gateNeed: gateNeed, bankedLP: banked)
        }
        if !hasDivisions {
            return RankInfo(tier: tierName, division: nil, marks: 0, marksTotal: 0, lpInTier: lpInTier, lpInDivision: 0,
                            lpAboveTier: lpInTier, isApex: true, isMasterReady: false,
                            displayName: "\(tierName) \(lpInTier) LP",
                            subLabel: gateTier.map { "\($0) ready" } ?? "\(lpInTier) LP in \(tierName)",
                            crestTier: tierName, gateTier: gateTier, gateNeed: gateNeed, bankedLP: banked)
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

    /// rank_progress(): everything the screens need to draw a rank (rank revamp: the
    /// preset's ladder, and the skill-tree gate when one holds the rank).
    func rankProgress(_ seasonLP: Int, _ streak: Int = 0, preset: String? = "standard", proof: TreeProof? = nil) -> JSON {
        let p = presetName(preset)
        let tiers = tierTable(p)
        let mpd = rules["marks_per_division"].int ?? 4
        let lp = max(0, seasonLP)
        let info = calculateRank(lp, currentWeeklyStreak: streak, preset: p, proof: proof)
        let tierIndex = tiers.firstIndex { $0["name"].string == info.tier } ?? 0
        let tier = tiers.indices.contains(tierIndex) ? tiers[tierIndex] : [:]
        var out: JSON = [
            "lp": .int(lp), "tier": .string(info.tier), "tier_index": .int(tierIndex), "division": JSON(info.division),
            "marks": .int(info.marks), "marks_total": .int(info.marksTotal), "display_name": .string(info.displayName),
            "sub_label": .string(info.subLabel), "is_apex": .bool(info.isApex), "is_master_ready": .bool(info.isMasterReady),
            "lp_above_tier": .int(info.lpAboveTier), "crest_tier": .string(info.crestTier),
            "preset": .string(p),
            "gate": info.gateTier.map { (t: String) -> JSON in
                ["tier": .string(t), "need": JSON(info.gateNeed), "banked_lp": .int(info.bankedLP)]
            } ?? .null,
        ]
        func put(_ pairs: [(String, JSON)]) { for (k, v) in pairs { out[k] = v } }
        if let gt = info.gateTier, !info.isMasterReady {
            // Held under a skill-tree gate: the bar is full, the proof is what is left.
            put([("mark_size", 0), ("lp_in_mark", 0), ("lp_to_next_mark", 0), ("mark_progress", 1.0),
                 ("next_name", .string(gt)), ("lp_to_next", 0)])
            return out
        }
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
                              yearly: Bool = false, preset: String? = "standard") -> SeasonReset {
        let cfg = rules["season_reset"]
        // Rank revamp: the caps are the preset's own Emerald IV and Gold IV lines.
        let lines = tierTable(preset)
        func line(_ tier: String) -> Int { lines.first { $0["name"].string == tier }?["start_lp"].int ?? 0 }
        let activeMax = line(cfg["active_max_tier"].stringValue), yearlyMax = line(cfg["yearly_reset_max_tier"].stringValue)
        let activity: String
        if isNormal { activity = hadWin ? "light" : "inactive" }
        else if weeksMet >= (cfg["active_min_weeks"].int ?? 4) { activity = "active" }
        else if weeksMet >= (cfg["light_min_weeks"].int ?? 1) { activity = "light" }
        else { activity = "inactive" }
        var newLP: Int
        switch activity {
        case "active": newLP = min(Int(Double(finalLP) * (cfg["active_lp_multiplier"].double ?? 0.6)), activeMax)
        case "light": newLP = Int(Double(finalLP) * (cfg["light_lp_multiplier"].double ?? 0.3))
        default: newLP = cfg["inactive_lp"].int ?? 0
        }
        if yearly {
            let cap = min(Int(Double(finalLP) * (cfg["yearly_reset_multiplier"].double ?? 0.25)), yearlyMax)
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
