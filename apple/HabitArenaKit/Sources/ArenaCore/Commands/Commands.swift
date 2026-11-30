// Ported from server.py (every POST endpoint the Mac app uses), core/undo.py, core/tree.py
// (node state), core/vitality.py (care), core/deadlines.py (busy days, Clash), core/stats.py
// (submit_checkup) and core/seasons.py (the season change) at commit a39408a.
// One entry point, perform(path, body), with the same paths and bodies as the web API, so a
// SwiftUI button calls the engine exactly the way a web button calls Python, and the command
// parity tool can run one script through both engines.

import Foundation

public struct APIError: Error, CustomStringConvertible {
    public let description: String
    public let status: Int
    public let code: String
    public init(_ message: String, status: Int = 400, code: String = "bad_request") {
        description = message
        self.status = status
        self.code = code
    }
}

/// The settings the Settings screen may change (server.py SETTINGS_KEYS).
let SETTINGS_KEYS: Set<String> = [
    "low_decision_mode", "capacity", "obsidian_vault", "icloud_folder", "focus_mode", "sound",
    "trello_api_key", "trello_token", "trello_list_id", "trello_champion_id", "year_goal", "reduce_motion",
    "day_am_start", "day_am_end", "day_pm_start", "day_pm_end", "day_full_start", "day_full_end",
    "get_ready_minutes", "wind_down_minutes", "travel_minutes", "regular_bedtime",
    "prime_am_start", "prime_am_end", "prime_pm_start", "prime_pm_end",
    "prime_full_start", "prime_full_end", "prime_off_start", "prime_off_end", "tm_reminder",
]

/// Requests that log something become one undoable action (server.py ACTION_KINDS).
let ACTION_KINDS: [String: String] = [
    "/api/champions/update": "champion_changed", "/api/matches/finish": "match", "/api/tasks": "quest_added",
    "/api/tasks/update": "quest_edited", "/api/tasks/complete": "quest_done", "/api/tasks/reopen": "quest_reopened",
    "/api/tasks/archive": "quest_archived", "/api/tasks/main": "main_quest", "/api/care": "care", "/api/care/log": "care",
    "/api/care/rest-day": "rest_day", "/api/nodes/create": "node_added", "/api/nodes/update": "node_state",
    "/api/nodes/edit": "node_edited", "/api/quick-capture": "quest_added", "/api/shutdown": "shutdown_note",
    "/api/checkup/submit": "checkup", "/api/deadlines": "deadline_added", "/api/deadlines/update": "deadline_edited",
    "/api/deadlines/complete": "deadline_done", "/api/busy-days/toggle": "busy_day", "/api/clash/start": "clash_started",
    "/api/clash/finish": "clash_finished", "/api/codex/propose": "rule_proposed", "/api/trello/import": "trello_import",
    "/api/schedule/week": "schedule_week", "/api/schedule/day": "schedule_day", "/api/schedule/apply": "schedule_apply",
    "/api/rest-day/set": "rest_day_set", "/api/rest-day/clear": "rest_day_cleared", "/api/mood": "mood_logged", "/api/deadlines/steps": "deadline_steps",
    "/api/insider/save": "insider_reading", "/api/ideas/add": "big_idea_added", "/api/ideas/update": "big_idea_edited",
    "/api/ideas/plan": "big_idea_planned", "/api/ideas/accept": "big_idea_quests",
    "/api/backup/confirm": "backup_done", "/api/shop/wish": "wish_added", "/api/shop/wish/update": "wish_edited",
    "/api/shop/wish/remove": "wish_removed", "/api/shop/claim": "wish_claimed", "/api/shop/fund": "project_funded",
]

/// Commands that never write the log, so they also work in shadow mode.
let READ_ONLY_COMMANDS: Set<String> = ["/api/schedule/preview"]

/// Request keys that name a thing by its id. A list or a number there would be written into a
/// line first, then refused by the database with a 500 (November 23, 2026), so every command
/// refuses it before it starts. Python: ID_KEYS in server.py.
let ID_KEYS = ["id", "champion_id", "deadline_id", "task_id", "main_quest_id", "start_id", "node_id",
               "clash_id", "action_id", "project_id", "parent_id", "list_id"]

/// The first id key whose value is given but is not text (null is fine: it means none).
func oddIDKey(_ body: JSON) -> String? {
    guard let o = body.object else { return nil }
    return ID_KEYS.first { k in
        guard let v = o[k], !v.isNull else { return false }
        return v.string == nil
    }
}

extension Arena {
    // MARK: - Entry points

    /// do_POST(): run one command and return what the web API returns (with the new state).
    /// Errors are thrown: APIError for the ones the screens show, anything else is a bug.
    public func perform(_ path: String, _ body: JSON = [:]) throws -> JSON {
        guard let handler = route(path) else { throw APIError("Endpoint not found", status: 404, code: "not_found") }
        if let odd = oddIDKey(body) { throw APIError("\(odd) must be text.", status: 400, code: "bad_request") }
        if !canWrite && !READ_ONLY_COMMANDS.contains(path) {
            throw APIError("Read-only: the other app is active.", status: 409, code: "read_only")
        }
        var result: JSON
        if let kind = ACTION_KINDS[path] {
            let (r, ctx) = try userAction(kind) { ctx -> JSON in
                var res = try handler(body)
                if !res.truthy { res = [:] }
                try describeAction(ctx, path, body, res)
                return res
            }
            result = r
            if ctx.events > 0 {
                result["action"] = ctx.info
                result["state"] = try currentAppState()  // includes the new action
            }
        } else {
            result = try handler(body)
            if !result.truthy { result = [:] }
        }
        if !result.has("success") { result["success"] = true }
        if !result.has("state") { result["state"] = try currentAppState() }
        return result
    }

    /// perform() with the HTTP status and error body of do_POST, for the parity tool and the app's toasts.
    public func performResponse(_ path: String, _ body: JSON = [:]) -> (status: Int, body: JSON) {
        do {
            return (200, try perform(path, body))
        } catch let e as APIError {
            return (e.status, ["success": false, "error": .string(e.description), "code": .string(e.code)])
        } catch {
            return (500, ["success": false, "error": .string(String(describing: error)), "code": "server_error"])
        }
    }

