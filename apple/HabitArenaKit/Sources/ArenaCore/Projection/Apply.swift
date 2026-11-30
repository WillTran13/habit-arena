// Ported from core/events.py (_apply_event and its helpers) at commit a39408a.
// Every event type writes the same rows as Python. Loose data from Shortcuts and old
// builds is coerced the same way (_int, _size, _bool_int; trap 10).

import Foundation

let TRACKED_CHAMPION_KEYS = ["weekly_goal", "mode", "is_benched", "is_retired", "rank_preset", "end_date"]
let UPDATABLE_CHAMPION_KEYS = ["name", "role", "icon", "color", "mode", "is_benched", "weekly_goal",
                               "default_duration", "is_retired", "banked_section", "rank_preset", "parallel_branches",
                               "end_date"]
let RANK_PRESETS = ["light", "standard", "intense"]
let NODE_SIZES = ["small", "medium", "large"]

/// Python's str.split() whitespace, so "a  b" and odd spaces collapse the same way.
private func isPySpace(_ u: Unicode.Scalar) -> Bool {
    switch u.value {
    case 0x09...0x0D, 0x1C...0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000: return true
    default: return false
    }
}

/// _preset(): a rank preset name (rank revamp); anything else is Standard.
func rankPreset(_ v: JSON?) -> String {
    guard let v, !v.isNull else { return "standard" }
    let t = pyStr(v).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return RANK_PRESETS.contains(t) ? t : "standard"
}

/// _node_size(): small, medium or large; anything else is Medium.
func nodeSize(_ v: JSON?) -> String {
    guard let v, !v.isNull else { return "medium" }
    let t = pyStr(v).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return NODE_SIZES.contains(t) ? t : "medium"
}

/// _stretch_goal(): one line of text, spaces collapsed, at most stretch_goal_max letters.
func stretchGoal(_ v: JSON?, _ maxLen: Int) -> JSON {
    guard let v else { return .null }
    switch v {
    case .null, .object, .array: return .null
    default: break
    }
    var words: [String] = []
    var cur = String.UnicodeScalarView()
    for u in pyStr(v).unicodeScalars {
        if isPySpace(u) { if !cur.isEmpty { words.append(String(cur)); cur = String.UnicodeScalarView() } }
        else { cur.append(u) }
    }
    if !cur.isEmpty { words.append(String(cur)) }
    let text = words.joined(separator: " ")
    let cut = String(String.UnicodeScalarView(text.unicodeScalars.prefix(max(0, maxLen))))
    return cut.isEmpty ? .null : .string(cut)
}

/// _stretch_result(): hit or missed, else nothing.
func stretchResult(_ v: JSON?) -> JSON {
    guard let s = v?.string else { return .null }
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return (t == "hit" || t == "missed") ? .string(t) : .null
}
let UPDATABLE_TASK_KEYS = ["title", "champion_id", "size", "due_date", "physical_action", "priority",
                           "node_id", "is_archived"]
let PRIORITY_WORDS: [String: Int] = ["high": 2, "urgent": 3, "normal": 1, "medium": 1, "low": 0]
let SIZE_WORDS: [String: String] = ["1": "small", "s": "small", "small": "small", "2": "medium", "3": "medium",
                                    "m": "medium", "medium": "medium", "l": "large", "large": "large"]

/// _int(): numbers, numeric text, or priority words (high, normal, low).
func looseInt(_ v: JSON?, _ fallback: Int = 0) -> Int {
    guard let v else { return fallback }
    switch v {
    case .null: return fallback
    case let .string(s) where s.isEmpty: return fallback
    case let .bool(b): return b ? 1 : 0
    case let .int(i): return i
    case let .double(d): return wholeNumber(d.rounded(.towardZero)) ?? fallback
    default:
        let text = pyStr(v).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let p = PRIORITY_WORDS[text] { return p }
        if let d = try? pyFloat(.string(text)), let i = wholeNumber(d.rounded(.towardZero)) { return i }
        return fallback
    }
}

/// _size()
func looseSize(_ v: JSON?) -> String {
    let text: String
    if let v, !v.isNull { text = pyStr(v).trimmingCharacters(in: .whitespacesAndNewlines).lowercased() } else { text = "small" }
    if let s = SIZE_WORDS[text] { return s }
    let n = looseInt(.string(text), 1)
    return n <= 1 ? "small" : n <= 3 ? "medium" : "large"
}

