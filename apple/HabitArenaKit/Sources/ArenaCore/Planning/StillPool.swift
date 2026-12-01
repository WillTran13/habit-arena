// The Still Pool (docs/STILL_POOL.md): what is in the Iron Saint's cave.
// A reading's lanterns (what works), koi (setbacks) and lotus (next steps), as things with stable
// ids, an order and a look. Pure: no clock, no places on the screen (the app's scene.json has
// those), nothing stored. A lantern's shape, a koi's size and whether a lotus has been released
// are worked out each time from the facts and the open quests, so they never go stale.
// (A stored reading keeps its first names: "storms" are the setbacks, "river" the next steps.)

import Foundation

public struct PoolThing: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case keeper, saint, lantern, koi, lotus }
    public let id: String
    public let kind: Kind
    /// A lantern's shape (round: the summary; tall: a peak window; small: a strength), a koi's
    /// look (big: a problem; small: something to watch; calm: its fix is an open quest), or "".
    public let variant: String
    /// Its place among its kind: the spot it takes, and the order the keys walk.
    public let order: Int
    /// What it shows: the reading's item, as stored.
    public let data: JSON
}

public enum StillPool {
    /// How many of each kind the cave has room for (the app's scene.json).
    public struct Places: Sendable {
        public var lanterns: Int, koi: Int, lotus: Int
        public init(lanterns: Int, koi: Int, lotus: Int) {
            self.lanterns = lanterns; self.koi = koi; self.lotus = lotus
        }
    }

    static let peakCodes: Set<String> = ["peak_span", "best_days", "best_day", "prime_use"]

    /// A quest's or an action's words, for comparing: lower case, single spaces, no space at the ends.
    public static func key(_ title: String) -> String {
        title.lowercased().split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).joined(separator: " ")
    }

    /// A reading's lanterns, setbacks ("storms") and next steps ("river"), as stored. A reading
    /// saved before the Still Pool used threats, peaks and orders: they map to the same things.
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

    /// The id of the thing for the item at `index` of a reading's list of that kind (as stored).
    public static func id(_ reading: JSON, _ kind: PoolThing.Kind, _ index: Int) -> String {
        "r" + (reading["id"].int.map(String.init) ?? reading["id"].stringValue) + "-\(kind.rawValue)-\(index)"
    }

    /// Everything in the cave for a saved reading (or none yet).
    /// `openQuests` holds the open quests' titles, each through `key`.
    public static func things(reading: JSON?, openQuests: Set<String>, places: Places) -> [PoolThing] {
        var out = [PoolThing(id: "keeper", kind: .keeper, variant: "", order: 0, data: .null),
                   PoolThing(id: "saint", kind: .saint, variant: "", order: 0, data: .null)]
        if let reading, !reading.isNull {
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
                out.append(PoolThing(id: id(reading, .lantern, l.index), kind: .lantern, variant: l.shape, order: n, data: l.data))
            }

            // Koi, one for each setback: big ones (they cite a problem) first, then small ones
            // (only things to watch). A koi whose fix is an open quest swims calm.
            var stated: [(rank: Int, index: Int, look: String, data: JSON)] = []
            for (i, s) in storms.enumerated() {
                let big = cited(s).contains { $0["tone"].stringValue == "threat" }
                let acted = !key(s["action"].stringValue).isEmpty && openQuests.contains(key(s["action"].stringValue))
                stated.append((big ? 0 : 1, i, acted ? "calm" : big ? "big" : "small", s))
            }
            stated.sort { ($0.rank, $0.index) < ($1.rank, $1.index) }
            for (n, s) in stated.prefix(places.koi).enumerated() {
                out.append(PoolThing(id: id(reading, .koi, s.index), kind: .koi, variant: s.look, order: n, data: s.data))
            }

            // Lotus, one for each next step: each keeps its spot; one whose words are an open quest
            // has been released.
            for (i, o) in river.prefix(places.lotus).enumerated() where !openQuests.contains(key(o["action"].stringValue)) {
                out.append(PoolThing(id: id(reading, .lotus, i), kind: .lotus, variant: "", order: i, data: o))
            }
        }
        return out
    }

    /// How many of these readings (their `created_at`) were asked for on the habit day of `now`.
    /// The habit day begins at `dayStartHour` local time (04:00): a reading at 02:00 belongs to the
    /// day before. The Saint speaks once a day (rules insider.prayers_per_day). A time with no zone
    /// is read as local time; one that cannot be read is not counted.
    public static func readingsToday(_ created: [String], now: Date, dayStartHour: Int, zone: TimeZone = .current) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        func habitDay(_ d: Date) -> String {
            let c = cal.dateComponents([.year, .month, .day], from: d.addingTimeInterval(-Double(dayStartHour) * 3600))
            return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }
        let today = habitDay(now)
        return created.filter { text in
            switch Timestamps.parse(text) {
            case .aware(let at): return habitDay(Date(timeIntervalSince1970: Double(at.epoch))) == today
            case .naive(let wall): return wall.logicalDay(dayStartHour: dayStartHour).iso == today
            case nil: return false
            }
        }.count
    }

    /// The calendar day a reading was asked on, where you are (yyyy-MM-dd). Readings are stamped in
    /// UTC: one asked at 21:00 in California is already "tomorrow" there, and showed tomorrow's date.
    public static func localDay(_ created: String, zone: TimeZone = .current) -> String {
        guard case .aware(let at)? = Timestamps.parse(created) else { return String(created.prefix(10)) }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(at.epoch)))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The order the arrow keys walk: the Keeper, the Saint, lanterns, koi, lotus.
    public static func walk(_ things: [PoolThing]) -> [PoolThing] {
        let rank: [PoolThing.Kind: Int] = [.keeper: 0, .saint: 1, .lantern: 2, .koi: 3, .lotus: 4]
        return things.sorted { (rank[$0.kind] ?? 9, $0.order) < (rank[$1.kind] ?? 9, $1.order) }
    }
}