    private func route(_ path: String) -> ((JSON) throws -> JSON)? {
        switch path {
        case "/api/champions": return createChampion
        case "/api/champions/update": return updateChampion
        case "/api/matches/start": return startMatch
        case "/api/matches/finish": return finishMatch
        case "/api/matches/cancel": return cancelMatch
        case "/api/matches/pause": return pauseMatch
        case "/api/matches/resume": return resumeMatch
        case "/api/tasks": return createTask
        case "/api/tasks/update": return { b in
            guard b["id"].truthy else { throw APIError("Missing task id") }
            try self.event("task_updated", self.pick(b, ["id", "title", "champion_id", "size", "due_date", "physical_action",
                                                          "priority", "node_id"]))
            return [:]
        }
        case "/api/tasks/complete": return { b in
            guard b["id"].truthy else { throw APIError("Missing task id") }
            try self.event("task_completed", ["id": b["id"], "done_at": .string(self.nowUTC().iso)])
            return [:]
        }
        case "/api/tasks/reopen": return { b in try self.event("task_reopened", ["id": b["id"]]); return [:] }
        case "/api/tasks/archive": return { b in try self.event("task_updated", ["id": b["id"], "is_archived": true]); return [:] }
        case "/api/tasks/main": return { b in try self.event("main_quest_set", ["id": b["id"]]); return [:] }
        case "/api/care", "/api/care/log": return { b in
            try self.checkManualCare(b)
            return ["care_action": try self.logCareAction(b.get("action_type", "recall_break_finished"))]
        }
        case "/api/care/rest-day": return { _ in ["rest_day": try self.acceptOverloadRestDay()] }
        case "/api/overload/dismiss": return { _ in
            try self.rebuildDatabase()  // Python reads the week from get_current_app_state()
            try self.event("settings_updated", ["overload_dismissed_week": .string(self.today.weekStart.iso)])
            return [:]
        }
        case "/api/nodes/create": return createNode
        case "/api/nodes/update": return { b in
            guard b["id"].truthy else { throw APIError("Missing node id") }
            let res = try self.updateNodeState(b["id"], b.get("state", "ready"))
            if !res["success"].truthy {
                throw APIError(res.get("error", "Could not change the node").stringValue, code: res.get("code", "node_error").stringValue)
            }
            return res
        }
        case "/api/nodes/edit": return { b in
            guard b["id"].truthy else { throw APIError("Missing node id") }
            var data = self.pick(b, ["id", "title", "branch_name", "size"])
            if data.has("size") { data["size"] = .string(nodeSize(data["size"])) }
            try self.event("tree_node_updated", data)
            return [:]
        }
        case "/api/quick-capture": return quickCapture
        case "/api/shutdown": return { b in
            let note = pyPrefix(pyStrip(pyStr(b.get("note", ""))), 200)
            if note.isEmpty { throw APIError("Write the first step for tomorrow.", code: "empty") }
            try self.event("shutdown_note_saved", ["note": .string(note)])
            return ["note": .string(note)]
        }
        case "/api/settings": return saveSettings
        case "/api/checkup/submit": return submitCheckup
        case "/api/deadlines": return createDeadline
        case "/api/deadlines/update": return { b in
            guard b["id"].truthy else { throw APIError("Missing deadline id") }
            try self.event("deadline_updated", self.pick(b, ["id", "title", "due_date", "size", "estimate_matches", "next_action"]))
            return [:]
        }
        case "/api/deadlines/complete": return { b in
            if b["id"].truthy { try self.event("deadline_completed", ["id": b["id"]]) }
            return [:]
        }
        case "/api/busy-days/toggle": return { b in
            try self.rebuildDatabase()  // Python reads today from get_current_app_state()
            return try self.toggleBusyDay(b["date"].truthy ? b["date"] : .string(self.today.iso), b.get("reason", ""))
        }
        case "/api/clash/start": return { b in
            let res = try self.startClash(b["deadline_id"], b["champion_id"])
            if !res["success"].truthy { throw APIError(res.get("error", "Could not start Clash").stringValue, code: "clash_error") }
            return res
        }
        case "/api/clash/finish": return { b in try self.finishClash(b["clash_id"], b.get("is_victorious", true).truthy) }
        case "/api/season/transition": return { _ in try self.checkAndApplySeasonTransition() }
        case "/api/season/recap-seen": return { _ in try self.event("settings_updated", ["pending_recap": ""]); return [:] }
        // The one-time "ranks were recalculated" note is read. Not in the log: cache bookkeeping.
        case "/api/rank-recalibration/seen": return { _ in
            try self.db.run("DELETE FROM meta WHERE key = 'rank_recalibration'")
            return [:]
        }
        case "/api/codex/propose": return { b in
            let what = pyStrip(pyStr(b.get("what", "")))
            if what.isEmpty { throw APIError("Write what should change.", code: "empty") }
            try self.event("changelog_entry", [
                "id": .string(newID("rule")), "date": .string(self.today.iso),
                "rule_name": .string(pyPrefix("\(pyStr(b.get("chapter_title", "Codex"))): \(what)", 200)),
                "reason": .string(pyPrefix(pyStrip(pyStr(b.get("why", ""))), 400)),
            ])
            return [:]
        }
        case "/api/backups/create": return { _ in var r = try self.createBackup(); r["backups"] = self.listBackups(); return r }
        case "/api/backups/restore": return { b in
            var r = try self.restoreBackup(fileName: pyStr(b.get("file_name", "")))
            r["backups"] = self.listBackups()
            return r
        }
        case "/api/trello/import": return trelloImport
        case "/api/sync/pull": return { _ in try self.syncDeviceEvents() }
        case "/api/sync/export": return { _ in try self.exportSummary() }
        case "/api/backup/confirm": return backupConfirm
        case "/api/backup/snooze": return { _ in
            let days = try pyInt(self.rules["backup"]["time_machine"].get("snooze_days", 7))
            let until = (self.today + days).iso
            try self.event("settings_updated", ["tm_reminder_snooze_until": .string(until)])
            return ["snoozed_until": .string(until)]
        }
        case "/api/actions/undo": return { b in ["action": try self.setUndone(b["action_id"], undo: true)] }
        case "/api/actions/redo": return { b in ["action": try self.setUndone(b["action_id"], undo: false)] }
        case "/api/schedule/week": return { b in
            let days = b["days"].arrayValue.filter { $0.object != nil }.compactMap(cleanDay)
            if days.isEmpty { throw APIError("Pick a shift for at least one day.", code: "schedule_empty") }
            let ws: JSON = b["week_start"].truthy ? b["week_start"] : .string(days.map { $0["date"].stringValue }.min() ?? "")
            try self.event("schedule_week_set", ["week_start": ws, "days": .array(days)])
            return ["week_start": ws, "days": .array(days)]
        }
        case "/api/schedule/day": return { b in
            guard let day = cleanDay(b) else { throw APIError("Pick a date and a shift.", code: "schedule_empty") }
            try self.event("schedule_day_set", day)
            return day
        }
        case "/api/schedule/apply": return scheduleApply
        case "/api/rest-day/set": return setRestDay
        case "/api/rest-day/clear": return clearRestDay
        case "/api/mood": return logMood
        case "/api/deadlines/steps": return deadlineSteps
        case "/api/insider/save": return saveInsiderReading
        case "/api/ideas/add": return addBigIdea
        case "/api/ideas/update": return updateBigIdea
        case "/api/ideas/plan": return planBigIdea
        case "/api/ideas/accept": return acceptBigIdeaSteps
        case "/api/schedule/preview": return { b in
            let changes = b["days"].arrayValue.filter { $0.object != nil }.compactMap(cleanDay)
            var data = try self.schedule(b["week_start"].truthy ? pyStr(b["week_start"]) : nil, overrides: changes)
            data["state"] = .null  // a preview never changes the app state
            return data
        }
        case "/api/shop/wish": return { b in
            var w = try self.cleanWishAPI(b)
            w["id"] = .string(newID("wish"))
            try self.event("wish_added", w)
            return ["wish": w, "shop": try self.shop()]
        }
        case "/api/shop/wish/update": return { b in
            let wish = try self.openWish(b["id"])
            let changes = try self.cleanWishAPI(b, partial: true)
            if changes.truthy {
                var d: JSON = ["id": wish["id"]]
                for (k, v) in changes.objectValue.pairs { d[k] = v }
                try self.event("wish_updated", d)
            }
            var merged = wish
            for (k, v) in changes.objectValue.pairs { merged[k] = v }
            return ["wish": merged, "shop": try self.shop()]
        }
        case "/api/shop/wish/remove": return { b in
            let wish = try self.openWish(b["id"])
            try self.event("wish_removed", ["id": wish["id"]])
            return ["wish": wish, "shop": try self.shop()]
        }
        case "/api/shop/claim": return { b in
            let wish = try self.openWish(b["id"])
            let shop = try self.shop()
            let balance = shop["embers"]["balance"], price = wish["price"]
            if (balance.int ?? 0) < (price.int ?? 0) {
                throw APIError("You need \((price.int ?? 0) - (balance.int ?? 0)) more Embers.", code: "not_enough_embers")
            }
            try self.event("wish_claimed", ["id": wish["id"], "price": price])
            return ["wish": wish, "shop": try self.shop(), "balance_before": balance]
        }
        case "/api/shop/fund": return fundProject
        default: return nil
        }
    }

    /// {k: v for k, v in body.items() if k in keys}: the body's own order.
    func pick(_ b: JSON, _ keys: [String]) -> JSON {
        .object(b.objectValue.filtered { k, _ in keys.contains(k) })
    }

    /// _focus(): macOS Focus follows matches only when the user turned that on.
    func focus(_ enabled: Bool) throws {
        let v = try db.row("SELECT value FROM settings WHERE key = 'focus_mode'")?.v("value")
        if let v, pyStr(v).lowercased() == "true" { hooks.focus?(enabled) }
    }

    // MARK: - Words for today's list (_describe_action)

    func lookup(_ table: String, _ column: String, _ id: JSON) throws -> JSON {
        guard id.truthy else { return .null }
        return try db.row("SELECT \(column) FROM \(table) WHERE id = ?", [id])?.v(column) ?? .null
    }

