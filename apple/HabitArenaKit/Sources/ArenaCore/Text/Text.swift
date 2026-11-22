// t() from static/js/core.js: every word on screen comes from locales/en.json
// (CLAUDE.md principle 2). {name} placeholders are filled from the vars; an unknown
// key shows the key itself, as the web app does.

import Foundation

public struct Words: Sendable {
    public let json: JSON

    public init(json: JSON) { self.json = json }

    public static func load(from url: URL) throws -> Words {
        Words(json: try JSON.parse(data: Data(contentsOf: url)))
    }

    public func value(_ key: String) -> JSON {
        var cur = json
        for part in key.split(separator: ".") { cur = cur[String(part)] }
        return cur
    }

    public func t(_ key: String, _ vars: [String: String] = [:]) -> String {
        var s = value(key).string ?? key
        if !vars.isEmpty { s = Words.fill(s, vars) }
        return s
    }

    /// Replace {word} placeholders (\w+ in JavaScript); unknown names stay as they are.
    public static func fill(_ s: String, _ vars: [String: String]) -> String {
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "{", let close = s[s.index(after: i)...].firstIndex(of: "}") {
                let name = String(s[s.index(after: i)..<close])
                if !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }), let v = vars[name] {
                    out += v
                    i = s.index(after: close)
                    continue
                }
            }
            out.append(s[i])
            i = s.index(after: i)
        }
        return out
    }
}
