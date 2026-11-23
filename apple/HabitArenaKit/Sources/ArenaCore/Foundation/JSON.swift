// A JSON value that behaves like Python's json module: objects keep their key order,
// numbers keep int vs float, and dumping matches json.dumps() byte for byte
// (separators ", " and ": ", the same escapes, the same float format).
// The engine is a line-by-line port of Python code that passes dicts around, so the
// port passes JSON values around too (docs/SWIFT_TRANSITION.md, section 6).

import Foundation

public struct JSONObject: Sendable, Equatable, Sequence {
    public private(set) var keys: [String] = []
    private var storage: [String: JSON] = [:]

    public init() {}
    public init(_ pairs: [(String, JSON)]) {
        for (k, v) in pairs { self[k] = v }
    }

    public subscript(key: String) -> JSON? {
        get { storage[key] }
        set {
            if let v = newValue {
                if storage.updateValue(v, forKey: key) == nil { keys.append(key) }
            } else if storage.removeValue(forKey: key) != nil {
                keys.removeAll { $0 == key }
            }
        }
    }

    public var count: Int { keys.count }
    public var isEmpty: Bool { keys.isEmpty }
    public func has(_ key: String) -> Bool { storage[key] != nil }
    public var values: [JSON] { keys.map { storage[$0] ?? .null } }
    public var pairs: [(String, JSON)] { keys.map { ($0, storage[$0] ?? .null) } }

    public func makeIterator() -> IndexingIterator<[(String, JSON)]> { pairs.makeIterator() }

    /// Python dict.update(): existing keys keep their place.
    public mutating func merge(_ other: JSONObject) {
        for (k, v) in other.pairs { self[k] = v }
    }

    public func filtered(_ keep: (String, JSON) -> Bool) -> JSONObject {
        JSONObject(pairs.filter { keep($0.0, $0.1) })
    }

    public static func == (a: JSONObject, b: JSONObject) -> Bool {
        guard a.count == b.count else { return false }
        for (k, v) in a.storage {
            guard let w = b.storage[k], v == w else { return false }
        }
        return true
    }
}

public enum JSON: Sendable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSON])
    case object(JSONObject)

    // MARK: Python-like equality (1 == 1.0)
    public static func == (a: JSON, b: JSON) -> Bool {
        switch (a, b) {
        case (.null, .null): return true
        case let (.bool(x), .bool(y)): return x == y
        case let (.int(x), .int(y)): return x == y
        case let (.double(x), .double(y)): return x == y
        case let (.int(x), .double(y)), let (.double(y), .int(x)): return Double(x) == y
        case let (.string(x), .string(y)): return x == y
        case let (.array(x), .array(y)): return x == y
        case let (.object(x), .object(y)): return x == y
        default: return false
        }
    }

    // MARK: Access
    public subscript(key: String) -> JSON {
        get { if case let .object(o) = self { return o[key] ?? .null }; return .null }
        set {
            if case var .object(o) = self { o[key] = newValue; self = .object(o) }
            else if case .null = self { var o = JSONObject(); o[key] = newValue; self = .object(o) }
        }
    }
    public subscript(index: Int) -> JSON {
        if case let .array(a) = self, index >= 0, index < a.count { return a[index] }
        return .null
    }

    public var isNull: Bool { if case .null = self { return true }; return false }
    public var string: String? { if case let .string(s) = self { return s }; return nil }
    public var bool: Bool? { if case let .bool(b) = self { return b }; return nil }
    public var array: [JSON]? { if case let .array(a) = self { return a }; return nil }
    public var object: JSONObject? { if case let .object(o) = self { return o }; return nil }
    /// Int for an int (or a bool, like Python); a float that is whole also counts.
    public var int: Int? {
        switch self {
        case let .int(i): return i
        case let .bool(b): return b ? 1 : 0
        case let .double(d): return d.isFinite && d == d.rounded() && abs(d) < 9.2e18 ? Int(d) : nil
        default: return nil
        }
    }
    public var double: Double? {
        switch self {
        case let .int(i): return Double(i)
        case let .double(d): return d
        case let .bool(b): return b ? 1 : 0
        default: return nil
        }
    }
    public var isNumber: Bool {
        switch self { case .int, .double: return true; default: return false }
    }
    public var arrayValue: [JSON] { array ?? [] }
    public var objectValue: JSONObject { object ?? JSONObject() }
    public var stringValue: String { string ?? "" }

    /// Python dict.get(key): None when missing (or when the value is null).
    public func get(_ key: String) -> JSON? {
        guard case let .object(o) = self, let v = o[key] else { return nil }
        return v
    }
    /// Python dict.get(key, default): the default only when the key is missing.
    public func get(_ key: String, _ fallback: JSON) -> JSON {
        guard case let .object(o) = self, let v = o[key] else { return fallback }
        return v
    }
    public func has(_ key: String) -> Bool { object?.has(key) ?? false }

    /// Python truthiness.
    public var truthy: Bool {
        switch self {
        case .null: return false
        case let .bool(b): return b
        case let .int(i): return i != 0
        case let .double(d): return d != 0
        case let .string(s): return !s.isEmpty
        case let .array(a): return !a.isEmpty
        case let .object(o): return !o.isEmpty
        }
    }

    /// `x or y` in Python.
    public func or(_ other: @autoclosure () -> JSON) -> JSON { truthy ? self : other() }
}

