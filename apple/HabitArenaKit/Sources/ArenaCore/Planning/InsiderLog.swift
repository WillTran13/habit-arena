// The All-Being Insider's records (November 30, 2026), Swift only like the mood check: each reading
// as it was written (the facts the app counted and the on-device model's answer), and the Big Idea
// Log (long-term goals, the steps the Insider proposed, and the quests made from them). A reading
// is saved in the event log, so it never changes after it was written.

import Foundation

extension Arena {
    static let ideaStatuses: Set<String> = ["open", "done", "archived"]
    static let questSizes: Set<String> = ["small", "medium", "large"]

    private func ideaRow(_ id: JSON) throws -> Row {
        guard id.string != nil, let row = try db.row("SELECT * FROM big_ideas WHERE id = ?", [id]) else {
            throw APIError("This Big Idea is gone.", code: "not_found")
        }
        return row
    }

    /// Steps as the Insider proposed them, cleaned: a title, a size, a first action.
    private func cleanSteps(_ raw: JSON) throws -> [JSON] {
        let most = rules.get("insider", [:]).get("idea_steps_max", 5).int ?? 5
        let steps: [JSON] = raw.arrayValue.compactMap { s in
            let title = pyPrefix(pyStrip(pyStr(s["title"])), 140)
            if title.isEmpty { return nil }
            let size = Arena.questSizes.contains(s["size"].stringValue) ? s["size"].stringValue : "small"
            return ["title": .string(title), "size": .string(size), "first_action": .string(pyPrefix(pyStrip(pyStr(s.get("first_action", ""))), 200))]
        }
        if steps.isEmpty { throw APIError("Pick at least one step.", code: "empty") }
        if steps.count > most { throw APIError("At most \(most) steps at a time.", code: "too_many") }
        return steps
    }

    /// /api/insider/save: one reading, as written.
    func saveInsiderReading(_ b: JSON) throws -> JSON {
        guard let facts = b["facts"].array, !facts.isEmpty, b["reading"].object != nil else {
            throw APIError("There is no reading to save.", code: "empty")
        }
        let data: JSON = ["id": .string(newID("ir")), "from": b["from"], "to": b["to"], "facts": .array(facts),
                          "heat": b.get("heat", []), "reading": b["reading"], "dropped": b.get("dropped", 0)]
        try event("insider_reading_saved", data)
        return ["reading": data]
    }

    /// /api/ideas/add: a long-term goal for the Big Idea Log.
    func addBigIdea(_ b: JSON) throws -> JSON {
        let title = pyPrefix(pyStrip(pyStr(b.get("title", ""))), 120)
        if title.isEmpty { throw APIError("Give the idea a title.", code: "title_required") }
        var someday = ""
        if b["someday"].truthy {
            guard let d = parseEndDate(b["someday"]) else { throw APIError("Pick a date for Someday.", code: "bad_date") }
            someday = d.iso
        }
        let data: JSON = ["id": .string(newID("bi")), "title": .string(title),
                          "why": .string(pyPrefix(pyStrip(pyStr(b.get("why", ""))), 400)), "someday": .string(someday)]
        try event("big_idea_added", data)
        return ["idea": data]
    }

    /// /api/ideas/update: change the words, the date, or the status (open, done, archived).
    func updateBigIdea(_ b: JSON) throws -> JSON {
        let row = try ideaRow(b["id"])
        var data: JSON = ["id": row.v("id")]
        if b.has("title") {
            let title = pyPrefix(pyStrip(pyStr(b["title"])), 120)
            if title.isEmpty { throw APIError("Give the idea a title.", code: "title_required") }
            data["title"] = .string(title)
        }
        if b.has("why") { data["why"] = .string(pyPrefix(pyStrip(pyStr(b["why"])), 400)) }
        if b.has("someday") {
            if b["someday"].truthy {
                guard let d = parseEndDate(b["someday"]) else { throw APIError("Pick a date for Someday.", code: "bad_date") }
                data["someday"] = .string(d.iso)
            } else { data["someday"] = "" }
        }
        if b.has("status") {
            guard Arena.ideaStatuses.contains(b["status"].stringValue) else { throw APIError("Unknown status.", code: "bad_status") }
            data["status"] = b["status"]
        }
        if data.objectValue.pairs.count == 1 { throw APIError("Nothing to change.", code: "empty") }
        try event("big_idea_updated", data)
        return ["idea": data]
    }

