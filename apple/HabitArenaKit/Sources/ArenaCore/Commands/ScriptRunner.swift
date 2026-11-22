// Runs a command script (apple/tools/scripts/*.json) the way apple/tools/commands.py runs it
// through Python's server: an empty folder (or a contract case's events), a frozen clock,
// counting ids, and the same reads. Plan P6: the written events, every response, and the
// final tables, state and page data must be equal in both engines.
//
// Steps:
//   {"post": "/api/...", "body": {...}, "save": "name"}   one command, like a click
//   {"event": "match_started", "data": {...}}             a raw event, like the Python tests write
//   {"at": "2026-11-18T18:00:00Z"} / {"advance": 30}       move the clock (minutes)
//   {"read": "stats", "args": ["all", "$ref:dl.champion.id"]}   a GET read (see read(_:_:_:))
// Values: "$now", "$now-30m", "$today", "$today+1", "$week", "$week+7", "$ref:name.path.0.id".

import Foundation

public struct ScriptError: Error, CustomStringConvertible {
    public let description: String
}

public struct ScriptRunner {
    let script: JSON
    let home: URL
    let repo: URL

    public init(script: JSON, home: URL, repo: URL) {
        self.script = script
        self.home = home
        self.repo = repo
    }

    public func run() throws -> JSON {
        let resources = ArenaResources.repo(repo)
        let folders = Folders.sandbox(home: home)
        let fm = FileManager.default
        try fm.createDirectory(at: folders.events, withIntermediateDirectories: true)
        if let seed = script["seed"].string {
            let dir = repo.appendingPathComponent("contract/cases/\(seed)/events", isDirectory: true)
            for n in try fm.contentsOfDirectory(atPath: dir.path).sorted() where n.hasSuffix(".jsonl") {
                try fm.copyItem(at: dir.appendingPathComponent(n), to: folders.events.appendingPathComponent(n))
            }
        }
        guard let tz = TimeZone(identifier: script.get("tz", "America/Los_Angeles").stringValue) else {
            throw ScriptError(description: "unknown time zone")
        }
        guard case let .aware(start)? = Timestamps.parse(script["start"]) else { throw ScriptError(description: "bad start") }
        let rules = try Rules.load(from: resources.rules)
        func clock(_ t: Instant) -> EngineClock { EngineClock(timeZone: tz, fixedNow: t, dayStartHour: rules.dayStartHour) }

        IDSource.shared.startCounting(at: 0)
        defer { IDSource.shared.useRandom() }
        let arena = try Arena(folders: folders, resources: resources, clock: clock(start))
        if let d = script["campaign_date"].string { arena.campaignDateOverride = LocalDay(iso: d) }
        arena.exportsSummary = true   // Python's runner is the real app in a folder: it writes summary.json
        var now = start
        var saved: [String: JSON] = [:]
        var results: [JSON] = []

        func resolve(_ v: JSON) throws -> JSON {
            switch v {
            case let .object(o): return .object(JSONObject(try o.pairs.map { ($0.0, try resolve($0.1)) }))
            case let .array(a): return .array(try a.map(resolve))
            case let .string(s) where s.hasPrefix("$"): return try token(s)
            default: return v
            }
        }
        func token(_ s: String) throws -> JSON {
            if s.hasPrefix("$ref:") {
                let parts = s.dropFirst(5).split(separator: ".").map(String.init)
                guard let first = parts.first else { throw ScriptError(description: "bad \(s)") }
                var cur = saved[first] ?? .null
                for p in parts.dropFirst() {
                    if cur.array != nil, let n = Int(p), n >= 0 { cur = cur[n] } else { cur = cur[p] }
                }
                return cur
            }
            func offset(_ prefix: String) -> Int? {
                guard s.hasPrefix(prefix) else { return nil }
                let rest = s.dropFirst(prefix.count)
                if rest.isEmpty { return 0 }
                return Int(rest.hasPrefix("+") ? String(rest.dropFirst()) : String(rest))
            }
            if s.hasPrefix("$now") {
                var rest = String(s.dropFirst(4))
                if rest.isEmpty { return .string(arena.nowUTC().iso) }
                guard rest.hasSuffix("m") else { throw ScriptError(description: "bad \(s)") }
                rest.removeLast()
                guard let n = Int(rest.hasPrefix("+") ? String(rest.dropFirst()) : rest) else { throw ScriptError(description: "bad \(s)") }
                return .string(arena.nowUTC().adding(seconds: n * 60).iso)
            }
            if let n = offset("$today") { return .string((arena.today + n).iso) }
            if let n = offset("$week") { return .string((arena.today.weekStart + n).iso) }
            throw ScriptError(description: "unknown value \(s)")
        }

        for (i, step) in script["steps"].arrayValue.enumerated() {
            if let at = step["at"].string {
                guard case let .aware(t)? = Timestamps.parse(at) else { throw ScriptError(description: "bad at \(at)") }
                now = t
                arena.clock = clock(now)
                results.append(["i": .int(i), "clock": .string(now.iso)])
            } else if step.has("advance") {
                now = now.adding(seconds: (step["advance"].int ?? 0) * 60)
                arena.clock = clock(now)
                results.append(["i": .int(i), "clock": .string(now.iso)])
            } else if let path = step["post"].string {
                let (status, body) = arena.performResponse(path, try resolve(step.get("body", [:])))
                if let name = step["save"].string { saved[name] = body }
                results.append(["i": .int(i), "post": .string(path), "status": .int(status), "body": body])
            } else if let file = step["cloud"].string {
                // A line another device wrote into the iCloud folder (syncDeviceEvents pulls it).
                let dev = (file as NSString).deletingPathExtension
                let ev = arena.createEvent(step["event"].stringValue, try resolve(step.get("data", [:])), device: dev)
                let dir = try folders.ensure(folders.cloud.appendingPathComponent("events", isDirectory: true))
                let url = dir.appendingPathComponent(file)
                if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
                let h = try FileHandle(forWritingTo: url)
                try h.seekToEnd()
                try h.write(contentsOf: Data((ev.dumps(ensureASCII: false) + "\n").utf8))
                try h.close()
                results.append(["i": .int(i), "cloud": .string(file)])
            } else if let type = step["event"].string {
                let dev = step.get("device", "mac").stringValue
                let ev = arena.createEvent(type, try resolve(step.get("data", [:])), device: dev)
                try arena.appendEvent(ev, device: dev)
                results.append(["i": .int(i), "event": .string(type)])
            } else if let what = step["read"].string {
                let body = try read(arena, what, try step.get("args", []).arrayValue.map(resolve))
                if let name = step["save"].string { saved[name] = body }
                results.append(["i": .int(i), "read": .string(what), "body": body])
            } else {
                throw ScriptError(description: "unknown step \(i)")
            }
        }

        var log = JSONObject()
        for n in try fm.contentsOfDirectory(atPath: folders.events.path).sorted() where n.hasSuffix(".jsonl") {
            log[n] = .string(String(decoding: try Data(contentsOf: folders.events.appendingPathComponent(n)), as: UTF8.self))
        }
        var files = JSONObject()
        let banked = folders.data.appendingPathComponent("Banked.md")
        if fm.fileExists(atPath: banked.path) {
            files["Banked.md"] = .string(String(decoding: try Data(contentsOf: banked), as: UTF8.self))
        }
        // summary.json, the iCloud event files and the backups (commands.py other_files).
        func text(_ u: URL) throws -> JSON { .string(String(decoding: try Data(contentsOf: u), as: UTF8.self)) }
        for rel in ["events/summary.json", "icloud/HabitArena/summary.json"] where fm.fileExists(atPath: home.appendingPathComponent(rel).path) {
            files[rel] = try text(home.appendingPathComponent(rel))
        }
        let cloudEvents = folders.cloud.appendingPathComponent("events", isDirectory: true)
        for n in arena.jsonlNames(cloudEvents) { files["icloud/HabitArena/events/\(n)"] = try text(cloudEvents.appendingPathComponent(n)) }
        let backups = ((try? fm.contentsOfDirectory(atPath: folders.backups.path)) ?? []).filter { $0.hasPrefix("backup_") && $0.hasSuffix(".json") }.sorted()
        if !backups.isEmpty { files["backups"] = .array(try backups.map { try text(folders.backups.appendingPathComponent($0)) }) }
        // The same order as the Python runner: the state first (it rebuilds), then the tables.
        let state = try arena.currentAppState()
        let tables = try arena.dumpTables()
        return ["steps": .array(results), "log": .object(log), "files": .object(files),
                "tables": tables, "state": state, "reads": try arena.parityReads()]
    }