// MARK: - Literals

extension JSON: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
                ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral,
                ExpressibleByNilLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .int(value) }
    public init(floatLiteral value: Double) { self = .double(value) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: JSON...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, JSON)...) { self = .object(JSONObject(elements)) }
    public init(nilLiteral: ()) { self = .null }
}

extension JSON {
    public init(_ s: String?) { self = s.map { .string($0) } ?? .null }
    public init(_ i: Int?) { self = i.map { .int($0) } ?? .null }
    public init(_ d: Double?) { self = d.map { .double($0) } ?? .null }
    public init(_ b: Bool?) { self = b.map { .bool($0) } ?? .null }
    public init(_ a: [JSON]) { self = .array(a) }
    public init(_ o: JSONObject) { self = .object(o) }
    public init(strings: [String]) { self = .array(strings.map { .string($0) }) }
}

// MARK: - Parsing (Python json.loads)

public struct JSONParseError: Error, CustomStringConvertible {
    public let message: String
    public var description: String { message }
}

extension JSON {
    public static func parse(_ text: String) throws -> JSON {
        var p = JSONParser(Array(text.utf8))
        p.skipSpace()
        let v = try p.value()
        p.skipSpace()
        guard p.i == p.b.count else { throw JSONParseError(message: "Extra data") }
        return v
    }
    public static func parse(data: Data) throws -> JSON {
        guard let s = String(data: data, encoding: .utf8) else { throw JSONParseError(message: "not UTF-8") }
        return try parse(s)
    }
}

private struct JSONParser {
    let b: [UInt8]
    var i = 0
    init(_ bytes: [UInt8]) { b = bytes }

    mutating func skipSpace() {
        while i < b.count, b[i] == 0x20 || b[i] == 0x0A || b[i] == 0x0D || b[i] == 0x09 { i += 1 }
    }
    func fail(_ m: String) -> JSONParseError { JSONParseError(message: "\(m) at \(i)") }

    mutating func literal(_ word: String, _ v: JSON) throws -> JSON {
        let w = Array(word.utf8)
        guard i + w.count <= b.count, Array(b[i..<(i + w.count)]) == w else { throw fail("bad literal") }
        i += w.count
        return v
    }

    mutating func value() throws -> JSON {
        guard i < b.count else { throw fail("unexpected end") }
        switch b[i] {
        case UInt8(ascii: "{"): return try object()
        case UInt8(ascii: "["): return try array()
        case UInt8(ascii: "\""): return .string(try string())
        case UInt8(ascii: "t"): return try literal("true", .bool(true))
        case UInt8(ascii: "f"): return try literal("false", .bool(false))
        case UInt8(ascii: "n"): return try literal("null", .null)
        case UInt8(ascii: "N"): return try literal("NaN", .double(.nan))
        case UInt8(ascii: "I"): return try literal("Infinity", .double(.infinity))
        default: return try number()
        }
    }

