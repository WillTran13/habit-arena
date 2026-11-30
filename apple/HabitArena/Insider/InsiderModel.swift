// The All-Being Insider's voice (November 30, 2026). Apple's on-device model (FoundationModels,
// macOS 26 and later, nothing leaves the Mac) reads only the fact sheet the engine counted
// (ArenaCore Planning/Insider.swift) and answers in a fixed shape (guided generation). Every item
// must cite fact ids; an item that cites no known fact is dropped, and the numbers on screen
// always come from the facts, never from the model. The words it is given live in
// locales/en.json (insider.model); the sizes in rules.json (insider).

import ArenaCore
import Foundation
import FoundationModels

@Generable(description: "The All-Being Insider's reading of the player's last weeks.")
struct InsiderReadingOut {
    @Guide(description: "One calm sentence in the voice of an old oracle who watches over the arena. Plain English, at most 20 words. No numbers.")
    var oracle: String
    @Guide(description: "Procrastination patterns the facts show: what keeps the work from happening.", .maximumCount(5))
    var threats: [ThreatOut]
    @Guide(description: "The times the player works best, from the facts.", .maximumCount(4))
    var peaks: [PeakOut]
    @Guide(description: "Concrete next steps for the next 7 days.", .maximumCount(5))
    var orders: [OrderOut]
}

@Generable(description: "A procrastination pattern.")
struct ThreatOut {
    @Guide(description: "A short name for the pattern, 2 to 5 words.")
    var name: String
    @Guide(description: "The ids of the facts that show it, like F3.", .maximumCount(3))
    var facts: [String]
    @Guide(description: "One plain sentence: how to counter it this week. No numbers.")
    var counter: String
}

@Generable(description: "A window when the player works best.")
struct PeakOut {
    @Guide(description: "The id of the fact that shows it, like F2.")
    var fact: String
    @Guide(description: "One plain sentence: how to use this window this week.")
    var use: String
}

@Generable(description: "One concrete next step.")
struct OrderOut {
    @Guide(description: "The action, starting with a verb, at most 12 words.")
    var action: String
    @Guide(description: "The Champion it belongs to, exactly as written in the list, or Any.")
    var champion: String
    @Guide(description: "When to do it, like 'Tuesday 19:00' or 'Tomorrow morning'.")
    var when: String
    @Guide(description: "The id of the fact it answers, like F4.")
    var fact: String
}

@Generable(description: "First steps that move a big idea forward.")
struct IdeaPlanOut {
    @Guide(description: "Concrete steps, smallest and most certain first.", .maximumCount(6))
    var steps: [IdeaStepOut]
}

@Generable(description: "One step, sized as a quest.")
struct IdeaStepOut {
    @Guide(description: "A quest title: a concrete action starting with a verb, at most 10 words.")
    var title: String
    @Guide(description: "small: one 25-minute match. medium: two or three matches. large: more than that.", .anyOf(["small", "medium", "large"]))
    var size: String
    @Guide(description: "The very first physical action, at most 8 words, like 'Open the notes app'.")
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

    /// A reading of the fact sheet (Arena.insiderFacts). Items that cite no known fact are dropped;
    /// the counts come from rules.json, the words from en.json.
    static func read(_ sheet: JSON, t: (String, [String: String]) -> String, rules: JSON) async throws -> (reading: JSON, dropped: Int) {
        let ins = rules["insider"]
        let maxThreats = ins["max_threats"].int ?? 3, maxPeaks = ins["max_peaks"].int ?? 2, orders = ins["orders"].int ?? 3
        let champions = sheet["champions"].arrayValue.map(\.stringValue)
        var vars = ["weeks": "\(sheet["weeks"].int ?? 4)", "threats": "\(maxThreats)", "peaks": "\(maxPeaks)", "orders": "\(orders)"]
        let instructions = t("insider.model.instructions", vars)
        vars["champions"] = champions.isEmpty ? "-" : champions.joined(separator: ", ")
        vars["facts"] = sheet["lines"].stringValue
        let prompt = t("insider.model.prompt", vars)
        let session = LanguageModelSession { instructions }
        let out = try await session.respond(to: Prompt { prompt }, generating: InsiderReadingOut.self).content

        let ids = Set(sheet["facts"].arrayValue.map { $0["id"].stringValue })
        var dropped = 0
        var threats: [JSON] = []
        for t in out.threats {
            var fs: [String] = []
            for f in t.facts { if let id = factID(f, ids), !fs.contains(id) { fs.append(id) } }
            if fs.isEmpty || trimmed(t.name).isEmpty { dropped += 1; continue }
            if threats.count < maxThreats {
                threats.append(["name": .string(trimmed(t.name)), "facts": .array(fs.map { .string($0) }), "counter": .string(trimmed(t.counter))])
            }
        }
        var peaks: [JSON] = []
        for p in out.peaks {
            guard let id = factID(p.fact, ids) else { dropped += 1; continue }
            if peaks.count < maxPeaks && !peaks.contains(where: { $0["fact"].stringValue == id }) {
                peaks.append(["fact": .string(id), "use": .string(trimmed(p.use))])
            }
        }
        var steps: [JSON] = []
        for o in out.orders {
            guard let id = factID(o.fact, ids), !trimmed(o.action).isEmpty else { dropped += 1; continue }
            let named = champions.first { $0.lowercased() == trimmed(o.champion).lowercased() }
            if steps.count < orders {
                steps.append(["action": .string(trimmed(o.action)), "champion": named.map { .string($0) } ?? .null,
                              "when": .string(trimmed(o.when)), "fact": .string(id)])
            }
        }
        let reading: JSON = ["oracle": .string(trimmed(out.oracle)), "threats": .array(threats), "peaks": .array(peaks), "orders": .array(steps)]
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
        let session = LanguageModelSession { instructions }
        let out = try await session.respond(to: Prompt { prompt }, generating: IdeaPlanOut.self).content
        let sizes: Set<String> = ["small", "medium", "large"]
        let steps: [JSON] = out.steps.compactMap { s in
            let title = trimmed(s.title)
            if title.isEmpty { return nil }
            return ["title": .string(title), "size": .string(sizes.contains(s.size) ? s.size : "small"), "first_action": .string(trimmed(s.firstAction))]
        }
        return Array(steps.prefix(most))
    }
}