    /// The GET endpoints a screen reads (server.py do_GET), by a short name.
    func read(_ a: Arena, _ what: String, _ args: [JSON]) throws -> JSON {
        let arg = args.first ?? .null
        switch what {
        case "state": return try a.currentAppState()
        case "shop": return try a.shop()
        case "schedule": return try a.schedule(arg.string)
        case "deadlines": return ["deadlines": .array(try a.deadlinesSummary())]
        case "recap": return try a.weeklyRecap()
        case "stats": return try a.statsSummary(period: arg.string ?? "season", championID: args.count > 1 ? args[1].string : nil)
        case "unlocks": return try a.unlocksStatus()
        case "season_history": return try a.seasonHistory()
        case "season_recap":
            guard let (y, s) = Arena.parseSeasonKey(arg.stringValue) else { throw ScriptError(description: "bad key \(arg)") }
            return try a.seasonRecapView(s, y)
        case "year_wrapped": return try a.yearWrappedView(arg.int ?? a.today.year)
        case "profile": return try a.championProfile(arg.stringValue) ?? .null
        case "codex": return ["chapters": .array(a.codexChapters()), "changelog": .array(try a.changelog())]
        case "campaign": return try a.campaign(a.campaignToday)
        case "summary": return try a.summaryJSON()
        case "sync_status": return try a.syncStatus()
        case "backups": return ["backups": a.listBackups()]
        case "shortcut_recipes": return ["shortcuts": a.shortcutRecipes()]
        case "capture_preview": return a.parseQuickCapture(arg.stringValue, try a.currentAppState()["champions"].arrayValue)
        default: throw ScriptError(description: "unknown read \(what)")
        }
    }
}