    /// /api/ideas/plan: keep the steps the Insider proposed, to pick from later.
    func planBigIdea(_ b: JSON) throws -> JSON {
        let row = try ideaRow(b["id"])
        let steps = try cleanSteps(b["steps"])
        try event("big_idea_updated", ["id": row.v("id"), "plan": .array(steps)])
        return ["id": row.v("id"), "title": row.v("title"), "steps": .array(steps)]
    }

    /// /api/ideas/accept: the steps you picked become quests on one Champion.
    func acceptBigIdeaSteps(_ b: JSON) throws -> JSON {
        let row = try ideaRow(b["id"])
        guard b["champion_id"].string != nil,
              let champ = try db.row("SELECT id FROM champions WHERE id = ? AND is_retired = 0 AND is_vitality = 0", [b["champion_id"]]) else {
            throw APIError("Pick an active Champion for these quests.", code: "bad_champion")
        }
        let steps = try cleanSteps(b["steps"])
        var made: [JSON] = []
        for s in steps {
            let data: JSON = ["id": .string(newID("t")), "champion_id": champ.v("id"), "title": s["title"], "size": s["size"],
                              "is_main_quest": false, "physical_action": s["first_action"], "due_date": .null, "node_id": .null]
            try event("task_created", data)
            made.append(data)
        }
        let before = (try? JSON.parse(row.v("quest_ids").stringValue))?.arrayValue ?? []
        try event("big_idea_updated", ["id": row.v("id"), "quest_ids": .array(before + made.map { $0["id"] })])
        return ["id": row.v("id"), "title": row.v("title"), "tasks": .array(made)]
    }

    /// The readings, newest first.
    public func insiderReadings(limit: Int = 12) throws -> JSON {
        _ = try rebuildDatabase()
        let rows = try db.rows("SELECT id, created_at, data FROM insider_readings ORDER BY created_at DESC, id DESC LIMIT ?", [.int(max(1, limit))])
        return .array(rows.map { r in
            var d = (try? JSON.parse(r.v("data").stringValue)) ?? [:]
            d["id"] = r.v("id")
            d["created_at"] = r.v("created_at")
            return d
        })
    }

    /// The Big Idea Log: open ideas first, then done, then archived; newest first in each.
    public func bigIdeas() throws -> JSON {
        _ = try rebuildDatabase()
        var quests: [String: JSON] = [:]
        for r in try db.rows("SELECT t.id, t.title, t.is_done, t.is_archived, c.name, c.color FROM tasks t JOIN champions c ON c.id = t.champion_id") {
            quests[r.v("id").stringValue] = ["id": r.v("id"), "title": r.v("title"), "is_done": .bool(r.v("is_done").truthy),
                                             "is_archived": .bool(r.v("is_archived").truthy), "champion": r.v("name"), "color": r.v("color")]
        }
        let rows = try db.rows("""
            SELECT * FROM big_ideas ORDER BY CASE status WHEN 'open' THEN 0 WHEN 'done' THEN 1 ELSE 2 END, created_at DESC, id DESC
            """)
        return .array(rows.map { r in
            let ids = (try? JSON.parse(r.v("quest_ids").stringValue))?.arrayValue ?? []
            let qs = ids.compactMap { quests[$0.stringValue] }
            return ["id": r.v("id"), "title": r.v("title"), "why": r.v("why"), "someday": r.v("someday"), "status": r.v("status"),
                    "created_at": r.v("created_at"), "updated_at": r.v("updated_at"),
                    "plan": (try? JSON.parse(r.v("plan").stringValue)) ?? [], "quests": .array(qs),
                    "quests_done": .int(qs.filter { $0["is_done"].truthy }.count)]
        })
    }
}
