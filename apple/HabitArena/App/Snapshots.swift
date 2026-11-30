// ./build.sh shots: draw every page and moment to PNG, then quit. Always in a throwaway folder
// seeded with the demo contract case (three months of made-up use, default 2026 season), with
// a fixed clock. Your real data is never opened here.
//
// Drawing uses ImageRenderer (SwiftUI only, no window), so it cannot hang on window drawing;
// fields and menus draw a still look-alike (\.snapshotting). Each step is written to
// shots.txt as it happens, and a watchdog ends the run after a few minutes no matter what.

import AppKit
import ArenaCore
import ArenaSound
import SwiftUI

@MainActor
enum Snapshots {
    /// The demo case's own clock and time zone (contract/cases/demo-three-months/case.json).
    static let demoNow = "2026-11-20T23:00:00Z"
    static let demoTZ = "America/Los_Angeles"

    static var folder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("HabitArena-Shots", isDirectory: true) }

    /// A fresh sandbox for this run (the old one is removed: it only ever holds demo data).
    static func prepare(_ options: inout LaunchOptions) -> URL {
        let fm = FileManager.default
        try? fm.removeItem(at: folder)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if options.now == nil, case let .aware(t)? = Timestamps.parse(demoNow) { options.now = t }
        if options.tz == nil { options.tz = TimeZone(identifier: demoTZ) }
        return folder
    }

    static func render(_ model: AppModel, to out: URL) async {
        let fm = FileManager.default
        try? fm.createDirectory(at: out, withIntermediateDirectories: true)
        let logURL = out.appendingPathComponent("shots.txt")
        if !fm.fileExists(atPath: logURL.path) { try? "".write(to: logURL, atomically: true, encoding: .utf8) }
        let started = Date()
        var saved = 0
        func note(_ s: String) {
            let line = String(format: "%6.1f  ", Date().timeIntervalSince(started)) + s + "\n"
            print(line, terminator: "")
            if let h = try? FileHandle(forWritingTo: logURL) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        }
        func shot<V: View>(_ name: String, _ v: V, width: CGFloat = 1240, height: CGFloat? = nil) {
            note("draw \(name)")
            if let size = save(v, model, width: width, height: height, to: out.appendingPathComponent("\(name).png")) {
                saved += 1
                note("  saved \(name).png \(size)")
            } else {
                note("  FAILED \(name)")
            }
        }

        note("mode \(model.mode == .real ? "real" : "sandbox"), today \(model.today), season \(model.state.at("season.key").str)")
        // The drawings are made offscreen (ImageRenderer). The window does not open in a shots run
        // (HabitArenaApp); one restored anyway is closed, since switching its page ten times a
        // second it could fall into an AppKit resize loop and end the run (b313, b314, b318).
        for w in NSApp.windows where w.isVisible && w.styleMask.contains(.titled) && !(w is NSPanel) { w.close() }
        guard model.mode != .real, model.state["champions"].array != nil else { note("refused: not the demo sandbox"); return }

        // The break scenes moving (./build.sh breakframes): each theme for 6 seconds at 24 frames a
        // second, small, to check that the motion is smooth and calm (build-output/breakframes/).
        if model.options.only == "breakframes" {
            for theme in BreakTheme.allCases {
                for k in 0..<144 {
                    shot("frames-\(theme.rawValue)-\(String(format: "%03d", k))",
                         BreakScene(theme: theme, still: true, time: 200 + Double(k) / 24), width: 480, height: 300)
                }
            }
            // The koi for 40 seconds at 12 frames a second: to check that they always swim head first.
            for k in 0..<480 {
                shot("koi40-\(String(format: "%03d", k))", BreakScene(theme: .koi, still: true, time: 300 + Double(k) / 12), width: 480, height: 300)
            }
            // And 30 moments spread over 15 minutes, to check the light at every breath
            // (tools/scene_light.py on build-output/breakframes: the sweep-* pictures).
            for theme in BreakTheme.allCases {
                for k in 0..<30 {
                    shot("sweep-\(theme.rawValue)-\(String(format: "%02d", k))",
                         BreakScene(theme: theme, still: true, time: 13 + Double(k) * 31.3), width: 1440, height: 900)
                }
            }
            note("done: \(saved) frames")
            return
        }

        // The Still Pool moving (./build.sh poolframes): 16 seconds at 4 frames a second, to check the
        // stone's drop, the Keeper listening, a reading arriving and a release (build-output/poolframes/).
        if model.options.only == "poolframes" {
            let sheet = (try? await model.engine?.insiderFacts()) ?? .null
            let facts = sheet["facts"].list
            func fact(_ tone: String) -> JSON { .string(facts.first { $0["tone"].str == tone }?["id"].str ?? "F1") }
            let reading: JSON = [
                "oracle": "Your mornings carry the work. Guard them.",
                "lanterns": [["title": "A steady month", "insight": "You kept showing up.", "facts": [fact("info")]],
                             ["title": "Your mornings carry the work", "insight": "Put your hardest quest there.", "facts": [fact("good")]]],
                "storms": [["name": "Stuck on the same blocker", "cause": "Nobody else hears about it.", "action": "Write the blocker down", "facts": [fact("threat")]],
                           ["name": "A thin day in the week", "cause": "One weekday gets almost no focus.", "action": "Plan one short match", "facts": [fact("watch")]]],
                "river": [["action": "Plan two morning matches", "champion": .null, "when": "Tuesday 08:00", "fact": fact("good")],
                          ["action": "Finish the oldest open quest", "champion": .null, "when": "Tomorrow", "fact": fact("threat")],
                          ["action": "Write tomorrow's first step tonight", "champion": .null, "when": "Sunday 21:00", "fact": fact("info")]],
            ]
            _ = await model.post("/api/insider/save", ["facts": sheet["facts"], "heat": sheet["heat"], "from": sheet["from"], "to": sheet["to"], "reading": reading], quiet: true)
            _ = await model.post("/api/ideas/add", ["title": "Write a short novel"], quiet: true)
            model.show(.insider)
            await model.reloadPageData()
            let layout = PoolLayout.shared
            let things = StillPool.things(reading: (model.pageData["insider_readings"] ?? .null).list.first, ideas: (model.pageData["big_ideas"] ?? .null).list,
                                          openQuests: [], places: layout.places)
            let motion = PoolMotion()
            let drop = 1.0, arrive = 5.0, release = 12.0
            motion.dropAt = drop
            motion.listenFrom = drop + PoolScene.fall
            motion.ripples.append((layout.dropPoint, drop + PoolScene.fall, 10))
            for k in 0..<66 {
                let t = 0.25 + Double(k) * 0.25
                if t >= arrive, motion.arrivedAt == nil {
                    motion.arrivedAt = arrive
                    motion.stoneBackAt = arrive + 5
                    for th in things where th.kind == .lantern {
                        motion.ripples.append((CGPoint(x: layout.home(th).x, y: layout.poolCenter.y + 40), arrive + 0.3 + Double(th.order) * 0.5, 5))
                    }
                }
                if t >= release, motion.floats.isEmpty {
                    if let first = things.first(where: { $0.kind == .river }) { motion.gone[first.id] = release }
                    motion.floats.append((PoolLayout.point(layout.ideas[0]), release, 3))
                }
                let hovered = t >= 10 && t < 12 ? things.first { $0.kind == .storm }?.id : nil
                shot("pool-\(String(format: "%03d", k))", StillPoolView(check: PoolCheck(t: t, motion: motion, consulting: t >= drop && t < arrive, asleep: false, hovered: hovered)),
                     width: 903, height: 636)
            }
            // The Keeper asleep (Apple Intelligence off), and a hover label.
            shot("pool-asleep", StillPoolView(check: PoolCheck(t: 40, motion: PoolMotion(), asleep: true, hovered: "keeper")), width: 903, height: 636)
            note("done: \(saved) frames")
            return
        }

        // The Well Keeper live (./build.sh insidershots, November 30, 2026): Apple's on-device
        // model reads the demo facts, then breaks a demo Big Idea into steps. Demo data only.
        if model.options.only == "insider" {
            let status = InsiderOracle.status
            note("insider status: \(status.rawValue)")
            let sheet = (try? await model.engine?.insiderFacts()) ?? .null
            note("insider facts: \(sheet["facts"].list.count), enough: \(sheet["enough"].on)")
            for line in sheet["lines"].str.split(separator: "\n") { note("  \(line)") }
            guard status == .ready else { note("insider live: SKIP, Apple Intelligence is not ready"); note("done: \(saved) images"); return }
            var started = Date()
            do {
                let out = try await InsiderOracle.read(sheet, t: { k, v in model.t(k, v) }, rules: model.rules)
                note("insider reading in \(String(format: "%.1f", Date().timeIntervalSince(started))) s, \(out.dropped) dropped")
                note("  \(out.reading.dumps(ensureASCII: false))")
                let ok = !out.reading["river"].list.isEmpty && !out.reading["oracle"].str.isEmpty
                    && (!out.reading["lanterns"].list.isEmpty || !out.reading["storms"].list.isEmpty)
                note("insider live reading: \(ok ? "PASS" : "FAIL") (\(out.reading["lanterns"].list.count) lanterns, \(out.reading["storms"].list.count) storms, \(out.reading["river"].list.count) river lanterns)")
                _ = await model.post("/api/insider/save", ["facts": sheet["facts"], "heat": sheet["heat"], "from": sheet["from"], "to": sheet["to"],
                                                           "reading": out.reading, "dropped": .int(out.dropped)], quiet: true)
            } catch {
                note("insider live reading: FAIL \(error)")
            }
            model.show(.insider)
            await model.reloadPageData()
            let missing = PoolArt.files.filter { PoolArt.load($0) == nil }
            note("pool art: \(missing.isEmpty ? "PASS" : "FAIL " + missing.joined(separator: ", "))")
            shot("pool-live", StillPoolView(), width: 1204, height: 848)
            for kind in ["keeper", "lantern", "storm", "river"] {
                shot("pool-live-\(kind)", StillPoolView(open: kind), width: 1204, height: 848)
            }
            if let idea = await model.post("/api/ideas/add", ["title": "Write a short novel", "why": "A story I keep thinking about on the commute."], quiet: true) {
                started = Date()
                do {
                    let steps = try await InsiderOracle.plan(idea["idea"], t: { k, v in model.t(k, v) }, rules: model.rules)
                    note("insider steps in \(String(format: "%.1f", Date().timeIntervalSince(started))) s: \(steps.count) -> \(steps.isEmpty ? "FAIL" : "PASS")")
                    for s in steps { note("  \(s.dumps(ensureASCII: false))") }
                    _ = await model.post("/api/ideas/plan", ["id": idea.at("idea.id"), "steps": .array(steps)], quiet: true)
                } catch {
                    note("insider steps: FAIL \(error)")
                }
            }
            await model.reloadPageData()
            shot("pool-live-idea", StillPoolView(open: "idea"), width: 1204, height: 848)
            note("done: \(saved) images")
            return
        }

        // Only the break scenes (./build.sh breakshots): each theme at three moments, then done.
        if model.options.only == "break" {
            // Every theme's painted art is in the app (else its drawn scene shows: PaintedScenes).
            for theme in BreakTheme.allCases {
                let ready = Painter(theme.rawValue, CGSize(width: 1440, height: 900)).ready
                note("painted art for \(theme.rawValue): \(ready) -> \(ready ? "PASS" : "FAIL")")
                // Its preview in Settings is a picture of its own (thumb.jpg), small and kept.
                let thumb = PaintBank.thumb(theme.rawValue) != nil
                note("preview picture for \(theme.rawValue): \(thumb) -> \(thumb ? "PASS" : "FAIL")")
            }
            // The koi swim forward the whole day: each one's pace keeps its sign, every quarter second.
            let forward = KoiPaint.fish.allSatisfy { f in
                stride(from: 0.0, to: 86_400, by: 0.25).allSatisfy { t in (KoiPaint.place(f, t + 0.25) - KoiPaint.place(f, t)) * f.dir > 0 }
            }
            note("koi swim forward all day: \(forward) -> \(forward ? "PASS" : "FAIL")")
            // The koi keep clear of the two rocks above the water (November 30, 2026: the gold one
            // swam under the upper rock). Each rock as the ellipse that fits its shape in pads.png
            // (centre, half-axes, the long axis's angle); each koi as points along its body, nose to
            // tail, centre and both sides out to the fins, every half second for an hour.
            let rockShapes: [(x: Double, y: Double, a: Double, b: Double, angle: Double)] =
                [(607, 413, 158, 94, 144.9 * .pi / 180), (2154, 1321, 126, 78, 131.7 * .pi / 180)]
            var closest = Double.infinity
            for f in KoiPaint.fish {
                let l = f.length * 1.05, w = l * (f.file == "koi_gold.png" ? 420.0 / 777 : 420.0 / 839)
                for t in stride(from: 0.0, to: 3600, by: 0.5) {
                    let ps = KoiPaint.pose(f, t)
                    for i in 0...10 {
                        let u = (Double(i) / 10 - 0.5) * l
                        for v in [-0.45 * w, 0, 0.45 * w] {
                            let x = ps.x + v * cos(ps.angle) - u * sin(ps.angle), y = ps.y + v * sin(ps.angle) + u * cos(ps.angle)
                            for r in rockShapes {
                                // Roughly how far outside the rock, in pixels (below 0: inside it).
                                let dx = x - r.x, dy = y - r.y
                                let p = dx * cos(r.angle) + dy * sin(r.angle), q = -dx * sin(r.angle) + dy * cos(r.angle)
                                closest = min(closest, (((p / r.a) * (p / r.a) + (q / r.b) * (q / r.b)).squareRoot() - 1) * min(r.a, r.b))
                            }
                        }
                    }
                }
            }
            note(String(format: "koi keep clear of the rocks: closest body point %.0f px outside a rock -> %@", closest, closest > 0 ? "PASS" : "FAIL"))
            // The shaders' phases, wrapped to whole turns (Calm.wrap) against Float steps late in the
            // day, read the same as unwrapped for every multiple the shaders take of them.
            var worst = 0.0
            for (turns, multiples) in [(1.0, [1.0]), (10, [1, 1.4, 0.7]), (10, [1, 1.3, 0.8]), (10, [1, 1.7]), (100, [1, 0.63])] {
                for x in stride(from: -400_000.0, through: 400_000, by: 97.3) {
                    let w = Calm.wrap(x, turns: turns)
                    for k in multiples { worst = max(worst, abs(sin(k * w) - sin(k * x)), abs(cos(k * w) - cos(k * x))) }
                }
            }
            note("shader phases wrap unseen (largest change \(String(format: "%.1e", worst))): \(worst < 1e-6) -> \(worst < 1e-6 ? "PASS" : "FAIL")")
            for theme in BreakTheme.allCases {
                for t in [47.0, 163.0, 331.0] {
                    shot("break-\(theme.rawValue)-\(Int(t))", BreakScene(theme: theme, still: true, time: t), width: 1440, height: 900)
                }
                // A screen turned on its side (the break covers every screen).
                shot("portrait-\(theme.rawValue)", BreakScene(theme: theme, still: true, time: 163), width: 900, height: 1440)
                // Its preview in Settings > Break screen (a picture, thumb.jpg, not the moving scene).
                shot("preview-\(theme.rawValue)", BreakScene(theme: theme, still: true, time: 120), width: 288, height: 180)
                if theme == .koi {
                    // The gold koi turning by the upper rock (before November 30, 2026 it swam under it here).
                    for t in [51.0, 62.0] { shot("break-koi-rock-\(Int(t))", BreakScene(theme: theme, still: true, time: t), width: 1440, height: 900) }
                }
                if theme == .deep, let cluster = DeepBubbles.clusters(from: 100, to: 200).first {
                    // A cluster of bubbles two seconds after it left its vent.
                    shot("break-deep-bubbles", BreakScene(theme: theme, still: true, time: cluster.at + 2), width: 1440, height: 900)
                }
                if theme == .snow, let slide = BranchSnow.slides(from: 100, to: 300).first {
                    // Snow sliding off a branch, half a second on.
                    shot("break-snow-slide", BreakScene(theme: theme, still: true, time: slide.at + 0.5), width: 1440, height: 900)
                }
                if theme == .dunes, let star = ShootingStars.stars(from: 100, to: 1000).first {
                    // A shooting star half way across: the moment the music's glint rings.
                    shot("break-dunes-star", BreakScene(theme: theme, still: true, time: star.at + ShootingStars.seconds / 2), width: 1440, height: 900)
                }
                if theme == .hearth, let pop = FirePops.pops(from: 100, to: 200).first {
                    // A log popping, half a second on: the sparks the sound pops with.
                    shot("break-hearth-pop", BreakScene(theme: theme, still: true, time: pop.at + 0.5), width: 1440, height: 900)
                }
            }
            // What a frame costs, drawn on the processor at 1440 x 900 (the app draws on the graphics
            // card, much faster): only to compare the scenes with each other.
            for theme in BreakTheme.allCases {
                let t0 = Date()
                for k in 0..<6 {
                    let r = ImageRenderer(content: BreakScene(theme: theme, still: true, time: 100 + Double(k) * 7).frame(width: 1440, height: 900))
                    r.scale = 1
                    _ = r.cgImage
                }
                note(String(format: "cost %@: %.1f ms a frame", theme.rawValue, Date().timeIntervalSince(t0) * 1000 / 6))
            }
            // Asking for a free break (startFreeBreak): a free break that is over gives way to the
            // new one; a running break, or an earned one waiting for its Done, comes back instead.
            let now = Date()
            let asks: [(String, Recall?, AppModel.FreeBreakStep)] = [
                ("no break", nil, .startNew),
                ("an earned break not started", Recall(kind: "recall", minutes: 5, started: nil), .startEarned),
                ("a free break running", Recall(kind: "free", minutes: 10, started: now.addingTimeInterval(-60)), .reopen),
                ("a free break that is over", Recall(kind: "free", minutes: 10, started: now.addingTimeInterval(-700)), .startNew),
                ("an earned break that is over", Recall(kind: "recall", minutes: 5, started: now.addingTimeInterval(-400)), .reopen),
            ]
            for (name, r, want) in asks {
                let got = AppModel.freeBreakStep(r, now: now)
                note("free break asked with \(name): \(got) -> \(got == want ? "PASS" : "FAIL")")
            }
            // A free break that is over and off the screen ends by itself; a running one stays.
            let kept = model.recall
            model.recall = Recall(kind: "free", minutes: 10, started: now.addingTimeInterval(-60))
            model.expireStaleBreak(now: now)
            let running = model.recall != nil
            model.recall = Recall(kind: "free", minutes: 10, started: now.addingTimeInterval(-700))
            model.expireStaleBreak(now: now)
            let ended = model.recall == nil
            note("a free break off the screen: running stays \(running), over ends \(ended) -> \(running && ended && !model.recallOpen ? "PASS" : "FAIL")")
            // The break screen's sound button: with the app's sound off it shows off and cannot
            // be pressed (it used to show "on" when pressed while the break stayed silent).
            let buttons: [(String, Bool, Bool, (Bool, Bool, String))] = [
                ("app sound off, break sound on", false, true, (false, false, "recall.sound_app_off")),
                ("app sound off, break sound off", false, false, (false, false, "recall.sound_app_off")),
                ("both on", true, true, (true, true, "recall.sound_off")),
                ("break sound off", true, false, (false, true, "recall.sound_on")),
            ]
            for (name, app, brk, want) in buttons {
                let got = BreakAmbience.control(appSound: app, breakSound: brk)
                note("break sound button, \(name): \(got) -> \(got == want ? "PASS" : "FAIL")")
            }
            // A break's Done: an earned break's writes (the care points), so shadow mode turns it
            // off; a free break's writes nothing, so it works there too (the break screen and the
            // menu bar panel both ask doneWrites).
            for (name, kind, want) in [("an earned break", "recall", true), ("a long break", "long", true), ("a free break", "free", false)] {
                let got = AppModel.doneWrites(Recall(kind: kind, minutes: 5, started: now.addingTimeInterval(-400)))
                note("\(name)'s Done writes to the log: \(got) -> \(got == want ? "PASS" : "FAIL")")
            }
            // The break's music after an output change (AirPods in or out) begins again where the
            // break is, so it keeps time with the picture (BreakMusic.realign). Never started here.
            let music = BreakMusic(theme: .shore, seed: 3, from: 100, ending: 300, sceneClock: 5_000)
            let before = music.streamTime
            music.realign(now: music.zero.addingTimeInterval(130))
            let after = music.streamTime
            let aligned = abs(before - 100) < 1e-6 && abs(after - 130) < 1e-6
            note("break music after an output change: \(before) s -> \(after) s -> \(aligned ? "PASS" : "FAIL")")
            model.recall = kept
            note("done: \(saved) images")
            return
        }

        // A campaign season's look (./build.sh lookshots, one run per season, its --now picking
        // the season): the window on Today and on the Season page, into build-output/.season-check.
        if model.options.only == "looks" {
            if let l = model.seasonLook {
                note("look \(l.key): \(l.display), \(l.border) \(l.frame), \(l.texture), \(l.light), \(l.tower.sorted()), break out \(l.breakOut), light mode \(l.isLight), scene \(l.scene)")
            } else {
                note("look: none (no campaign season)")
            }
            for page in [Page.today, .season] {
                model.show(page)
                await model.reloadPageData()
                shot("window-\(page.rawValue)", SnapshotWindow(page: page), width: 1440, height: 900)
                // The page in the smallest window (980 wide, less the sidebar): titles must wrap.
                shot("narrow-\(page.rawValue)", PageBody(page: page), width: 744, height: 1100)
            }
            note("done: \(saved) images")
            return
        }

        // 1. The window as it opens, and every page at full length.
        model.show(.today)
        await model.reloadPageData()
        shot("window-today", SnapshotWindow(page: .today), width: 1440, height: 900)
        for page in Page.allCases {
            model.show(page)
            await model.reloadPageData()
            shot("page-\(page.rawValue)", PageBody(page: page))
        }
        // The Settings tabs after the first (page-settings shows Work).
        model.show(.settings)
        for tab in SETTINGS_TABS.dropFirst() {
            model.pageData["settings_tab"] = .string(tab)
            shot("page-settings-\(tab)", PageBody(page: .settings))
        }
        model.pageData["settings_tab"] = nil
        if let c = model.activeChampions.first {
            model.showProfile(c["id"].str)
            await model.reloadPageData()
            shot("page-profile", PageBody(page: .champions, profile: c["id"].str))
            shot("window-profile", SnapshotWindow(page: .champions, profile: c["id"].str), width: 1440, height: 900)
        }
        if let v = model.state["champions"].list.first(where: { $0["is_vitality"].on }) {
            model.showProfile(v["id"].str)
            await model.reloadPageData()
            shot("page-profile-vitality", PageBody(page: .champions, profile: v["id"].str))
        }
        model.pageData["rewards_tab"] = "world"
        model.show(.rewards)
        await model.reloadPageData()
        shot("page-rewards-world", PageBody(page: .rewards))
        model.pageData["rewards_tab"] = "wishlist"
        model.pageData["season_tab"] = "story"
        model.show(.season)
        await model.reloadPageData()
        shot("page-season-story", PageBody(page: .season))
        model.pageData["season_tab"] = "overview"
        model.show(.today)

        // 2. Sheets and panels.
        let first = model.activeChampions.first?["id"].str
        let firstQuest = model.state["open_tasks"].list.first { $0["champion_id"].str == first }?["id"].string
        shot("match-found", MatchFoundView(found: MatchFound(champion: first, task: firstQuest, deadline: nil)), width: 1440, height: 900)
        shot("match-found-low", MatchFoundView(found: MatchFound(champion: first, task: nil, deadline: nil), energy: "low"), width: 1440, height: 900)
        // Rank revamp: a stretch goal on Match Found, and the one-time note on how ranks moved.
        shot("match-found-stretch", MatchFoundView(found: MatchFound(champion: first, task: nil, deadline: nil), stretch: "Derive the GRU update by hand"),
             width: 1440, height: 900)
        let sampleRanks = ["Gold II", "Silver I", "Platinum IV", "Bronze III"]
        let recal: JSON = ["season_key": "2026-S3", "champions": .array(model.activeChampions.enumerated().map { i, c in
            ["id": c["id"], "name": c["name"], "rank": .string(sampleRanks[i % sampleRanks.count]), "lp": .int(1000 + 300 * i)]
        })]
        shot("note-recalibration", RankRecalibrationNote(note: recal).padding(20), width: 860)
        if let preset = await CheckupSheet.preset(model) {
            for i in 0..<4 { shot("sheet-checkup-\(i + 1)", CheckupSheet(step: i, preset: preset), width: 760) }
        }
        // The wellbeing check: the demo week, a strained week, three calm notes, the mood faces.
        await model.reloadWellbeing(force: true)
        note("wellbeing: \(model.wellbeing["status"].str), \(model.wellbeing["suggestions"].list.count) steps, note \(model.calmNote?["code"].str ?? "none")")
        shot("wellbeing-week", WellbeingPanel(w: model.wellbeing).padding(20), width: 940)
        shot("wellbeing-strained", WellbeingPanel(w: WellbeingSamples.strained(model.wellbeing)).padding(20), width: 940)
        shot("wellbeing-checkup", WellbeingPanel(w: WellbeingSamples.strained(model.wellbeing), checkup: true).padding(20), width: 760)
        for (i, n) in WellbeingSamples.notes.enumerated() { shot("calm-note-\(i + 1)", CalmNoteView(note: n).padding(20), width: 860) }
        shot("mood-check", MoodCheck(always: true).padding(20), width: 860)
        let sample = "Read chapter 4 !tomorrow"
        let preview = await model.engine?.capturePreview(sample, model.state["champions"].list) ?? .null
        shot("panel-capture", CaptureView(close: {}, text: sample, preview: preview), width: 620)
        shot("panel-menubar", MenuBarPanel(), width: 340)
        // The same panel on a white desk in light mode: no part of it may let the desk through.
        shot("panel-menubar-light", MenuBarPanel().padding(24).background(Color.white).environment(\.colorScheme, .light), width: 388)
        shot("menubar-icon", MenuBarIconStrips(), width: 760)
        // The Dock tile in each state, beside the app's own icon (the tile is never bigger).
        shot("dock-tiles", DockTileStrip(), width: 1140)
        // The demo copy's Dock icon (DemoLook): the app icon with its DEMO band, and a demo match tile.
        shot("dock-demo", HStack(spacing: 40) {
            Image(nsImage: DemoLook.marked(NSApp.applicationIconImage)).resizable().frame(width: 256, height: 256)
            Image(nsImage: DemoLook.marked(DockTileArt.image(DockTileState(kind: .match, fraction: 0.4, left: 900, hex: "#3987E5")))).resizable().frame(width: 256, height: 256)
        }.padding(22).background(Color(white: 0.24)), width: 640)
        // Every rank emblem at the sizes the pages use, on the page and on a white desk.
        shot("crest-ladder", CrestLadder(), width: 2400)
        // The forms as they open for something new (an edit form fills itself when it appears,
        // which a drawing never does).
        shot("sheet-quest", QuestForm(id: nil, champion: first), width: 520)
        shot("sheet-champion", ChampionForm(id: nil), width: 600)
        shot("sheet-deadline", DeadlineForm(id: nil), width: 520)
        if let c = first, let branch = model.champion(c)?["branches"].objectValue.keys.first {
            shot("sheet-node", NodeForm(champion: c, branch: branch), width: 520)
        }
        shot("sheet-busy", BusyForm(date: model.today), width: 520)
        shot("sheet-wish", WishForm(id: nil), width: 520)
        shot("sheet-propose", ProposeSheet(chapter: model.t("codex.title")), width: 520)
        shot("sheet-confirm", ConfirmSheet(title: model.t("champions.retire"), message: model.t("champions.retire_confirm", ["name": model.activeChampions.first?["name"].str ?? ""]), confirm: model.t("champions.retire"), token: 0), width: 440)
        shot("sheet-confirm-past-day", ConfirmSheet(title: model.t("schedule.past.title"), message: model.t("schedule.past.body", ["days": [-6, -5].map { "\(Fmt.weekdayName(Fmt.addDays(model.today, $0)).prefix(3)) \(Fmt.shortDate(Fmt.addDays(model.today, $0)))" }.joined(separator: ", ")]), confirm: model.t("schedule.past.confirm"), token: 0), width: 440)

        // 3. The match loop, in the sandbox: start, the arena, then 30 minutes later, the win.
        if let c = first {
            await model.beginMatch(champion: c, task: nil, deadline: nil, warmup: false, energy: "medium",
                                   stretchGoal: "Derive the GRU update by hand")
            model.arenaOpen = false
            note("match started: \(model.state["active_match"].on)")
            shot("arena-start", ArenaView(), width: 1440, height: 900)
            // 30 minutes after the run's own clock (the demo's, or --now in a lookshots run).
            if let t0 = model.options.now { model.options.now = Instant(epoch: t0.epoch + 1800, micro: t0.micro) }
            await model.open(model.mode)
            model.arenaOpen = false
            shot("arena-late", ArenaView(), width: 1440, height: 900)
            shot("window-timer", SnapshotWindow(page: .today), width: 1440, height: 900)
            shot("panel-menubar-match", MenuBarPanel(), width: 340)
            shot("panel-menubar-finish", MenuBarPanel(finishing: true), width: 340)
            if let s = DockTile.state(model) { shot("dock-tile-match", Image(nsImage: DockTileArt.image(s)).resizable().interpolation(.high).frame(width: 256, height: 256).padding(22).background(Color(white: 0.24)), width: 300) }
            // The same match, paused: the dial dims, the pill and the panel say Paused.
            await model.pauseMatch()
            note("paused: \(model.matchPaused)")
            shot("arena-paused", ArenaView(), width: 1440, height: 900)
            shot("panel-menubar-paused", MenuBarPanel(), width: 340)
            if let s = DockTile.state(model) { shot("dock-tile-paused", Image(nsImage: DockTileArt.image(s)).resizable().interpolation(.high).frame(width: 256, height: 256).padding(22).background(Color(white: 0.24)), width: 300) }
            shot("window-paused", SnapshotWindow(page: .today), width: 1440, height: 900)
            shot("sheet-pause-check", PauseCheckSheet(), width: 460)
            await model.resumeMatch()
            note("resumed: \(!model.matchPaused)")
            shot("sheet-outcome", OutcomeSheet(fromTimer: true), width: 600)
            await model.finishMatch(outcome: "shipped", note: "", blocker: "", complete: false)
            if let v = model.victory {
                note("victory: win \(v["is_win"].on), lp \(v["lp_earned"].i)")
                shot("panel-menubar-result", MenuBarPanel(), width: 340)
                shot("victory", VictoryView(victory: v, shown: v["lp_earned"].i, final: true), width: 1440, height: 900)
                model.victory = nil
                shot("sheet-log", LogSheet(), width: 520)   // now it lists the match
            } else {
                note("no victory")
            }
            // The break: the full-screen calm scene while it runs (and when it is over), the card
            // that offers one, and the menu bar panel and window pill for each state.
            model.recall = Recall(kind: "recall", minutes: model.breakMinutes("recall"), started: Date().addingTimeInterval(-95))
            shot("recall", BreakOverlay(), width: 1440, height: 900)
            shot("recall-small-screen", BreakOverlay(), width: 1024, height: 640)
            shot("panel-menubar-recall", MenuBarPanel(), width: 340)
            shot("pill-recall", RecallPill().padding(20), width: 320)
            model.recall = Recall(kind: "long", minutes: 15, started: nil, created: Date(), inRow: 4)
            shot("recall-ready", RecallView(), width: 900, height: 640)
            // A long break earned by one match in a row (a threshold of 1) reads "1 match", not "1 matches".
            let one = model.t("recall.long_body_one", ["min": 15])
            note("long break line for one match: \(one) -> \(one.hasPrefix("1 match in a row") ? "PASS" : "FAIL")")
            shot("panel-menubar-break-ready", MenuBarPanel(), width: 340)
            shot("pill-break-ready", RecallPill().padding(20), width: 320)
            model.recall = Recall(kind: "recall", minutes: model.breakMinutes("recall"), started: Date().addingTimeInterval(-3600))
            shot("recall-over", BreakOverlay(), width: 1440, height: 900)
            // With the app's sound off, the sound button is dim and cannot be pressed (dev keys:
            // never the real app's settings).
            let appSound = SoundPlayer.shared.isOn
            SoundPlayer.shared.isOn = false
            model.recall = Recall(kind: "recall", minutes: model.breakMinutes("recall"), started: Date().addingTimeInterval(-95))
            shot("recall-app-sound-off", BreakOverlay(), width: 1440, height: 900)
            SoundPlayer.shared.isOn = appSound
            // The ten themes (BreakScenes.swift), and a free break.
            for theme in BreakTheme.allCases where theme != .petals {
                model.recall = Recall(kind: "recall", minutes: model.breakMinutes("recall"), started: Date().addingTimeInterval(-95), theme: theme.rawValue)
                shot("recall-\(theme.rawValue)", BreakOverlay(), width: 1440, height: 900)
            }
            model.recall = Recall(kind: "free", minutes: 15, started: Date().addingTimeInterval(-15 * 60 - 5), theme: BreakTheme.koi.rawValue)
            shot("recall-free-over", BreakOverlay(), width: 1440, height: 900)
            model.recall = nil
            shot("panel-menubar-free-break", MenuBarPanel(), width: 340)
        }

        // 4. The season story (the demo season's recap).
        if let e = model.engine {
            let sn = model.state["season"]
            if let data = try? await e.seasonRecap(sn["number"].i, sn["year"].i) {
                let cards = data["cards"].list
                note("recap cards: \(cards.count)")
                for i in cards.indices {   // every card: each has its own scene
                    shot("story-\(i + 1)", StoryView(kind: "season", title: model.t("season.recap"), cards: cards, index: i), width: 1200, height: 800)
                }
                // A sample Year Wrapped card for the calendar scene (the sample number is made up; it is a layout check).
                let sample: JSON = ["title": .string(model.t("recaps.year_2_title")), "stat": "41",
                                    "subtitle": .string(model.t("recaps.year_2_sub")), "visual": "calendar"]
                shot("story-year-calendar", StoryView(kind: "year", title: model.t("season.wrapped"), cards: [sample, sample], index: 0), width: 1200, height: 800)
            }
        }
        // 5. Deadlines: the forecast, the what-if strip and a deadline split into steps. Last, because
        //    the steps are new quests (in the throwaway demo folder) that other shots would show.
        if let first = model.state["deadlines"].list.first(where: { !$0["is_done"].on }) {
            let made = await model.post("/api/deadlines/steps", ["id": first["id"], "steps": ["Read the brief", "Draft the outline", "Write it", "Check and submit"]], quiet: true)
            if let step = made?["tasks"].list.first { await model.completeQuest(step["id"].str) }
            note("deadline steps: \(made?["tasks"].list.count ?? 0)")
        }
        let deadlinePlan = (try? await model.engine?.deadlinePlan()) ?? .null
        note("deadline plan: \(deadlinePlan["deadlines"].list.map { "\($0["title"].str) \($0["status"].str)" }), days \(deadlinePlan["days"].list.map { $0["rating"].str })")
        shot("page-deadlines-plan", DeadlinesView(plan: deadlinePlan), width: 1240)
        if let d = model.state["deadlines"].list.first(where: { !$0["is_done"].on }) {
            shot("deadline-due-editor", DueDateEditorSnapshot(d: d, plan: deadlinePlan).padding(20), width: 360)
        }
        // A double click writes once (AppModel.oneShotWrites): the same care action twice in a
        // row logs one; two at once (Done pressed while the first runs) log one; another goes.
        let care: JSON = ["action_type": "meal_outside_people"]
        let once = await model.post("/api/care/log", care, quiet: true)
        let twice = await model.post("/api/care/log", care, quiet: true)
        note("the same care action twice in a row: \(once != nil), \(twice != nil) -> \(once != nil && twice == nil ? "PASS" : "FAIL")")
        try? await Task.sleep(for: .milliseconds(1100))
        async let a = model.post("/api/care/log", care, quiet: true)
        async let b = model.post("/api/care/log", care, quiet: true)
        let (ra, rb) = await (a, b)
        note("the same care action twice at once: \(ra != nil), \(rb != nil) -> \((ra != nil) != (rb != nil) ? "PASS" : "FAIL")")
        let other = await model.post("/api/care/log", ["action_type": "workout_or_run"], quiet: true)
        note("another care action right after: \(other != nil) -> \(other != nil ? "PASS" : "FAIL")")
        // An earned break's Done once: a second Done finds no break and logs nothing.
        model.recall = Recall(kind: "recall", minutes: 5, started: Date().addingTimeInterval(-400))
        await model.finishRecall()
        try? await Task.sleep(for: .milliseconds(1100))
        let logBefore = await model.engine?.logSignature()
        await model.finishRecall()
        let logAfter = await model.engine?.logSignature()
        note("an earned break's Done twice: one log -> \(model.recall == nil && logBefore == logAfter ? "PASS" : "FAIL")")
        // 6. Retired (November 30, 2026). Last, because the last active Champion retires (in the
        //    throwaway demo folder): the Champions page with its Retired section, then its read-only
        //    profile. It keeps the rank it had a moment before.
        if let c = model.activeChampions.last {
            let before = c.at("rank.display_name").str
            _ = await model.post("/api/champions/update", ["id": c["id"], "is_retired": true], quiet: true)
            let after = model.state["retired_champions"].list.first { $0["id"].str == c["id"].str }?.at("rank.display_name").str ?? "missing"
            note("retired keeps its rank: \(before) -> \(after) -> \(after == before ? "PASS" : "FAIL")")
            model.show(.champions)
            await model.reloadPageData()
            shot("page-champions-retired", PageBody(page: .champions))
            model.showProfile(c["id"].str)
            await model.reloadPageData()
            shot("page-profile-retired", PageBody(page: .champions, profile: c["id"].str))
        }
        // 7. A Champion past its Target End Date: the calm card on Today (retire, or a new end date).
        if let c = model.activeChampions.first {
            let end = Fmt.day(model.today).map { ($0 + -1).iso } ?? ""
            _ = await model.post("/api/champions/update", ["id": c["id"], "end_date": .string(end)], quiet: true)
            let over = model.champion(c["id"].str)?.at("horizon.over").on ?? false
            note("a past end date shows the card: \(over ? "PASS" : "FAIL")")
            model.show(.today)
            await model.reloadPageData()
            shot("notice-horizon-over", TodayNotices().padding(20), width: 900)
        }
        // 8. The Still Pool (November 30, 2026): a reading written here by hand, the way the
        //    on-device model answers (shots never call the model), then a Big Idea with steps and
        //    one quest made from it. All in the throwaway demo folder.
        let sheet = (try? await model.engine?.insiderFacts()) ?? .null
        let facts = sheet["facts"].list
        func factID(_ codes: [String]) -> JSON? { facts.first { codes.contains($0["code"].str) }.map { .string($0["id"].str) } }
        let total = factID(["total"]) ?? "F1"
        let peak = factID(["peak_span", "best_days", "best_day"]) ?? total
        let strength = factID(["goal_steady", "prime_use", "best_days"])
        let threatFact = facts.first { $0["tone"].str == "threat" }
        let threat: JSON = .string(threatFact?["id"].str ?? "F1")
        let watch = facts.first { $0["tone"].str == "watch" }.map { JSON.string($0["id"].str) }
        let named: (String, String, String) = threatFact?["code"].str.hasPrefix("stuck") == true
            ? ("Stuck on the same blocker", "The same blocker comes back because nobody else hears about it.", "Write the blocker down before you stop, and ask one person about it.")
            : ("A slow start on free days", "Free days have no first match planned, so the day starts late.", "Start one short match before noon on your next free day.")
        let champs = model.activeChampions
        var lanterns: [JSON] = [["title": "A steady month", "insight": "You kept showing up. Keep the same rhythm this week.", "facts": [total]],
                                ["title": "Your mornings carry the work", "insight": "Put your hardest quest in this window twice this week.", "facts": [peak]]]
        if let strength { lanterns.append(["title": "Goals you can trust", "insight": "Your weekly goal is the right size. Leave it as it is.", "facts": [strength]]) }
        var storms: [JSON] = [["name": .string(named.0), "cause": .string(named.1), "action": .string(named.2), "facts": [threat]]]
        if let watch { storms.append(["name": "A thin day in the week", "cause": "One weekday gets almost no focus.", "action": "Plan one short match on your weakest day.", "facts": [watch]]) }
        let reading: JSON = [
            "oracle": "Your mornings carry the work. Guard them, and write down what blocks you.",
            "lanterns": .array(lanterns), "storms": .array(storms),
            "river": [["action": "Plan two morning matches this week", "champion": champs.first?["name"] ?? .null, "when": "Tuesday 08:00", "fact": peak],
                      ["action": "Finish the oldest open quest first", "champion": .null, "when": "Tomorrow morning", "fact": threat],
                      ["action": "Write tomorrow's first step tonight", "champion": .null, "when": "Sunday 21:00", "fact": total]],
        ]
        // The pool before any reading: the hint, the Keeper waiting.
        model.show(.insider)
        await model.reloadPageData()
        let missing = PoolArt.files.filter { PoolArt.load($0) == nil }
        note("pool art: \(PoolArt.files.count - missing.count) of \(PoolArt.files.count) files -> \(missing.isEmpty ? "PASS" : "FAIL " + missing.joined(separator: ", "))")
        let fallbackOK = (try? JSONDecoder.snake.decode(PoolLayout.self, from: Data(PoolLayout.fallback.utf8)))?.usable == true
        note("pool layout: \(PoolLayout.shared.usable ? "PASS" : "FAIL"), fallback decodes: \(fallbackOK ? "PASS" : "FAIL")")
        shot("page-pool-first", StillPoolView(), width: 1204, height: 848)
        let readingSaved = await model.post("/api/insider/save", ["facts": sheet["facts"], "heat": sheet["heat"], "from": sheet["from"], "to": sheet["to"],
                                                           "reading": reading], quiet: true)
        note("insider facts: \(facts.count), enough: \(sheet["enough"].on), reading saved: \(readingSaved != nil ? "PASS" : "FAIL")")
        await model.reloadPageData()
        if let idea = await model.post("/api/ideas/add", ["title": "Write a short novel", "why": "A story I keep thinking about on the commute.",
                                                          "someday": "2027-12-31"], quiet: true) {
            let steps: JSON = [["title": "Write a one-page story summary", "size": "small", "first_action": "Open a blank note"],
                               ["title": "Sketch the three main characters", "size": "medium", "first_action": "List their names"],
                               ["title": "Draft the first scene", "size": "medium", "first_action": "Write the first sentence"]]
            _ = await model.post("/api/ideas/plan", ["id": idea.at("idea.id"), "steps": steps], quiet: true)
            if let c = champs.first { _ = await model.post("/api/ideas/accept", ["id": idea.at("idea.id"), "champion_id": c["id"], "steps": [steps[0]]], quiet: true) }
        }
        _ = await model.post("/api/ideas/add", ["title": "Run a half marathon"], quiet: true)
        await model.reloadPageData()
        note("big ideas: \(model.pageData["big_ideas"]?.list.count ?? 0) -> \(model.pageData["big_ideas"]?.list.count == 2 ? "PASS" : "FAIL")")
        let quests = Set(model.state["open_tasks"].list.map { StillPool.key($0["title"].str) })
        let things = StillPool.things(reading: (model.pageData["insider_readings"] ?? .null).list.first, ideas: (model.pageData["big_ideas"] ?? .null).list,
                                      openQuests: quests, places: PoolLayout.shared.places)
        let kinds = Dictionary(grouping: things, by: \.kind).mapValues(\.count)
        let seen = things.map { $0.variant.isEmpty ? $0.kind.rawValue : $0.kind.rawValue + ":" + $0.variant }.joined(separator: " ")
        let thingsOK = kinds[.lantern] == lanterns.count && kinds[.storm] == storms.count && kinds[.river] == 3 && kinds[.idea] == 2
        note("pool things: \(seen) -> \(thingsOK ? "PASS" : "FAIL")")
        shot("page-pool", StillPoolView(), width: 1204, height: 848)
        for kind in ["keeper", "lantern", "storm", "river", "idea", "altar", "tablet"] {
            shot("page-pool-\(kind)", StillPoolView(open: kind), width: 1204, height: 848)
        }
        // Other window shapes: an ultrawide one, a small one, and a narrow one (the card comes from the bottom).
        shot("page-pool-wide", StillPoolView(open: "lantern"), width: 1720, height: 720)
        shot("page-pool-small", StillPoolView(), width: 900, height: 600)
        shot("page-pool-narrow", StillPoolView(open: "storm"), width: 700, height: 900)
        shot("window-pool", SnapshotWindow(page: .insider), width: 1440, height: 900)
        note("done: \(saved) images")
    }

    // MARK: Drawing

    /// Draws the view and writes a PNG; returns its size, or nil.
    private static func save<V: View>(_ v: V, _ model: AppModel, width: CGFloat, height: CGFloat?, to u: URL) -> String? {
        // The backdrop inside the environment, so it takes the season's colors and look too.
        let root = v
            .frame(width: width, alignment: .topLeading)
            .frame(minHeight: height, maxHeight: height ?? .infinity, alignment: .top)   // the backdrop fills it all
            .background(Backdrop())
            .environment(model)
            .environment(\.palette, model.palette)
            .environment(\.seasonLook, model.seasonLook)
            .environment(\.colorScheme, model.palette.scheme)
            .environment(\.snapshotting, true)
        let r = ImageRenderer(content: root)
        r.proposedSize = ProposedViewSize(width: width, height: height)
        for scale in [2.0, 1.0] {
            r.scale = scale
            if let img = r.cgImage {
                let rep = NSBitmapImageRep(cgImage: img)
                guard let data = rep.representation(using: .png, properties: [:]), (try? data.write(to: u)) != nil else { return nil }
                return "\(img.width)x\(img.height)"
            }
        }
        return nil
    }
}