    /// Titles and names as they were at that moment.
    func describeAction(_ ctx: ActionContext, _ path: String, _ body: JSON, _ result: JSON) throws {
        var v = ctx.vars
        func set(_ k: String, _ x: JSON) { v[k] = x }
        let kind = ctx.kind
        if kind == "match" {
            let vic = result["victory"]
            set("champion", vic["champion_name"]); set("outcome", vic["outcome"]); set("lp", vic["lp_earned"])
        } else if kind == "quest_added" && result["task"].truthy {
            set("title", result["task"]["title"])
        } else if kind.hasPrefix("quest_") || kind == "main_quest" {
            set("title", body["title"].truthy ? body["title"] : try lookup("tasks", "title", body["id"]))
        } else if kind == "care" {
            let care = result["care_action"]
            set("type", care["action_type"].truthy ? care["action_type"] : body["action_type"]); set("cp", care["cp_awarded"])
        } else if ["node_added", "node_state", "node_edited"].contains(kind) {
            set("title", body["title"].truthy ? body["title"] : try lookup("tree_nodes", "title", body["id"]))
            set("state", body["state"])
        } else if ["deadline_added", "deadline_edited", "deadline_done"].contains(kind) {
            set("title", body["title"].truthy ? body["title"] : try lookup("deadlines", "title", body["id"]))
        } else if kind == "backup_done" {
            set("n", result.get("reward", 0))
        } else if kind == "project_funded" {
            set("name", result["project"]["name"]); set("n", result["amount"])
        } else if kind.hasPrefix("wish_") {
            let w = result["wish"]
            set("name", w["name"].truthy ? w["name"] : body["name"].truthy ? body["name"] : try lookup("wishes", "name", body["id"]))
            set("price", w["price"])
        } else if kind == "busy_day" {
            set("date", result["date"]); set("reason", result["reason"])
            if result["is_busy"] == .bool(false) { ctx.kind = "busy_day_off" }
        } else if kind == "clash_started" {
            set("title", try lookup("deadlines", "title", body["deadline_id"]))
        } else if kind == "clash_finished" {
            let did = try lookup("clashes", "deadline_id", body["clash_id"])
            set("title", try lookup("deadlines", "title", did)); set("victory", .bool(body.get("is_victorious", true).truthy))
        } else if kind == "champion_changed" {
            set("name", body["name"].truthy ? body["name"] : try lookup("champions", "name", body["id"]))
            if body["is_retired"] == .bool(true) { ctx.kind = "champion_retired" }
            else if body["is_benched"] == .bool(true) { ctx.kind = "champion_benched" }
            else if body["is_benched"] == .bool(false) { ctx.kind = "champion_activated" }
        } else if kind == "rule_proposed" {
            set("title", .string(pyPrefix(pyStr(body.get("what", "")), 80)))
        } else if kind == "trello_import" {
            set("n", result.get("imported_count", 0))
        } else if kind == "schedule_week" {
            set("date", result["week_start"]); set("n", .int(result["days"].arrayValue.count))
        } else if kind == "schedule_day" {
            set("date", result["date"]); set("type", result["type"])
        } else if kind == "rest_day_set" || kind == "rest_day_cleared" {
            set("date", result["date"])
        } else if kind == "deadline_steps" {
            set("title", result["title"]); set("n", .int(result["tasks"].arrayValue.count))
        } else if kind.hasPrefix("big_idea_") {
            set("title", body["title"].truthy ? body["title"] : try lookup("big_ideas", "title", body["id"]))
            if kind == "big_idea_quests" { set("n", .int(result["tasks"].arrayValue.count)) }
            if kind == "big_idea_edited" && body["status"].truthy { set("status", body["status"]) }
        } else if kind == "mood_logged" {
            set("date", result["date"]); set("value", result["value"])
        } else if kind == "schedule_apply" {
            let marked = result["marked"].arrayValue
            set("n", .int(marked.count))
            set("date", marked.count == 1 ? marked[0]["date"] : .null)
            set("reason", marked.count == 1 ? marked[0]["reason"] : .null)
            if marked.count == 1 { ctx.kind = "schedule_apply_one" }
        }
        ctx.vars = v.filtered { _, x in !x.isNull }
    }

    // MARK: - Champions

    func activeChampionCount() throws -> Int {
        try db.scalar("SELECT COUNT(*) AS n FROM champions WHERE is_benched = 0 AND is_vitality = 0 AND is_retired = 0").int ?? 0
    }

    func createChampion(_ b: JSON) throws -> JSON {
        let name = pyStrip(pyStr(b.get("name", "")))
        if name.isEmpty { throw APIError("Give the Champion a name.", code: "name_required") }
        let active = try activeChampionCount()
        var benched = b.get("is_benched", false).truthy
        var auto = false
        if !benched && active >= (rules.limits["max_active_champions"].int ?? 5) {
            benched = true  // section 4d: extra Champions go to the Bench
            auto = true
        }
        let cid: JSON = b["id"].truthy ? b["id"] : .string(newID("c"))
        var data: JSON = [
            "id": cid, "name": .string(pyPrefix(name, 40)), "role": b.get("role", "Personal"), "mode": "ranked",
            "is_benched": .bool(benched), "banked_section": b.get("banked_section", "life"),
            "weekly_goal": .int(max(1, min(21, try pyInt(b.get("weekly_goal", 4))))),
            "default_duration": .int(max(10, min(120, try pyInt(b.get("default_duration", rules.match["default_duration_minutes"]))))),
            "color": b.get("color", "#C8AA6E"), "icon": b.get("icon", "shield"), "is_vitality": false,
        ]
        if b.has("rank_preset") { data["rank_preset"] = .string(rankPreset(b["rank_preset"])) }  // rank revamp
        if b.has("parallel_branches") { data["parallel_branches"] = .bool(b["parallel_branches"].truthy) }  // several books at once
        // A horizon: the Target End Date (Horizon.swift), on or after today.
        if b.has("end_date") { data["end_date"] = .string(try validEndDate(b["end_date"], start: toLogicalDay(nowUTC()))) }
        try event("champion_created", data)
        return ["champion": data, "auto_benched": .bool(auto)]
    }

    func updateChampion(_ b: JSON) throws -> JSON {
        let cid = b["id"]
        guard cid.truthy else { throw APIError("Missing champion id") }
        if b["is_benched"] == .bool(false) || b["is_retired"] == .bool(false) {
            let row = try db.row("SELECT is_benched, is_retired FROM champions WHERE id = ?", [cid])
            let active = try activeChampionCount()
            if let row, row.v("is_benched").truthy || row.v("is_retired").truthy,
               active >= (rules.limits["max_active_champions"].int ?? 5) {
                throw APIError("Limit reached: 5 active Champions. Bench one first.", code: "max_active")
            }
        }
        var data = pick(b, ["id", "name", "role", "icon", "color", "mode", "is_benched", "weekly_goal",
                            "default_duration", "is_retired", "banked_section", "rank_preset", "parallel_branches",
                            "end_date"])
        if data.has("rank_preset") { data["rank_preset"] = .string(rankPreset(data["rank_preset"])) }
        if data.has("end_date") {
            let row = try db.row("SELECT created_at FROM champions WHERE id = ?", [cid])
            let start = row.flatMap { createdDay($0.v("created_at")) } ?? toLogicalDay(nowUTC())
            data["end_date"] = .string(try validEndDate(data["end_date"], start: start))
        }
        try event("champion_updated", data)
        return [:]
    }

    // MARK: - Matches

    func champion(in state: JSON, _ cid: JSON) -> JSON? {
        state["champions"].arrayValue.first { $0["id"] == cid }
    }

    func startMatch(_ b: JSON) throws -> JSON {
        let state = try currentAppState()
        if state["active_match"].truthy { throw APIError("A match is already running.", code: "match_running") }
        let cid = b["champion_id"]
        guard let champ = champion(in: state, cid), cid.truthy, !champ["is_vitality"].truthy else {
            throw APIError("Pick a Champion first.", code: "champion_required")
        }
        let warmup = b["is_warmup"].truthy
        let energy = b["energy"]
        let planned: Int
        if warmup { planned = try pyInt(rules.match["warmup_minutes"]) }
        else if b["planned_minutes"].truthy { planned = try pyInt(b["planned_minutes"]) }
        else { planned = matchMinutes(champ["default_duration"].int, energy.string) }
        // Rank revamp: a stretch goal set at the start counts the match x1.25, hit or missed.
        let stretch = b["stretch"].truthy && !warmup
        let goal = stretchGoal(b["stretch_goal"].truthy ? b["stretch_goal"] : .string(""), rules["rank"]["stretch_goal_max"].int ?? 120)
        if stretch && goal.isNull { throw APIError("Write the stretch goal first.", code: "stretch_goal_required") }
        let mid = newID("m")
        var started: JSON = [
            "id": .string(mid), "champion_id": cid, "task_id": b["task_id"], "deadline_id": b["deadline_id"],
            "start_time": .string(nowUTC().iso), "planned_duration_minutes": .int(max(1, min(180, planned))),
            "is_warmup": .bool(warmup), "energy": energy,
        ]
        if stretch { started["stretch"] = true; started["stretch_goal"] = goal }
        try event("match_started", started)
        try focus(true)
        return ["match_id": .string(mid)]
    }

