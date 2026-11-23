// Ported from core/deadlines.py and core/health.py at commit a39408a:
// deadline pace, capacity, Clash, the Recovery week, and the healthy-week check.

import Foundation

extension Arena {
    // MARK: deadlines.py

    func calculateDeadlinePace(_ dueText: String, _ estimate: Int, completed: Int = 0, today todayIn: LocalDay? = nil,
                               createdDay createdIn: LocalDay? = nil) throws -> JSON {
        let today = todayIn ?? self.today
        var createdDay = createdIn ?? today
        if createdDay > today { createdDay = today }
        let buffer = rules.get("deadlines", [:]).get("buffer_days", 1).int ?? 1
        guard let due = LocalDay(iso: String(dueText.prefix(10))) else { throw PyValueError("Invalid isoformat string: '\(dueText)'") }
        let daysRemaining = due - today
        var planEnd = due - buffer
        if planEnd < createdDay { planEnd = createdDay }
        let totalDays = (planEnd - createdDay) + 1
        let needed = max(0, estimate - completed)
        if needed == 0 {
            return ["days_remaining": .int(daysRemaining), "matches_needed": 0, "matches_this_week": 0,
                    "expected_by_today": .int(estimate), "plan_end": .string(planEnd.iso), "progress": 1.0,
                    "expected_progress": 1.0, "status": "Done", "status_message": "All planned matches are done."]
        }
        func plannedBy(_ d: LocalDay) -> Double {
            let days = max(0, min(totalDays, (d - createdDay) + 1))
            return Double(estimate) * Double(days) / Double(totalDays)
        }
        let expectedToday = plannedBy(today)
        let diff = Double(completed) - expectedToday
        let status: String
        if daysRemaining < 0 { status = "Behind" }
        else if diff >= 1 { status = "Ahead" }
        else if diff <= -1 { status = "Behind" }
        else { status = "On pace" }
        let weekEnd = today.weekStart + 6
        let targetWeek = today <= planEnd ? plannedBy(min(weekEnd, planEnd)) : Double(estimate)
        var thisWeek = max(0, pyCeil(targetWeek - Double(completed) - 1e-9))
        if status == "Behind" { thisWeek = max(1, thisWeek) }
        thisWeek = min(thisWeek, needed)
        let message: String
        if thisWeek == 0 { message = "This week's planned matches are done." }
        else if thisWeek == 1 { message = "1 match this week keeps you on pace." }
        else { message = "\(thisWeek) matches this week keeps you on pace." }
        return [
            "days_remaining": .int(daysRemaining), "matches_needed": .int(needed), "matches_this_week": .int(thisWeek),
            "expected_by_today": .double(pyRound(expectedToday, 1)), "plan_end": .string(planEnd.iso),
            "progress": estimate != 0 ? .double(pyRound(Double(completed) / Double(estimate), 3)) : 0.0,
            "expected_progress": estimate != 0 ? .double(pyRound(expectedToday / Double(estimate), 3)) : 0.0,
            "status": .string(status), "status_message": .string(message),
        ]
    }

    func checkCapacity(_ goals: [Int], _ needs: [Int], capacity: Int = 10) -> JSON {
        let total = goals.reduce(0, +) + needs.reduce(0, +)
        let over = total > capacity
        return ["total_planned": .int(total), "capacity": .int(capacity), "is_over": .bool(over),
                "warning": .string(over ? "Planned \(total) matches. Capacity \(capacity). Lower a goal, bench a Champion, or start Clash?" : "")]
    }

    func recoveryInfo() throws -> JSON {
        guard let row = try db.row("SELECT finished_at FROM clashes WHERE finished_at IS NOT NULL ORDER BY finished_at DESC LIMIT 1") else {
            return ["active": false, "end": .null, "cooldown_until": .null]
        }
        let fin = parseLocal(row.v("finished_at"))
        let finDay = fin.map { logicalDayOf($0) } ?? today
        let end = finDay + 6
        let cooldown = end + (rules.get("deadlines", [:]).get("clash_recovery_cooldown_days", 7).int ?? 7)
        let t = today
        return ["active": .bool(finDay <= t && t <= end), "end": .string(end.iso), "cooldown_until": .string(cooldown.iso),
                "in_cooldown": .bool(t <= cooldown)]
    }

