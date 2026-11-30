// The Still Pool (docs/STILL_POOL.md, November 30, 2026): what is in the Well Keeper's cave.
// A reading's golden lanterns, storms and river lanterns, and the open Big Ideas, as things with
// stable ids, an order and a look. Pure: no clock, no places on the screen (the app's scene.json
// has those), nothing stored. A lantern's shape, a storm's state and whether a river lantern has
// left are worked out each time from the facts and the open quests, so they never go stale.

import Foundation

public struct PoolThing: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case keeper, lantern, storm, river, idea, altar, tablet }
    public let id: String
    public let kind: Kind
    /// A lantern's shape (round: the summary; tall: a peak window; small: a strength), a storm's
    /// state (forming, full, breaking), or "".
    public let variant: String
    /// Its place among its kind: the mooring it takes, and the order the keys walk.
    public let order: Int
    /// What it shows: the reading's item, or the Big Idea, as stored.
    public let data: JSON
    /// A Big Idea's share of quests done (0 ... 1); 1 for everything else.
    public let glow: Double
}

public enum StillPool {
    /// How many of each kind the cave has room for (the app's scene.json).
    public struct Places: Sendable {
        public var lanterns: Int, storms: Int, river: Int, ideas: Int
        public init(lanterns: Int, storms: Int, river: Int, ideas: Int) {
            self.lanterns = lanterns; self.storms = storms; self.river = river; self.ideas = ideas
        }
    }

    static let peakCodes: Set<String> = ["peak_span", "best_days", "best_day", "prime_use"]

    /// A quest's or an action's words, for comparing: lower case, single spaces, no space at the ends.
    public static func key(_ title: String) -> String {
        title.lowercased().split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).joined(separator: " ")
    }

    /// A reading's lanterns, storms and river lanterns. A reading saved before the Still Pool used
    /// threats, peaks and orders: they map to the same things.
    public static func parts(_ r: JSON) -> (lanterns: [JSON], storms: [JSON], river: [JSON]) {
        var lanterns = r["lanterns"].arrayValue
        if lanterns.isEmpty {
            lanterns = r["peaks"].arrayValue.map { x -> JSON in ["title": "", "insight": x["use"], "facts": [x["fact"]]] }
        }
        var storms = r["storms"].arrayValue
        if storms.isEmpty {
            storms = r["threats"].arrayValue.map { x -> JSON in ["name": x["name"], "cause": "", "action": x["counter"], "facts": x["facts"]] }
        }
        let river = r["river"].arrayValue.isEmpty ? r["orders"].arrayValue : r["river"].arrayValue
        return (lanterns, storms, river)
    }

    /// Everything in the cave for a saved reading (or none yet) and the Big Ideas.
    /// `openQuests` holds the open quests' titles, each through `key`.
    public static func things(reading: JSON?, ideas: [JSON], openQuests: Set<String>, places: Places) -> [PoolThing] {
        var out = [PoolThing(id: "keeper", kind: .keeper, variant: "", order: 0, data: .null, glow: 1)]
        if let reading, !reading.isNull {
            let rid = "r" + (reading["id"].int.map(String.init) ?? reading["id"].stringValue)
            let facts = Dictionary(reading["facts"].arrayValue.map { ($0["id"].stringValue, $0) }, uniquingKeysWith: { a, _ in a })
            let (lanterns, storms, river) = parts(reading["reading"])
            func cited(_ item: JSON) -> [JSON] { item["facts"].arrayValue.compactMap { facts[$0.stringValue] } }

            // Golden lanterns: the summary (it cites the total) first, then peak windows, then strengths.
            var summaryTaken = false
            var shaped: [(rank: Int, index: Int, shape: String, data: JSON)] = []
            for (i, l) in lanterns.enumerated() {
                let codes = Set(cited(l).map { $0["code"].stringValue })
                if codes.contains("total") && !summaryTaken {
                    summaryTaken = true
                    shaped.append((0, i, "round", l))
                } else if !codes.isDisjoint(with: peakCodes) {
                    shaped.append((1, i, "tall", l))
                } else if !codes.contains("total") || codes.count > 1 {
                    shaped.append((2, i, "small", l))
                }
                // A second lantern that cites only the total says nothing new: it is left out.
            }
            shaped.sort { ($0.rank, $0.index) < ($1.rank, $1.index) }
            for (n, l) in shaped.prefix(places.lanterns).enumerated() {
                out.append(PoolThing(id: "\(rid)-lantern-\(l.index)", kind: .lantern, variant: l.shape, order: n, data: l.data, glow: 1))
            }

            // Storms: full ones (they cite a problem) first, then forming ones (only things to watch).
            var stated: [(rank: Int, index: Int, state: String, data: JSON)] = []
            for (i, s) in storms.enumerated() {
                let full = cited(s).contains { $0["tone"].stringValue == "threat" }
                let acted = !key(s["action"].stringValue).isEmpty && openQuests.contains(key(s["action"].stringValue))
                stated.append((full ? 0 : 1, i, acted ? "breaking" : full ? "full" : "forming", s))
            }
            stated.sort { ($0.rank, $0.index) < ($1.rank, $1.index) }
            for (n, s) in stated.prefix(places.storms).enumerated() {
                out.append(PoolThing(id: "\(rid)-storm-\(s.index)", kind: .storm, variant: s.state, order: n, data: s.data, glow: 1))
            }

            // River lanterns: each keeps its mooring; one whose words are an open quest has left.
            for (i, o) in river.prefix(places.river).enumerated() where !openQuests.contains(key(o["action"].stringValue)) {
                out.append(PoolThing(id: "\(rid)-river-\(i)", kind: .river, variant: "", order: i, data: o, glow: 1))
            }
        }
        out.append(PoolThing(id: "altar", kind: .altar, variant: "", order: 0, data: .null, glow: 1))
        // Open Big Ideas: lanterns moored by the altar, brighter as their quests get done.
        for (n, idea) in ideas.filter({ $0["status"].stringValue == "open" }).prefix(places.ideas).enumerated() {
            let quests = idea["quests"].arrayValue.count
            let share = quests == 0 ? 0 : Double(idea["quests_done"].int ?? 0) / Double(quests)
            let id = idea["id"].int.map(String.init) ?? idea["id"].stringValue
            out.append(PoolThing(id: "idea-\(id)", kind: .idea, variant: "", order: n, data: idea, glow: max(0, min(1, share))))
        }
        out.append(PoolThing(id: "tablet", kind: .tablet, variant: "", order: 0, data: .null, glow: 1))
        return out
    }

    /// The order the arrow keys walk: the Keeper, lanterns, storms, river lanterns, the altar, its ideas, the tablet.
    public static func walk(_ things: [PoolThing]) -> [PoolThing] {
        let rank: [PoolThing.Kind: Int] = [.keeper: 0, .lantern: 1, .storm: 2, .river: 3, .altar: 4, .idea: 5, .tablet: 6]
        return things.sorted { (rank[$0.kind] ?? 9, $0.order) < (rank[$1.kind] ?? 9, $1.order) }
    }
}
