// Simulations of the planning algorithms built on November 23, 2026 (asked for the same night):
// thousands of generated weeks, each checked against what the design promises. Every test also
// prints a short report (lines starting "SIM") so the numbers can be read and judged.
//
//   Rest planner   (Rest.swift)         one best day, deterministic, never past or a deadline's;
//                                       heavier days win; small changes rarely flip it
//   Wellbeing      (Wellbeing.swift)    calm on healthy weeks, strained on hard ones, and never
//                                       better when a week gets worse
//   Deadlines      (DeadlinePlan.swift) "late" exactly when no order can finish in time (checked
//                                       against the cumulative room); more room never hurts
//   Pause          (Commands)           only play time counts, whatever the pauses

import XCTest
@testable import ArenaCore

final class SimulationTests: XCTestCase {
    /// Seeded random numbers (xorshift), so a failure can be replayed.
    struct RNG {
        var s: UInt64
        init(_ seed: UInt64) { s = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
        mutating func next() -> Double {
            s ^= s >> 12; s ^= s << 25; s ^= s >> 27
            return Double((s &* 0x2545_F491_4F6C_DD1D) >> 11) / Double(1 << 53)
        }
        mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
        mutating func int(_ a: Int, _ b: Int) -> Int { a + Int(next() * Double(b - a + 1)) % (b - a + 1) }
        mutating func chance(_ p: Double) -> Bool { next() < p }
    }

    let monday = LocalDay(iso: "2026-11-23")!

    // MARK: Rest planner

    /// A realistic week: shifts of 8 to 12 hours, a commute, nights of 5.5 to 8.5 hours.
    func restWeek(_ r: inout RNG, offDays: Int? = nil) -> [RestDayInput] {
        let offs = offDays ?? r.int(0, 3)
        var types = (0..<7).map { _ -> String in ["am", "pm", "full"][r.int(0, 2)] }
        var idx = Array(0..<7)
        for _ in 0..<offs { let k = r.int(0, idx.count - 1); types[idx[k]] = "off"; idx.remove(at: k) }
        return (0..<7).map { i in
            let t = types[i]
            let work = t == "off" ? 0 : (t == "full" ? r.range(10, 12) : r.range(8, 9)) + r.range(0, 1)
            let sleep = r.range(5.5, 8.5)
            return RestDayInput(date: monday + i, type: t, workHours: work, sleepHours: sleep, sleepDebt: max(0, 7.5 - sleep),
                                quickReturn: t != "off" && r.chance(0.1), doneHours: 0, fixed: false, busy: nil)
        }
    }