    func cancelMatch(_ b: JSON) throws -> JSON {
        let state = try currentAppState()
        let active = state["active_match"]
        if !active.truthy { return [:] }
        let elapsedMin = floorDiv(active["elapsed_seconds"].int ?? 0, 60)
        if elapsedMin >= (rules.match["min_win_minutes"].int ?? 10) {
            // 10 minutes or more is a win even when ended early (glossary: Win).
            throw APIError("This match already counts. Pick an outcome to finish it.", code: "counts_as_win")
        }
        try event("match_canceled", ["id": active["id"], "elapsed_minutes": .int(elapsedMin)])
        try focus(false)
        return ["canceled": true, "elapsed_minutes": .int(elapsedMin)]
    }

    /// Pause the running match: its clock stops until resume. Paused time is never match time.
    func pauseMatch(_ b: JSON) throws -> JSON {
        let active = try currentAppState()["active_match"]
        guard active.truthy else { throw APIError("No match is running.", code: "no_match") }
        if active["paused"].truthy { return ["paused": true] }
        try event("match_paused", ["id": active["id"], "at": .string(nowUTC().iso)])
        try focus(false)   // the Mac's Focus mode is for play, not for the thing you stepped away for
        return ["paused": true]
    }

    func resumeMatch(_ b: JSON) throws -> JSON {
        let active = try currentAppState()["active_match"]
        guard active.truthy else { throw APIError("No match is running.", code: "no_match") }
        if !active["paused"].truthy { return ["paused": false] }
        try event("match_resumed", ["id": active["id"], "at": .string(nowUTC().iso)])
        try focus(true)
        return ["paused": false]
    }

    func finishMatch(_ b: JSON) throws -> JSON {
        let before = try currentAppState()
        let active = before["active_match"]
        var outcome = pyStr(b.get("outcome", "progress")).lowercased()
        if !["shipped", "progress", "stuck"].contains(outcome) { outcome = "progress" }
        let completeTask = b["complete_task"].truthy
        if completeTask { outcome = "shipped" }  // section 4m: marking the linked quest done counts as Shipped

        let cid: JSON
        var data: JSON
        if active.truthy {
            cid = active["champion_id"]
            let elapsed = floorDiv(max(0, active["elapsed_seconds"].int ?? 0), 60)
            let duration = min(try pyInt(active["planned_minutes"]), elapsed)
            data = ["id": active["id"], "champion_id": cid, "start_time": active["start_time"],
                    "end_time": .string(nowUTC().iso), "duration_minutes": .int(duration),
                    "planned_minutes": active["planned_minutes"], "task_id": active["task_id"],
                    "deadline_id": active["deadline_id"], "is_warmup": active["is_warmup"]]
            // Only a paused match writes this, so a match without a pause reads exactly as before.
            let pausedSeconds = max(0, active["paused_seconds"].int ?? 0)
            if pausedSeconds > 0 { data["paused_minutes"] = .int(floorDiv(pausedSeconds, 60)) }
            if active["stretch"].truthy {
                let result = pyStr(b["stretch_result"].truthy ? b["stretch_result"] : .string("")).lowercased()
                data["stretch"] = true
                data["stretch_goal"] = active["stretch_goal"]
                data["stretch_result"] = .string(["hit", "missed"].contains(result) ? result : "missed")
            }
        } else {
            // Direct log (older clients and the menu bar): a finished match with a length.
            cid = b["champion_id"]
            guard champion(in: before, cid) != nil else { throw APIError("No match is running.", code: "no_match") }
            let duration = max(0, try pyInt(b.get("duration_minutes", rules.match["default_duration_minutes"])))
            let start: String
            if let s = Timestamps.parse(b["start_time"]) { start = stampISO(s, minusMinutes: 0, original: pyStrip(pyStr(b["start_time"]))) }
            else { start = nowUTC().iso }
            data = ["id": .string(newID("m")), "champion_id": cid, "start_time": .string(start),
                    "end_time": .string(nowUTC().iso), "duration_minutes": .int(duration), "planned_minutes": .int(duration),
                    "task_id": b["task_id"]]
        }
        data["outcome"] = .string(outcome)
        data["note"] = .string(pyPrefix(pyStr(b.get("note", "")), 500))
        data["blocker_note"] = .string(outcome == "stuck" ? pyPrefix(pyStr(b.get("blocker_note", "")), 300) : "")
        try event("match_finished", data)
        if completeTask, data["task_id"].truthy {
            try event("task_completed", ["id": data["task_id"], "done_at": .string(nowUTC().iso)])
        }
        try focus(false)

        let after = try currentAppState()
        var victory = try computeVictory(before, after, data["id"], cid)
        if outcome == "shipped" && victory["is_win"].truthy {
            let champ = champion(in: after, cid) ?? [:]
            let note = data["note"].stringValue.isEmpty ? pyStr(b.get("task_title", "").or("")) : data["note"].stringValue
            victory["banked_exported"] = .bool(try exportMatchToBanked(
                path: try bankedPath(), champion: pyStr(champ.get("name", "Champion")),
                section: pyStr(champ.get("banked_section", "life")), outcome: outcome, note: note,
                lp: victory["lp_earned"].int ?? 0))
        }
        return ["match": data, "victory": victory, "state": after]
    }

    func bankedPath() throws -> String {
        let row = try db.row("SELECT value FROM settings WHERE key = 'obsidian_vault'")
        let v = pyStrip(row?.v("value").stringValue ?? "")
        if !v.isEmpty {
            return URL(fileURLWithPath: (v as NSString).expandingTildeInPath).appendingPathComponent("Banked.md").path
        }
        return try folders.ensure(folders.data).appendingPathComponent("Banked.md").path
    }

    /// _victory(): what changed, for the Victory screen.
    func computeVictory(_ before: JSON, _ after: JSON, _ matchID: JSON, _ cid: JSON) throws -> JSON {
        let b = champion(in: before, cid) ?? [:], a = champion(in: after, cid) ?? [:]
        let m = try db.row("SELECT * FROM matches WHERE id = ?", [matchID])
        let bonus = try db.rows("SELECT source, points FROM lp_ledger WHERE ref_id = ? AND source != 'match'", [matchID])
            .map { JSON.object($0) }
        // Rank revamp: Embers follow reward points, not rank LP.
        let reward = try db.row("SELECT COALESCE(SUM(reward_points), 0) AS p FROM lp_ledger WHERE ref_id = ?", [matchID])?.v("p").int ?? 0
        let breakdown: JSON = m.map { (try? JSON.parse($0.v("lp_breakdown").truthy ? $0.v("lp_breakdown").stringValue : "{}")) ?? [:] } ?? [:]
        let rb = b.get("rank") ?? rankProgress(0), ra = a.get("rank") ?? rankProgress(0)
        let tierUp = (ra["tier_index"].int ?? 0) > (rb["tier_index"].int ?? 0)
        let divUp = !tierUp && ra.get("division") != rb.get("division")
        let apexUp = ra["is_apex"].truthy && !rb["is_apex"].truthy
        var marksGained = 0
        if !tierUp && !divUp { marksGained = max(0, (ra["marks"].int ?? 0) - (rb["marks"].int ?? 0)) }
        let anim = apexUp ? "apex_promo" : tierUp ? "tier_promo" : divUp ? "division_promo"
            : marksGained > 0 ? "mark_fill" : (m?.v("lp_earned").truthy ?? false) ? "lp_only" : "none"
        let lpTotal = (a.get("season_lp", 0).int ?? 0) - (b.get("season_lp", 0).int ?? 0)
        return [
            "match_id": matchID, "champion_id": cid, "champion_name": a.get("name") ?? .null,
            "champion_color": a.get("color") ?? .null, "is_win": .bool(m?.v("is_win").truthy ?? false),
            "duration_minutes": m?.v("duration_minutes") ?? 0, "outcome": m?.v("outcome") ?? .null,
            "lp_earned": .int(lpTotal), "reward_points": .int(reward), "match_lp": m?.v("lp_earned") ?? 0, "breakdown": breakdown,
            "bonuses": .array(bonus), "guard": m?.v("guard") ?? .null,
            "prev_rank": rb, "new_rank": ra, "prev_lp": b.get("season_lp", 0), "new_lp": a.get("season_lp", 0),
            "marks_before": rb["marks"], "marks_after": ra["marks"], "marks_gained": .int(marksGained),
            "is_promoted": .bool(tierUp || divUp || apexUp), "is_tier_promotion": .bool(tierUp),
            "is_apex_promotion": .bool(apexUp), "animation_type": .string(anim),
            "weekly_before": b.get("weekly") ?? .null, "weekly_after": a.get("weekly") ?? .null,
            "weekly_streak": a.get("weekly_streak") ?? .null,
            "daily_streak_before": before["daily_streak"]["current"], "daily_streak_after": after["daily_streak"]["current"],
            "placements_left": a.get("placements_left", 0),
            "suggest_long_break": .bool((after["matches_in_row"].int ?? 0) >= (rules.match["long_break_threshold_matches"].int ?? 3)),
        ]
    }

