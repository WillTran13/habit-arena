// The Well Keeper's voice (the Still Pool, docs/STILL_POOL.md; November 30, 2026). Apple's on-device
// model (FoundationModels, macOS 26 and later, nothing leaves the Mac) reads only the fact sheet
// the engine counted (ArenaCore Planning/Insider.swift) and answers in a fixed shape (guided
// generation). Each fact is labelled a strength, a problem, a watch or the summary. A rising
// lantern must cite a strength or the summary, a storm a problem or a watch, a river lantern any
// fact; an item that cites no such fact is dropped, and the numbers on screen always come from
// the facts, never from the model. Counts from rules.json (insider) at run time, through a
// dynamic schema; the words from en.json.

import ArenaCore
import Foundation
import FoundationModels

@Generable(description: "A strength or a summary the player can build on: a lantern that rises from the pool.")
struct RisingLanternOut {
    @Guide(description: "A short, plain name for the strength.")
    var title: String
    @Guide(description: "One plain sentence: what to keep doing, with a weekday or a time from the facts when they give one.")
    var insight: String
    @Guide(description: "The ids of the strength or summary facts that show it, like F2.")
    var facts: [String]
}

@Generable(description: "A pattern that keeps work from happening: a storm under the water.")
struct UnderwaterStormOut {
    @Guide(description: "A short, plain name for the pattern this player shows.")
    var name: String
    @Guide(description: "The root cause in one plain sentence, from the facts only.")
    var cause: String
    @Guide(description: "One corrective action for this week, with when and how long.")
    var action: String
    @Guide(description: "The ids of the problem or watch facts that show it, like F4.")
    var facts: [String]
}

@Generable(description: "One next step for the next 7 days: a lantern released down the stream.")
struct RiverLanternOut {
    @Guide(description: "One concrete action with how long, in the form 'Do <how many> <length> <Champion> matches'. Never vague.")
    var action: String
    @Guide(description: "The Champion it belongs to, exactly as written in the list, or Any.")
    var champion: String
    @Guide(description: "A weekday and a clock time, like 'Thursday 07:00'. Never 'every day'.")
    var when: String
    @Guide(description: "The id of the fact it answers, like F4.")
    var fact: String
}

@Generable(description: "One first step for a big idea, sized as a quest.")
struct IdeaStepOut {
    @Guide(description: "A short concrete action that starts with a verb and names what is made or done, in the form '<Verb> <a thing for this idea>'.")
    var title: String
    @Guide(description: "small: one 25-minute match. medium: two or three matches. large: more than that.", .anyOf(["small", "medium", "large"]))
    var size: String
    @Guide(description: "The very first physical action, small enough to start in one minute.")
    var firstAction: String
}

enum InsiderOracle {
    /// Whether the on-device model can answer (the words: insider.status.<rawValue>).
    enum Status: String { case ready, off, notEligible = "not_eligible", notReady = "not_ready", unknown }

    static var status: Status {
        switch SystemLanguageModel.default.availability {
        case .available: return .ready
        case .unavailable(let reason):
            switch reason {
            case .appleIntelligenceNotEnabled: return .off
            case .deviceNotEligible: return .notEligible
            case .modelNotReady: return .notReady
            @unknown default: return .unknown
            }
        }
    }