    mutating func object() throws -> JSON {
        i += 1
        var o = JSONObject()
        skipSpace()
        if i < b.count, b[i] == UInt8(ascii: "}") { i += 1; return .object(o) }
        while true {
            skipSpace()
            guard i < b.count, b[i] == UInt8(ascii: "\"") else { throw fail("expected key") }
            let k = try string()
            skipSpace()
            guard i < b.count, b[i] == UInt8(ascii: ":") else { throw fail("expected :") }
            i += 1
            skipSpace()
            o[k] = try value()
            skipSpace()
            guard i < b.count else { throw fail("unexpected end") }
            if b[i] == UInt8(ascii: ",") { i += 1; continue }
            if b[i] == UInt8(ascii: "}") { i += 1; return .object(o) }
            throw fail("expected , or }")
        }
    }

    mutating func array() throws -> JSON {
        i += 1
        var a: [JSON] = []
        skipSpace()
        if i < b.count, b[i] == UInt8(ascii: "]") { i += 1; return .array(a) }
        while true {
            skipSpace()
            a.append(try value())
            skipSpace()
            guard i < b.count else { throw fail("unexpected end") }
            if b[i] == UInt8(ascii: ",") { i += 1; continue }
            if b[i] == UInt8(ascii: "]") { i += 1; return .array(a) }
            throw fail("expected , or ]")
        }
    }

    mutating func hex4() throws -> UInt32 {
        guard i + 4 <= b.count else { throw fail("bad escape") }
        var v: UInt32 = 0
        for _ in 0..<4 {
            let c = b[i]
            let d: UInt32
            switch c {
            case 0x30...0x39: d = UInt32(c - 0x30)
            case 0x41...0x46: d = UInt32(c - 0x41 + 10)
            case 0x61...0x66: d = UInt32(c - 0x61 + 10)
            default: throw fail("bad hex")
            }
            v = v * 16 + d
            i += 1
        }
        return v
    }

    mutating func string() throws -> String {
        i += 1
        var out = [UInt8]()
        while true {
            guard i < b.count else { throw fail("unterminated string") }
            let c = b[i]
            if c == UInt8(ascii: "\"") { i += 1; break }
            if c < 0x20 { throw fail("invalid control character") }
            if c == UInt8(ascii: "\\") {
                i += 1
                guard i < b.count else { throw fail("bad escape") }
                let e = b[i]
                i += 1
                switch e {
                case UInt8(ascii: "\""): out.append(0x22)
                case UInt8(ascii: "\\"): out.append(0x5C)
                case UInt8(ascii: "/"): out.append(0x2F)
                case UInt8(ascii: "b"): out.append(0x08)
                case UInt8(ascii: "f"): out.append(0x0C)
                case UInt8(ascii: "n"): out.append(0x0A)
                case UInt8(ascii: "r"): out.append(0x0D)
                case UInt8(ascii: "t"): out.append(0x09)
                case UInt8(ascii: "u"):
                    var code = try hex4()
                    if code >= 0xD800 && code < 0xDC00, i + 6 <= b.count, b[i] == UInt8(ascii: "\\"), b[i + 1] == UInt8(ascii: "u") {
                        let save = i
                        i += 2
                        let low = try hex4()
                        if low >= 0xDC00 && low < 0xE000 {
                            code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                        } else { i = save }
                    }
                    let scalar = Unicode.Scalar(code) ?? Unicode.Scalar(0xFFFD)!
                    out.append(contentsOf: Array(String(Character(scalar)).utf8))
                default: throw fail("bad escape")
                }
                continue
            }
            out.append(c)
            i += 1
        }
        return String(decoding: out, as: UTF8.self)
    }

    mutating func number() throws -> JSON {
        let start = i
        if i < b.count, b[i] == UInt8(ascii: "-") {
            i += 1
            if i < b.count, b[i] == UInt8(ascii: "I") { _ = try literal("Infinity", .null); return .double(-.infinity) }
        }
        var isFloat = false
        guard i < b.count, b[i] >= 0x30, b[i] <= 0x39 else { throw fail("bad number") }
        if b[i] == 0x30 { i += 1 } else { while i < b.count, b[i] >= 0x30, b[i] <= 0x39 { i += 1 } }
        if i < b.count, b[i] == UInt8(ascii: ".") {
            isFloat = true
            i += 1
            guard i < b.count, b[i] >= 0x30, b[i] <= 0x39 else { throw fail("bad number") }
            while i < b.count, b[i] >= 0x30, b[i] <= 0x39 { i += 1 }
        }
        if i < b.count, b[i] == UInt8(ascii: "e") || b[i] == UInt8(ascii: "E") {
            isFloat = true
            i += 1
            if i < b.count, b[i] == UInt8(ascii: "+") || b[i] == UInt8(ascii: "-") { i += 1 }
            guard i < b.count, b[i] >= 0x30, b[i] <= 0x39 else { throw fail("bad number") }
            while i < b.count, b[i] >= 0x30, b[i] <= 0x39 { i += 1 }
        }
        let text = String(decoding: b[start..<i], as: UTF8.self)
        if !isFloat, let v = Int(text) { return .int(v) }
        guard let d = Double(text) else { throw fail("bad number") }
        return .double(d)
    }
}