    // MARK: - Quests

    func createTask(_ b: JSON) throws -> JSON {
        let title = pyStrip(pyStr(b.get("title", "")))
        if title.isEmpty { throw APIError("Give the quest a title.", code: "title_required") }
        let data: JSON = [
            "id": .string(newID("t")), "champion_id": b["champion_id"], "title": .string(pyPrefix(title, 140)),
            "size": b.get("size", "small"), "is_main_quest": .bool(b["is_main_quest"].truthy),
            "physical_action": .string(pyPrefix(pyStr(b.get("physical_action", "")), 200)),
            "due_date": b["due_date"].truthy ? b["due_date"] : .null, "node_id": b["node_id"],
        ]
        try event("task_created", data)
        return ["task": data]
    }

    func quickCapture(_ b: JSON) throws -> JSON {
        let text = pyStrip(pyStr(b.get("text", "")))
        if text.isEmpty { throw APIError("Type a quest first.", code: "empty") }
        let state = try currentAppState()
        let parsed = parseQuickCapture(text, state["champions"].arrayValue)
        if !parsed["title"].truthy { throw APIError("Type a quest first.", code: "empty") }
        let data: JSON = [
            "id": .string(newID("t")), "champion_id": b["champion_id"].truthy ? b["champion_id"] : parsed["champion_id"],
            "title": parsed["title"], "size": parsed["size"], "due_date": parsed["due_date"],
            "is_main_quest": .bool(b["is_main_quest"].truthy || parsed["is_main_quest"].truthy),
        ]
        try event("task_created", data)
        return ["task": data, "parsed": parsed]
    }

    // MARK: - Care (core/vitality.py)

    /// log_care_action(): the ledger decides the CP (daily cap 60).
    /// What the care-log command says for a care action that counts by itself (core/vitality.py).
    static let careAutomatic: [String: String] = [
        "recall_break_finished": "A recall break counts when you finish a break in the app.",
        "planned_rest_day": "A planned rest day counts by itself on the day. Mark it on the Schedule page.",
        "shutdown_note": "The shutdown note counts when you save it.",
        "weekly_checkup": "The Weekly Checkup counts when you finish it.",
    ]
    static let careUnknown = "Unknown care action. Log a workout or run, a meal, time outside or with people, or sleep in your window."

    /// manual_care_type() (core/vitality.py, November 25, 2026): the care-log command takes the
    /// care you log by hand (rules.json care_manual, or one of its words in care_aliases) and the
    /// recall break that the break screen's Done sends (source "break"). The others count by
    /// themselves ("care_automatic"); anything else is "care_unknown".
    func checkManualCare(_ b: JSON) throws {
        guard let kind = b.get("action_type", "recall_break_finished").string else {
            throw APIError(Self.careUnknown, code: "care_unknown")
        }
        let key = rules.get("care_aliases", [:])[kind].string ?? kind
        if rules.get("care_manual", []).arrayValue.contains(where: { $0.string == key }) { return }
        if key == "recall_break_finished" && b["source"].string == "break" { return }
        if rules["care_points"].has(key) { throw APIError(Self.careAutomatic[key] ?? Self.careUnknown, code: "care_automatic") }
        throw APIError(Self.careUnknown, code: "care_unknown")
    }

    func logCareAction(_ requested: JSON) throws -> JSON {
        var type = requested
        let known = (requested.string.map { rules["care_points"].has($0) || rules.get("care_aliases", [:]).has($0) }) ?? false
        if !known { type = "recall_break_finished" }
        let careID = newID("care")
        try appendEvent(createEvent("care_action_logged", ["id": .string(careID), "action_type": type]))
        try rebuildDatabase()
        let awarded = try db.row("SELECT cp_earned FROM care_actions WHERE id = ?", [.string(careID)])?.v("cp_earned").int ?? 0
        let total = try db.scalar("SELECT COALESCE(SUM(points), 0) AS p FROM lp_ledger WHERE champion_id = 'vitality' AND local_day = ?",
                                  [.string(today.iso)]).int ?? 0
        return ["success": true, "id": .string(careID), "action_type": type, "cp_awarded": .int(awarded),
                "total_today_cp": .int(total), "cap_reached": .bool(total >= (rules.limits["max_daily_cp"].int ?? 60))]
    }

    /// accept_overload_rest_day(): +10 CP, one free shield, and the card hides for the week.
    /// accept_overload_rest_day(): a free shield; the app opens the rest-day picker. The rest day's
    /// CP comes on the day itself (refreshAutoRestDays): since November 25, 2026 a tap no longer
    /// gives rest-day CP, so one rest day cannot count twice.
    func acceptOverloadRestDay() throws -> JSON {
        let t = today
        try appendEvent(createEvent("shield_granted", ["id": .string(newID("shield")), "reason": "overload_rest_day"]))
        try appendEvent(createEvent("settings_updated", ["overload_dismissed_week": .string(t.weekStart.iso)]))
        try rebuildDatabase()
        return ["success": true, "shield_granted": true, "date": .string(t.iso)]
    }

    // MARK: - Skill tree (core/tree.py)

    func createNode(_ b: JSON) throws -> JSON {
        let cid = b["champion_id"]
        let title = pyStrip(pyStr(b.get("title", "")))
        var branch = pyStrip(pyStr(b.get("branch_name", "")))
        if branch.isEmpty { branch = "Core" }
        if !cid.truthy || title.isEmpty { throw APIError("A node needs a title.", code: "title_required") }
        let branches = Set(try db.rows("SELECT DISTINCT branch_name FROM tree_nodes WHERE champion_id = ?", [cid]).map { pyStr($0.v("branch_name")) })
        let maxB = rules["tree"]["max_branches"].int ?? 5
        if !branches.contains(branch) && branches.count >= maxB {
            throw APIError("A tree has at most \(maxB) branches.", code: "max_branches")
        }
        let last = try db.row("""
            SELECT id, order_index, state FROM tree_nodes WHERE champion_id = ? AND branch_name = ?
            ORDER BY order_index DESC LIMIT 1
            """, [cid, .string(branch)])
        // The first node of a branch is ready; later nodes unlock when the one before is done.
        let state = (last == nil || last?.v("state") == "done") ? "ready" : "locked"
        let nid = newID("node")
        var data: JSON = [
            "id": .string(nid), "champion_id": cid, "branch_name": .string(pyPrefix(branch, 40)),
            "parent_id": last?.v("id") ?? .null, "title": .string(pyPrefix(title, 80)), "state": .string(state),
            "order_index": .int(last.map { ($0.v("order_index").int ?? 0) + 1 } ?? 0),
        ]
        if b.has("size") { data["size"] = .string(nodeSize(b["size"])) }  // rank revamp: bonus by size
        try event("tree_node_created", data)
        return ["node_id": .string(nid)]
    }

    /// wip_blocker() in core/tree.py. Section 4g: 1 node In Progress across Champions. A Champion
    /// with parallel_branches (several books at once) has one per branch instead, and its nodes
    /// never block the others. A retired Champion's node never blocks.
    func wipBlocker(_ node: Row) throws -> (String, String)? {
        let par = try db.row("SELECT parallel_branches FROM champions WHERE id = ?", [node.v("champion_id")])
        if let par, par.v("parallel_branches").truthy {
            let r = try db.row("""
                SELECT n.id, n.title FROM tree_nodes n
                                    WHERE n.state = 'in_progress' AND n.champion_id = ? AND n.branch_name = ?
                                    ORDER BY n.created_at, n.id LIMIT 1
                """, [node.v("champion_id"), node.v("branch_name")])
            return r.map { ("wip_branch", pyStr($0.v("title"))) }
        }
        let r = try db.row("""
            SELECT n.id, n.title FROM tree_nodes n JOIN champions c ON c.id = n.champion_id
                         WHERE n.state = 'in_progress' AND c.parallel_branches = 0 AND c.is_retired = 0
                         ORDER BY n.created_at, n.id LIMIT 1
            """)
        return r.map { ("wip_limit", pyStr($0.v("title"))) }
    }

