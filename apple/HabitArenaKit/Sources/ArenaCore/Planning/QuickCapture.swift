// Ported from core/tree.py (quick capture and due-date words) at commit a39408a.
// "read ch 4 #DL tomorrow": #tag picks a Champion, a date word sets the due date,
// !main makes it the Main Quest, ~s ~m ~l set the size. Regex patterns are the same
// as Python's; \w and \b are Unicode-aware in both (trap 14).

import Foundation

let WEEKDAY_WORDS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
let MONTH_WORDS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
let DATE_PATTERNS = [
    #"\bin \d{1,3} days?\b"#,
    #"\bnext week\b"#,
    #"\b(?:today|tonight|tomorrow)\b"#,
    #"\b(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b"#,
    #"\b(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]* \d{1,2}\b"#,
    #"\b\d{4}-\d{2}-\d{2}\b"#,
]

/// A tiny wrapper so the port reads like Python's re module.
struct PyRegex {
    let re: NSRegularExpression?
    init(_ pattern: String, ignoreCase: Bool = false) {
        // Patterns are fixed strings in this file; a bad one would only stop matching (tests catch it).
        re = try? NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }
    func search(_ s: String) -> (range: Range<String.Index>, groups: [String?])? {
        let ns = s as NSString
        guard let re, let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)),
              let r = Range(m.range, in: s) else { return nil }
        var groups: [String?] = []
        if m.numberOfRanges > 1 {
            for i in 1..<m.numberOfRanges {
                let gr = m.range(at: i)
                groups.append(gr.location == NSNotFound ? nil : ns.substring(with: gr))
            }
        }
        return (r, groups)
    }
    func fullMatch(_ s: String) -> [String?]? {
        guard let m = search(s), m.range == s.startIndex..<s.endIndex else { return nil }
        return m.groups
    }
    func sub(_ s: String, _ with: String) -> String {
        let ns = s as NSString
        guard let re else { return s }
        return re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: ns.length),
                                           withTemplate: NSRegularExpression.escapedTemplate(for: with))
    }
}

/// The characters Python's str.isspace() accepts: what strip() and split() remove by default.
let PY_WHITESPACE: Set<Unicode.Scalar> = Set(
    [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x1C, 0x1D, 0x1E, 0x1F, 0x20, 0x85, 0xA0, 0x1680,
     0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A,
     0x2028, 0x2029, 0x202F, 0x205F, 0x3000].compactMap { Unicode.Scalar($0) })

/// str.strip(chars) in Python, by code point (so "\r\n" at the end goes, like in Python).
func pyStrip(_ s: String, _ chars: String? = nil) -> String {
    let set = chars.map { Set($0.unicodeScalars) } ?? PY_WHITESPACE
    let u = Array(s.unicodeScalars)
    var a = 0, b = u.count
    while a < b, set.contains(u[a]) { a += 1 }
    while b > a, set.contains(u[b - 1]) { b -= 1 }
    var v = String.UnicodeScalarView()
    v.append(contentsOf: u[a..<b])
    return String(v)
}

/// str.lstrip() and str.rstrip() with Python's default whitespace.
func pyLStrip(_ s: String) -> String {
    var v = String.UnicodeScalarView()
    v.append(contentsOf: s.unicodeScalars.drop { PY_WHITESPACE.contains($0) })
    return String(v)
}
func pyRStrip(_ s: String) -> String {
    let u = Array(s.unicodeScalars)
    var b = u.count
    while b > 0, PY_WHITESPACE.contains(u[b - 1]) { b -= 1 }
    var v = String.UnicodeScalarView()
    v.append(contentsOf: u[0..<b])
    return String(v)
}

/// str.split() with no argument: runs of whitespace separate, empty parts are dropped.
func pySplit(_ s: String) -> [String] {
    var out: [String] = []
    var cur = String.UnicodeScalarView()
    for c in s.unicodeScalars {
        if PY_WHITESPACE.contains(c) {
            if !cur.isEmpty { out.append(String(cur)); cur = String.UnicodeScalarView() }
        } else { cur.append(c) }
    }
    if !cur.isEmpty { out.append(String(cur)) }
    return out
}

