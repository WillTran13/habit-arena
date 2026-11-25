// Ported from core/shop.py and core/timemachine.py (reminder part) at commit a39408a:
// Embers, the Wishlist, world projects, the Time Machine reminder.

import Foundation

public struct ShopError: Error, CustomStringConvertible {
    public let code: String
    public let description: String
}

extension Arena {
    func embers() throws -> JSON {
        let shop = rules["shop"]
        let excluded = shop["excluded_sources"].arrayValue
        let marks = excluded.isEmpty ? "''" : excluded.map { _ in "?" }.joined(separator: ", ")
        // Reward points keep today's values (rank revamp): Embers never move with the rank rules.
        let points = try db.scalar("SELECT COALESCE(SUM(reward_points), 0) FROM lp_ledger WHERE source NOT IN (\(marks))", excluded).int ?? 0
        let bonus = try backupBonus()["total"].int ?? 0
        let earned = max(0, points) * (shop["embers_per_point"].int ?? 1) + bonus
        var spent = try db.scalar("SELECT COALESCE(SUM(claimed_price), 0) FROM wishes WHERE claimed_at IS NOT NULL").int ?? 0
        spent += try db.scalar("SELECT COALESCE(SUM(amount), 0) FROM project_funds").int ?? 0
        let minutes = try db.scalar("SELECT COALESCE(SUM(duration_minutes), 0) FROM matches").int ?? 0
        let perHour: JSON = minutes >= 60 ? .int(pyRound(Double(earned) / (Double(minutes) / 60.0))) : .null
        return ["earned": .int(earned), "spent": .int(spent), "balance": .int(earned - spent), "per_hour": perHour,
                "backup_bonus": .int(bonus)]
    }

    func backupBonus() throws -> JSON {
        let tm = rules.get("backup", [:]).get("time_machine", [:])
        let reward = tm.get("reward_embers", 0).int ?? 0, every = tm.get("reward_every_days", 90).int ?? 90
        var total = 0
        var last: LocalDay?
        let rows = (try? db.rows("SELECT confirmed_at FROM backup_checks ORDER BY confirmed_at")) ?? []
        for r in rows {
            guard let s = Timestamps.parse(r.v("confirmed_at")) else { continue }
            let day = toLogicalDay(s)
            if last == nil || day - (last ?? day) >= every {
                total += reward
                last = day
            }
        }
        return ["total": .int(total), "last_rewarded_day": JSON(last?.iso), "next_reward_day": JSON(last.map { ($0 + every).iso })]
    }

    func dayOf(_ ts: JSON) -> String {
        if let s = Timestamps.parse(ts) { return toLogicalDay(s).iso }
        return String(ts.stringValue.prefix(10))
    }

    /// wishlist(): open wishes (cheapest first) with progress, and claimed ones (newest first).
    public func wishlist() throws -> JSON {
        let e = try embers()
        let bal = e["balance"].int ?? 0
        let perHour = e["per_hour"]
        var open: [JSON] = []
        var claimed: [JSON] = []
        for r in try db.rows("SELECT * FROM wishes WHERE removed = 0 OR claimed_at IS NOT NULL ORDER BY price, created_at") {
            if r.v("claimed_at").truthy {
                if !r.v("removed").truthy {
                    let cp = r.v("claimed_price")
                    claimed.append(["id": r.v("id"), "name": r.v("name"), "note": r.v("note"), "price": cp,
                                    "claimed_at": r.v("claimed_at"), "claimed_day": .string(dayOf(r.v("claimed_at"))),
                                    "hours": perHour.truthy ? .double(pyRound((cp.double ?? 0) / (perHour.double ?? 1), 1)) : .null])
                }
                continue
            }
            let price = r.v("price").int ?? 0
            open.append(["id": r.v("id"), "name": r.v("name"), "note": r.v("note"), "price": .int(price),
                         "can_claim": .bool(bal >= price), "missing": .int(max(0, price - bal)),
                         "progress_pct": .int(price != 0 ? min(100, floorDiv(max(0, bal) * 100, price)) : 100),
                         "hours": perHour.truthy ? .double(pyRound(Double(price) / (perHour.double ?? 1), 1)) : .null,
                         "created_at": r.v("created_at")])
        }
        claimed = claimed.enumerated().sorted { a, b in
            let x = a.element["claimed_at"].stringValue, y = b.element["claimed_at"].stringValue
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element)
        return ["embers": e, "wishes": .array(open), "claimed": .array(claimed)]
    }

    /// clean_wish(): check and trim a wish from the screen.
    func cleanWish(_ body: JSON, partial: Bool = false) throws -> JSON {
        let shop = rules["shop"]
        var out = JSONObject()
        if !partial || body.has("name") {
            let name = pyPrefix(pySplit(pyStr(body["name"].or(""))).joined(separator: " "),
                                shop["name_max"].int ?? 60)
            if name.isEmpty { throw ShopError(code: "wish_name", description: "Give the reward a name.") }
            out["name"] = .string(name)
        }
        if !partial || body.has("price") {
            let price = (try? pyInt(.string(pyStrip(pyStr(body["price"]))))) ?? 0
            let lo = shop["price_min"].int ?? 1, hi = shop["price_max"].int ?? 100000
            if !(lo <= price && price <= hi) {
                throw ShopError(code: "wish_price", description: "Set a price from \(lo) to \(hi) Embers.")
            }
            out["price"] = .int(price)
        }
        if !partial || body.has("note") {
            out["note"] = .string(pyPrefix(pyStrip(pyStr(body["note"].or(""))), shop["note_max"].int ?? 200))
        }
        return .object(out)
    }