    /// update_node_state(): one node in progress at a time; Done unlocks the next node.
    func updateNodeState(_ nodeID: JSON, _ newState: JSON) throws -> JSON {
        guard let st = newState.string, ["locked", "ready", "in_progress", "done"].contains(st) else {
            return ["success": false, "error": "Unknown state"]
        }
        guard let node = try db.row("SELECT * FROM tree_nodes WHERE id = ?", [nodeID]) else {
            return ["success": false, "error": "Node not found"]
        }
        let prev = node.v("state")
        if st == "in_progress" && prev != "in_progress", let (code, title) = try wipBlocker(node) {
            return ["success": false, "error": .string("WIP limit reached: Node: \(title) is already in progress"),
                    "code": .string(code)]
        }
        let nowISO = nowUTC().iso
        var lp: JSON = 0
        var unlocked: [JSON] = []
        var data: JSON = ["id": nodeID, "champion_id": node.v("champion_id"), "state": .string(st)]
        if st == "done" { data["done_at"] = node.v("done_at").truthy ? node.v("done_at") : .string(nowISO) }
        try appendEvent(createEvent("tree_node_updated", data))
        if st == "done" && prev != "done" {
            lp = .int(nodeBonus(node.v("size").string))   // by size (rank revamp)
            var children = try db.rows("SELECT id FROM tree_nodes WHERE parent_id = ? AND state = 'locked'", [nodeID])
            if children.isEmpty && node.v("parent_id").isNull {
                // No explicit child: unlock the next locked node in the same branch.
                children = try db.rows("""
                    SELECT id FROM tree_nodes WHERE champion_id = ? AND branch_name = ? AND state = 'locked'
                    AND order_index > ? ORDER BY order_index ASC LIMIT 1
                    """, [node.v("champion_id"), node.v("branch_name"), node.v("order_index")])
            }
            for c in children {
                unlocked.append(c.v("id"))
                try appendEvent(createEvent("tree_node_updated", ["id": c.v("id"), "champion_id": node.v("champion_id"), "state": "ready"]))
            }
        }
        try rebuildDatabase()
        return ["success": true, "new_state": .string(st), "lp_awarded": lp, "unlocked_node_ids": .array(unlocked)]
    }

    // MARK: - Settings and the Weekly Checkup

    func saveSettings(_ b: JSON) throws -> JSON {
        var clean = JSONObject()
        for (k, v) in b.objectValue.pairs where SETTINGS_KEYS.contains(k) {
            switch v {
            case let .string(s): clean[k] = .string(s)
            case .object, .array: clean[k] = .string(v.dumps())
            case let .bool(x): clean[k] = .string(x ? "true" : "false")
            default: clean[k] = .string(pyStr(v))
            }
        }
        if clean.isEmpty { throw APIError("Nothing to save.", code: "empty") }
        try event("settings_updated", .object(clean))
        return [:]
    }

    /// submit_checkup(): the answers, +10 CP, next week's goals and modes, the Main Quest, and the note.
    func submitCheckup(_ data: JSON) throws -> JSON {
        let reward = rules.get("checkup", [:]).get("reward_cp", 10)
        let weekStart: JSON = data["week_start"].truthy ? data["week_start"] : .string(reviewWeekFor(today).iso)
        let checkupID = newID("checkup")
        let plans: JSON = data.get("champion_plans", []).truthy ? data.get("champion_plans", []) : []
        // Read everything before the first line is written: a request that fails must save nothing
        // (no half-saved Checkup with its +10 CP). Each check fails exactly where the writes below would.
        guard LocalDay(iso: pyStr(weekStart)) != nil else { throw PyValueError("Invalid isoformat string: '\(pyStr(weekStart))'") }
        guard let planList = plans.array, planList.allSatisfy({ $0.object != nil }) else {
            throw PyValueError("champion_plans must be a list of plans")
        }
        for plan in planList where plan["champion_id"].truthy && plan["champion_id"] != "vitality" {
            _ = try pyInt(plan.get("weekly_goal", 4))
        }
        if data["capacity"].truthy { _ = try pyInt(data["capacity"]) }
        try event("checkup_completed", [
            "id": .string(checkupID), "week_start": weekStart,
            "worked_note": data.get("worked_note", ""), "blocked_note": data.get("blocked_note", ""),
            "change_note": data.get("change_note", ""), "prev_change_helped": data.get("prev_change_helped", ""),
            "main_quest_id": data["main_quest_id"], "main_quest_title": data.get("main_quest_title", ""),
            "champion_plans": plans,
        ])
        try event("care_action_logged", ["id": .string("care_checkup_\(checkupID)"), "action_type": "weekly_checkup"])
        for plan in plans.arrayValue {
            let pc = plan["champion_id"]
            if !pc.truthy || pc == "vitality" { continue }
            let mode = plan.get("mode", "ranked")
            var update: JSON = ["id": pc, "weekly_goal": .int(try pyInt(plan.get("weekly_goal", 4)))]
            if mode == "bench" {
                update["is_benched"] = true
            } else {
                update["mode"] = (mode == "ranked" || mode == "normal") ? mode : "ranked"
                update["is_benched"] = false
            }
            try event("champion_updated", update)
        }
        if data["main_quest_id"].truthy { try event("main_quest_set", ["id": data["main_quest_id"]]) }
        let pinned: JSON = ["week_start": weekStart, "change_note": data.get("change_note", ""),
                            "main_quest_title": data.get("main_quest_title", ""), "champion_plans": plans,
                            "committed_at": .string(nowUTC().iso)]
        try event("settings_updated", ["pinned_checkup": .string(pinned.dumps())])
        if data["capacity"].truthy { try event("settings_updated", ["capacity": .string(String(try pyInt(data["capacity"])))]) }
        try rebuildDatabase()
        return ["success": true, "checkup_id": .string(checkupID), "cp_awarded": reward,
                "pinned_card": ["week_start": weekStart, "change_note": data.get("change_note", ""),
                                "main_quest_title": data.get("main_quest_title", ""), "champion_plans": plans],
                "note_path": checkupNote(data, weekStart).map { .string($0) } ?? .null]
    }

