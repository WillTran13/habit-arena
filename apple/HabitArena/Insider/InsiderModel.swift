// The All-Being Insider's voice (November 30, 2026). Apple's on-device model (FoundationModels,
// macOS 26 and later, nothing leaves the Mac) reads only the fact sheet the engine counted
// (ArenaCore Planning/Insider.swift) and answers in a fixed shape (guided generation). Each fact
// is labelled a strength, a problem, a watch or the summary. A threat must cite a problem or a
// watch, a peak window a strength, an order any fact; an item that cites no such fact is dropped,
// and the numbers on screen always come from the facts, never from the model. The counts come
// from rules.json (insider) at run time, through a dynamic schema; the words from en.json.

import ArenaCore
import Foundation
import FoundationModels

@Generable(description: "A procrastination pattern: what keeps the work from happening.")
struct ThreatOut {
    @Guide(description: "A short, plain name for the pattern this player shows.")
    var name: String
    @Guide(description: "The ids of the problem or watch facts that show it, like F4.")
    var facts: [String]
    @Guide(description: "One concrete action for this week that answers this pattern, with when and how long.")
    var counter: String
}

@Generable(description: "A window when the player works best.")
struct PeakOut {
    @Guide(description: "The id of the strength fact that shows it, like F2.")
    var fact: String
    @Guide(description: "One concrete way to use this window this week, with a weekday and a time from the facts.")
    var use: String
}

@Generable(description: "One concrete step for the next 7 days.")
struct OrderOut {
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

    /// A reading of the fact sheet (Arena.insiderFacts): the counts from rules.json, the words from en.json.
    static func read(_ sheet: JSON, t: (String, [String: String]) -> String, rules: JSON) async throws -> (reading: JSON, dropped: Int) {
        let ins = rules["insider"]
        let maxThreats = ins["max_threats"].int ?? 3, maxPeaks = ins["max_peaks"].int ?? 2, orders = ins["orders"].int ?? 3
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

        let root = DynamicGenerationSchema(name: "InsiderReading", description: "The All-Being Insider's reading of the player's last weeks.", properties: [
            DynamicGenerationSchema.Property(name: "oracle", description: "One calm sentence in the voice of an old oracle. Plain English. No numbers.",
                                             schema: DynamicGenerationSchema(type: String.self, guides: [])),
            array(ThreatOut.self, "threats", "Problem patterns the facts show.", min: nil, max: maxThreats),
            array(PeakOut.self, "peaks", "The windows when the player works best.", min: nil, max: maxPeaks),
            array(OrderOut.self, "orders", "Concrete steps for the next 7 days.", min: orders, max: orders),
        ])
        let schema = try GenerationSchema(root: root, dependencies: [])
        let session = LanguageModelSession { instructions }
        let content = try await session.respond(to: Prompt { prompt }, schema: schema).content
        let oracle = (try? content.value(String.self, forProperty: "oracle")) ?? ""
        let outThreats = (try? content.value([ThreatOut].self, forProperty: "threats")) ?? []
        let outPeaks = (try? content.value([PeakOut].self, forProperty: "peaks")) ?? []
        let outOrders = (try? content.value([OrderOut].self, forProperty: "orders")) ?? []

        let ids = Set(facts.map { $0["id"].stringValue })
        let tone = Dictionary(facts.map { ($0["id"].stringValue, $0["tone"].stringValue) }, uniquingKeysWith: { a, _ in a })
        var dropped = 0
        var threats: [JSON] = []
        for th in outThreats {
            var fs: [String] = []
            for f in th.facts {
                if let id = factID(f, ids), ["threat", "watch"].contains(tone[id] ?? ""), !fs.contains(id), fs.count < factsPerItem { fs.append(id) }
            }
            if fs.isEmpty || trimmed(th.name).isEmpty { dropped += 1; continue }
            if threats.count < maxThreats {
                threats.append(["name": .string(trimmed(th.name)), "facts": .array(fs.map { .string($0) }), "counter": .string(trimmed(th.counter))])
            }
        }
        var peaks: [JSON] = []
        for pk in outPeaks {
            guard let id = factID(pk.fact, ids), tone[id] == "good" else { dropped += 1; continue }
            if peaks.count < maxPeaks && !peaks.contains(where: { $0["fact"].stringValue == id }) {
                peaks.append(["fact": .string(id), "use": .string(trimmed(pk.use))])
            }
        }
        var steps: [JSON] = []
        for o in outOrders {
            guard let id = factID(o.fact, ids), !trimmed(o.action).isEmpty else { dropped += 1; continue }
            let named = champions.first { $0.lowercased() == trimmed(o.champion).lowercased() }
            if steps.count < orders {
                steps.append(["action": .string(trimmed(o.action)), "champion": named.map { .string($0) } ?? .null,
                              "when": .string(trimmed(o.when)), "fact": .string(id)])
            }
        }
        let reading: JSON = ["oracle": .string(trimmed(oracle)), "threats": .array(threats), "peaks": .array(peaks), "orders": .array(steps)]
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