    /// world_projects(): projects in the regions shown so far.
    func worldProjects(_ regions: [JSON]) throws -> JSON {
        let costs = rules["shop"]["project_costs"]
        var funded: [String: Int] = [:]
        var last: [String: JSON] = [:]
        for r in try db.rows("SELECT project_id, amount, created_at FROM project_funds ORDER BY created_at") {
            let pid = pyStr(r.v("project_id"))
            funded[pid, default: 0] += r.v("amount").int ?? 0
            last[pid] = r.v("created_at")
        }
        var out: [JSON] = []
        var built: [JSON] = []
        for reg in regions {
            var items: [JSON] = []
            for p in reg.get("projects", []).arrayValue {
                let cost = costs[p["size"].stringValue].int ?? 1
                let got = min(cost, funded[pyStr(p["id"])] ?? 0)
                var item: JSON = ["id": p["id"], "art": p.get("art", "lamp"), "name": p["name"], "size": p["size"],
                                  "about": p["about"], "cost": .int(cost), "funded": .int(got), "left": .int(cost - got),
                                  "pct": .int(floorDiv(got * 100, cost)), "done": .bool(got >= cost)]
                if got >= cost {
                    item["built"] = p["built"]
                    item["built_day"] = .string(dayOf(last[pyStr(p["id"])] ?? .null))
                    var b = item
                    b["region"] = reg["name"]
                    b["region_id"] = reg["id"]
                    built.append(b)
                }
                items.append(item)
            }
            out.append(["id": reg["id"], "name": reg["name"], "feeling": reg.get("feeling", ""), "kind": reg.get("kind") ?? .null,
                        "colors": reg.get("colors") ?? .null, "projects": .array(items)])
        }
        built = built.enumerated().sorted { a, b in
            let x = a.element["built_day"].stringValue, y = b.element["built_day"].stringValue
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element)
        return ["regions": .array(out), "built": .array(built)]
    }

    func fundAmount(_ asked: JSON, left: Int, balance: Int) throws -> Int {
        if left <= 0 { throw ShopError(code: "project_done", description: "This project is already built.") }
        let a = (try? pyInt(asked)) ?? 0
        if a <= 0 { throw ShopError(code: "fund_amount", description: "Choose how many Embers to give.") }
        let amount = min(a, left)
        if amount > balance { throw ShopError(code: "not_enough_embers", description: "You need \(amount - balance) more Embers.") }
        return amount
    }

    // MARK: timemachine.py (reminder). Detecting macOS backups lives in the app (TimeMachine.swift).

    func backupReminder(_ settings: [String: JSON], today: LocalDay, detected: JSON) throws -> JSON {
        let tm = rules.get("backup", [:]).get("time_machine", [:])
        let remindAfter = tm.get("remind_after_days", 90).int ?? 90
        let enabled = ["1", "true", "yes"].contains(pyStrip(pyStr(settings["tm_reminder"] ?? "false")).lowercased())
        let row = try db.row("SELECT backup_date, confirmed_at FROM backup_checks ORDER BY confirmed_at DESC LIMIT 1")
        let noted = row?.v("backup_date").string
        let candidates = [detected["date"].string, noted].compactMap { $0 }.filter { !$0.isEmpty }
        let last = candidates.max()
        let source: JSON = last != nil && last == detected["date"].string ? "mac" : (last != nil ? "you" : .null)
        let daysSince: Int? = last.flatMap(LocalDay.init(iso:)).map { today - $0 }
        let snooze = String(pyStr((settings["tm_reminder_snooze_until"] ?? "").or("")).prefix(10))
        let snoozed = !snooze.isEmpty && today.iso < snooze
        let due = enabled && !snoozed && (daysSince == nil || (daysSince ?? 0) >= remindAfter)
        let bonus = try backupBonus()
        let nextReward = bonus["next_reward_day"]
        let reward = (!nextReward.truthy || today.iso >= nextReward.stringValue) ? (tm.get("reward_embers", 0).int ?? 0) : 0
        let first = try db.row("SELECT MIN(timestamp) AS t FROM processed_events")
        let matches = try db.scalar("SELECT COUNT(*) FROM matches").int ?? 0
        return [
            "enabled": .bool(enabled), "due": .bool(due), "last_backup": JSON(last), "source": source,
            "days_since": JSON(daysSince), "remind_after_days": .int(remindAfter),
            "snoozed_until": snoozed ? .string(snooze) : .null, "reward": .int(reward), "next_reward_day": nextReward,
            "mac_checked": .bool(detected["checked"].truthy),
            "at_stake": ["matches": .int(matches), "since": .string(String((first?.v("t").string ?? "").prefix(10)))],
        ]
    }
}