    /// The optional Markdown note in the Obsidian vault. Any failure means no note, never an error.
    func checkupNote(_ data: JSON, _ weekStart: JSON) -> String? {
        guard let vault = try? db.row("SELECT value FROM settings WHERE key = 'obsidian_vault'")?.v("value"),
              vault.truthy else { return nil }
        let folder = URL(fileURLWithPath: (pyStr(vault) as NSString).expandingTildeInPath).appendingPathComponent("Habit Arena")
        let file = folder.appendingPathComponent("Checkup \(pyStr(weekStart)).md")
        var lines = ["# Weekly Checkup — week of \(pyStr(weekStart))", "",
                     "- What worked: \(pyStr(data.get("worked_note", "")))",
                     "- What blocked me: \(pyStr(data.get("blocked_note", "")))",
                     "- One change next week: \(pyStr(data.get("change_note", "")))"]
        if data["prev_change_helped"].truthy { lines.append("- Last week's change helped: \(pyStr(data["prev_change_helped"]))") }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: file)
            return file.path
        } catch { return nil }
    }

    // MARK: - Deadlines, Busy days, Clash (core/deadlines.py)

    func createDeadline(_ b: JSON) throws -> JSON {
        let title = pyStrip(pyStr(b.get("title", ""))), due = pyStrip(pyStr(b.get("due_date", "")))
        if title.isEmpty || due.isEmpty { throw APIError("A deadline needs a title and a due date.", code: "fields_required") }
        let size = b.get("size", "medium")
        let est = try pyInt(b["estimate_matches"].truthy ? b["estimate_matches"] : rules["deadlines"]["sizes"].get(pyStr(size), 6))
        let did = newID("dl")
        try event("deadline_created", [
            "id": .string(did), "champion_id": b["champion_id"], "title": .string(pyPrefix(title, 120)),
            "due_date": .string(pyPrefix(due, 10)), "size": size, "estimate_matches": .int(max(1, est)),
            "next_action": .string(pyPrefix(pyStr(b.get("next_action", "")), 200)),
        ])
        return ["deadline_id": .string(did)]
    }

    /// toggle_busy_day(): a Busy day never breaks a streak and never uses a shield.
    func toggleBusyDay(_ date: JSON, _ reason: JSON) throws -> JSON {
        if try db.row("SELECT date FROM busy_days WHERE date = ?", [date]) != nil {
            try appendEvent(createEvent("busy_day_removed", ["date": date]))
            try rebuildDatabase()
            return ["date": date, "is_busy": false]
        }
        try appendEvent(createEvent("busy_day_marked", ["date": date, "reason": reason]))
        try rebuildDatabase()
        return ["date": date, "is_busy": true, "reason": reason]
    }

    /// start_clash(): max 14 days, one at a time.
    func startClash(_ deadlineID: JSON, _ championID: JSON) throws -> JSON {
        let activeRow = try db.row("SELECT id FROM clashes WHERE is_active = 1")
        let d = try db.row("SELECT due_date, champion_id FROM deadlines WHERE id = ?", [deadlineID])
        if activeRow != nil { return ["success": false, "error": "A Clash is already active"] }
        let maxDays = rules.get("deadlines", [:]).get("clash_max_duration_days", 14).int ?? 14
        let t = today
        let maxEnd = t + (maxDays - 1)
        var end = maxEnd
        if let due = d?.v("due_date"), due.truthy, let dd = LocalDay(iso: pyPrefix(pyStr(due), 10)) { end = min(dd, maxEnd) }
        var cid = championID
        if !cid.truthy, let d { cid = d.v("champion_id") }
        let clashID = newID("clash")
        try appendEvent(createEvent("clash_started", ["id": .string(clashID), "champion_id": cid, "deadline_id": deadlineID,
                                                     "start_date": .string(t.iso), "end_date": .string(end.iso)]))
        try rebuildDatabase()
        return ["success": true, "clash_id": .string(clashID), "champion_id": cid, "end_date": .string(end.iso)]
    }

    /// finish_clash(): on time = Clash Victory and +50 LP (the ledger adds it). A Recovery week follows.
    func finishClash(_ clashID: JSON, _ victorious: Bool) throws -> JSON {
        let bonus: JSON = victorious ? rules.scoring.get("clash_victory_bonus_lp", 50) : 0
        let row = try db.row("SELECT deadline_id FROM clashes WHERE id = ?", [clashID])
        try appendEvent(createEvent("clash_finished", ["id": clashID, "is_victorious": .bool(victorious)]))
        if victorious, let did = row?.v("deadline_id"), did.truthy {
            try appendEvent(createEvent("deadline_completed", ["id": did]))
        }
        try rebuildDatabase()
        let rec = try recoveryInfo()
        return ["success": true, "is_victorious": .bool(victorious), "bonus_lp": bonus, "recovery_week_end": rec.get("end") ?? .null]
    }

    // MARK: - Schedule

    /// schedule_apply(): mark the rest days and Busy days you approved. Never changes a shift.
    func scheduleApply(_ b: JSON) throws -> JSON {
        let reasons = ["rest": "rest", "busy": "short_night"]
        var marked: [JSON] = []
        var seen = Set<String>()
        for item in b["items"].arrayValue {
            guard item.object != nil, let kind = item["kind"].string, let reason = reasons[kind],
                  let day = cleanDay(["date": item["date"], "type": "off"]) else { continue }
            let d = day["date"].stringValue
            if seen.contains(d) { continue }
            seen.insert(d)
            marked.append(["date": .string(d), "reason": .string(reason)])
        }
        if marked.isEmpty { throw APIError("Nothing to apply.", code: "apply_empty") }
        for m in marked { try event("busy_day_marked", m) }
        return ["marked": .array(marked)]
    }

    /// Make a day the week's rest day (Swift only). One rest day a week: a rest day planned on
    /// another day of that week that is still ahead moves here. A day with matches played
    /// already is not a rest day.
    func setRestDay(_ b: JSON) throws -> JSON {
        guard let d = LocalDay(iso: String(b["date"].stringValue.prefix(10))) else { throw APIError("Pick a day.", code: "bad_date") }
        if try matchDays(d, d).contains(d) { throw APIError("This day already has matches, so it is not a rest day.", code: "played_that_day") }
        let t = today
        let week = d.weekStart
        var moved: [JSON] = []
        for (day, reason) in try busyMap(week, week + 6) where day != d && day >= t && reason.lowercased() == "rest" {
            try event("busy_day_removed", ["date": .string(day.iso)])
            moved.append(.string(day.iso))
        }
        try event("busy_day_marked", ["date": .string(d.iso), "reason": "rest"])
        return ["date": .string(d.iso), "reason": "rest", "moved_from": .array(moved)]
    }

    func clearRestDay(_ b: JSON) throws -> JSON {
        guard let d = LocalDay(iso: String(b["date"].stringValue.prefix(10))) else { throw APIError("Pick a day.", code: "bad_date") }
        guard (try busyMap(d, d)[d] ?? "").lowercased() == "rest" else { throw APIError("This day is not a rest day.", code: "not_rest") }
        try event("busy_day_removed", ["date": .string(d.iso)])
        return ["date": .string(d.iso)]
    }

    /// The evening mood check (Wellbeing.swift): one face from 1 (very low) to 5 (great) for a
    /// day, today by default or one of the 6 days before. A second one the same day replaces it.
    func logMood(_ b: JSON) throws -> JSON {
        guard let v = b["value"].int, (1...5).contains(v) else { throw APIError("Pick a face from 1 to 5.", code: "bad_mood") }
        var d = today
        if b["date"].truthy {
            guard let x = LocalDay(iso: String(b["date"].stringValue.prefix(10))), x <= today, x >= today - 6 else {
                throw APIError("A mood can be logged for today or the 6 days before.", code: "bad_date")
            }
            d = x
        }
        try event("mood_logged", ["date": .string(d.iso), "value": .int(v)])
        return ["date": .string(d.iso), "value": .int(v)]
    }

    /// _schedule(): two weeks of day plans (shift, bedtime, sleep, prime hours) from a Monday.
    public func schedule(_ week: String?, overrides: [JSON] = []) throws -> JSON {
        let base: LocalDay
        if let w = week, !w.isEmpty {
            guard let d = LocalDay(iso: w) else { throw APIError("Unknown week", status: 400, code: "bad_request") }
            base = d
        } else {
            base = today
        }
        let start = base.weekStart
        let settings = try settingsMap()
        var entries = try loadEntries(start - 1, start + 15)
        for c in overrides {
            guard let d = LocalDay(iso: c["date"].stringValue) else { continue }
            if c["type"] == "unset" { entries[d] = nil } else { entries[d] = ["type": c["type"], "start": c["start"], "end": c["end"]] }
        }
        let prefs = prefsFrom { settings[$0] }
        let days = planDays((0..<14).map { start + $0 }, entries, prefs)
        let health = try checkWeeks([start, start + 7], entries, prefs, today: today)
        var busy = JSONObject()
        for r in try db.rows("SELECT date, reason FROM busy_days WHERE date BETWEEN ? AND ?", [.string(start.iso), .string((start + 13).iso)]) {
            guard let d = LocalDay(iso: r.v("date").stringValue) else { continue }
            busy[d.iso] = r.v("reason").truthy ? .string(pyStr(r.v("reason"))) : ""
        }
        var defaults = JSONObject()
        for t in WORK_TYPES { if let x = prefs.types[t] { defaults[t] = ["start": .string(x.start), "end": .string(x.end)] } }
        return ["week_start": .string(start.iso), "days": .array(days), "health": .array(health), "busy": .object(busy),
                "defaults": .object(defaults)]
    }

    // MARK: - Rewards (Embers, Wishlist, world projects)

    /// _shop(): the Wishlist, and the world projects in the regions the campaign has shown so far.
    public func shop() throws -> JSON {
        try rebuildDatabase()
        var out = try wishlist()
        var regions: [JSON] = []
        do {
            let c = try campaign(campaignToday)
            regions = c["available"].truthy ? c["world"]["regions"].arrayValue : []
            // Each region wears the colors of the season that took you there.
            let shown = c["past"].arrayValue + (c["current"].truthy ? [c["current"]] : [])
            var colors: [String: JSON] = [:]
            for x in shown {
                var col = x["theme"]["colors"].objectValue
                col["mode"] = x["theme"].get("mode", "dark")
                colors[pyStr(x["region"]["id"])] = .object(col)
            }
            regions = regions.map { r in var x = r; x["colors"] = colors[pyStr(r["id"])] ?? .null; return x }
            out["projects_open"] = .bool(c["current"].truthy || c["past"].truthy)
            let locked = c["locked"].truthy ? c["locked"].arrayValue : [[:]]
            out["climb_starts"] = locked.first?.get("starts") ?? .null
        } catch {
            regions = []
            out["projects_open"] = false
        }
        out["projects"] = try worldProjects(regions)
        return out
    }

    /// _open_wish(): a wish that is still open (not claimed, not removed).
    func openWish(_ id: JSON) throws -> JSON {
        guard let w = try shop()["wishes"].arrayValue.first(where: { $0["id"] == id }) else {
            throw APIError("This reward is not on your list.", status: 404, code: "wish_not_found")
        }
        return ["id": w["id"], "name": w["name"], "price": w["price"], "note": w["note"]]
    }

    func cleanWishAPI(_ b: JSON, partial: Bool = false) throws -> JSON {
        do { return try cleanWish(b, partial: partial) } catch let e as ShopError { throw APIError(e.description, code: e.code) }
    }

    /// fund_project(): Embers into a world project. When the funds reach the cost, it is built.
    func fundProject(_ b: JSON) throws -> JSON {
        let s = try shop()
        let all = s["projects"]["regions"].arrayValue.flatMap { $0["projects"].arrayValue }
        guard let project = all.first(where: { $0["id"] == b["id"] }) else {
            throw APIError("This project is not open yet.", status: 404, code: "project_not_found")
        }
        let amount: Int
        do { amount = try fundAmount(b["amount"], left: project["left"].int ?? 0, balance: s["embers"]["balance"].int ?? 0) }
        catch let e as ShopError { throw APIError(e.description, code: e.code) }
        try event("project_funded", ["id": .string(newID("fund")), "project_id": project["id"], "amount": .int(amount)])
        let after = try shop()
        let regionsAfter = after["projects"]["regions"].arrayValue
        guard let done = regionsAfter.flatMap({ $0["projects"].arrayValue }).first(where: { $0["id"] == project["id"] }),
              let region = regionsAfter.first(where: { $0["projects"].arrayValue.contains { $0["id"] == project["id"] } }) else {
            throw PyValueError("StopIteration")
        }
        return ["project": done, "region": ["id": region["id"], "name": region["name"]], "amount": .int(amount),
                "built_now": done["done"], "shop": after]
    }

    // MARK: - Time Machine (backup_confirm)

    /// You made a Time Machine backup. macOS confirms the date when it will tell us.
    func backupConfirm(_ b: JSON) throws -> JSON {
        let t = today
        let det = hooks.detectBackup?() ?? detectedBackup
        if let d = det["date"].string, !d.isEmpty, let dd = LocalDay(iso: d), t - dd > 1 {
            throw APIError("Time Machine still shows \(d) as the last backup. Back up first, then tap Done.", code: "tm_not_recent")
        }
        let before = try backupBonus()["total"].int ?? 0
        let date: JSON = det["date"].truthy ? det["date"] : .string(t.iso)
        try event("backup_confirmed", ["id": .string(newID("bk")), "backup_date": date, "detected": .bool(det["date"].truthy)])
        try rebuildDatabase()
        let after = try backupBonus()["total"].int ?? 0
        return ["reward": .int(after - before), "backup_date": date]
    }

    // MARK: - Undo and redo (core/undo.py)

    /// _set(): Undo appends action_undone, Redo appends action_restored. Only today's actions.
    func setUndone(_ actionID: JSON, undo: Bool) throws -> JSON {
        try rebuildDatabase()
        let day = today.iso
        let row: Row
        if actionID.truthy {
            guard let r = try db.row("SELECT * FROM actions WHERE id = ?", [actionID]) else {
                throw APIError("This action was not found.", status: 409, code: "action_not_found")
            }
            if r.v("local_day").string != day { throw APIError("Only today's actions can be undone.", status: 409, code: "undo_too_old") }
            if r.v("undone").truthy != !undo {
                throw APIError(undo ? "This action is already undone." : "This action is not undone.", status: 409,
                               code: undo ? "undo_already" : "redo_nothing")
            }
            row = r
        } else if !undo {
            guard let r = try db.row("SELECT * FROM actions WHERE local_day = ? AND undone = 1 ORDER BY undone_at DESC LIMIT 1",
                                     [.string(day)]) else {
                throw APIError("Nothing to redo.", status: 409, code: "redo_nothing")
            }
            row = r
        } else {
            guard let r = try db.row("SELECT * FROM actions WHERE local_day = ? AND undone = 0 ORDER BY created_at DESC LIMIT 1",
                                     [.string(day)]) else {
                throw APIError("Nothing to undo today.", status: 409, code: "undo_nothing")
            }
            row = r
        }
        var names: [String: JSON] = [:]
        for r in try db.rows("SELECT id, name FROM champions") { names[pyStr(r.v("id"))] = r.v("name") }
        var action = rowToAction(row, names)
        try appendEvent(createEvent(undo ? "action_undone" : "action_restored", ["action_id": row.v("id")]))
        try rebuildDatabase()
        action["undone"] = .bool(undo)
        return action
    }

    // MARK: - The season change (core/seasons.py)

    /// At the first launch in a new season: freeze the Season Recap (and the Year Wrapped on
    /// January 1), then mark the season as processed. Running it again does nothing.
    public func checkAndApplySeasonTransition(_ current: LocalDay? = nil) throws -> JSON {
        let d = current ?? today
        let key = seasonKey(d)
        let last = try db.row("SELECT value FROM settings WHERE key = 'last_processed_season'")?.v("value")
        if let last, last == .string(key) { return ["transition_occurred": false, "season": .string(key)] }
        let curNum = seasonNumber(d)
        let (start, _) = seasonBounds(d)
        let prior = start - 1
        let priorNum = seasonNumber(prior), priorYear = prior.year
        let first = (last ?? .null).isNull
        let snapID = "snap_s\(priorNum)_\(priorYear)"
        let recap = try seasonRecap(priorNum, priorYear)
        try db.transaction {
            try db.run("INSERT OR REPLACE INTO season_snapshots (id, season_number, year, theme, snapshot_data, created_at) VALUES (?, ?, ?, ?, ?, ?)",
                       [.string(snapID), .int(priorNum), .int(priorYear), recap["theme"], .string(recap.dumps()), .string(nowUTC().iso)])
        }
        if curNum == 1 {
            let wrapped = try yearWrapped(priorYear)
            try db.transaction {
                try db.run("INSERT OR REPLACE INTO year_snapshots (id, year, snapshot_data, created_at) VALUES (?, ?, ?, ?)",
                           [.string("wrapped_\(priorYear)"), .int(priorYear), .string(wrapped.dumps()), .string(nowUTC().iso)])
            }
        }
        try appendEvent(createEvent("settings_updated", [
            "last_processed_season": .string(key),
            "pending_recap": .string(first ? "" : "\(priorYear)-S\(priorNum)"),  // a first install has no old season
        ]))
        try rebuildDatabase()
        return ["transition_occurred": true, "prior_season": .string("\(priorYear)-S\(priorNum)"),
                "new_season": ["number": .int(curNum), "year": .int(d.year),
                               "theme": rules.seasons.first { $0["season"].int == curNum }?["theme"] ?? .null],
                "snapshot_id": .string(snapID), "first_run": .bool(first)]
    }

    /// GET /api/season/recap: the frozen snapshot when there is one.
    public func seasonRecapView(_ season: Int, _ year: Int) throws -> JSON {
        if let r = try db.row("SELECT snapshot_data FROM season_snapshots WHERE season_number = ? AND year = ?", [.int(season), .int(year)]),
           var data = try? JSON.parse(r.v("snapshot_data").stringValue) {
            data["frozen"] = true
            return data
        }
        return try seasonRecap(season, year)
    }

    /// GET /api/year/wrapped: the goal card always shows the latest goal you wrote.
    public func yearWrappedView(_ year: Int) throws -> JSON {
        var data: JSON
        if let r = try db.row("SELECT snapshot_data FROM year_snapshots WHERE year = ?", [.int(year)]),
           let d = try? JSON.parse(r.v("snapshot_data").stringValue) {
            data = d
        } else {
            data = try yearWrapped(year)
        }
        if let goal = try db.row("SELECT value FROM settings WHERE key = 'year_goal'")?.v("value"), goal.truthy {
            data["cards"] = .array(data["cards"].arrayValue.map { c in
                var x = c
                if c["input"] == "year_goal" { x["stat"] = goal }
                return x
            })
        }
        return data
    }
}