// MARK: - Dumping (Python json.dumps)

extension JSON {
    /// json.dumps(value) with Python's defaults (ensure_ascii=True) or ensure_ascii=False.
    public func dumps(ensureASCII: Bool = true, sortKeys: Bool = false) -> String {
        var out = ""
        JSON.write(self, into: &out, ascii: ensureASCII, sortKeys: sortKeys)
        return out
    }

    /// json.dumps(value, indent=n): one item per line, ", " becomes ",\n", ": " stays.
    public func dumps(indent: Int, ensureASCII: Bool = true) -> String {
        var out = ""
        JSON.writeIndented(self, into: &out, ascii: ensureASCII, indent: indent, level: 0)
        return out
    }

    private static func writeIndented(_ v: JSON, into out: inout String, ascii: Bool, indent: Int, level: Int) {
        let pad = String(repeating: " ", count: indent * (level + 1))
        switch v {
        case let .array(a) where !a.isEmpty:
            out += "[\n"
            for (n, x) in a.enumerated() {
                out += pad
                writeIndented(x, into: &out, ascii: ascii, indent: indent, level: level + 1)
                out += n < a.count - 1 ? ",\n" : "\n"
            }
            out += String(repeating: " ", count: indent * level) + "]"
        case let .object(o) where !o.pairs.isEmpty:
            out += "{\n"
            for (n, (k, x)) in o.pairs.enumerated() {
                out += pad
                writeString(k, into: &out, ascii: ascii)
                out += ": "
                writeIndented(x, into: &out, ascii: ascii, indent: indent, level: level + 1)
                out += n < o.pairs.count - 1 ? ",\n" : "\n"
            }
            out += String(repeating: " ", count: indent * level) + "}"
        default:
            write(v, into: &out, ascii: ascii, sortKeys: false)
        }
    }

    private static func write(_ v: JSON, into out: inout String, ascii: Bool, sortKeys: Bool) {
        switch v {
        case .null: out += "null"
        case let .bool(b): out += b ? "true" : "false"
        case let .int(i): out += String(i)
        case let .double(d):
            if d.isNaN { out += "NaN" } else if d.isInfinite { out += d > 0 ? "Infinity" : "-Infinity" } else { out += pyRepr(d) }
        case let .string(s): writeString(s, into: &out, ascii: ascii)
        case let .array(a):
            out += "["
            for (n, x) in a.enumerated() {
                if n > 0 { out += ", " }
                write(x, into: &out, ascii: ascii, sortKeys: sortKeys)
            }
            out += "]"
        case let .object(o):
            out += "{"
            let pairs = sortKeys ? o.pairs.sorted { $0.0 < $1.0 } : o.pairs
            for (n, (k, x)) in pairs.enumerated() {
                if n > 0 { out += ", " }
                writeString(k, into: &out, ascii: ascii)
                out += ": "
                write(x, into: &out, ascii: ascii, sortKeys: sortKeys)
            }
            out += "}"
        }
    }

    private static func hex4(_ v: UInt32) -> String {
        let h = String(v, radix: 16)
        return String(repeating: "0", count: max(0, 4 - h.count)) + h
    }

    static func writeString(_ s: String, into out: inout String, ascii: Bool) {
        out += "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                let v = u.value
                if v < 0x20 {
                    out += "\\u" + hex4(v)
                } else if ascii && v > 0x7E {
                    if v >= 0x10000 {
                        let n = v - 0x10000
                        out += "\\u" + hex4(0xD800 + (n >> 10)) + "\\u" + hex4(0xDC00 + (n & 0x3FF))
                    } else {
                        out += "\\u" + hex4(v)
                    }
                } else {
                    out.unicodeScalars.append(u)
                }
            }
        }
        out += "\""
    }
}

