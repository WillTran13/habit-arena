// Ported from core/scoring.py (load_rules). config/rules.json is read as it is; the
// engine reads it the way Python does (rules["match"]["min_win_minutes"]), so no rule
// number is ever copied into Swift code (CLAUDE.md principle 1).

import Foundation

public struct Rules: Sendable {
    public let json: JSON

    public init(json: JSON) { self.json = json }

    public static func load(from url: URL) throws -> Rules {
        Rules(json: try JSON.parse(data: Data(contentsOf: url)))
    }

    public subscript(key: String) -> JSON { json[key] }
    public func get(_ key: String, _ fallback: JSON) -> JSON { json.get(key, fallback) }

    public var dayStartHour: Int { json.get("day_start_hour", 4).int ?? 4 }
    public var tiers: [JSON] { json["tiers"].arrayValue }
    public var seasons: [JSON] { json["seasons"].arrayValue }
    public var match: JSON { json["match"] }
    public var scoring: JSON { json["scoring"] }
    public var limits: JSON { json["limits"] }
}