extension Arena {
    func resolveDueHint(_ hint: String?, today todayIn: LocalDay? = nil) -> String? {
        guard let hint, !hint.isEmpty else { return nil }
        let today = todayIn ?? self.today
        let h = pyStrip(hint).lowercased()
        if h == "today" || h == "tonight" { return today.iso }
        if h == "tomorrow" { return (today + 1).iso }
        if h == "next week" { return (today + (7 - today.pythonWeekday)).iso }
        if let g = PyRegex(#"in (\d{1,3}) days?"#).fullMatch(h), let n = g.first.flatMap({ $0 }).flatMap(Int.init) {
            return (today + n).iso
        }
        for (i, name) in WEEKDAY_WORDS.enumerated() where h == name || h == String(name.prefix(3)) {
            var delta = floorMod(i - today.pythonWeekday, 7)
            if delta == 0 { delta = 7 }
            return (today + delta).iso
        }
        if let g = PyRegex(#"([a-z]{3})[a-z]* (\d{1,2})"#).fullMatch(h), let mon = g[0], let idx = MONTH_WORDS.firstIndex(of: mon),
           let dd = g[1].flatMap(Int.init) {
            guard var d = LocalDay(year: today.year, month: idx + 1, day: dd) else { return nil }
            if d < today { guard let n = LocalDay(year: today.year + 1, month: idx + 1, day: dd) else { return nil }; d = n }
            return d.iso
        }
        return LocalDay(iso: h)?.iso
    }

    func defaultChampionID(_ champions: [JSON]) -> JSON {
        for c in champions where !c["is_vitality"].truthy && !c["is_benched"].truthy && c["id"] != "vitality" {
            return c["id"]
        }
        return champions.first?["id"] ?? .null
    }

    /// parse_quick_capture()
    public func parseQuickCapture(_ text: String, _ champions: [JSON], today: LocalDay? = nil) -> JSON {
        var raw = pyStrip(text)
        var target: JSON?
        if let m = PyRegex(#"#([\w-]+)"#).search(raw), let tagRaw = m.groups.first ?? nil {
            let tag = tagRaw.lowercased()
            for c in champions {
                let name = c["name"].stringValue.lowercased()
                let words = name.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                let initials = words.compactMap { $0.first.map(String.init) }.joined()
                if tag == c["id"].stringValue.lowercased() || tag == initials
                    || name.replacingOccurrences(of: " ", with: "").hasPrefix(tag) || words.contains(tag) {
                    target = c["id"]; break
                }
            }
            if target == nil {
                for c in champions where c["name"].stringValue.lowercased().contains(tag) { target = c["id"]; break }
            }
            raw = pyStrip(PyRegex(#"#[\w-]+"#).sub(raw, ""))
        }
        var size = "small"
        if let m = PyRegex(#"(?:^|\s)~([sml])\b"#, ignoreCase: true).search(raw), let g = m.groups.first ?? nil {
            size = ["s": "small", "m": "medium", "l": "large"][g.lowercased()] ?? "small"
            raw = pyStrip(PyRegex(#"(?:^|\s)~[sml]\b"#, ignoreCase: true).sub(raw, " "))
        }
        let isMain = PyRegex(#"(?:^|\s)!main\b"#, ignoreCase: true).search(raw) != nil
        raw = pyStrip(PyRegex(#"(?:^|\s)!main\b"#, ignoreCase: true).sub(raw, " "))
        var hint: String?
        for pat in DATE_PATTERNS {
            if let m = PyRegex(pat, ignoreCase: true).search(raw) {
                hint = String(raw[m.range]).lowercased()
                raw = pyStrip(String(raw[..<m.range.lowerBound]) + String(raw[m.range.upperBound...]))
                break
            }
        }
        let title = pyStrip(PyRegex(#"\s+"#).sub(raw, " "), " ,.-")
        return [
            "title": .string(title),
            "champion_id": target ?? defaultChampionID(champions),
            "champion_matched": .bool(target != nil),
            "due_date_hint": JSON(hint),
            "due_date": JSON(resolveDueHint(hint, today: today)),
            "size": .string(size),
            "is_main_quest": .bool(isMain),
        ]
    }
}