// MARK: - Python number and string formatting

/// repr(float) in Python 3: the shortest digits that round-trip, fixed notation when
/// 1e-4 <= |x| < 1e16, otherwise like 1e-05 or 1e+16.
public func pyRepr(_ x: Double) -> String {
    if x.isNaN { return "nan" }
    if x.isInfinite { return x > 0 ? "inf" : "-inf" }
    if x == 0 { return x.sign == .minus ? "-0.0" : "0.0" }
    var s = "\(abs(x))"   // Swift's description also gives the shortest round-trip digits
    var exp10 = 0
    if let e = s.firstIndex(where: { $0 == "e" || $0 == "E" }) {
        exp10 = Int(s[s.index(after: e)...]) ?? 0
        s = String(s[..<e])
    }
    let parts = s.split(separator: ".", omittingEmptySubsequences: false)
    let intPart = String(parts[0])
    let fracPart = parts.count > 1 ? String(parts[1]) : ""
    var digits = intPart + fracPart
    var decpt = intPart.count + exp10
    while digits.hasPrefix("0") && digits.count > 1 { digits.removeFirst(); decpt -= 1 }
    while digits.hasSuffix("0") && digits.count > 1 { digits.removeLast() }
    let sign = x < 0 ? "-" : ""
    if decpt > -4 && decpt <= 16 {
        if decpt <= 0 { return sign + "0." + String(repeating: "0", count: -decpt) + digits }
        if decpt >= digits.count { return sign + digits + String(repeating: "0", count: decpt - digits.count) + ".0" }
        let i = digits.index(digits.startIndex, offsetBy: decpt)
        return sign + digits[..<i] + "." + digits[i...]
    }
    let first = digits.prefix(1)
    let rest = digits.dropFirst()
    let e = decpt - 1
    let es = (e < 0 ? "-" : "+") + (abs(e) < 10 ? "0" : "") + String(abs(e))
    return sign + first + (rest.isEmpty ? "" : "." + rest) + "e" + es
}

/// str(value) in Python for a JSON value.
public func pyStr(_ v: JSON) -> String {
    switch v {
    case .null: return "None"
    case let .bool(b): return b ? "True" : "False"
    case let .int(i): return String(i)
    case let .double(d): return pyRepr(d)
    case let .string(s): return s
    case .array, .object: return pyReprValue(v)
    }
}

/// repr() of a value, as Python prints lists and dicts.
public func pyReprValue(_ v: JSON) -> String {
    switch v {
    case let .string(s):
        let q = s.contains("'") && !s.contains("\"") ? "\"" : "'"
        var out = q
        for ch in s {
            switch ch {
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default: out += (String(ch) == q ? "\\" + q : String(ch))
            }
        }
        return out + q
    case let .array(a): return "[" + a.map(pyReprValue).joined(separator: ", ") + "]"
    case let .object(o): return "{" + o.pairs.map { pyReprValue(.string($0.0)) + ": " + pyReprValue($0.1) }.joined(separator: ", ") + "}"
    default: return pyStr(v)
    }
}

public struct PyValueError: Error, CustomStringConvertible {
    public let description: String
    public init(_ d: String) { description = d }
}

/// Python compares text by code point. Swift's String compares by "canonical equivalence"
/// (a precomposed letter equals the letter plus a combining mark), so text from the user
/// is compared with these helpers wherever Python does it (trap 14).
public func pyEqual(_ a: String, _ b: String) -> Bool { a.unicodeScalars.elementsEqual(b.unicodeScalars) }
public func pyStartsWith(_ s: String, _ prefix: String) -> Bool { s.unicodeScalars.starts(with: prefix.unicodeScalars) }
/// `sub in s`
public func pyContains(_ s: String, _ sub: String) -> Bool {
    let a = Array(s.unicodeScalars), b = Array(sub.unicodeScalars)
    if b.isEmpty { return true }
    if b.count > a.count { return false }
    for i in 0...(a.count - b.count) where a[i] == b[0] && Array(a[i..<(i + b.count)]) == b { return true }
    return false
}
/// s.replace(old, new), by code point.
public func pyReplace(_ s: String, _ old: String, _ new: String) -> String {
    let a = Array(s.unicodeScalars), b = Array(old.unicodeScalars)
    guard !b.isEmpty else { return s }
    var out = String.UnicodeScalarView()
    var i = 0
    while i < a.count {
        if i + b.count <= a.count && Array(a[i..<(i + b.count)]) == b {
            out.append(contentsOf: new.unicodeScalars)
            i += b.count
        } else {
            out.append(a[i])
            i += 1
        }
    }
    return String(out)
}

