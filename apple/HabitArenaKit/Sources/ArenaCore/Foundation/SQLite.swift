// A small SQLite wrapper with Python sqlite3 behavior: rows are dicts (column order
// kept), values come back as int, float, text or null, and binding a dict or a list
// fails like Python does (so a broken event fails the same way in both engines).
// Plain C API on purpose: no outside packages (decision 13), and it builds on Linux too.

import CSQLite
import Foundation

public typealias Row = JSONObject

public struct SQLError: Error, CustomStringConvertible {
    public let description: String
    public init(_ d: String) { description = d }
}

private let SQLITE_TRANSIENT_PTR = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public final class SQLiteDB {
    private var handle: OpaquePointer?
    private var cache: [String: OpaquePointer] = [:]
    public let path: String

    /// readOnly opens another app's file to read it, never to change it.
    public init(path: String, readOnly: Bool = false) throws {
        self.path = path
        var h: OpaquePointer?
        let rc = sqlite3_open_v2(path, &h, readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE), nil)
        guard rc == SQLITE_OK, let h else {
            let msg = h.map { String(cString: sqlite3_errmsg($0)) } ?? "open failed"
            if let h { sqlite3_close_v2(h) }
            throw SQLError("cannot open database \(path): \(msg)")
        }
        handle = h
        sqlite3_busy_timeout(h, 5000)
    }

    deinit {
        for (_, st) in cache { sqlite3_finalize(st) }
        if let handle { sqlite3_close_v2(handle) }
    }

    private var errorMessage: String { handle.map { String(cString: sqlite3_errmsg($0)) } ?? "closed" }

    /// Several statements at once (the schema script).
    public func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(handle, sql, nil, nil, &err) != SQLITE_OK {
            let m = err.map { String(cString: $0) } ?? errorMessage
            sqlite3_free(err)
            throw SQLError(m)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        if let st = cache[sql] {
            sqlite3_reset(st)
            sqlite3_clear_bindings(st)
            return st
        }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &st, nil) == SQLITE_OK, let st else {
            throw SQLError(errorMessage)
        }
        if cache.count > 400 { for (_, s) in cache { sqlite3_finalize(s) }; cache.removeAll() }
        cache[sql] = st
        return st
    }

    private func bind(_ st: OpaquePointer, _ args: [JSON]) throws {
        for (n, v) in args.enumerated() {
            let i = Int32(n + 1)
            let rc: Int32
            switch v {
            case .null: rc = sqlite3_bind_null(st, i)
            case let .bool(b): rc = sqlite3_bind_int64(st, i, b ? 1 : 0)
            case let .int(x): rc = sqlite3_bind_int64(st, i, Int64(x))
            case let .double(d): rc = sqlite3_bind_double(st, i, d)
            case let .string(s): rc = sqlite3_bind_text(st, i, s, -1, SQLITE_TRANSIENT_PTR)
            case .array, .object:
                throw SQLError("Error binding parameter \(n + 1): type is not supported")
            }
            if rc != SQLITE_OK { throw SQLError(errorMessage) }
        }
    }

    private func column(_ st: OpaquePointer, _ i: Int32) -> JSON {
        switch sqlite3_column_type(st, i) {
        case SQLITE_INTEGER: return .int(Int(sqlite3_column_int64(st, i)))
        case SQLITE_FLOAT: return .double(sqlite3_column_double(st, i))
        case SQLITE_TEXT:
            guard let p = sqlite3_column_text(st, i) else { return .string("") }
            return .string(String(cString: p))
        case SQLITE_NULL: return .null
        default:
            let n = Int(sqlite3_column_bytes(st, i))
            guard n > 0, let p = sqlite3_column_blob(st, i) else { return .string("") }
            return .string(String(decoding: UnsafeRawBufferPointer(start: p, count: n), as: UTF8.self))
        }
    }

    /// INSERT, UPDATE, DELETE and friends. Returns the number of changed rows.
    @discardableResult
    public func run(_ sql: String, _ args: [JSON] = []) throws -> Int {
        let st = try prepare(sql)
        defer { sqlite3_reset(st) }
        try bind(st, args)
        while true {
            let rc = sqlite3_step(st)
            if rc == SQLITE_DONE { break }
            if rc == SQLITE_ROW { continue }
            throw SQLError(errorMessage)
        }
        return Int(sqlite3_changes(handle))
    }

    public func rows(_ sql: String, _ args: [JSON] = []) throws -> [Row] {
        let st = try prepare(sql)
        defer { sqlite3_reset(st) }
        try bind(st, args)
        var out: [Row] = []
        let n = sqlite3_column_count(st)
        var names: [String] = []
        for i in 0..<n { names.append(String(cString: sqlite3_column_name(st, i))) }
        while true {
            let rc = sqlite3_step(st)
            if rc == SQLITE_DONE { break }
            guard rc == SQLITE_ROW else { throw SQLError(errorMessage) }
            var r = Row()
            for i in 0..<n { r[names[Int(i)]] = column(st, i) }
            out.append(r)
        }
        return out
    }

    public func row(_ sql: String, _ args: [JSON] = []) throws -> Row? {
        try rows(sql, args).first
    }

    /// The first column of the first row, or null.
    public func scalar(_ sql: String, _ args: [JSON] = []) throws -> JSON {
        guard let r = try row(sql, args), let k = r.keys.first else { return .null }
        return r[k] ?? .null
    }

    public var lastInsertRowID: Int { Int(sqlite3_last_insert_rowid(handle)) }

    /// BEGIN ... COMMIT, rolled back on error (Python's `with conn:` around explicit work).
    @discardableResult
    public func transaction<T>(_ body: () throws -> T) throws -> T {
        try run("BEGIN")
        do {
            let v = try body()
            try run("COMMIT")
            return v
        } catch {
            _ = try? run("ROLLBACK")
            throw error
        }
    }

    public func tableExists(_ name: String) throws -> Bool {
        try row("SELECT name FROM sqlite_master WHERE type='table' AND name=?", [.string(name)]) != nil
    }
}

extension Row {
    /// The value of a column (null when missing), like row["x"] in Python.
    public func v(_ key: String) -> JSON { self[key] ?? .null }
    public func str(_ key: String) -> String? { self[key]?.string }
    public func int(_ key: String) -> Int? { self[key]?.int }
    public var json: JSON { .object(self) }
}