/// The page as the shell shows it, without the scroll view (so it can be drawn at full length).
private struct PageBody: View {
    var page: Page
    var profile: String? = nil
    @Environment(AppModel.self) private var model
    var body: some View {
        if page == .insider {
            StillPoolView().frame(maxWidth: .infinity).frame(height: 848)
        } else {
        VStack(alignment: .leading, spacing: 0) {
            if !model.canWrite { ShadowBanner().padding(.bottom, 18) }
            switch page {
            case .today: TodayView()
            case .champions: if let profile { ChampionProfileView(id: profile) } else { ChampionsView() }
            case .deadlines: DeadlinesView()
            case .schedule: ScheduleView()
            case .stats: StatsView()
            case .season: SeasonView()
            case .rewards: RewardsView()
            case .codex: CodexView()
            case .insider: EmptyView()     // the Still Pool fills the window (above)
            case .settings: SettingsPage()
            }
        }
        .padding(.horizontal, 40).padding(.vertical, 30)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

/// The window the way it opens: the sidebar, the title row, the top of the page, and the
/// match pill when a match runs. Drawn without AppKit, so the glass is left out.
private struct SnapshotWindow: View {
    var page: Page
    var profile: String? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        ZStack {
            window
            // As in the window (ShellView): the match pill is centred on the whole window, like
            // the toasts. (Glass does not draw offscreen, so the pill itself does not show here.)
            if model.state["active_match"].on {
                TimerPill().padding(.bottom, 22)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(width: 1440, height: 900)
    }

    private var window: some View {
        HStack(spacing: 0) {
            Sidebar()
                .frame(width: 236)
                .padding(.top, 40)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(p.rail.color)
            Rectangle().fill(p.lineSoft).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                TopBar().frame(height: 52)
                // A fixed height, so a long page runs off the bottom like the scrolled window,
                // instead of pushing the title row off the top.
                ZStack(alignment: .bottom) {
                    PageBody(page: page, profile: profile)
                        .frame(maxWidth: 1240, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .frame(height: 848, alignment: .top)
                        .clipped()
                }
                .frame(height: 848)
            }
        }
    }
}

/// Every rank emblem at the sizes the pages use: the rings must line up and a small one
/// must stay readable.
private struct CrestLadder: View {
    var body: some View {
        VStack(spacing: 0) { rows.padding(20); rows.padding(20).background(Color(white: 0.95)) }
    }

    private var rows: some View {
        VStack(spacing: 14) {
            // the lights caught at three moments of the sweep
            ForEach([0.5, 1.0, 1.5], id: \.self) { moment in
                row { Crest(tier: $0, size: 170, at: moment) }
            }
            ForEach([170, 78, 44, 22], id: \.self) { size in
                row { Crest(tier: $0, size: CGFloat(size)) }
            }
        }
    }

    private func row(_ crest: @escaping (String) -> Crest) -> some View {
        HStack(spacing: 0) {
            ForEach(TIER_ORDER, id: \.self) { tier in crest(tier).frame(maxWidth: .infinity) }
        }
    }
}

/// The menu bar picture as macOS tints a template: on a light menu bar and on a dark one,
/// idle (the streak), during a match, and during a break.
private struct MenuBarIconStrips: View {
    var body: some View {
        VStack(spacing: 0) {
            strip(background: Color(white: 0.93), ink: Color.black.opacity(0.85))
            strip(background: Color(white: 0.16), ink: Color.white)
        }
    }

    private func strip(background: Color, ink: Color) -> some View {
        HStack(spacing: 26) {
            Image(systemName: "wifi").foregroundStyle(ink)
            Image(nsImage: MenuBarIcon.image(text: "12")).renderingMode(.template).foregroundStyle(ink)
            Image(nsImage: MenuBarIcon.image(text: "12", demo: true)).renderingMode(.template).foregroundStyle(ink)
            Image(nsImage: MenuBarIcon.image(text: "18:42")).renderingMode(.template).foregroundStyle(ink)
            Image(nsImage: MenuBarIcon.image(text: "03:25", resting: true)).renderingMode(.template).foregroundStyle(ink)
            Image(nsImage: MenuBarIcon.image(text: "12:40", paused: true)).renderingMode(.template).foregroundStyle(ink)
            Image(nsImage: MenuBarIcon.image(text: "03:25", petal: true)).renderingMode(.template).foregroundStyle(ink)
            Image(nsImage: MenuBarIcon.image(text: "Break ready", petal: true)).renderingMode(.template).foregroundStyle(ink)
            Text("10:03").font(.system(size: 13, weight: .medium)).foregroundStyle(ink)
        }
        .frame(maxWidth: .infinity).frame(height: 30)
        .background(background)
    }
}

/// Made-up wellbeing weeks for snapshots: a strained week and three calm notes.
enum WellbeingSamples {
    static let notes: [JSON] = [
        ["code": "hours_high", "pillar": "load", "level": 2, "vars": ["hours": 57.5, "cut": 8, "line": 55, "under": 50]],
        ["code": "no_rest", "pillar": "recovery", "level": 1, "vars": ["n": 8, "date": "2026-11-26"]],
        ["code": "support", "pillar": "mood", "level": 3, "vars": [:]],
    ]

    static func strained(_ base: JSON) -> JSON {
        var w = base
        w["status"] = "strained"
        w["level"] = 2
        w["pillars"]["sleep"]["level"] = 1
        w["pillars"]["sleep"]["short_nights"] = 2
        w["pillars"]["sleep"]["quick_returns"] = 1
        w["pillars"]["load"]["level"] = 2
        w["pillars"]["load"]["hours"] = 57.5
        w["pillars"]["load"]["usual"] = 46
        w["pillars"]["recovery"]["level"] = 0
        w["pillars"]["recovery"]["rest_days"] = 1
        w["pillars"]["recovery"]["breaks"] = 5
        w["pillars"]["recovery"]["wins"] = 7
        w["pillars"]["mood"]["level"] = 1
        w["pillars"]["mood"]["logged"] = 5
        w["pillars"]["mood"]["average"] = 2.8
        w["suggestions"] = [
            notes[0],
            ["code": "short_night_ahead", "pillar": "sleep", "level": 1, "vars": ["n": 2, "date": "2026-11-27", "hours": 6.5, "bedtime": "22:45"]],
            ["code": "mood_low", "pillar": "mood", "level": 1, "vars": ["n": 2]],
        ]
        w["good"] = ["rest_ok", "breaks_ok"]
        return w
    }
}