    func clashEligibility(_ deadline: JSON) throws -> JSON {
        let cfg = rules.get("deadlines", [:])
        let pace = deadline.get("pace", [:])
        let dr = pace.get("days_remaining", 99).int ?? 99
        let within = 0 <= dr && dr <= (cfg.get("clash_trigger_days_before", 14).int ?? 14)
        let behind = pace["status"] == "Behind"
        if try activeClashInfo() != nil { return ["eligible": false, "reason": "active"] }
        let rec = try recoveryInfo()
        if rec["in_cooldown"].truthy { return ["eligible": false, "reason": "cooldown", "until": rec["cooldown_until"]] }
        if deadline["is_done"].truthy { return ["eligible": false, "reason": "done"] }
        if !within { return ["eligible": false, "reason": "too_far"] }
        return ["eligible": true, "reason": .string(behind ? "behind" : "allowed"), "suggested": .bool(behind)]
    }

    func activeClashInfo() throws -> JSON? {
        guard let row = try db.row("""
        SELECT c.*, d.title AS deadline_title, d.due_date AS due_date, ch.name AS champion_name,
               ch.color AS champion_color
        FROM clashes c
        JOIN deadlines d ON c.deadline_id = d.id
        JOIN champions ch ON c.champion_id = ch.id
        WHERE c.is_active = 1
        """) else { return nil }
        var info = row
        if let end = LocalDay(iso: String(row.v("end_date").stringValue.prefix(10))) {
            info["days_left"] = .int(end - today)
        } else {
            info["days_left"] = .null
        }
        return .object(info)
    }

    /// get_deadlines_summary(): every deadline with its pace line.
    public func deadlinesSummary() throws -> [JSON] {
        let rows = try db.rows("""
        SELECT d.*, c.name AS champion_name, c.color AS champion_color, c.icon AS champion_icon
        FROM deadlines d
        JOIN champions c ON d.champion_id = c.id
        ORDER BY d.is_done ASC, d.due_date ASC
        """)
        let matches = try db.rows("SELECT champion_id, deadline_id, start_time FROM matches WHERE is_win = 1")
        let t = today
        var done: [String: Int] = [:]
        var window: [String: (WallTime?, WallTime?)] = [:]
        for r in rows {
            let id = pyStr(r.v("id"))
            done[id] = 0
            window[id] = (parseLocal(r.v("created_at")), r.v("completed_at").truthy ? parseLocal(r.v("completed_at")) : nil)
        }
        for m in matches {
            if m.v("deadline_id").truthy {
                let did = pyStr(m.v("deadline_id"))
                if done[did] != nil { done[did, default: 0] += 1 }
                continue
            }
            guard let st = parseLocal(m.v("start_time")) else { continue }
            let candidates = rows.filter { r in
                let w = window[pyStr(r.v("id"))] ?? (nil, nil)
                guard r.v("champion_id") == m.v("champion_id"), let c = w.0, c <= st else { return false }
                return w.1 == nil || st <= (w.1 ?? st)
            }
            if let target = candidates.min(by: { a, b in
                (a.v("due_date").stringValue, a.v("created_at").stringValue) < (b.v("due_date").stringValue, b.v("created_at").stringValue)
            }) {
                done[pyStr(target.v("id")), default: 0] += 1
            }
        }
        var out: [JSON] = []
        for r in rows {
            // A due date that cannot be read (a hand edit, a Shortcut) leaves this deadline out of
            // the list: it used to stop every page. Python does the same.
            guard LocalDay(iso: String(r.v("due_date").stringValue.prefix(10))) != nil else { continue }
            let created = parseLocal(r.v("created_at"))
            let createdDay = created.map { logicalDayOf($0) } ?? t
            let d = done[pyStr(r.v("id"))] ?? 0
            let pace = try calculateDeadlinePace(r.v("due_date").stringValue, r.v("estimate_matches").int ?? 0,
                                                 completed: d, today: t, createdDay: createdDay)
            out.append([
                "id": r.v("id"), "champion_id": r.v("champion_id"), "champion_name": r.v("champion_name"),
                "champion_color": r.v("champion_color"), "champion_icon": r.v("champion_icon"),
                "title": r.v("title"), "due_date": r.v("due_date"), "size": r.v("size"),
                "estimate_matches": r.v("estimate_matches"), "matches_done": .int(d),
                "next_action": r.v("next_action").or(""), "is_done": .bool(r.v("is_done").truthy),
                "created_day": .string(createdDay.iso), "pace": pace,
            ])
        }
        for i in out.indices { out[i]["clash"] = try clashEligibility(out[i]) }
        // The deadline's steps (DeadlinePlan.swift), in order. Swift only.
        for i in out.indices {
            let steps = try db.rows("""
            SELECT t.id, t.title, t.is_done, t.due_date FROM deadline_steps s JOIN tasks t ON t.id = s.task_id
            WHERE s.deadline_id = ? AND t.is_archived = 0 ORDER BY s.position, t.created_at
            """, [out[i]["id"]])
            out[i]["step_quests"] = .array(steps.map { r in
                ["id": r.v("id"), "title": r.v("title"), "is_done": .bool(r.v("is_done").truthy), "due_date": r.v("due_date")]
            })
        }
        return out
    }

