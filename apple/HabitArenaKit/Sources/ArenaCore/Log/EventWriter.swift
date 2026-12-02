// Ported from core/events.py (create_event, append_event, user_action) at commit a39408a.
// Lines are written byte-compatible with Python (trap 11): the same key order, the same
// separators, the same timestamp format, so either app can read what the other wrote.
// The writer lock (events/.writer) decides which app may write; in shadow mode nothing is written.

import Foundation

public struct WriteRefused: Error, CustomStringConvertible {
    public let description: String
}

final class ActionContext {
    let id = newID("act")
    var kind: String
    var vars = JSONObject()
    var events = 0
    var firstAt: String?
    init(kind: String) { self.kind = kind }
    var info: JSON { ["id": .string(id), "kind": .string(kind), "vars": .object(vars)] }
}

extension Arena {
    /// Who may write the shared log: "python", "swift", or nil when no lock file exists.
    public var writerLockOwner: String? {
        guard let d = try? Data(contentsOf: folders.writerLock), let j = try? JSON.parse(data: d) else { return nil }
        return j["app"].string
    }

    /// True when this engine may append events.
    public var canWrite: Bool {
        if readOnly { return false }
        if folders.sandboxed { return true }
        return writerLockOwner == "swift"
    }

    /// A new install: no lock file and no event files yet. Then this app takes the lock, so the
    /// first launch can log. A folder that already has events keeps its writer until the switch
    /// tool (apple/tools/writer.py) changes it (decision 14). True when this call wrote the lock.
    @discardableResult
    public func claimWriterLockIfNew() throws -> Bool {
        if readOnly || folders.sandboxed { return false }
        let fm = FileManager.default
        if fm.fileExists(atPath: folders.writerLock.path) { return false }
        let names = (try? fm.contentsOfDirectory(atPath: folders.events.path)) ?? []
        if names.contains(where: { $0.hasSuffix(".jsonl") }) { return false }
        _ = try folders.ensure(folders.events)
        let lock: JSON = ["app": "swift", "since": .string(nowUTC().iso)]   // writer.py's format
        try Data((lock.dumps() + "\n").utf8).write(to: folders.writerLock, options: .withoutOverwriting)
        return true
    }

    func createEvent(_ type: String, _ data: JSON, device dev: String? = nil, eventID: String? = nil, timestamp: String? = nil) -> JSON {
        var ev: JSON = [
            "event_id": .string(eventID ?? newUUID()), "device": .string(dev ?? device), "event_type": .string(type),
            "timestamp": .string(timestamp ?? nowUTC().iso), "data": data,
        ]
        if let ctx = currentAction, !META_EVENT_TYPES.contains(type) {
            ev["action_id"] = .string(ctx.id)
            ctx.events += 1
            if ctx.firstAt == nil { ctx.firstAt = ev["timestamp"].string }
        }
        return ev
    }

    @discardableResult
    func appendEvent(_ ev: JSON, device dev: String? = nil) throws -> JSON {
        guard canWrite else { throw WriteRefused(description: "Read-only: the other app is active.") }
        let file = try folders.ensure(folders.events).appendingPathComponent("\(dev ?? device).jsonl")
        let line = ev.dumps(ensureASCII: false) + "\n"
        if !FileManager.default.fileExists(atPath: file.path) {
            FileManager.default.createFile(atPath: file.path, contents: nil)
        }
        let h = try FileHandle(forUpdating: file)
        defer { try? h.close() }
        let end = try h.seekToEnd()
        var bytes = Data(line.utf8)
        // A line cut short (a crash mid-write, a half-synced copy) has no newline at the end.
        // Start on a fresh line, or the new event joins the broken one and both are lost.
        if end > 0 {
            try h.seek(toOffset: end - 1)
            if try h.read(upToCount: 1) != Data([0x0A]) { bytes.insert(0x0A, at: 0) }
            try h.seekToEnd()
        }
        try h.write(contentsOf: bytes)
        try h.synchronize()   // on disk before the action counts as done
        return ev
    }

    /// _event() in server.py: create and append one event.
    @discardableResult
    func event(_ type: String, _ data: JSON) throws -> JSON { try appendEvent(createEvent(type, data)) }

    /// user_action(): every event written inside `body` belongs to one undoable action.
    func userAction<T>(_ kind: String, _ body: (ActionContext) throws -> T) throws -> (T, ActionContext) {
        let ctx = ActionContext(kind: kind)
        let previous = currentAction
        currentAction = ctx
        let result: T
        do {
            result = try body(ctx)
        } catch {
            currentAction = previous
            throw error
        }
        currentAction = previous
        if ctx.events > 0 {
            try appendEvent(createEvent("action_logged", ["id": .string(ctx.id), "kind": .string(ctx.kind), "vars": .object(ctx.vars),
                                                         "at": JSON(ctx.firstAt)]))
        }
        return (result, ctx)
    }
}