    /// "F3" from "f3", "F3:" or "fact F3"; nil when it names no fact on the sheet.
    static func factID(_ raw: String, _ ids: Set<String>) -> String? {
        guard let r = raw.uppercased().range(of: #"F[0-9]+"#, options: .regularExpression) else { return nil }
        let id = String(raw.uppercased()[r])
        return ids.contains(id) ? id : nil
    }

    static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func array<T: Generable>(_ type: T.Type, _ name: String, _ description: String, min: Int?, max: Int?) -> DynamicGenerationSchema.Property {
        DynamicGenerationSchema.Property(name: name, description: description,
                                         schema: DynamicGenerationSchema(arrayOf: DynamicGenerationSchema(type: T.self, guides: []),
                                                                         minimumElements: min, maximumElements: max))
    }

    /// A reading of the fact sheet (Arena.insiderFacts): the Keeper's words, rising lanterns (strengths),
    /// underwater storms (problems, with a root cause) and river lanterns (next steps). The counts come
    /// from rules.json, the words from en.json. Each item must cite a matching fact, or it is dropped.
    static func read(_ sheet: JSON, t: (String, [String: String]) -> String, rules: JSON) async throws -> (reading: JSON, dropped: Int) {
        let ins = rules["insider"]
        let maxLanterns = ins["max_lanterns"].int ?? 3, maxStorms = ins["max_threats"].int ?? 3, orders = ins["orders"].int ?? 3
        let factsPerItem = ins["facts_per_threat"].int ?? 3
        let champions = sheet["champions"].arrayValue.map(\.stringValue)
        let facts = sheet["facts"].arrayValue
        func label(_ tone: String) -> String { t("insider.tone_labels.\(tone)", [:]) }
        var vars = ["weeks": "\(sheet["weeks"].int ?? 4)", "orders": "\(orders)",
                    "strength": label("good"), "problem": label("threat"), "watch": label("watch"), "summary": label("info")]
        let instructions = t("insider.model.instructions", vars)
        vars["champions"] = champions.isEmpty ? "-" : champions.joined(separator: ", ")
        vars["facts"] = facts.map { "\($0["id"].stringValue) [\(label($0["tone"].stringValue))]: \($0["text"].stringValue)" }.joined(separator: "\n")
        let prompt = t("insider.model.prompt", vars)

        let root = DynamicGenerationSchema(name: "StillPoolReading", description: "The Well Keeper's reading of the player's last weeks.", properties: [
            DynamicGenerationSchema.Property(name: "keeper", description: "The Well Keeper's words: one calm sentence. Plain English. No numbers.",
                                             schema: DynamicGenerationSchema(type: String.self, guides: [])),
            array(RisingLanternOut.self, "lanterns", "Strengths and the summary, as lanterns rising from the pool.", min: nil, max: maxLanterns),
            array(UnderwaterStormOut.self, "storms", "Problem patterns, as storms under the water.", min: nil, max: maxStorms),
            array(RiverLanternOut.self, "river", "Next steps for the next 7 days, as lanterns on the stream.", min: orders, max: orders),
        ])
        let schema = try GenerationSchema(root: root, dependencies: [])
        let session = LanguageModelSession { instructions }
        let content = try await session.respond(to: Prompt { prompt }, schema: schema).content
        let keeper = (try? content.value(String.self, forProperty: "keeper")) ?? ""
        let outLanterns = (try? content.value([RisingLanternOut].self, forProperty: "lanterns")) ?? []
        let outStorms = (try? content.value([UnderwaterStormOut].self, forProperty: "storms")) ?? []
        let outRiver = (try? content.value([RiverLanternOut].self, forProperty: "river")) ?? []

        let ids = Set(facts.map { $0["id"].stringValue })
        let tone = Dictionary(facts.map { ($0["id"].stringValue, $0["tone"].stringValue) }, uniquingKeysWith: { a, _ in a })
        var dropped = 0
        func cited(_ raw: [String], _ tones: Set<String>) -> [String] {
            var fs: [String] = []
            for f in raw where fs.count < factsPerItem {
                if let id = factID(f, ids), tones.contains(tone[id] ?? ""), !fs.contains(id) { fs.append(id) }
            }
            return fs
        }
        var lanterns: [JSON] = []
        for l in outLanterns {
            let fs = cited(l.facts, ["good", "info"])
            if fs.isEmpty || trimmed(l.title).isEmpty { dropped += 1; continue }
            if lanterns.count < maxLanterns {
                lanterns.append(["title": .string(trimmed(l.title)), "insight": .string(trimmed(l.insight)), "facts": .array(fs.map { .string($0) })])
            }
        }
        var storms: [JSON] = []
        for s in outStorms {
            let fs = cited(s.facts, ["threat", "watch"])
            if fs.isEmpty || trimmed(s.name).isEmpty { dropped += 1; continue }
            if storms.count < maxStorms {
                storms.append(["name": .string(trimmed(s.name)), "cause": .string(trimmed(s.cause)), "action": .string(trimmed(s.action)),
                               "facts": .array(fs.map { .string($0) })])
            }
        }
        var river: [JSON] = []
        for o in outRiver {
            guard let id = factID(o.fact, ids), !trimmed(o.action).isEmpty else { dropped += 1; continue }
            let named = champions.first { $0.lowercased() == trimmed(o.champion).lowercased() }
            if river.count < orders {
                river.append(["action": .string(trimmed(o.action)), "champion": named.map { .string($0) } ?? .null,
                              "when": .string(trimmed(o.when)), "fact": .string(id)])
            }
        }
        let reading: JSON = ["oracle": .string(trimmed(keeper)), "lanterns": .array(lanterns), "storms": .array(storms), "river": .array(river)]
        return (reading, dropped)
    }

    /// First steps for a Big Idea: each a quest with a size and a first action.
    static func plan(_ idea: JSON, t: (String, [String: String]) -> String, rules: JSON) async throws -> [JSON] {
        let ins = rules["insider"]
        let least = ins["idea_steps_min"].int ?? 3, most = ins["idea_steps_max"].int ?? 5
        let vars = ["min": "\(least)", "max": "\(most)", "title": idea["title"].stringValue,
                    "why": idea["why"].stringValue.isEmpty ? "-" : idea["why"].stringValue,
                    "someday": idea["someday"].stringValue.isEmpty ? "-" : idea["someday"].stringValue]
        let instructions = t("insider.model.idea_instructions", vars)
        let prompt = t("insider.model.idea_prompt", vars)
        let root = DynamicGenerationSchema(name: "IdeaPlan", description: "First steps that move a big idea forward.", properties: [
            array(IdeaStepOut.self, "steps", "The first steps, smallest and most certain first.", min: least, max: most),
        ])
        let schema = try GenerationSchema(root: root, dependencies: [])
        let session = LanguageModelSession { instructions }
        let content = try await session.respond(to: Prompt { prompt }, schema: schema).content
        let out = (try? content.value([IdeaStepOut].self, forProperty: "steps")) ?? []
        let sizes: Set<String> = ["small", "medium", "large"]
        let steps: [JSON] = out.compactMap { s in
            let title = trimmed(s.title)
            if title.isEmpty { return nil }
            return ["title": .string(title), "size": .string(sizes.contains(s.size) ? s.size : "small"), "first_action": .string(trimmed(s.firstAction))]
        }
        return Array(steps.prefix(most))
    }
}