    // MARK: health.py

    private func restScore(_ p: JSON, _ w: [String: Int]) -> Int {
        var s = p["short_before"].truthy ? (w["after_short_night"] ?? 3) : 0
        switch p["type"].stringValue {
        case "full": s += w["full"] ?? 2
        case "off": s += w["off"] ?? 0
        default: s += w["work"] ?? 1
        }
        return s
    }

    private func restWhy(_ p: JSON) -> String {
        if p["short_before"].truthy { return "short_night" }
        return ["full": "full_day", "off": "off_day"][p["type"].stringValue] ?? "work_day"
    }

    func checkWeek(_ weekStart: LocalDay, _ entries: [LocalDay: JSON], _ prefs: SchedulePrefs, busy: [LocalDay: String],
                   matchDays: Set<LocalDay>, today: LocalDay, restPlan: JSON = .null) -> JSON {
        let days = (0..<7).map { weekStart + $0 }
        let plans = planDays(days, entries, prefs)
        let target = prefs.sleepTarget
        var nights: [JSON] = []
        for (d, p) in zip(days, plans) where p["short_before"].truthy {
            let before = planDay(d - 1, entries, prefs)
            nights.append([
                "date": .string(d.iso), "from": .string((d - 1).iso), "bedtime": before["bedtime"], "wake": p["wake"],
                "hours": p["sleep_before"], "short_by": .double(pyRound(target - (p["sleep_before"].double ?? 0), 2)),
                "turnaround": p["turnaround_before"], "handled": .bool(busy[d] != nil), "past": .bool(d <= today),
            ])
        }
        let planned = days.filter { (busy[$0] ?? "").lowercased() == "rest" }
        let done = days.filter { $0 < today && !matchDays.contains($0) }
        let restOK = !planned.isEmpty || !done.isEmpty
        func ahead(_ d: LocalDay) -> Bool { d > today || (d == today && !matchDays.contains(d)) }
        var suggestions: [JSON] = []
        var restDay: LocalDay?
        if !restOK && restPlan["days"].arrayValue.count == 7 {
            // The rest planner's day (Rest.swift), with its main reason. No day: every day left
            // is past or needed by a deadline, so nothing is suggested.
            if let bestISO = restPlan["best"].string, let d = LocalDay(iso: bestISO) {
            restDay = d
            let day = restPlan["days"].arrayValue.first { $0["date"].string == bestISO } ?? [:]
            let why = day["why"].arrayValue.first ?? ["code": "work_day"]
            var item: JSON = ["id": .string("rest:\(d.iso)"), "kind": "rest", "date": .string(d.iso), "why": why["code"]]
            for (k, v) in why.objectValue.pairs where k != "code" { item[k] = v }
            suggestions.append(item)
            }
        } else if !restOK {
            var weights = ["after_short_night": 3, "full": 2, "work": 1, "off": 0]
            for (k, v) in rules.get("schedule", [:]).get("health", [:]).get("rest_score", [:]).objectValue.pairs {
                if let i = v.int { weights[k] = i }
            }
            var best: ((Int, LocalDay), LocalDay, JSON)?
            for (d, p) in zip(days, plans) where ahead(d) {
                let key = (restScore(p, weights), d)
                if best == nil || key > (best?.0 ?? (Int.min, d)) { best = (key, d, p) }
            }
            if let (_, d, p) = best {
                restDay = d
                var item: JSON = ["id": .string("rest:\(d.iso)"), "kind": "rest", "date": .string(d.iso), "why": .string(restWhy(p))]
                if p["short_before"].truthy { item["hours"] = p["sleep_before"] }
                suggestions.append(item)
            }
        }
        for night in nights {
            guard let d = LocalDay(iso: night["date"].stringValue) else { continue }
            if d == restDay || busy[d] != nil || !ahead(d) { continue }
            suggestions.append(["id": .string("busy:\(night["date"].stringValue)"), "kind": "busy", "date": night["date"],
                                "why": "short_night", "hours": night["hours"]])
        }
        let unset = plans.filter { !$0["is_set"].truthy }.map { $0["date"] }
        let healthy = nights.isEmpty && restOK
        let restFixable = !restOK && days.contains(where: ahead)
        let toFix = (restFixable ? 1 : 0) + nights.filter { !$0["handled"].truthy && !$0["past"].truthy }.count
        return [
            "week_start": .string(weekStart.iso), "healthy": .bool(healthy),
            "status": .string(healthy ? "healthy" : toFix > 0 ? "fix" : "planned"), "to_fix": .int(toFix),
            "days_set": .int(7 - unset.count), "unset": .array(unset),
            "sleep": ["ok": .bool(nights.isEmpty), "target": .double(target), "nights": .array(nights)],
            "rest": ["ok": .bool(restOK), "planned": JSON(strings: planned.map(\.iso)), "done": JSON(strings: done.map(\.iso))],
            "suggestions": .array(suggestions), "rest_plan": restPlan,
        ]
    }

