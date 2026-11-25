// Ported from core/trello.py (Trello cards as quests) and shortcuts/generate_shortcuts.py
// (the iPhone Shortcut recipes) at commit 4a38ba2.
// The engine never goes to the network: the app fetches the Trello cards and passes them in
// as "cards", as the web API also accepts. Python fetches here when no cards are given.

import Foundation

extension Arena {
    /// parse_trello_card_to_quest(): a card becomes task_created data.
    func trelloQuest(_ card: JSON, champion: String) -> JSON {
        // Python evaluates card.get("id", str(uuid.uuid4())): one id is drawn for every card.
        let fallbackID = newUUID()
        let cardID = card.get("id") ?? .string(fallbackID)
        let name = card.get("name", "Untitled Trello Card").stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let desc = card.get("desc", "").stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var due: JSON = .null
        if let d = card.get("due"), d.truthy { due = .string(String(pyStr(d).split(separator: "T", omittingEmptySubsequences: false).first ?? "")) }
        var action = ""
        for raw in desc.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("->") || line.hasPrefix("→") {
                // line.lstrip("->→ ").strip()
                action = String(line.drop { "->→ ".contains($0) }).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        let lower = name.lowercased()
        let size = lower.contains("[small]") || name.contains("[2]") ? 2
            : lower.contains("[medium]") || name.contains("[6]") ? 6
            : lower.contains("[large]") || name.contains("[12]") ? 12 : 1
        let id = pyStr(cardID)
        return ["id": .string("trello_\(id)"), "champion_id": .string(champion), "title": .string(name), "size": .int(size),
                "priority": .string(due.truthy ? "high" : "normal"), "due_date": due, "physical_action": .string(action),
                "is_main_quest": false, "trello_id": cardID, "trello_url": card.get("url", "")]
    }

    /// server.py trello_import + import_trello_cards(): new cards become quests; cards already
    /// imported (same id) are skipped.
    func trelloImport(_ b: JSON) throws -> JSON {
        let cards = (b["cards"].truthy ? b["cards"] : []).arrayValue
        var champ = b["champion_id"].truthy ? pyStr(b["champion_id"]) : ""
        if champ.isEmpty, let s = try db.row("SELECT value FROM settings WHERE key = 'trello_champion_id'")?.v("value"), s.truthy {
            champ = pyStr(s)
        }
        if champ.isEmpty {
            let state = try currentAppState()
            champ = state["champions"].arrayValue.first { !$0["is_vitality"].truthy && !$0["is_benched"].truthy }.map { pyStr($0["id"]) } ?? "vitality"
        }
        let existing = Set(try db.rows("SELECT id FROM tasks").map { pyStr($0.v("id")) })
        var titles: [JSON] = []
        var imported = 0
        for c in cards {
            let quest = trelloQuest(c, champion: champ)
            if !existing.contains(pyStr(quest["id"])) {
                try appendEvent(createEvent("task_created", quest, device: "mac"), device: "mac")
                titles.append(quest["title"])
                imported += 1
            }
        }
        if imported > 0 { try rebuildDatabase() }
        return ["success": true, "imported_count": .int(imported), "imported_cards": .array(titles)]
    }

    /// The Trello key, token and list from Settings, for the app's fetch.
    public func trelloCredentials() throws -> (key: String, token: String, list: String) {
        func v(_ k: String) throws -> String { pyStr(try db.row("SELECT value FROM settings WHERE key = ?", [.string(k)])?.v("value") ?? "") }
        return (try v("trello_api_key"), try v("trello_token"), try v("trello_list_id"))
    }

    /// get_shortcut_recipes(): the 4 iPhone Shortcuts (section 4n), with build steps.
    public func shortcutRecipes() -> JSON {
        let r = rules.json
        let lp = r["scoring"]["outcome_lp"]
        let len = r["match"]["default_duration_minutes"]
        let lenText = pyStr(len)
        func line(_ type: String, _ data: String) -> String {
            "{\"event_id\": \"<UUID>\", \"device\": \"iphone\", \"event_type\": \"\(type)\", \"timestamp\": \"<ISO 8601 UTC>\", \"data\": \(data)}"
        }
        let names: [(String, String)] = [
            ("recall_break_finished", "Recall break"), ("sleep_in_window", "Slept in my sleep window"),
            ("workout_or_run", "Workout or run"), ("planned_rest_day", "Planned rest day"),
            ("meal_outside_people", "Meal away from desk, outside, or people"), ("shutdown_note", "Shutdown note"),
        ]
        let cp = r["care_points"]
        // Only the care you log by hand: the rest count by themselves (rules.json care_manual).
        let manual = r["care_manual"].arrayValue.compactMap { $0.string }
        let care = names.filter { cp.has($0.0) && (manual.isEmpty || manual.contains($0.0)) }.map { "\($0.1) (+\(pyStr(cp[$0.0])) CP) -> action_type \"\($0.0)\"" }
        let start: JSON = [
            "id": "start_match", "name": "Start Match",
            "description": "Asks which Champion, writes a match-started event, and starts an iPhone timer.",
            "voice_trigger": "Hey Siri, Start Match", "event_type": "match_started",
            "trigger_modes": ["Home Screen icon", "Action Button", "Siri", "Back Tap", "NFC tag"],
            "steps": [
                "Get File: iCloud Drive/HabitArena/summary.json. Get Dictionary Value: champions.",
                "Choose from List: the Champion names. Keep the chosen id.",
                "Text: build the event line below. Use Generate UUID and Current Date (ISO 8601).",
                "Append to File: iCloud Drive/HabitArena/events/iphone.jsonl (Make New Line on).",
                .string("Start Timer: \(lenText) minutes."),
            ],
            "event_line": .string(line("match_started", "{\"id\": \"<UUID>\", \"champion_id\": \"<id>\", \"start_time\": \"<ISO 8601 UTC>\", \"planned_duration_minutes\": \(lenText)}")),
            "default_params": ["duration_minutes": len],
        ]
        let finish: JSON = [
            "id": "finish_match", "name": "Finish Match",
            "description": "Asks Shipped, Progress, or Stuck, then writes the match-finished event. The Mac computes LP.",
            "voice_trigger": "Hey Siri, Finish Match", "event_type": "match_finished",
            "trigger_modes": ["Home Screen icon", "Timer automation", "Action Button", "Siri"],
            "steps": [
                .string("Choose from Menu: Shipped (\(pyStr(lp["shipped"])) LP), Progress (\(pyStr(lp["progress"])) LP), Stuck (\(pyStr(lp["stuck"])) LP)."),
                "If Stuck: Ask for Input \"What blocked you?\" (one line).",
                "Text: build the event line below. Use the start time saved by Start Match.",
                "Append to File: iCloud Drive/HabitArena/events/iphone.jsonl (Make New Line on).",
            ],
            "event_line": .string(line("match_finished", "{\"id\": \"<UUID>\", \"start_id\": \"<id from Start Match>\", \"champion_id\": \"<id>\", \"start_time\": \"<ISO>\", \"end_time\": \"<ISO>\", \"outcome\": \"shipped|progress|stuck\", \"note\": \"\", \"blocker_note\": \"\"}")),
            "default_params": ["outcome": "progress", "duration_minutes": len, "note": "", "blocker_note": ""],
        ]
        let logCare: JSON = [
            "id": "log_care", "name": "Log Care",
            "description": "Picks a Care action from a list and writes the event. The Mac applies the 60 CP daily cap.",
            "voice_trigger": "Hey Siri, Log Care", "event_type": "care_action_logged",
            "trigger_modes": ["Home Screen icon", "Apple Watch", "Back Tap", "Siri"],
            "steps": [.string("Choose from List: " + care.joined(separator: "; ") + "."),
                      "Text: build the event line below with the chosen action_type.",
                      "Append to File: iCloud Drive/HabitArena/events/iphone.jsonl (Make New Line on)."],
            "event_line": .string(line("care_action_logged", "{\"id\": \"<UUID>\", \"action_type\": \"workout_or_run\"}")),
            "default_params": ["action_type": "workout_or_run"],
        ]
        let capture: JSON = [
            "id": "quick_capture", "name": "Quick Capture",
            "description": "Adds a quest to the inbox. Use #tag for the Champion and a date word like tomorrow.",
            "voice_trigger": "Hey Siri, Quick Capture", "event_type": "task_created",
            "trigger_modes": ["Home Screen icon", "Lock Screen widget", "Action Button", "Siri"],
            "steps": ["Ask for Input: \"Quest\" (for example: read ch 4 #DL tomorrow).",
                      "Text: build the event line below.",
                      "Append to File: iCloud Drive/HabitArena/events/iphone.jsonl (Make New Line on)."],
            "event_line": .string(line("task_created", "{\"id\": \"<UUID>\", \"capture_text\": \"read ch 4 #DL tomorrow\"}")),
            "default_params": ["title": "New quest", "physical_action": ""],
        ]
        return [start, finish, logCare, capture]
    }
}