/// s[:n] in Python: the first n code points (Swift's prefix counts grapheme clusters, so a
/// title with an emoji or a combining mark would be cut in a different place).
public func pyPrefix(_ s: String, _ n: Int) -> String {
    var v = String.UnicodeScalarView()
    v.append(contentsOf: s.unicodeScalars.prefix(max(0, n)))
    return String(v)
}

/// int(value) in Python: bools and numbers convert; text must be a whole number.
public func pyInt(_ v: JSON) throws -> Int {
    switch v {
    case let .bool(b): return b ? 1 : 0
    case let .int(i): return i
    case let .double(d):
        // Too big for a whole number (1e40 from a hand-edited line) stops the program, not just the
        // line, so it is an error like any other (found by the fuzz test, November 23, 2026).
        guard let i = wholeNumber(d.rounded(.towardZero)) else { throw PyValueError("cannot convert float to integer") }
        return i
    case let .string(s):
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "_", with: "")
        if let i = Int(t) { return i }
        throw PyValueError("invalid literal for int() with base 10: '\(s)'")
    case .null: throw PyValueError("int() argument must be a string, a bytes-like object or a real number, not 'NoneType'")
    default: throw PyValueError("int() argument must be a string or a number")
    }
}

/// float(value) in Python.
public func pyFloat(_ v: JSON) throws -> Double {
    switch v {
    case let .bool(b): return b ? 1 : 0
    case let .int(i): return Double(i)
    case let .double(d): return d
    case let .string(s):
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t == "nan" { return .nan }
        if t == "inf" || t == "infinity" || t == "+inf" { return .infinity }
        if t == "-inf" || t == "-infinity" { return -.infinity }
        if let d = Double(t.replacingOccurrences(of: "_", with: "")) { return d }
        throw PyValueError("could not convert string to float: '\(s)'")
    default: throw PyValueError("float() argument must be a string or a real number")
    }
}

/// Python's round(x): halves go to the even neighbor.
public func pyRound(_ x: Double) -> Int {
    let r = x.rounded(.toNearestOrEven)
    return r.isFinite ? Int(r) : 0
}

/// Python's round(x, n) for display numbers: rounds the exact binary value, like CPython.
public func pyRound(_ x: Double, _ digits: Int) -> Double {
    guard x.isFinite else { return x }
    let s = String(format: "%.\(digits)f", x)
    return Double(s) ?? x
}

/// Python's // (floor division) and % (floor modulo).
public func floorDiv(_ a: Int, _ b: Int) -> Int {
    let q = a / b
    return (a % b != 0 && ((a < 0) != (b < 0))) ? q - 1 : q
}
public func floorMod(_ a: Int, _ b: Int) -> Int {
    let r = a % b
    return (r != 0 && ((r < 0) != (b < 0))) ? r + b : r
}
/// Python's float // (CPython float_floor_div, so exact multiples land on the right side).
public func floorDiv(_ vx: Double, _ wx: Double) -> Double {
    guard wx != 0 else { return .nan }
    var mod = fmod(vx, wx)
    var div = (vx - mod) / wx
    if mod != 0 {
        if (wx < 0) != (mod < 0) { mod += wx; div -= 1.0 }
    }
    if div != 0 {
        var f = div.rounded(.down)
        if div - f > 0.5 { f += 1.0 }
        return f
    }
    return (vx / wx).sign == .minus ? -0.0 : 0.0
}

/// Python's math.ceil for doubles, as Int (held at the ends of Int, where Python would grow).
public func pyCeil(_ x: Double) -> Int { wholeNumber(x.rounded(.up)) ?? (x > 0 ? Int.max : Int.min) }

/// A whole Double as an Int, or nil when it is not finite or does not fit: Int(1e40) stops the
/// whole program, so every conversion of a number read from the log goes through here.
public func wholeNumber(_ d: Double) -> Int? {
    guard d.isFinite, d >= -9.2e18, d <= 9.2e18 else { return nil }
    return Int(d)
}