    func busyMap(_ start: LocalDay, _ end: LocalDay) throws -> [LocalDay: String] {
        var out: [LocalDay: String] = [:]
        for r in try db.rows("SELECT date, reason FROM busy_days WHERE date BETWEEN ? AND ?", [.string(start.iso), .string(end.iso)]) {
            if let d = LocalDay(iso: r.v("date").stringValue) { out[d] = r.v("reason").truthy ? pyStr(r.v("reason")) : "" }
        }
        return out
    }

    func matchDays(_ start: LocalDay, _ end: LocalDay) throws -> Set<LocalDay> {
        var out = Set<LocalDay>()
        for r in try db.rows("SELECT start_time FROM matches WHERE start_time BETWEEN ? AND ?", [.string((start - 1).iso), .string((end + 2).iso)]) {
            if let dt = parseLocal(r.v("start_time")) {
                let d = logicalDayOf(dt)
                if start <= d && d <= end { out.insert(d) }
            }
        }
        return out
    }

    func checkWeeks(_ weeks: [LocalDay], _ entries: [LocalDay: JSON], _ prefs: SchedulePrefs, today: LocalDay) throws -> [JSON] {
        guard let lo = weeks.min(), let hiW = weeks.max() else { return [] }
        let hi = hiW + 6
        let busy = try busyMap(lo, hi)
        let played = try matchDays(lo, min(hi, today))
        let deadlines = try deadlinesSummary()
        let check = try deadlineCheck(deadlines, through: hi, prefs, today: today)
        return try weeks.map { w in
            let plan = try restPlan(w, entries, prefs, busy: busy, deadlines: deadlines, today: today, check: check)
            return checkWeek(w, entries, prefs, busy: busy, matchDays: played, today: today, restPlan: plan)
        }
    }
}