/// _bool_int()
func boolInt(_ v: JSON?) -> Int {
    guard let v else { return 0 }
    if case let .string(s) = v { return ["1", "true", "yes"].contains(s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ? 1 : 0 }
    return v.truthy ? 1 : 0
}

/// _truthy() in core/ledger.py
func truthyValue(_ v: JSON?) -> Bool {
    guard let v else { return false }
    if case let .string(s) = v { return ["1", "true", "yes"].contains(s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }
    return v.truthy
}

/// Python str slicing value[:n] for a timestamp that is text.
func prefix(_ v: JSON, _ n: Int) throws -> String {
    guard case let .string(s) = v else { throw PyValueError("'\(pyStr(v))' is not subscriptable") }
    return String(s.prefix(n))
}

extension Arena {
    func recordChampionHistory(_ cid: JSON, _ data: JSONObject, _ ts: JSON, _ keys: [String]) throws {
        for key in keys {
            if let v = data[key] {
                try db.run("INSERT INTO champion_history (champion_id, key, value, effective_at) VALUES (?, ?, ?, ?)",
                           [cid, .string(key), .string(pyStr(v)), ts])
            }
        }
    }

    func applyEvent(_ ev: JSON) throws {
        let evID = ev.get("event_id") ?? .null
        let device = ev.get("device", "mac")
        let evType = ev.get("event_type") ?? .null
        let tsRaw = ev.get("timestamp") ?? .null
        let ts: JSON = tsRaw.truthy ? tsRaw : .string(nowUTC().iso)
        let rawData = ev.get("data", [:])
        guard rawData.object != nil || !rawData.truthy else { throw PyValueError("event data is not an object") }
        var data = rawData.objectValue
        func g(_ k: String) -> JSON { data[k] ?? .null }
        func g(_ k: String, _ d: JSON) -> JSON { data[k] ?? d }
        let type = evType.string ?? ""

        switch type {
        case "champion_created":
            let cid = g("id", evID)
            try db.run("""
            INSERT OR REPLACE INTO champions (
                id, name, role, mode, is_benched, banked_section,
                weekly_goal, default_duration, color, icon, created_at, is_vitality, rank_preset, parallel_branches,
                end_date
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [cid, g("name", "Untitled Champion"), g("role", "Personal"), g("mode", "ranked"),
                  .int(boolInt(data["is_benched"])), g("banked_section", "life"),
                  .int(looseInt(data["weekly_goal"], 4)),
                  .int(looseInt(data["default_duration"], rules["match"]["default_duration_minutes"].int ?? 25)),
                  g("color", "#C8AA6E"), g("icon", "shield"), ts, .int(boolInt(data["is_vitality"])),
                  .string(rankPreset(data["rank_preset"])), .int(boolInt(data["parallel_branches"])),
                  .string(cleanEndDate(data["end_date"]))])
            let hist: JSONObject = JSONObject([("weekly_goal", .int(looseInt(data["weekly_goal"], 4))),
                                               ("mode", g("mode", "ranked")),
                                               ("is_benched", .int(boolInt(data["is_benched"]))),
                                               ("is_retired", .int(0)),
                                               ("rank_preset", .string(rankPreset(data["rank_preset"]))),
                                               ("end_date", .string(cleanEndDate(data["end_date"])))])
            try recordChampionHistory(cid, hist, ts, TRACKED_CHAMPION_KEYS)

        case "champion_updated":
            let cid = g("id")
            if cid.truthy {
                if cid == "vitality" {
                    data = data.filtered { k, _ in !["is_benched", "is_retired", "mode"].contains(k) }
                }
                var updates: [String] = []
                var params: [JSON] = []
                for key in UPDATABLE_CHAMPION_KEYS {
                    guard var value = data[key] else { continue }
                    if key == "is_benched" || key == "is_retired" || key == "parallel_branches" { value = .int(boolInt(value)) }
                    else if key == "weekly_goal" || key == "default_duration" { value = .int(looseInt(value, 1)) }
                    else if key == "rank_preset" { value = .string(rankPreset(value)) }
                    else if key == "end_date" { value = .string(cleanEndDate(value)) }
                    updates.append("\(key) = ?")
                    params.append(value)
                }
                if !updates.isEmpty {
                    params.append(cid)
                    try db.run("UPDATE champions SET \(updates.joined(separator: ", ")) WHERE id = ?", params)
                    var tracked = JSONObject()
                    for k in TRACKED_CHAMPION_KEYS {
                        if let v = data[k] {
                            tracked[k] = (k == "is_benched" || k == "is_retired") ? .int(boolInt(v))
                                : k == "rank_preset" ? .string(rankPreset(v))
                                : k == "end_date" ? .string(cleanEndDate(v)) : v
                        }
                    }
                    try recordChampionHistory(cid, tracked, ts, TRACKED_CHAMPION_KEYS)
                }
            }

        case "match_started":
            let mid = g("id", evID)
            let planned = data["planned_duration_minutes"] ?? data["planned_minutes"]
            try db.run("""
            INSERT OR REPLACE INTO active_matches (
                id, champion_id, task_id, deadline_id, start_time, planned_minutes, is_warmup, energy, device, created_at,
                stretch, stretch_goal
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [mid, g("champion_id"), g("task_id"), g("deadline_id"), g("start_time", ts),
                  .int(looseInt(planned, rules["match"]["default_duration_minutes"].int ?? 25)),
                  .int(boolInt(data["is_warmup"])), g("energy"), device, ts,
                  .int(boolInt(data["stretch"])), stretchGoal(data["stretch_goal"], rules["rank"]["stretch_goal_max"].int ?? 120)])

        case "match_canceled":
            try endPause(g("id"), at: ts)
            try db.run("DELETE FROM active_matches WHERE id = ?", [g("id")])

        case "match_paused":
            // A second pause while paused changes nothing: the first pause keeps its start.
            if g("id").truthy {
                try db.run("INSERT OR IGNORE INTO match_pauses (match_id) VALUES (?)", [g("id")])
                try db.run("UPDATE match_pauses SET paused_at = ?, pauses = pauses + 1 WHERE match_id = ? AND paused_at IS NULL",
                           [g("at", ts), g("id")])
            }

        case "match_resumed":
            try endPause(g("id"), at: g("at", ts))

        case "match_finished":
            let mid = g("id", evID)
            var start = g("start_time")
            let end = g("end_time", ts)
            var duration = g("duration_minutes")
            if duration.isNull {
                if let s = Timestamps.parse(start), let e = Timestamps.parse(end) {
                    duration = .int(Int(floorDiv(try stampDiff(e, s), 60)))
                } else {
                    duration = .int(0)
                }
            }
            if !start.truthy {
                let minutes = try pyInt(duration)
                // Python cannot go back further than the calendar does (OverflowError); here the
                // sum itself would stop the program, so a length that long is an error first.
                guard abs(minutes) <= 5_000_000_000 else { throw PyValueError("date value out of range") }
                if let e = Timestamps.parse(end) {
                    start = .string(stampISO(e, minusMinutes: minutes, original: end.string ?? ""))
                } else {
                    start = .string(nowUTC().adding(seconds: -minutes * 60).iso)
                }
            }
            let dur = looseInt(duration, 0)
            // Longer than the calendar: an odd line (as Python). Two of them stored would overflow
            // every SUM of minutes and stop the state read.
            guard abs(dur) <= 5_000_000_000 else { throw PyValueError("date value out of range") }
            let outcome = g("outcome").truthy ? pyStr(g("outcome")).lowercased() : "progress"
            try db.run("""
            INSERT OR REPLACE INTO matches (
                id, champion_id, start_time, end_time, duration_minutes, planned_minutes,
                outcome, note, blocker_note, task_id, deadline_id, is_warmup, energy, device,
                lp_earned, is_win, created_at, stretch, stretch_goal, stretch_result
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 0, ?, ?, ?, ?)
            """, [mid, g("champion_id"), start, end, .int(dur), g("planned_minutes"), .string(outcome),
                  g("note", ""), g("blocker_note", ""), g("task_id"), g("deadline_id"),
                  .int(boolInt(data["is_warmup"])), g("energy"), device, ts,
                  .int(boolInt(data["stretch"])), stretchGoal(data["stretch_goal"], rules["rank"]["stretch_goal_max"].int ?? 120),
                  boolInt(data["stretch"]) == 1 ? stretchResult(data["stretch_result"]) : .null])
            try endPause(mid, at: end)
            try db.run("DELETE FROM active_matches WHERE id = ? OR id = ?", [mid, g("start_id")])

        case "task_created":
            if !g("title").truthy, g("capture_text").truthy {
                let champs = try db.rows("SELECT id, name, is_vitality, is_benched FROM champions WHERE is_retired = 0 " +
                                         "ORDER BY is_vitality ASC, is_benched ASC, created_at ASC").map { JSON.object($0) }
                let evStamp = Timestamps.parse(ts) ?? .aware(nowUTC())
                let parsed = parseQuickCapture(pyStr(g("capture_text")), champs, today: toLogicalDay(evStamp))
                data["title"] = parsed["title"].truthy ? parsed["title"] : g("capture_text")
                data["champion_id"] = g("champion_id").truthy ? g("champion_id") : parsed["champion_id"]
                data["due_date"] = g("due_date").truthy ? g("due_date") : parsed["due_date"]
                data["size"] = parsed["size"]
            }
            if !g("champion_id").truthy {
                let row = try db.row("SELECT id FROM champions WHERE is_retired = 0 ORDER BY is_vitality ASC, " +
                                     "is_benched ASC, created_at ASC LIMIT 1")
                data["champion_id"] = row?.v("id") ?? "vitality"
            }
            let tid = g("id", evID)
            try db.run("""
            INSERT OR REPLACE INTO tasks (
                id, champion_id, node_id, title, size, priority,
                due_date, is_done, is_main_quest, physical_action, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?)
            """, [tid, g("champion_id"), g("node_id"), g("title", "New quest"), .string(looseSize(g("size", "small"))),
                  .int(looseInt(data["priority"], 0)), g("due_date"), .int(boolInt(data["is_main_quest"])),
                  g("physical_action", ""), ts])
            if boolInt(data["is_main_quest"]) == 1 {
                try db.run("UPDATE tasks SET is_main_quest = 0 WHERE id != ?", [tid])
            }
            // A step of a deadline (DeadlinePlan.swift). Swift only: Python ignores the field.
            if g("deadline_id").truthy {
                try db.run("INSERT OR REPLACE INTO deadline_steps (task_id, deadline_id, position) VALUES (?, ?, ?)",
                           [tid, g("deadline_id"), .int(g("step").int ?? 0)])
            }

        case "task_updated":
            let tid = g("id")
            if tid.truthy {
                var updates: [String] = []
                var params: [JSON] = []
                for key in UPDATABLE_TASK_KEYS {
                    guard let v = data[key] else { continue }
                    updates.append("\(key) = ?")
                    params.append(key == "is_archived" ? .int(boolInt(v)) : v)
                }
                if !updates.isEmpty {
                    params.append(tid)
                    try db.run("UPDATE tasks SET \(updates.joined(separator: ", ")) WHERE id = ?", params)
                }
            }

        case "main_quest_set":
            let tid = g("id")
            try db.run("UPDATE tasks SET is_main_quest = 0")
            if tid.truthy { try db.run("UPDATE tasks SET is_main_quest = 1 WHERE id = ?", [tid]) }

        case "task_completed":
            let tid = g("id")
            if tid.truthy {
                try db.run("UPDATE tasks SET is_done = 1, done_at = ?, is_main_quest = 0 WHERE id = ?", [g("done_at", ts), tid])
            }

        case "task_reopened":
            try db.run("UPDATE tasks SET is_done = 0, done_at = NULL WHERE id = ?", [g("id")])

        case "care_action_logged":
            let base = try pyInt(g("base_cp", g("cp_earned", 0)).or(.int(0)))
            try db.run("""
            INSERT OR REPLACE INTO care_actions (id, action_type, base_cp, cp_earned, device, created_at)
            VALUES (?, ?, ?, 0, ?, ?)
            """, [g("id", evID), g("action_type", "recall_break_finished"), .int(base), device, g("at", ts)])

        case "shield_granted":
            try db.run("INSERT OR REPLACE INTO shield_grants (id, reason, granted_at) VALUES (?, ?, ?)",
                       [g("id", evID), g("reason", ""), ts])

        case "busy_day_marked":
            if g("date").truthy {
                try db.run("INSERT OR REPLACE INTO busy_days (date, reason, created_at) VALUES (?, ?, ?)",
                           [g("date"), g("reason", ""), ts])
            }

        case "mood_logged":
            // One mood a day: a later one replaces it (undo voids the later one, and replay brings the first back).
            if g("date").truthy, let v = g("value").int, (1...5).contains(v) {
                try db.run("INSERT OR REPLACE INTO moods (date, value, logged_at) VALUES (?, ?, ?)", [g("date"), .int(v), ts])
            }

        case "insider_reading_saved":
            // The Insider (InsiderLog.swift): a reading, kept as it was written.
            if g("id").truthy { try db.run("INSERT OR REPLACE INTO insider_readings (id, created_at, data) VALUES (?, ?, ?)", [g("id"), ts, .string(JSON.object(data).dumps())]) }

        case "big_idea_added":
            if g("id").truthy && g("title").truthy {
                try db.run("""
                INSERT OR IGNORE INTO big_ideas (id, title, why, someday, status, plan, quest_ids, created_at, updated_at)
                VALUES (?, ?, ?, ?, 'open', '[]', '[]', ?, ?)
                """, [g("id"), g("title"), g("why", ""), g("someday", ""), ts, ts])
            }

        case "big_idea_updated":
            var sets: [String] = [], args: [JSON] = []
            for k in ["title", "why", "someday", "status"] where data[k] != nil { sets.append("\(k) = ?"); args.append(.string(pyStr(g(k)))) }
            for k in ["plan", "quest_ids"] where data[k] != nil { sets.append("\(k) = ?"); args.append(.string(g(k).dumps())) }
            if g("id").truthy && !sets.isEmpty {
                try db.run("UPDATE big_ideas SET \(sets.joined(separator: ", ")), updated_at = ? WHERE id = ?", args + [ts, g("id")])
            }

        case "busy_day_removed":
            if g("date").truthy { try db.run("DELETE FROM busy_days WHERE date = ?", [g("date")]) }

        case "tree_node_created":
            try db.run("""
            INSERT OR REPLACE INTO tree_nodes (
                id, champion_id, branch_name, parent_id, title, state, order_index, created_at, done_at, size
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [g("id", evID), g("champion_id"), g("branch_name", "Core"), g("parent_id"), g("title", "New node"),
                  g("state", "ready"), .int(looseInt(data["order_index"], 0)), ts, g("done_at"),
                  .string(nodeSize(data["size"]))])

        case "tree_node_updated":
            let nid = g("id")
            if nid.truthy {
                var updates: [String] = []
                var params: [JSON] = []
                for key in ["state", "done_at", "title", "branch_name", "parent_id", "order_index", "size"] {
                    guard let v = data[key] else { continue }
                    updates.append("\(key) = ?")
                    params.append(key == "size" ? .string(nodeSize(v)) : v)
                }
                if !updates.isEmpty {
                    params.append(nid)
                    try db.run("UPDATE tree_nodes SET \(updates.joined(separator: ", ")) WHERE id = ?", params)
                }
            }

        case "settings_updated":
            for (k, v) in data.pairs {
                let value: String
                switch v {
                case let .string(s): value = s
                case .object, .array: value = v.dumps()
                default: value = pyStr(v)
                }
                try db.run("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES (?, ?, ?)", [.string(k), .string(value), ts])
                try db.run("INSERT INTO settings_history (key, value, effective_at) VALUES (?, ?, ?)", [.string(k), .string(value), ts])
            }

        case "shutdown_note_saved":
            try db.run("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES ('last_shutdown_note', ?, ?)", [g("note", ""), ts])
            try db.run("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES ('last_shutdown_at', ?, ?)", [ts, ts])
            let cp = try pyInt(rules["care_points"].get("shutdown_note", 5))
            try db.run("""
            INSERT OR REPLACE INTO care_actions (id, action_type, base_cp, cp_earned, device, created_at)
            VALUES (?, 'shutdown_note', ?, 0, ?, ?)
            """, [.string("care_shutdown_\(pyStr(evID))"), .int(cp), device, ts])

        case "wish_added":
            try db.run("INSERT OR REPLACE INTO wishes (id, name, price, note, created_at) VALUES (?, ?, ?, ?, ?)",
                       [g("id", evID), g("name", ""), .int(looseInt(data["price"], 1)), g("note", ""), ts])

        case "wish_updated":
            let wid = g("id")
            let sets = ["name", "price", "note"].compactMap { k in data[k].map { (k, $0) } }
            if wid.truthy, !sets.isEmpty {
                try db.run("UPDATE wishes SET \(sets.map { $0.0 + " = ?" }.joined(separator: ", ")) WHERE id = ? AND claimed_at IS NULL",
                           sets.map { $0.1 } + [wid])
            }

        case "wish_removed":
            if g("id").truthy { try db.run("UPDATE wishes SET removed = 1 WHERE id = ?", [g("id")]) }

        case "wish_claimed":
            if g("id").truthy {
                // Two such prices would overflow the Embers sum (as Python).
                guard abs(looseInt(data["price"], 0)) <= 5_000_000_000 else { throw PyValueError("number out of range") }
                try db.run("UPDATE wishes SET claimed_at = ?, claimed_price = ? WHERE id = ? AND claimed_at IS NULL",
                           [ts, .int(looseInt(data["price"], 0)), g("id")])
            }

        case "project_funded":
            // Two such amounts would overflow the Embers sum (as Python).
            guard abs(looseInt(data["amount"], 0)) <= 5_000_000_000 else { throw PyValueError("number out of range") }
            if g("project_id").truthy, looseInt(data["amount"], 0) > 0 {
                try db.run("INSERT OR REPLACE INTO project_funds (id, project_id, amount, created_at) VALUES (?, ?, ?, ?)",
                           [g("id", evID), g("project_id"), .int(looseInt(data["amount"], 0)), ts])
            }

        case "backup_confirmed":
            var day = String(pyStr(g("backup_date").or("")).prefix(10))
            if day.isEmpty || !g("backup_date").truthy {
                day = toLogicalDay(Timestamps.parse(ts) ?? .aware(nowUTC())).iso
            }
            try db.run("INSERT OR REPLACE INTO backup_checks (id, confirmed_at, backup_date, detected) VALUES (?, ?, ?, ?)",
                       [g("id", evID), ts, .string(day), .int(boolInt(data["detected"]))])

        case "deadline_created":
            let est = looseInt(data["estimate_matches"], 6)
            try db.run("""
            INSERT OR REPLACE INTO deadlines (
                id, champion_id, title, due_date, size, estimate_matches, next_action, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, [g("id", evID), g("champion_id"), g("title", ""), g("due_date", ""), g("size", "medium"),
                  .int(est != 0 ? est : 6), g("next_action", ""), ts])

        case "deadline_updated":
            let did = g("id")
            if did.truthy {
                var updates: [String] = []
                var params: [JSON] = []
                for key in ["title", "due_date", "size", "estimate_matches", "next_action", "champion_id"] {
                    guard let v = data[key] else { continue }
                    updates.append("\(key) = ?")
                    params.append(v)
                }
                if !updates.isEmpty {
                    params.append(did)
                    try db.run("UPDATE deadlines SET \(updates.joined(separator: ", ")) WHERE id = ?", params)
                }
            }

        case "deadline_completed":
            if g("id").truthy { try db.run("UPDATE deadlines SET is_done = 1, completed_at = ? WHERE id = ?", [ts, g("id")]) }

        case "clash_started":
            let tsDay: JSON = data["start_date"] == nil ? .string(try prefix(ts, 10)) : .null
            let startDate = data["start_date"] ?? tsDay
            let endDate = g("end_date").truthy ? g("end_date") : startDate
            try db.run("""
            INSERT OR REPLACE INTO clashes (
                id, champion_id, deadline_id, start_date, end_date, is_active, is_victorious, created_at
            ) VALUES (?, ?, ?, ?, ?, 1, 0, ?)
            """, [g("id", evID), g("champion_id"), g("deadline_id"), startDate, endDate, ts])

        case "clash_finished":
            if g("id").truthy {
                try db.run("UPDATE clashes SET is_active = 0, is_victorious = ?, finished_at = ? WHERE id = ?",
                           [.int(boolInt(data["is_victorious"])), ts, g("id")])
            }

        case "checkup_completed":
            try db.run("""
            INSERT OR REPLACE INTO checkups (
                id, week_start, worked_note, blocked_note, change_note, prev_change_helped, main_quest_id,
                main_quest_title, plan_json, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [g("id", evID), data["week_start"] == nil ? .string(try prefix(ts, 10)) : g("week_start"), g("worked_note", ""),
                  g("blocked_note", ""), g("change_note", ""), g("prev_change_helped", ""),
                  g("main_quest_id"), g("main_quest_title", ""), .string(g("champion_plans", []).dumps()), ts])

        case "schedule_week_set", "schedule_day_set":
            let items: [JSON] = type == "schedule_week_set" ? g("days", []).arrayValue : [.object(data)]
            for item in items {
                guard let day = cleanDay(item.truthy ? item : [:]) else { continue }
                if day["type"] == "unset" {
                    try db.run("DELETE FROM schedule_days WHERE date = ?", [day["date"]])
                } else {
                    try db.run("INSERT OR REPLACE INTO schedule_days (date, type, start, end, updated_at) VALUES (?, ?, ?, ?, ?)",
                               [day["date"], day["type"], day["start"], day["end"], ts])
                }
                try db.run("INSERT INTO schedule_history (date, type, start, end, effective_at) VALUES (?, ?, ?, ?, ?)",
                           [day["date"], day["type"], day["start"], day["end"], ts])
            }

        case "changelog_entry":
            try db.run("INSERT OR REPLACE INTO changelog (id, date, rule_name, reason, created_at) VALUES (?, ?, ?, ?, ?)",
                       [g("id", evID), data["date"] == nil ? .string(try prefix(ts, 10)) : g("date"), g("rule_name", ""), g("reason", ""), ts])

        default:
            break
        }

        try db.run("INSERT INTO processed_events (event_id, device, event_type, timestamp) VALUES (?, ?, ?, ?)",
                   [evID, device, evType.truthy ? evType : "unknown", ts])
    }

    /// Ends a match's open pause at `at`: its length joins the paused time.
    func endPause(_ matchID: JSON, at: JSON) throws {
        guard matchID.truthy, let row = try db.row("SELECT paused_at FROM match_pauses WHERE match_id = ?", [matchID]),
              row.v("paused_at").truthy else { return }
        var seconds = 0
        if let a = Timestamps.parse(row.v("paused_at")), let b = Timestamps.parse(at), let d = try? stampDiff(b, a) {
            seconds = max(0, wholeNumber(d.rounded(.down)) ?? 0)
        }
        try db.run("UPDATE match_pauses SET paused_seconds = paused_seconds + ?, paused_at = NULL WHERE match_id = ?",
                   [.int(seconds), matchID])
    }

    /// (e - s).total_seconds() for two parsed timestamps; aware minus naive fails like Python.
    func stampDiff(_ e: Stamp, _ s: Stamp) throws -> Double {
        switch (e, s) {
        case let (.aware(a), .aware(b)): return a - b
        case let (.naive(a), .naive(b)): return a - b
        default: throw PyValueError("can't subtract offset-naive and offset-aware datetimes")
        }
    }

    /// (end - timedelta(minutes=n)).isoformat(), keeping the end's own offset like Python.
    func stampISO(_ e: Stamp, minusMinutes n: Int, original: String) -> String {
        switch e {
        case let .naive(w): return w.adding(minutes: -n).iso
        case let .aware(i):
            let off = Timestamps.offsetSeconds(original) ?? 0
            let wall = i.adding(seconds: -n * 60 + off).utcWall
            return wall.iso + Timestamps.offsetText(off)
        }
    }
}

extension Timestamps {
    /// The UTC offset written in a timestamp, in seconds (nil when it has none).
    public static func offsetSeconds(_ raw: String) -> Int? {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasSuffix("Z") || t.hasSuffix("z") { return 0 }
        guard t.count > 10 else { return nil }
        t = String(t.dropFirst(10))
        guard let i = t.lastIndex(where: { $0 == "+" || $0 == "-" }) else { return nil }
        let sign = t[i] == "-" ? -1 : 1
        let nums = t[t.index(after: i)...].split(separator: ":").map { Int($0) ?? 0 }
        guard let h = nums.first else { return nil }
        var hh = h, mm = nums.count > 1 ? nums[1] : 0
        if nums.count == 1, h > 99 { hh = h / 100; mm = h % 100 }
        let ss = nums.count > 2 ? nums[2] : 0
        return sign * (hh * 3600 + mm * 60 + ss)
    }

    /// "+HH:MM" like Python's isoformat (with ":SS" when the offset has seconds).
    public static func offsetText(_ off: Int) -> String {
        let sign = off < 0 ? "-" : "+"
        let a = abs(off)
        let base = String(format: "%@%02d:%02d", sign, a / 3600, (a % 3600) / 60)
        return a % 60 == 0 ? base : base + String(format: ":%02d", a % 60)
    }
}