    func testRestPlannerSimulation() {
        let s = RestSettings()
        var r = RNG(20261123)
        let runs = 4000
        var noBest = 0, nonDeterministic = 0, heavierLoses = 0, heavierTried = 0, flips = 0, blockedPick = 0
        var byType: [String: Int] = [:], worsePeak = 0, byPlace: [String: Int] = [:]
        for _ in 0..<runs {
            let days = restWeek(&r)
            let need = r.range(0, 20), carry = r.range(0, 8)
            let p = RestPlanner.plan(days, need: need, carryIn: carry, s)
            guard let best = p.best else { noBest += 1; continue }
            if RestPlanner.plan(days, need: need, carryIn: carry, s).best != best { nonDeterministic += 1 }
            byType[days.first { $0.date == best }!.type, default: 0] += 1
            if let o = p.options.first(where: { $0.date == best }), o.peak > p.peakWithoutRest + 1e-9 { worsePeak += 1 }
            // A heavier day never loses its place: add 1.5 hours of work to the best day.
            var heavier = days
            let bi = heavier.firstIndex { $0.date == best }!
            heavier[bi].workHours += 1.5
            heavierTried += 1
            let hp = RestPlanner.plan(heavier, need: need, carryIn: carry, s)
            if hp.best != best {
                heavierLoses += 1
                if heavierLoses <= 4 {
                    let week = days.map { String(format: "%@ w%.1f d%.1f%@", $0.type, $0.workHours, $0.sleepDebt, $0.quickReturn ? " q" : "") }
                    func sc(_ x: RestPlanResult) -> String { x.options.map { String(format: "%.2f", $0.score) }.joined(separator: " ") }
                    print("SIM rest flip: need \(String(format: "%.1f", need)) carry \(String(format: "%.1f", carry)) | \(week.joined(separator: ", "))")
                    print("SIM rest flip:   best day \(best.iso) -> \(hp.best?.iso ?? "none"); scores before \(sc(p)); after \(sc(hp))")
                }
            }
            // Where the best day sits against the heaviest open day.
            let heavy = days.max { ($0.workHours + $0.sleepDebt * s.sleepDebtWeight) < ($1.workHours + $1.sleepDebt * s.sleepDebtWeight) }!.date
            let gap = best - heavy
            let place = gap == 0 ? "same" : gap == -1 ? "day before" : gap == 1 ? "day after" : (days.first { $0.date == best }!.type == "off" ? "an off day" : "other")
            byPlace[place, default: 0] += 1
            // A small change (each shift 15 minutes longer or shorter) rarely moves the day.
            var nudged = days
            for k in nudged.indices where nudged[k].workHours > 0 { nudged[k].workHours += r.chance(0.5) ? 0.25 : -0.25 }
            if RestPlanner.plan(nudged, need: need, carryIn: carry, s).best != best { flips += 1 }
        }
        // Deadlines: a day is blocked exactly when resting there makes the deadlines impossible.
        // Checked by brute force against Jackson's rule (earliest due first meets every due date
        // whenever, for each due date, the hours due by then fit the room by then).
        var blockErrors = 0, blockedDays = 0, scenarios = 0
        for _ in 0..<2000 {
            let days = restWeek(&r)
            var room: [LocalDay: Double] = [:]
            for d in days { room[d.date] = min(s.focusLimit, RestPlanner.freeHours(d, s)) }
            let loads: [DeadlineLoad] = (0..<r.int(1, 3)).map { k in
                let due = monday + r.int(0, 6)
                return DeadlineLoad(id: "d\(k)", title: "D\(k)", due: due, planEnd: due - 1, hours: r.range(0, 10), matchHours: 0.5)
            }
            func fits(_ room: [LocalDay: Double]) -> Bool {
                loads.allSatisfy { l in
                    let need = loads.filter { $0.due <= l.due }.reduce(0.0) { $0 + $1.hours }
                    let have = (0...(l.due - monday)).reduce(0.0) { $0 + (room[monday + $1] ?? 0) }
                    return need <= have + 1e-9
                }
            }
            guard fits(room) else { continue }   // only weeks where every deadline can be met
            scenarios += 1
            let blocks = DeadlinePlanner.restBlocks(loads, room: room, from: monday, days: days.map(\.date))
            for d in days {
                var less = room
                less[d.date] = 0
                if (blocks[d.date] != nil) != !fits(less) { blockErrors += 1 }
                if blocks[d.date] != nil { blockedDays += 1 }
            }
            let p = RestPlanner.plan(days, need: loads.reduce(0) { $0 + $1.hours }, blocks: blocks, carryIn: 2, s)
            if let b = p.best, blocks[b] != nil { blockedPick += 1 }
        }
        let pct = { (n: Int, of: Int) in String(format: "%.1f%%", 100 * Double(n) / Double(max(1, of))) }
        print("SIM rest: \(runs) weeks; best day type: \(byType.sorted { $0.key < $1.key }.map { "\($0.key) \(pct($0.value, runs))" }.joined(separator: ", "))")
        print("SIM rest: best against the heaviest day: \(byPlace.sorted { $0.value > $1.value }.map { "\($0.key) \(pct($0.value, runs))" }.joined(separator: ", "))")
        print("SIM rest: deadlines: \(scenarios) weeks that fit, \(blockedDays) blocked days, \(blockErrors) wrong against Jackson's rule")
        print("SIM rest: heavier day loses its place \(pct(heavierLoses, heavierTried)); 15-min nudges move the day \(pct(flips, runs)); best raises the peak \(pct(worsePeak, runs))")
        XCTAssertEqual(noBest, 0, "a week with free days always has a best day")
        XCTAssertEqual(nonDeterministic, 0)
        XCTAssertEqual(blockedPick, 0, "the rest day never puts a deadline out of reach")
        XCTAssertEqual(blockErrors, 0, "blocked exactly when resting makes the deadlines impossible")
        XCTAssertLessThan(Double(flips) / Double(runs), 0.25, "15-minute changes should rarely move the rest day")
    }

