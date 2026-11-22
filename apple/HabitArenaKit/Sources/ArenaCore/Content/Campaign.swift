// Ported from core/content.py at commit a39408a: the sealed season files (gzip + base64)
// and what the app may show today. A season is never shown before its time:
// sealed -> key and start date; teaser -> name and colors; current -> chapters up to
// this week; past -> everything. gzip is read with the system zlib (trap 13).

import CZlib
import Foundation

let SEAL_HEADER = "HABIT-ARENA SEALED v1"

public enum Seal {
    public static func gunzip(_ data: Data) throws -> Data {
        var stream = z_stream()
        var status = inflateInit2_(&stream, 16 + MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { throw PyValueError("zlib init failed") }
        defer { inflateEnd(&stream) }
        var out = Data()
        let chunk = 64 * 1024
        var buffer = [UInt8](repeating: 0, count: chunk)
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.bindMemory(to: Bytef.self).baseAddress else { return }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(data.count)
            repeat {
                let produced: Int = try buffer.withUnsafeMutableBufferPointer { buf in
                    stream.next_out = buf.baseAddress
                    stream.avail_out = uInt(chunk)
                    status = inflate(&stream, Z_NO_FLUSH)
                    guard status == Z_OK || status == Z_STREAM_END else { throw PyValueError("gzip data is broken") }
                    return chunk - Int(stream.avail_out)
                }
                out.append(contentsOf: buffer[0..<produced])
            } while status != Z_STREAM_END
        }
        return out
    }

    public static func unseal(_ text: String) throws -> JSON {
        let lines = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        guard let first = lines.first, first.hasPrefix(SEAL_HEADER) else { throw PyValueError("not a sealed content file") }
        let b64 = lines.dropFirst().joined().trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else { throw PyValueError("bad base64") }
        return try JSON.parse(data: gunzip(raw))
    }
}

extension Arena {
    var contentRoot: URL { resources.content }

    func contentManifest() -> JSON {
        let p = contentRoot.appendingPathComponent("manifest.json")
        guard let d = try? Data(contentsOf: p), let j = try? JSON.parse(data: d) else { return ["seasons": []] }
        return j
    }

    func readSealed(_ rel: String) throws -> JSON {
        try Seal.unseal(String(contentsOf: contentRoot.appendingPathComponent(rel), encoding: .utf8))
    }

    func contentWorld() throws -> JSON {
        let m = contentManifest()
        guard m["world"].truthy else { return [:] }
        return try readSealed(m["world"].stringValue)
    }

    public func contentSeason(_ key: String) throws -> JSON? {
        guard let e = contentManifest()["seasons"].arrayValue.first(where: { $0["key"].string == key }) else { return nil }
        return try readSealed(e["file"].stringValue)
    }

    func seasonDates(_ key: String) -> (start: LocalDay, end: LocalDay)? {
        guard let s = seasonStart(forKey: key) else { return nil }
        return (s, seasonBounds(s).1)
    }

    public func contentStage(_ key: String, _ today: LocalDay) -> String {
        guard let d = seasonDates(key) else { return "sealed" }
        let teaser = d.start - (rules["campaign"]["teaser_days"].int ?? 14)
        if today > d.end { return "past" }
        if today >= d.start { return "current" }
        if today >= teaser { return "teaser" }
        return "sealed"
    }

    /// The campaign day: today, or a stand-in date for checking content in dev mode.
    public var campaignToday: LocalDay { campaignDateOverride ?? today }

    private func started(_ key: JSON, _ today: LocalDay) -> Bool {
        guard key.truthy, let d = seasonDates(key.stringValue) else { return true }
        return today >= d.start
    }
    private func ended(_ key: String, _ today: LocalDay) -> Bool {
        guard let d = seasonDates(key) else { return false }
        return today > d.end
    }

    private func full(_ s: JSON, _ w: JSON, week: Int?, regions: [String: JSON], legends: [String: JSON]) -> JSON {
        let over = week == nil
        var out = s.objectValue.filtered { k, _ in !["chapters", "sound", "whispers", "epilogue", "gift"].contains(k) }
        let reg = regions[s["region"].stringValue] ?? [:]
        out["region"] = .object(JSONObject(["id", "name", "look", "feeling", "lore", "saying"].map { ($0, reg.get($0) ?? .null) }))
        let lg = legends[s["legend"].stringValue] ?? [:]
        out["legend"] = .object(JSONObject(["id", "name", "title", "region", "about"].map { ($0, lg.get($0) ?? .null) }))
        out["cameos"] = .array(s.get("cameos", []).arrayValue.map { c in
            ["id": c, "name": legends[c.stringValue]?["name"] ?? .null, "title": legends[c.stringValue]?["title"] ?? .null]
        })
        let chapters = s.get("chapters", []).arrayValue
        let shown = chapters.filter { over || ($0["unlock_week"].int ?? 99) <= (week ?? 0) }
        out["chapters"] = .array(shown)
        out["chapters_locked"] = .int(chapters.count - shown.count)
        let whispers = s.get("whispers", []).arrayValue
        if over { out["whispers"] = .array(whispers) }
        else { out["whispers"] = .array(Array(whispers.prefix(max(0, min(week ?? 0, whispers.count))))) }
        if whispers.isEmpty { out["whisper"] = .null }
        else if over { out["whisper"] = whispers[whispers.count - 1] }
        else {
            // Python: whispers[min(week, len) - 1] (index -1 is the last one when week is 0).
            let i = min(week ?? 0, whispers.count) - 1
            out["whisper"] = i >= 0 ? whispers[i] : whispers[whispers.count - 1]
        }
        if over {
            out["epilogue"] = s.get("epilogue") ?? .null
            out["gift"] = s.get("gift") ?? .null
        }
        if let d = seasonDates(s["key"].stringValue) {
            out["starts"] = .string(d.start.iso)
            out["ends"] = .string(d.end.iso)
        }
        return .object(out)
    }