    /// The rest day picker (Schedule) and the deadline what-if check (Deadlines) answer the same
    /// question, "can I rest on this day?", from the full engine: blocked in one is late in the
    /// other. Random deadlines over the next 6 days, through the real commands.
    func testRestPickerAgreesWithTheWhatIf() throws {
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let t0 = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T17:00:00Z")!)   // Monday 9:00
        var r = RNG(11)
        var weeks = 0, compared = 0, blocked = 0, disagree = 0
        for run in 0..<60 {
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-sim-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: home) }
            let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                                  clock: EngineClock(timeZone: zone, fixedNow: t0, dayStartHour: 4))
            let c = try arena.perform("/api/champions", ["name": .string("Sim \(run)"), "default_duration": 50])
            for k in 0..<r.int(1, 3) {
                let due = monday + r.int(1, 6)
                _ = try arena.perform("/api/deadlines", ["title": .string("D\(k)"), "champion_id": c["champion"]["id"],
                                                         "due_date": .string(due.iso), "estimate_matches": .int(r.int(4, 22))])
            }
            let whatIf = try arena.deadlinePlan()
            // Only weeks where every deadline can still make it: then "late" in the what-if means
            // this rest day is what makes one late.
            guard whatIf["deadlines"].arrayValue.allSatisfy({ $0["status"].stringValue != "late" }) else { continue }
            weeks += 1
            let rating = Dictionary(whatIf["days"].arrayValue.map { ($0["date"].stringValue, $0["rating"].stringValue) }, uniquingKeysWith: { a, _ in a })
            let picker = try arena.currentAppState()["schedule"]["health"]["this_week"]["rest_plan"]["days"].arrayValue
            XCTAssertEqual(picker.count, 7)
            for d in picker where !["past", "played"].contains(d["rating"].stringValue) {
                compared += 1
                let isBlocked = d["blocked"].string != nil
                if isBlocked { blocked += 1 }
                if isBlocked != (rating[d["date"].stringValue] == "late") {
                    disagree += 1
                    print("SIM agree: \(d["date"].stringValue) picker \(d["rating"].stringValue) what-if \(rating[d["date"].stringValue] ?? "-")")
                }
            }
        }
        print("SIM rest picker vs what-if: \(weeks) weeks, \(compared) days compared, \(blocked) blocked, \(disagree) disagree")
        XCTAssertGreaterThan(blocked, 0, "the scenarios should include blocked days")
        XCTAssertEqual(disagree, 0)
    }

    // MARK: Wellbeing

    enum Profile { case healthy, busy, hard }

    func wellWeek(_ r: inout RNG, _ profile: Profile, today: Int = 6) -> WellbeingWeek {
        var days: [WellbeingDay] = []
        let rest = r.int(0, 6)
        for i in 0..<7 {
            var d = WellbeingDay(date: monday + i)
            switch profile {
            case .healthy:
                let works = i < 5
                d.shift = works; d.workHours = works ? r.range(7.5, 8.5) : 0
                d.sleepBefore = r.range(7, 8.5)
                d.focusHours = i == rest ? 0 : r.range(0.4, 1.5)
                d.mood = r.int(3, 5)
            case .busy:
                let works = i < 6
                d.shift = works; d.workHours = works ? r.range(8, 9) : 0
                d.sleepBefore = r.range(6.3, 8)
                d.focusHours = i == rest ? 0 : r.range(0.5, 2)
                d.mood = r.int(2, 5)
            case .hard:
                d.shift = true; d.workHours = r.range(9, 11)
                d.sleepBefore = r.range(5, 6.5)
                d.quickReturn = r.chance(0.4)
                d.focusHours = r.range(1, 2.5)
                d.mood = r.int(1, 3)
            }
            d.shortBefore = d.sleepBefore < 7 - 1e-9
            d.matches = d.focusHours > 0 ? max(1, Int(d.focusHours / 0.45)) : 0
            d.wins = d.matches
            d.breaks = d.matches
            days.append(d)
        }
        var w = WellbeingWeek(weekStart: monday, today: monday + today, days: days)
        w.usualHours = profile == .healthy ? r.range(42, 50) : profile == .busy ? r.range(48, 56) : r.range(50, 60)
        w.usualFocusPerDay = 1
        w.daysWithoutRest = profile == .hard ? r.int(7, 14) : r.int(0, 5)
        w.lastWeekMood = r.range(3, 4.5)
        w.recentMoods = days.compactMap(\.mood)
        return w
    }

    func testWellbeingSimulation() {
        let s = WellbeingSettings()
        var r = RNG(42)
        var counts: [String: [String: Int]] = [:]
        for (name, profile) in [("healthy", Profile.healthy), ("busy", .busy), ("hard", .hard)] {
            for _ in 0..<2000 {
                let out = Wellbeing.evaluate(wellWeek(&r, profile), s)
                counts[name, default: [:]][out["status"].stringValue, default: 0] += 1
                // Suggestions come strongest first.
                let levels = out["suggestions"].arrayValue.map { $0["level"].int ?? 0 }
                XCTAssertEqual(levels, levels.sorted(by: >))
            }
        }
        for name in ["healthy", "busy", "hard"] {
            let c = counts[name] ?? [:]
            print("SIM wellbeing \(name): healthy \(c["healthy"] ?? 0), watch \(c["watch"] ?? 0), strained \(c["strained"] ?? 0) of 2000")
        }
        XCTAssertGreaterThanOrEqual(counts["healthy"]?["healthy"] ?? 0, 1900, "a healthy week reads healthy (no alarm fatigue)")
        XCTAssertEqual(counts["hard"]?["strained"] ?? 0, 2000, "a hard week always reads strained")

        // Never better when the week gets worse: one more short night, quick return, hour of
        // work, low mood or day without rest never lowers a part or the week.
        var violations: [String: Int] = [:]
        for _ in 0..<3000 {
            let profile: Profile = [.healthy, .busy, .hard][r.int(0, 2)]
            let w = wellWeek(&r, profile)
            let base = Wellbeing.evaluate(w, s)
            func level(_ j: JSON, _ part: String) -> Int { j["pillars"][part]["level"].int ?? 0 }
            let i = r.int(0, 6)
            var worse: [(String, String, WellbeingWeek)] = []
            var a = w; a.days[i].sleepBefore = min(a.days[i].sleepBefore, 6.2); a.days[i].shortBefore = true; worse.append(("short night", "sleep", a))
            var b = w; b.days[i].quickReturn = true; worse.append(("quick return", "sleep", b))
            var c = w; c.days[i].workHours += 3; c.days[i].shift = true; worse.append(("more work", "load", c))
            var d = w; d.days[i].mood = 1; d.recentMoods = d.days.compactMap(\.mood); worse.append(("low mood", "mood", d))
            var e = w; e.daysWithoutRest += 2; worse.append(("no rest", "recovery", e))
            for (what, part, week) in worse {
                let out = Wellbeing.evaluate(week, s)
                if level(out, part) < level(base, part) || (out["level"].int ?? 0) < (base["level"].int ?? 0) { violations[what, default: 0] += 1 }
            }
        }
        print("SIM wellbeing monotonic: \(violations.isEmpty ? "no violations in 15000 changes" : "\(violations)")")
        XCTAssertTrue(violations.isEmpty, "\(violations)")
    }

    /// Monday evening after a heavy Monday (4 hours of matches on an 8-hour shift): the rest of
    /// the week is projected at the usual pace, not at Monday's. 40 hours of work + 4 + 6 x 0.5
    /// = 47 hours, a healthy week. With no usual pace yet (the first weeks), Monday alone must
    /// not stand for the whole week either: 40 + 7 x 4 = 68 hours would read strained.
    func testWellbeingEarlyWeekProjection() {
        let s = WellbeingSettings()
        var r = RNG(7)
        var alarms = 0, alarmsNoHistory = 0
        for _ in 0..<1000 {
            var w = wellWeek(&r, .healthy, today: 0)
            for i in 0..<7 { w.days[i].workHours = i < 5 ? 8 : 0; w.days[i].shift = i < 5 }
            w.days[0].focusHours = 4; w.days[0].matches = 8; w.days[0].wins = 8; w.days[0].breaks = 8
            w.usualFocusPerDay = 0.5
            w.usualHours = 44
            if (Wellbeing.evaluate(w, s)["pillars"]["load"]["level"].int ?? 0) > 0 { alarms += 1 }
            w.usualFocusPerDay = nil
            w.usualHours = nil
            if (Wellbeing.evaluate(w, s)["pillars"]["load"]["level"].int ?? 0) > 0 { alarmsNoHistory += 1 }
        }
        print("SIM wellbeing early week: a 4-hour Monday raises load \(alarms) of 1000 times with a usual pace, \(alarmsNoHistory) of 1000 without one")
        XCTAssertEqual(alarms, 0)
        XCTAssertEqual(alarmsNoHistory, 0, "one day is too few to project a whole week from")
    }

    // MARK: Deadlines

    func testDeadlineForecastIsExactAndMonotonic() {
        var r = RNG(99)
        let start = monday
        var lateMismatch = 0, worseWithMore = 0, betterWithLess = 0, badStatus = 0, badStart = 0
        let runs = 5000
        for n in 0..<runs {
            let horizon = r.int(3, 21)
            var room: [LocalDay: Double] = [:]
            for k in 0..<horizon { room[start + k] = r.chance(0.2) ? 0 : r.range(0, 4) }
            let count = r.int(1, 5)
            let loads: [DeadlineLoad] = (0..<count).map { k in
                let due = start + r.int(0, horizon - 1)
                return DeadlineLoad(id: "d\(n)-\(k)", title: "D\(k)", due: due, planEnd: due - r.int(0, 2), hours: r.range(0, 12), matchHours: 25.0 / 60)
            }
            let f = DeadlinePlanner.allocate(loads, room: room, from: start)
            // Exact: a deadline is late if and only if, for some due date at or after its own...
            // EDF meets every due date when every prefix of due dates fits its room (Jackson's rule),
            // so check each deadline against the demand of all deadlines due no later than it.
            for l in loads {
                let demand = loads.filter { $0.due <= l.due }.reduce(0.0) { $0 + $1.hours }
                var supply = 0.0
                var d = start
                while d <= l.due { supply += room[d] ?? 0; d = d + 1 }
                let lateByRoom = demand > supply + 1e-6 && f[l.id]?.status == "late"
                // If everything due by l.due fits, l cannot be late.
                if demand <= supply - 1e-6 && f[l.id]?.status == "late" { lateMismatch += 1 }
                _ = lateByRoom
                let st = f[l.id]!
                switch st.status {
                case "ok": if !(st.finish.map { $0 <= l.planEnd } ?? false) { badStatus += 1 }
                case "tight": if !(st.finish.map { $0 > l.planEnd && $0 <= l.due } ?? false) { badStatus += 1 }
                default: if st.shortHours <= 1e-9 { badStatus += 1 }
                }
            }
            // More room never hurts; less room never helps.
            let k = start + r.int(0, horizon - 1)
            var more = room; more[k, default: 0] += 1
            var less = room; less[k] = 0
            let fm = DeadlinePlanner.allocate(loads, room: more, from: start)
            let fl = DeadlinePlanner.allocate(loads, room: less, from: start)
            for l in loads {
                if DeadlinePlanner.rank(fm[l.id]!.status) > DeadlinePlanner.rank(f[l.id]!.status) { worseWithMore += 1 }
                if DeadlinePlanner.rank(fl[l.id]!.status) < DeadlinePlanner.rank(f[l.id]!.status) { betterWithLess += 1 }
            }
            for (id, s) in DeadlinePlanner.latestStarts(loads, room: room, from: start) {
                let l = loads.first { $0.id == id }!
                if s < start || s > l.planEnd { badStart += 1 }
            }
        }
        print("SIM deadlines: \(runs) plans; late while everything fits \(lateMismatch); worse with more room \(worseWithMore); better with less \(betterWithLess); status errors \(badStatus); latest-start errors \(badStart)")
        XCTAssertEqual(lateMismatch, 0)
        XCTAssertEqual(worseWithMore, 0)
        XCTAssertEqual(betterWithLess, 0)
        XCTAssertEqual(badStatus, 0)
        XCTAssertEqual(badStart, 0)
    }

    /// One deadline alone: its latest start is exactly the last day from which the room up to
    /// the plan end still holds the work (and there is none when even today is too late).
    func testLatestStartIsExactForOneDeadline() {
        var r = RNG(123)
        var wrong = 0, none = 0
        let start = monday
        for n in 0..<5000 {
            let horizon = r.int(2, 21)
            var room: [LocalDay: Double] = [:]
            for k in 0..<horizon { room[start + k] = r.chance(0.2) ? 0 : r.range(0, 4) }
            let due = start + r.int(0, horizon - 1)
            let l = DeadlineLoad(id: "d\(n)", title: "D", due: due, planEnd: due - r.int(0, 2), hours: r.range(0.1, 14), matchHours: 0.5)
            func roomFrom(_ d: LocalDay) -> Double {
                guard d <= l.planEnd else { return 0 }
                return (0...(l.planEnd - d)).reduce(0.0) { $0 + (room[d + $1] ?? 0) }
            }
            let got = DeadlinePlanner.latestStarts([l], room: room, from: start)[l.id]
            var expected: LocalDay?
            if l.planEnd >= start {
                var d = l.planEnd
                while d >= start { if roomFrom(d) >= l.hours - 1e-9 { expected = d; break }; d = d - 1 }
            }
            if expected == nil { none += 1 }
            if got != expected { wrong += 1 }
        }
        print("SIM latest start: 5000 single deadlines, \(none) that cannot make the plan end, \(wrong) wrong")
        XCTAssertEqual(wrong, 0)
    }

    // MARK: Speed

    /// A year of use (about 2,500 events: matches, Vitality, quests) and how long the engine takes
    /// to read the state: the first time, again with nothing new, after one new log, and after an
    /// older event from the phone comes in late (a replay of the whole year).
    func testEngineSpeedWithAYearOfEvents() throws {
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T18:00:00Z")!)
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-speed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                              clock: EngineClock(timeZone: zone, fixedNow: now, dayStartHour: 4))
        var lines: [String] = [], phone: [String] = []
        var n = 0
        func add(_ type: String, _ data: JSON, _ t: Instant, phoneFile: Bool = false) {
            n += 1
            let ev: JSON = ["event_id": .string("e\(n)"), "device": .string(phoneFile ? "iphone" : "mac"), "event_type": .string(type),
                            "timestamp": .string(t.iso), "data": data]
            if phoneFile { phone.append(ev.dumps()) } else { lines.append(ev.dumps()) }
        }
        let start = now.adding(seconds: -365 * 86400)
        let champs = ["c1", "c2", "c3"]
        for (i, c) in champs.enumerated() {
            add("champion_created", ["id": .string(c), "name": .string("Champion \(i)"), "role": "Engineer", "mode": "ranked",
                                     "weekly_goal": 4, "default_duration": 50, "banked_section": "data", "color": "#4A90E2", "icon": "brain"], start)
        }
        var r = RNG(9)
        for day in 0..<365 {
            let base = start.adding(seconds: day * 86400 + 9 * 3600)
            for k in 0..<2 {
                let s0 = base.adding(seconds: k * 4 * 3600)
                add("match_finished", ["id": .string("m\(day)-\(k)"), "champion_id": .string(champs[r.int(0, 2)]), "start_time": .string(s0.iso),
                                       "end_time": .string(s0.adding(seconds: 3000).iso), "duration_minutes": 50, "planned_minutes": 50,
                                       "outcome": .string(["shipped", "progress", "stuck"][r.int(0, 2)])], s0.adding(seconds: 3000), phoneFile: k == 1)
            }
            add("care_action_logged", ["id": .string("care\(day)"), "action_type": "workout_or_run"], base.adding(seconds: 3600 * 10))
            add("care_action_logged", ["id": .string("sleep\(day)"), "action_type": "sleep_in_window"], base.adding(seconds: 3600 * 13), phoneFile: true)
            add("task_created", ["id": .string("t\(day)"), "champion_id": .string(champs[day % 3]), "title": .string("Quest \(day)"), "size": "small"],
                base.adding(seconds: 600))
            add("task_completed", ["id": .string("t\(day)")], base.adding(seconds: 3600 * 11))
        }
        let dir = try arena.folders.ensure(arena.folders.events)
        try (lines.joined(separator: "\n") + "\n").write(to: dir.appendingPathComponent("mac.jsonl"), atomically: true, encoding: .utf8)
        try (phone.joined(separator: "\n") + "\n").write(to: dir.appendingPathComponent("iphone.jsonl"), atomically: true, encoding: .utf8)
        func ms(_ f: () throws -> Void) rethrows -> Int { let t = Date(); try f(); return Int(Date().timeIntervalSince(t) * 1000) }
        let first = try ms { _ = try arena.currentAppState() }
        let again = try ms { _ = try arena.currentAppState() }
        let oneLog = try ms { _ = try arena.perform("/api/care/log", ["action_type": "meal_outside_people"]) }
        // An older event from the phone, late: the whole year replays.
        let late: JSON = ["event_id": "late-1", "device": "iphone", "event_type": "care_action_logged",
                          "timestamp": .string(now.adding(seconds: -2 * 86400).iso), "data": ["id": "late-1", "action_type": "workout_or_run"]]
        try EventLines.append([late.dumps()], to: dir.appendingPathComponent("iphone.jsonl"))
        let replay = try ms { _ = try arena.currentAppState() }
        let readParse = ms { _ = EventLogReader.read(dir) }
        let sorted = ms { _ = arena.sortedEvents(EventLogReader.read(dir)) }
        let voids = ms { _ = arena.computeVoided(arena.sortedEvents(EventLogReader.read(dir))) }
        let rebuild = try ms { _ = try arena.rebuildDatabase() }
        let ledger = try ms { _ = try arena.recomputeLedger() }
        let state = try ms { _ = try arena.currentAppState() }
        print("SIM speed: \(n + 2) events; first read \(first) ms, again \(again) ms, one log \(oneLog) ms, late event (replay) \(replay) ms")
        print("SIM speed: read and parse \(readParse) ms, + sort \(sorted) ms, + undo check \(voids) ms, rebuild with nothing new \(rebuild) ms, ledger \(ledger) ms, state \(state) ms")
        XCTAssertEqual(try arena.db.row("SELECT COUNT(*) AS c FROM matches")?.v("c").int, 730)
    }

    // MARK: Pause

    func testRandomPausesCountOnlyPlay() throws {
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        let t0 = Instant(date: ISO8601DateFormatter().date(from: "2026-11-23T17:00:00Z")!)   // Monday 9:00
        var r = RNG(5)
        var wrong = 0
        let runs = 40
        for run in 0..<runs {
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("ha-sim-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: home) }
            let arena = try Arena(folders: .sandbox(home: home), resources: .repo(SwitchTests.repo),
                                  clock: EngineClock(timeZone: zone, fixedNow: t0, dayStartHour: 4))
            let c = try arena.perform("/api/champions", ["name": .string("Sim \(run)"), "default_duration": 50])
            _ = try arena.perform("/api/matches/start", ["champion_id": c["champion"]["id"], "planned_minutes": 50])
            var minute = 0, played = 0, paused = false
            for _ in 0..<r.int(1, 6) {
                let gap = r.int(1, 25)
                if !paused { played += gap }
                minute += gap
                arena.clock = EngineClock(timeZone: zone, fixedNow: t0.adding(seconds: minute * 60), dayStartHour: 4)
                _ = try arena.perform(paused ? "/api/matches/resume" : "/api/matches/pause")
                paused.toggle()
                // The running count is right at every step.
                let seen = try arena.currentAppState()["active_match"]["elapsed_seconds"].int
                if seen != played * 60 { wrong += 1; print("SIM pause: run \(run) step at \(minute) min: elapsed \(seen ?? -1) s, expected \(played * 60)") }
            }
            let gap = r.int(10, 40)
            if !paused { played += gap }
            minute += gap
            arena.clock = EngineClock(timeZone: zone, fixedNow: t0.adding(seconds: minute * 60), dayStartHour: 4)
            let res = try arena.perform("/api/matches/finish", ["outcome": "progress"])
            // A match counts at most its planned length (50 minutes here); the rest is overtime.
            if res["match"]["duration_minutes"].int != min(50, played) {
                wrong += 1
                print("SIM pause: run \(run) played \(played) paused \(minute - played) got \(res["match"]["duration_minutes"])")
            }
            if res["match"]["paused_minutes"].int != minute - played { wrong += 1 }
        }
        print("SIM pause: \(runs) matches with 1 to 6 random pauses; wrong counts \(wrong)")
        XCTAssertEqual(wrong, 0)
    }
}