    private func legendView(_ lg: JSON, _ today: LocalDay) -> JSON {
        let bio = lg.get("bio", []).arrayValue
        let secret = lg.get("secret_until") ?? .null
        let openAll = secret.truthy ? started(secret, today) : ended(lg["debut"].stringValue, today)
        var out = JSONObject(["id", "name", "title", "region", "debut", "about", "quotes"].map { ($0, lg.get($0) ?? .null) })
        out["bio"] = .array(openAll ? bio : Array(bio.prefix(1)))
        out["verse"] = openAll ? (lg.get("verse") ?? .null) : .null
        out["ties"] = openAll ? (lg.get("ties") ?? .null) : []
        return .object(out)
    }

    /// campaign(): everything the app may show today, and nothing more.
    public func campaign(_ today: LocalDay) throws -> JSON {
        let m = contentManifest()
        if !m["seasons"].truthy { return ["available": false] }
        let w = try contentWorld()
        var regions: [String: JSON] = [:], regionOrder: [String] = []
        for r in w.get("regions", []).arrayValue { let id = r["id"].stringValue; if regions[id] == nil { regionOrder.append(id) }; regions[id] = r }
        var legends: [String: JSON] = [:], legendOrder: [String] = []
        for x in w.get("legends", []).arrayValue { let id = x["id"].stringValue; if legends[id] == nil { legendOrder.append(id) }; legends[id] = x }
        var current: JSON?
        var teaser: JSON?
        var past: [JSON] = []
        var locked: [JSON] = []
        for e in m["seasons"].arrayValue {
            let key = e["key"].stringValue
            let st = contentStage(key, today)
            guard let d = seasonDates(key) else { continue }
            if st == "sealed" {
                locked.append(["key": e["key"], "saga": e["saga"], "starts": .string(d.start.iso)])
                continue
            }
            guard let s = try contentSeason(key) else { continue }
            if st == "past" { past.append(full(s, w, week: nil, regions: regions, legends: legends)) }
            else if st == "current" {
                let wk = seasonWeekNumber(today)
                var c = full(s, w, week: wk, regions: regions, legends: legends)
                c["week"] = .int(wk)
                current = c
            } else if st == "teaser" {
                teaser = ["key": s["key"], "saga": s["saga"], "name": s["name"], "tagline": s["tagline"], "kind": s["kind"],
                          "starts": .string(d.start.iso), "days_left": .int(d.start - today),
                          "theme": ["mode": s["theme"]["mode"], "colors": s["theme"]["colors"]]]
            }
        }
        let seen = past + (current.map { [$0] } ?? [])
        var met = Set(past.map { $0["legend"]["id"].stringValue })
        for x in past { for c in x["cameos"].arrayValue { met.insert(c["id"].stringValue) } }
        if var c = current {
            let ck = c["key"].stringValue
            let debuted = Set(w.get("legends", []).arrayValue.filter { $0["debut"].stringValue <= ck }.map { $0["id"].stringValue })
            c["cameos"] = .array(c["cameos"].arrayValue.filter { met.contains($0["id"].stringValue) || debuted.contains($0["id"].stringValue) })
            current = c
        }
        let seenAll = past + (current.map { [$0] } ?? [])
        var shownLegends = Set(seenAll.map { $0["legend"]["id"].stringValue })
        for x in seenAll { for c in x["cameos"].arrayValue { shownLegends.insert(c["id"].stringValue) } }
        let sagaNo = current?["saga"].int ?? past.last?["saga"].int ?? 0
        let wd = w["world"]
        if var t = teaser, let s = try contentSeason(t["key"].stringValue) {
            t["hook"] = s.get("invocation", [:]).get("lines", [""])[0]
            teaser = t
        }
        var lore: JSON = [:]
        if !seen.isEmpty {
            lore = [
                "creation": wd.get("creation") ?? .null,
                "history": .array(wd.get("history", []).arrayValue.filter { started($0.get("from") ?? .null, today) }),
                "stair": .array(wd.get("stair", []).arrayValue.filter { ($0["tier"].int ?? 99) <= sagaNo }),
                "bell": wd.get("bell") ?? .null, "undertow": wd.get("undertow") ?? .null,
                "factions": .array(wd.get("factions", []).arrayValue.filter { started($0.get("from") ?? .null, today) }),
                "sayings": wd.get("sayings", []),
            ]
        }
        let anySeen = !seen.isEmpty
        return [
            "available": true,
            "today": .string(today.iso),
            "world": [
                "name": anySeen || teaser != nil ? wd["name"] : .null,
                "premise": anySeen ? wd["premise"] : [],
                "rule_of_tone": anySeen ? wd["rule_of_tone"] : .null,
                "terms": anySeen ? wd["terms"] : [:],
                "lore": lore,
                "legends": .array(legendOrder.filter { shownLegends.contains($0) }.compactMap { legends[$0].map { legendView($0, today) } }),
                "regions": .array(regionOrder.filter { id in seenAll.contains { $0["region"]["id"].stringValue == id } }.compactMap { regions[$0] }),
            ],
            "saga": w.get("sagas", []).arrayValue.first { $0["saga"].int == sagaNo } ?? .null,
            "current": current ?? .null, "teaser": teaser ?? .null, "past": .array(past), "locked": .array(locked),
        ]
    }
}
