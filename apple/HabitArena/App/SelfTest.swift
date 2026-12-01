// A self-test of the real window, for checks that snapshots cannot do (./build.sh selftest).
// It runs only on the demo data (--demo, the dev folder), never on your data.
//
// 1. Typing: opens the Codex, puts the cursor in its search field and types "ngt? 1" as key
//    presses. Each of those keys is a one-key shortcut elsewhere (N adds a quest, G then T opens
//    Today, ? opens the Codex, Space starts a match, 1 starts a Champion), so the field must
//    get all six characters and nothing else may happen.
// 2. Shortcuts: with the cursor out of the field, G then T must still open Today.
// 3. Sidebar: Control-Command-S hides and shows it; the window can be looked at without it.
// 4. Full screen: the window goes full screen and back, so the top bar can be looked at in both.
// 5. The break (BreakScene.swift): the calm scene covers every screen, Esc hides it while the break
//    goes on, it opens again, another app in front hides it, and at the end Return finishes it.
//    No sound plays: the wind is rendered offline and measured, and the test copy's break sound
//    is switched off (it may run at night).
//
// Results go to <dir>/selftest.txt. Between steps it waits for a file named "next" in <dir>
// (written by the person or the session checking it), so the window can be looked at.
//
// Known limit: the test copy shares saved window state with your installed app (same app ID),
// and sometimes starts with no main window. It then opens one through the app's menu commands; if
// even that fails it writes "FAIL: no main window", runs only the break steps, and quits.

import AppKit
import ArenaSound
import SwiftUI

@MainActor
enum SelfTest {
    static func run(_ model: AppModel, dir: URL) async {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let log = dir.appendingPathComponent("selftest.txt")
        try? Data().write(to: log)
        func note(_ s: String) {
            if let h = try? FileHandle(forWritingTo: log) { h.seekToEndOfFile(); h.write(Data((s + "\n").utf8)); try? h.close() }
        }
        func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        /// The app's CPU over the next three seconds, against a limit (percent of one core).
        func cpuNote(_ label: String, limit: Double = 5) async {
            let c0 = cpuSeconds(), t0 = Date()
            await wait(3)
            let pct = 100 * (cpuSeconds() - c0) / Date().timeIntervalSince(t0)
            note(String(format: "cpu %@: %.0f%% of one core -> %@", label, pct, pct < limit ? "PASS" : "FAIL"))
        }
        /// Waits for <dir>/next (then removes it), at most `limit` seconds.
        func step(_ name: String, limit: Double = 240) async {
            note("waiting: \(name)")
            let next = dir.appendingPathComponent("next")
            var waited = 0.0
            while !FileManager.default.fileExists(atPath: next.path), waited < limit { await wait(0.5); waited += 0.5 }
            try? FileManager.default.removeItem(at: next)
        }
        guard model.mode != .real else { note("refused: this is your real data"); return }
        // a test copy never stays behind, even if its main thread hangs
        DispatchQueue.global().asyncAfter(deadline: .now() + 300) { exit(0) }
        // Your app's own "season opening seen" mark, to check at the end that the test left it be.
        let realSeen = UserDefaults.standard.string(forKey: "ha.seen.reveal")
        note("seen marks kept apart: test copy \(Seen.prefix), your app ha. -> \(Seen.prefix != "ha." ? "PASS" : "FAIL")")
        // In a campaign season (build-output/selftest-now), the season's opening would cover the
        // window and take the keys: it is marked seen for this test copy only, and closed.
        for _ in 0..<20 where model.state["champions"].array == nil { await wait(0.25) }
        if let key = model.state.at("campaign.current.key").string {
            Seen.setReveal(key)
            await wait(0.5)
            model.layer = nil
            note("campaign season \(key): its opening marked seen for the test copy")
        }

        // Older dev copies of this same app (never the installed one) are closed first.
        let me = ProcessInfo.processInfo.processIdentifier
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        where app.processIdentifier != me && app.bundleURL?.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL {
            note("closing an older dev copy, pid \(app.processIdentifier)")
            app.terminate()
            await wait(2)
            if !app.isTerminated { app.forceTerminate() }
        }

        // 0. The sidebar key: Control-Command-S through the menu hides the sidebar, again shows it
        func menuKey() {
            if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .control], timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: 0, context: nil, characters: "s", charactersIgnoringModifiers: "s", isARepeat: false, keyCode: 1) {
                _ = NSApp.mainMenu?.performKeyEquivalent(with: e)
            }
        }
        let before = model.sidebarShown
        menuKey(); await wait(0.5); let hidden = !model.sidebarShown
        menuKey(); await wait(0.5); let back = model.sidebarShown
        note("sidebar key: shown at start \(before), hidden after one press \(hidden), shown after two \(back) -> \(before && hidden && back ? "PASS" : "FAIL")")

        // 5. The break, as a function: it needs no main window, so it runs even when that is missing.
        func breakSteps() async {
            // The break's music follows the break, not its screen (November 27, 2026): it plays on
            // when the screen hides, and the pill and the menu bar mute it and set its volume. The
            // test copy is muted (SoundPlayer.muted), so the music runs at level 0 and nothing is heard.
            let minutes = model.breakMinutes("recall")
            let volumeBefore = BreakAmbience.state.volume
            UserDefaults.standard.set(true, forKey: model.stateKey("break.sound"))
            model.recall = Recall(kind: "recall", minutes: minutes, started: Date(), created: Date())
            model.recallOpen = true
            await wait(2)
            let plays = BreakAmbience.state.playing
            note("break music starts with the screen: playing \(plays) -> \(plays ? "PASS" : "FAIL")")
            model.recallOpen = false
            await wait(1.5)
            let goesOn = !BreakWindow.isShown && BreakAmbience.state.playing
            note("break music with the screen hidden: shown \(BreakWindow.isShown), playing \(BreakAmbience.state.playing) -> \(goesOn ? "PASS" : "FAIL")")
            BreakAmbience.set(false, model)
            await wait(0.5)
            let muted = !BreakAmbience.state.playing
            BreakAmbience.set(true, model)
            await wait(0.5)
            let again = BreakAmbience.state.playing
            note("mute and play with the screen hidden: muted \(muted), playing again \(again) -> \(muted && again ? "PASS" : "FAIL")")
            BreakAmbience.setVolume(0.3, model)
            let level = BreakAmbience.level ?? -1
            let set = abs(BreakAmbience.state.volume - 0.3) < 0.001 && abs(level - 0.3) < 0.001
            note(String(format: "break volume with the screen hidden: control %.2f, music %.2f -> %@", BreakAmbience.state.volume, level, set ? "PASS" : "FAIL"))
            BreakAmbience.setVolume(volumeBefore, model)
            model.skipRecall()
            await wait(0.5)
            let stopped = !BreakAmbience.state.playing && BreakAmbience.level == nil
            note("skip with the screen hidden: the music stops \(stopped) -> \(stopped ? "PASS" : "FAIL")")

            UserDefaults.standard.set(false, forKey: model.stateKey("break.sound"))
            for theme in BreakTheme.allCases { note("break sound \(BreakAmbience.offlineCheck(theme)), rendered offline and not played") }
            model.recall = Recall(kind: "recall", minutes: minutes, started: Date().addingTimeInterval(24 - Double(minutes * 60)), created: Date())
            model.recallOpen = true
            await wait(2)
            let covered = BreakWindow.count == NSScreen.screens.count && BreakWindow.summary.contains(" key")
            note("break screen: \(BreakWindow.summary) for \(NSScreen.screens.count) screen(s) -> \(covered ? "PASS" : "FAIL")")
            let cpu0 = cpuSeconds(), t0 = Date()
            await wait(4)
            note(String(format: "cpu while the scene moves: %.0f%% of one core", 100 * (cpuSeconds() - cpu0) / Date().timeIntervalSince(t0)))
            await step("look at the break screen", limit: 8)
            if let k = NSApp.keyWindow { press(k, "\u{1b}", 53, []) }
            await wait(1.5)
            let hid = !BreakWindow.isShown && !model.recallOpen && model.recall?.started != nil
            note("Esc: screen shown \(BreakWindow.isShown), break still running \(model.recall?.started != nil) -> \(hid ? "PASS" : "FAIL")")
            model.recallOpen = true
            await wait(2)
            note("open again: shown \(BreakWindow.isShown) -> \(BreakWindow.isShown ? "PASS" : "FAIL")")
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
            await wait(1.5)
            let redrawn = BreakWindow.isShown && BreakWindow.count == NSScreen.screens.count && model.recall?.started != nil
            note("screens changed: shown \(BreakWindow.isShown) on \(BreakWindow.count) screen(s), break still running -> \(redrawn ? "PASS" : "FAIL")")
            NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApp)
            await wait(1.5)
            let stepped = !BreakWindow.isShown && model.recall?.started != nil
            note("another app in front: shown \(BreakWindow.isShown), break still running \(model.recall?.started != nil) -> \(stepped ? "PASS" : "FAIL")")
            model.recallOpen = true
            while let r = model.recall, let st = r.started, Date().timeIntervalSince(st) < Double(r.minutes * 60) + 1.5 { await wait(0.5) }
            await wait(1)
            if model.state["settings"]["sound"].on {
                note("the test copy has Sound on: Skip instead of Return, so no chime plays")
                model.skipRecall()
            } else if let k = NSApp.keyWindow {
                note("at the end the keyboard is on a break window: \(k is BreakPanel)")
                press(k, "\r", 36, [])
            }
            await wait(2.5)
            let finished = model.recall == nil && !BreakWindow.isShown
            note("Return at the end: break \(model.recall == nil ? "finished" : "still open"), screen shown \(BreakWindow.isShown) -> \(finished ? "PASS" : "FAIL")")
        }

        var found: NSWindow?
        for i in 0..<40 {
            await wait(0.5)
            found = NSApp.windows.first { $0.canBecomeMain && $0.contentView != nil && !($0 is NSPanel) && $0.frame.width > 600 }
            if found != nil { break }
            // A copy that starts with no window (saved state shared with your app): open it.
            if i == 9 {
                note("no main window after 5 s; opening it (\(model.openMainWindow == nil ? "no way to" : "through the menu commands"))")
                model.openMainWindow?()
            }
        }
        guard let w = found else {
            for x in NSApp.windows { note("  window \(type(of: x)) visible \(x.isVisible) main \(x.canBecomeMain) \(Int(x.frame.width))x\(Int(x.frame.height)) \(x.title)") }
            note("FAIL: no main window (steps 1 to 4 skipped)")
            await breakSteps()
            note("done")
            NSApp.terminate(nil); return
        }
        if w.styleMask.contains(.fullScreen) { note("the window opened in full screen; leaving it first"); w.toggleFullScreen(nil); await wait(2.5) }
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
        note("pid \(me), window \(w.windowNumber), frame \(Int(w.frame.width))x\(Int(w.frame.height))")
        note("window chrome: \(chrome(w))")

        // The Still Pool only (./build.sh pooltest): the page in the real window. It draws, its keys
        // work, Space drops the stone and a reading from the on-device model arrives, and it stays
        // light on the CPU while it moves. Demo data only.
        if model.options.only == "pool" {
            model.show(.insider)
            await wait(3)
            let missing = PoolArt.files.filter { PoolArt.ready($0) == nil }
            let drawn = missing.isEmpty && model.poolKeys != nil
            note("still pool: page \(model.page.rawValue), art decoded \(PoolArt.files.count - missing.count) of \(PoolArt.files.count), keys ready \(model.poolKeys != nil) -> \(drawn ? "PASS" : "FAIL")")
            await cpuNote("while the still pool rests", limit: 60)
            // The Sanctum's sound (docs/SANCTUM_SOUND.md), at level 0: with the page open its music and
            // its waterfall play; a break's music takes the music's place and gives it back; each of
            // the three switches quiets its own part only; a prayer's sound lasts while it goes on.
            do {
                let sp = SoundPlayer.shared
                sp.muted = false; sp.silentTest = true
                func now() -> String { let p = SanctumSound.playing; return (p.music ? "M" : "-") + (p.water ? "W" : "-") + (p.prayer ? "P" : "-") }
                // (The switches are kept on this Mac, and the demo copy shares them: begin with all three on, and put them back.)
                let kept = (SanctumSound.state.music, SanctumSound.state.water, SanctumSound.state.effects)
                SanctumSound.setMusic(true, model); SanctumSound.setWater(true, model); SanctumSound.setEffects(true, model)
                SanctumSound.refresh(model); await wait(1.0)
                let both = now()
                BreakAmbience.state.playing = true; await wait(0.3)
                let rested = now()
                BreakAmbience.state.playing = false; await wait(0.3)
                let back = now()
                SanctumSound.setWater(false, model); await wait(0.2)
                let dry = now()
                SanctumSound.setWater(true, model); await wait(0.2)
                SanctumSound.prayer(true, model); await wait(0.3)
                let prays = now()
                SanctumSound.setEffects(false, model); await wait(0.2)
                let hushed = now()
                SanctumSound.setEffects(true, model); await wait(0.2)
                SanctumSound.prayer(false, model); await wait(0.2)
                let after = now()
                sp.play(.sanctumRelease, force: true); await wait(0.6)
                let rang = sp.isPlaying(.sanctumRelease)
                sp.stopAll(); sp.muted = true; sp.silentTest = false
                SanctumSound.refresh(model); await wait(0.2)
                let off = now()
                SanctumSound.setMusic(kept.0, model); SanctumSound.setWater(kept.1, model); SanctumSound.setEffects(kept.2, model)
                let got = [both, rested, back, dry, prays, hushed, after, off]
                let ok = got == ["MW-", "-W-", "MW-", "M--", "MWP", "MW-", "MW-", "---"] && rang
                // The break themes from Will's recordings (docs/SOUND_REVAMP_PLAN.md), read from the bundle and
                // rendered offline: the start of a 5-minute break near the coded music's level, and its closing.
                for (theme, coded) in [(BreakTheme.petals, -25.7), (.koi, -27.8), (.dunes, -27.0)] {
                    let recorded = RecordedBreaks.themes[theme] != nil
                    func level(_ b: StereoBuffer) -> Double {
                        20 * log10(max(1e-9, (b.left.reduce(0.0) { $0 + Double($1 * $1) } / Double(max(1, b.count))).squareRoot()))
                    }
                    let start = RecordedBreaks.source(theme: theme, seed: 1, from: 0, ending: 300, sceneClock: 0)
                    _ = start.render(seconds: 5)
                    let music = level(start.render(seconds: 10))
                    let end = RecordedBreaks.source(theme: theme, seed: 1, from: 262, ending: 300, sceneClock: 0)
                    let close = end.render(seconds: 40)
                    let closing = level(StereoBuffer(left: Array(close.left[0..<Int(30 * soundRate)]), right: Array(close.right[0..<Int(30 * soundRate)])))
                    let finite = close.left.allSatisfy(\.isFinite) && close.right.allSatisfy(\.isFinite)
                    let ok = recorded && abs(music - coded) < 5 && closing > -42 && finite
                    note(String(format: "%@ break from the recordings: found %@, music %.1f dB RMS (coded %.1f), closing %.1f dB, clean %@ -> %@",
                                theme.rawValue, "\(recorded)", music, coded, closing, "\(finite)", ok ? "PASS" : "FAIL"))
                }
                note("sanctum recordings in the app: music \(SanctumSound.recorded.music), prayer \(SanctumSound.recorded.prayer) -> \(SanctumSound.recorded == (true, true) ? "PASS" : "FAIL")")
                note("sanctum sound (Music, Waterfall, Prayer): open \(both), during a break's music \(rested), after it \(back), waterfall off \(dry), praying \(prays), praying with effects off \(hushed), after the prayer \(after), a lotus's release rings \(rang), app sound off \(off) -> \(ok ? "PASS" : "FAIL")")
            }
            press(w, "s", 1, [], queued: true); await wait(0.7)
            let whole = model.poolOpen == "all"
            press(w, "\u{1b}", 53, [], queued: true); await wait(0.7)
            let closed = model.poolOpen == nil
            note("still pool keys: S opens the Saint's whole reading \(whole), Esc closes \(closed) -> \(whole && closed ? "PASS" : "FAIL")")
            // The arrows walk the cave (the Keeper, the Saint, then the lanterns), Return opens what is pointed at.
            let right = String(UnicodeScalar(NSRightArrowFunctionKey)!)
            for _ in 0..<3 { press(w, right, 124, [.function, .numericPad], queued: true); await wait(0.4) }
            press(w, "\r", 36, [], queued: true); await wait(0.7)
            let walked = model.poolOpen?.contains("lantern") == true
            note("still pool arrows: three steps right and Return opened \(model.poolOpen ?? "nothing") -> \(walked ? "PASS" : "FAIL")")
            press(w, "\u{1b}", 53, [], queued: true); await wait(0.7)
            // Clicks: on the Saint (the card opens), on the card (it stays), on a lotus (its part), on empty rock (it closes).
            func click(_ at: CGPoint) async {
                let h = w.contentView?.bounds.height ?? w.frame.height
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: type, location: CGPoint(x: at.x, y: h - at.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                        NSApp.postEvent(e, atStart: false)
                    }
                    await wait(0.08)
                }
                await wait(0.7)
            }
            if let saintAt = model.poolSpot?("saint") {
                await click(saintAt)
                let opened = model.poolOpen == "all"
                let size = w.contentView?.bounds.size ?? w.frame.size
                await click(CGPoint(x: size.width - 200, y: 62))
                let stays = model.poolOpen == "all"
                if let lotusAt = model.poolSpot?("lotus") { await click(lotusAt) }
                let switched = model.poolOpen?.contains("lotus") == true
                // Empty rock: on the stairs, between the Keeper and the Saint (always inside the page, however
                // far the open card has slid the cave; a fixed step left of the Saint could land in the sidebar).
                if let again = model.poolSpot?("saint"), let k = model.poolSpot?("keeper") { await click(CGPoint(x: (again.x + k.x) / 2, y: k.y - 120)) }
                let shut = model.poolOpen == nil
                note("still pool clicks: the Saint opens the card \(opened), a click on the card keeps it \(stays), a lotus shows its part \(switched), empty rock closes it \(shut) -> \(opened && stays && switched && shut ? "PASS" : "FAIL")")
            } else {
                note("still pool clicks: FAIL (no place for the Saint)")
            }
            // The newest reading's id (the list shows only the last few, so its length may not grow).
            func newest() -> String { (model.pageData["insider_readings"] ?? .null).list.first?["id"].str ?? "" }
            var before = newest()
            if InsiderOracle.status == .ready, (model.pageData["insider_facts"] ?? .null)["enough"].on, model.canWrite {
                // A prayer, asked for as the card's held "Pray again" asks (it works whether or not the
                // Saint has spoken today, so the test does not depend on the day): a reading comes from
                // the on-device model, and its card opens.
                var waited = 0.0
                model.poolPrayAgain?()
                while newest() == before, waited < 60 { await wait(0.5); waited += 0.5 }
                let came = newest() != before
                await cpuNote("while the answer's lanterns rise", limit: 80)
                var opened = 0.0
                while model.poolOpen != "all", opened < 9 { await wait(0.5); opened += 0.5 }
                note(String(format: "a held Pray again starts a prayer: a new reading came after %.1f s, the whole reading's card opened %@, no match offered %@ -> %@",
                            waited, "\(model.poolOpen == "all")", "\(model.matchFound == nil)",
                            came && model.poolOpen == "all" && model.matchFound == nil ? "PASS" : "FAIL"))
                if !came { note("  the prayer's last step: \(model.poolStep)") }
                if came {
                    await wait(3)
                    press(w, "\u{1b}", 53, [], queued: true); await wait(0.7)
                    // The Saint rests after a reading (rules insider.pray_cooldown_seconds): even the held
                    // button asks for nothing.
                    before = newest()
                    model.poolPrayAgain?(); await wait(3)
                    let rests = newest() == before && model.poolStep.hasPrefix("not now") && model.poolStep.contains("resting true")
                    note("Pray again during the Saint's rest asks for no reading: step \"\(model.poolStep)\" -> \(rests ? "PASS" : "FAIL")")
                    press(w, "\u{1b}", 53, [], queued: true); await wait(0.7)
                    // She speaks once a day (rules insider.prayers_per_day): Space asks for nothing.
                    model.poolStep = "none"
                    press(w, " ", 49, [], queued: true); await wait(3)
                    let once = newest() == before && model.poolStep.hasPrefix("not now") && model.poolStep.contains("spoken today true")
                    note("Space after today's reading asks for no reading: step \"\(model.poolStep)\" -> \(once ? "PASS" : "FAIL")")
                }
                await wait(3)
            } else {
                note("a prayer: skipped (status \(InsiderOracle.status.rawValue), enough \((model.pageData["insider_facts"] ?? .null)["enough"].on))")
            }
            if let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("pool-window.png"))
            }
            press(w, "\u{1b}", 53, [], queued: true); await wait(0.5)
            press(w, "g", 5, [], queued: true); await wait(0.15); press(w, "t", 17, [], queued: true); await wait(0.8)
            note("G then T on the still pool: page \(model.page.rawValue) -> \(model.page == .today ? "PASS" : "FAIL")")
            note("art let go after leaving: \(PoolArt.ready("sp_back.jpg") == nil ? "PASS" : "FAIL")")
            note("done")
            NSApp.terminate(nil); return
        }

        // 1. Typing in the Codex search
        model.show(.codex)
        await wait(1.5)
        guard let field = textFields(in: w.contentView).first(where: { $0.isEditable }) else { note("FAIL: no search field on the Codex page"); NSApp.terminate(nil); return }
        w.makeFirstResponder(field)
        await wait(0.3)
        let keys: [(String, UInt16, NSEvent.ModifierFlags)] = [("n", 45, []), ("g", 5, []), ("t", 17, []), ("?", 44, .shift), (" ", 49, []), ("1", 18, [])]
        for (c, code, mods) in keys { press(w, c, code, mods); await wait(0.15) }
        await wait(0.6)
        let typed = (field.currentEditor()?.string ?? field.stringValue)
        let pass1 = typed == "ngt? 1" && model.page == .codex && model.sheet == nil && model.matchFound == nil && !model.state["active_match"].on
        note("typing: field has \"\(typed)\", page \(model.page.rawValue), sheet \(model.sheet == nil ? "none" : "open"), match found \(model.matchFound == nil ? "no" : "yes") -> \(pass1 ? "PASS" : "FAIL")")
        await step("look at the window with the Codex search typed in")

        // 2. Out of the field (Esc leaves it), G then T still opens Today
        press(w, "\u{1b}", 53, [], queued: true)
        await wait(0.6)
        note("after Esc: still typing \(TextEntry.active), fields left with Esc \(FieldExit.count) -> \(TextEntry.active ? "FAIL" : "PASS")")
        press(w, "g", 5, [], queued: true); await wait(0.15); press(w, "t", 17, [], queued: true)
        await wait(0.8)
        note("shortcut G T outside the field: page \(model.page.rawValue) -> \(model.page == .today ? "PASS" : "FAIL")")

        // 2c. A field that goes away while it has the cursor (here the page changes): the keys
        // must still work after.
        model.show(.codex); await wait(1.2)
        if let f2 = textFields(in: w.contentView).first(where: { $0.isEditable }) { w.makeFirstResponder(f2); await wait(0.3) }
        let typingBefore = TextEntry.active
        model.show(.today); await wait(1.2)
        let fr2 = w.firstResponder.map { String(describing: type(of: $0)).prefix(40) } ?? "none"
        press(w, "?", 44, .shift, queued: true); await wait(0.8)
        note("field gone while typing (typing before \(typingBefore), first responder after \(fr2), window id \(w.identifier?.rawValue ?? "none")): ? opens \(model.page.rawValue) -> \(model.page == .codex ? "PASS" : "FAIL")")
        model.show(.today); await wait(0.8)

        // 2d. A sheet with a text field: N opens it, typing goes into it, Esc closes it (nothing
        // saved), and the keys work again after.
        press(w, "n", 45, [], queued: true); await wait(1.2)
        let sheetOpen = model.sheet != nil
        var sheetTyped = ""
        if let sw = w.attachedSheet {
            if let f3 = textFields(in: sw.contentView).first(where: { $0.isEditable }) {
                sw.makeFirstResponder(f3); await wait(0.3)
                press(sw, "x", 7, [], queued: true); await wait(0.4)
                sheetTyped = f3.currentEditor()?.string ?? f3.stringValue
            }
            press(sw, "\u{1b}", 53, [], queued: true); await wait(1.2)
        }
        let sheetClosed = model.sheet == nil
        press(w, "?", 44, .shift, queued: true); await wait(0.8)
        let sheetPass = sheetOpen && sheetTyped == "x" && sheetClosed && model.page == .codex
        note("sheet: N opened it \(sheetOpen), typed \"\(sheetTyped)\", Esc closed it \(sheetClosed), then ? opens \(model.page.rawValue) -> \(sheetPass ? "PASS" : "FAIL")")
        model.show(.today); await wait(0.8)

        // 2b. More of Today's keys: ? opens the Codex; Space offers a match and Esc closes the
        // offer; on the match screen Space pauses and resumes. The test match is cancelled after.
        press(w, "?", 44, .shift, queued: true); await wait(0.8)
        note("? on Today: page \(model.page.rawValue) -> \(model.page == .codex ? "PASS" : "FAIL")")
        press(w, "g", 5, [], queued: true); await wait(0.15); press(w, "t", 17, [], queued: true); await wait(0.8)
        if model.state["active_match"].on {
            note("a match is already running in the demo data: the Space checks are skipped")
        } else {
            press(w, " ", 49, [], queued: true); await wait(1.2)
            let offered = model.matchFound != nil
            press(w, "\u{1b}", 53, [], queued: true); await wait(1.0)
            let closed = model.matchFound == nil
            note("Space on Today: match found shown \(offered), Esc closed it \(closed) -> \(offered && closed ? "PASS" : "FAIL")")
            if let c = model.activeChampions.first?["id"].str {
                await model.beginMatch(champion: c, task: nil, deadline: nil, warmup: false, energy: "medium")
                await wait(3.5)   // after the match's opening banner
                // The arena in front costs about 60% of one core (November 25, 2026: SwiftUI blurs
                // its glows on the processor). Not fixed yet; this catches it getting worse.
                await cpuNote("with the arena open in a match", limit: 80)
                model.arenaOpen = false
                await wait(1)
                await cpuNote("in a match with the arena hidden", limit: 80)
                model.arenaOpen = true
                await wait(1)
                press(w, " ", 49, [], queued: true); await wait(1.2)
                let paused = model.matchPaused
                press(w, " ", 49, [], queued: true); await wait(1.2)
                let resumed = model.state["active_match"].on && !model.matchPaused
                note("Space on the match screen: screen open \(model.arenaOpen), paused \(paused), resumed \(resumed) -> \(paused && resumed ? "PASS" : "FAIL")")
                if model.state["active_match"].on { _ = await model.post("/api/matches/cancel", quiet: true) }
                model.arenaOpen = false
                await wait(0.8)
                note("test match cancelled: \(!model.state["active_match"].on)")
                // A break and a match never overlap (November 25, 2026): during a break that runs
                // (its screen hidden), Space shows a calm note and no way in starts a match.
                model.startFreeBreak(minutes: 5)
                model.recallOpen = false
                await wait(0.8)
                press(w, " ", 49, [], queued: true); await wait(1.0)
                let noFound = model.matchFound == nil
                await model.beginMatch(champion: c, task: nil, deadline: nil, warmup: false, energy: "medium")
                await wait(0.8)
                let noMatch = !model.state["active_match"].on
                note("Space during a break: match found \(!noFound), a match started \(!noMatch) -> \(noFound && noMatch ? "PASS" : "FAIL")")
                model.skipRecall()
                await wait(0.5)
            }
        }

        // 2f. The match screen opens at once from every page (November 30, 2026: from a page other
        //     than Today it came late). It used to wait for the engine to write the start, in line
        //     behind the page's own reads (390 to 535 ms on the demo data, more on a big log). Each
        //     page is opened, and 0.6 s later the match is accepted (the call Accept makes); the
        //     screen must be open before the start is written, and still open after it.
        //     On the Schedule page (time fields) the keys do it too: Space offers, Return accepts.
        if !model.state["active_match"].on, let c = model.activeChampions.first?["id"].str {
            let stops: [(String, () -> Void)] = Page.allCases.map { pg in (pg.rawValue, { model.show(pg) }) }
                + [("profile", { model.showProfile(c) })]
            var slow: [String] = []
            for (name, go) in stops {
                model.show(.today)
                await wait(1.0)
                go()
                await wait(0.6)
                let t0 = Date(), before = model.pendingAt
                let start = Task { await model.beginMatch(champion: c, task: nil, deadline: nil, warmup: false, energy: "medium") }
                // The first look after Accept ran: the screen is already open while the start is
                // still being written (it no longer waits for the engine).
                while model.pendingAt == before && Date().timeIntervalSince(t0) < 3 { await Task.yield() }
                let early = model.arenaOpen && model.pendingMatch != nil && model.matchNumbers() != nil
                // Then how long the window takes to draw it (the next time the main thread is free).
                try? await Task.sleep(for: .milliseconds(1))
                let drawnMs = Date().timeIntervalSince(model.pendingAt) * 1000
                await start.value
                let writtenMs = Date().timeIntervalSince(model.pendingAt) * 1000
                await wait(1)
                let running = model.arenaOpen && model.state["active_match"].on
                note(String(format: "match screen from %@: open before the start was written %@ (drawn after %.0f ms, written after %.0f ms), running and up after 1 s %@",
                            name, "\(early)", drawnMs, writtenMs, "\(running)"))
                if !early || !running { slow.append(name) }
                if model.state["active_match"].on { _ = await model.post("/api/matches/cancel", quiet: true) }
                model.arenaOpen = false
                await wait(0.6)
            }
            note("match screen at once from every page: \(slow.isEmpty ? "all" : "waited on " + slow.joined(separator: ", ")) -> \(slow.isEmpty ? "PASS" : "FAIL")")
            model.show(.schedule)
            await wait(1.0)
            let k0 = Date()
            press(w, " ", 49, [], queued: true)
            var keyMs = -1.0, accepted = false
            while Date().timeIntervalSince(k0) < 4 {
                try? await Task.sleep(for: .milliseconds(5))
                if model.matchFound != nil && !accepted { accepted = true; press(w, "\r", 36, [], queued: true) }
                if accepted && model.arenaOpen && model.matchNumbers() != nil { keyMs = Date().timeIntervalSince(k0) * 1000; break }
            }
            await wait(1.5)
            let keyRunning = model.arenaOpen && model.state["active_match"].on
            note(String(format: "keys on Schedule: Space offered %@, Return: screen up after %@, running %@ -> %@", "\(accepted)",
                        keyMs < 0 ? "never" : String(format: "%.0f ms", keyMs), "\(keyRunning)", keyMs >= 0 && keyRunning ? "PASS" : "FAIL"))
            if model.state["active_match"].on { _ = await model.post("/api/matches/cancel", quiet: true) }
            model.matchFound = nil
            model.arenaOpen = false
            model.show(.today)
            await wait(0.8)
        }

        // 2g. A schedule change to a day that has passed asks first (November 30, 2026). A draft
        //     edit to an earlier day of this week, then Cmd-S: the calm confirm opens and nothing is
        //     written; Esc keeps the draft. A change to today writes at once (checked on the gate
        //     itself, so the test writes nothing).
        model.show(.schedule)
        await wait(1.5)
        let weekStart = model.pageData["schedule_week"]?.string ?? ""
        if !weekStart.isEmpty, weekStart < model.today {
            let savedBefore = model.pageData["schedule_saved"]?[weekStart] ?? .null
            let other = savedBefore["type"].str == "off" ? "full" : "off"
            model.setDraftDay(weekStart, ["type": .string(other)])
            await model.previewSchedule()
            await wait(0.5)
            press(w, "s", 1, .command, queued: true)
            await wait(1.2)
            var asked = false
            if case .confirm? = model.sheet { asked = true }
            if let sw = w.attachedSheet { press(sw, "\u{1b}", 53, [], queued: true) } else { model.sheet = nil }
            await wait(1.0)
            await model.loadSchedule()
            let savedAfter = model.pageData["schedule_saved"]?[weekStart] ?? .null
            let unchanged = savedAfter["type"].str == savedBefore["type"].str && savedAfter["is_set"].on == savedBefore["is_set"].on
            let kept = model.scheduleDraft.has(weekStart)
            note("schedule edit to \(weekStart) (passed): asked first \(asked), nothing saved \(unchanged), draft kept after Cancel \(kept) -> \(asked && unchanged && kept && model.sheet == nil ? "PASS" : "FAIL")")
            model.clearScheduleDraft()
            await model.previewSchedule()
        } else {
            note("schedule past-day check skipped: today is the first day of the week")
        }
        var wrote = false
        await model.confirmPastSchedule([model.today, Fmt.addDays(model.today, 3)]) { wrote = true }
        note("schedule change to today and later: written at once \(wrote), no question \(model.sheet == nil) -> \(wrote && model.sheet == nil ? "PASS" : "FAIL")")
        model.show(.today)
        await wait(0.8)

        // 2e. The sounds (docs/SOUND.md), silent: the sounds are made, registered as the Mac's sound
        //     effects, and play (at level 0).
        let sp = SoundPlayer.shared
        sp.muted = false; sp.silentTest = true
        let soundStart = Date()
        sp.warmUp()
        while sp.stats.cached < 20 && Date().timeIntervalSince(soundStart) < 8 { await wait(0.1) }
        let warm = Date().timeIntervalSince(soundStart)
        for c in [SoundCue.tap, .questDone, .care, .rankUp] { sp.play(c, force: true); await wait(0.25) }
        await wait(0.5)
        let st = sp.stats
        note(String(format: "sounds: %d made at launch in %.2f s, %d registered as sound effects, playing %d -> %@", st.cached, warm,
                    st.registered, st.playing, st.cached >= 20 && st.registered > 0 && st.playing > 0 ? "PASS" : "FAIL"))
        // Victory with the LP pips over it: the pips never cut the big sound.
        sp.stopAll()
        sp.play(.win, force: true); await wait(0.3)
        for _ in 0..<8 { sp.play(.points, force: true); await wait(0.09) }
        let winStill = sp.isPlaying(.win)
        sp.play(.rankUp, force: true); await wait(0.3)
        note("sounds: win still playing under 8 pips \(winStill), then rank up replaces it \(!sp.isPlaying(.win) && sp.isPlaying(.rankUp)) -> \(winStill && !sp.isPlaying(.win) && sp.isPlaying(.rankUp) ? "PASS" : "FAIL")")
        // The claim's fanfare (November 30, 2026), made while its sheet is open, plays the moment it is
        // asked for (a long sound made only when asked is dropped after 0.35 s).
        sp.stopAll()
        sp.prepare(.claim); await wait(2.0)
        sp.play(.claim, force: true); await wait(0.1)
        note("sounds: the claim fanfare, made ahead, plays at once \(sp.isPlaying(.claim)) -> \(sp.isPlaying(.claim) ? "PASS" : "FAIL")")
        sp.stopAll(); sp.muted = true; sp.silentTest = false

        // 3. The sidebar hidden, then full screen
        model.sidebarShown = false
        await wait(1)
        note("sidebar hidden: chrome \(chrome(w))")
        await step("look at the window with the sidebar hidden")
        model.sidebarShown = true
        await wait(0.6)

        // 4. Full screen
        w.toggleFullScreen(nil)
        await wait(3)
        note("full screen: \(w.styleMask.contains(.fullScreen)), frame \(Int(w.frame.width))x\(Int(w.frame.height)), window \(w.windowNumber)")
        note("full screen chrome: \(chrome(w))")
        await step("look at the window in full screen")
        model.show(.champions)
        await wait(1)
        await step("look at Champions in full screen")
        if w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil); await wait(2.5) }
        // How much the window itself costs while it is open on Today (its animations).
        // The card that offers a break: its living scene plays, then rests (shortened here).
        RecallView.restAfter = 4
        model.recall = Recall(kind: "recall", minutes: 5, started: nil, created: Date())
        model.recallOpen = true
        await wait(1.5)
        await cpuNote("with the break card's scene playing", limit: 100)
        await wait(1)
        await cpuNote("with the break card's scene at rest")
        model.skipRecall()
        await wait(0.5)
        // After a page's first moments (its flames and crests play for ten seconds, then rest):
        // the window open all day must cost next to nothing.
        for pg in [Page.today, .champions] {
            model.show(pg)
            await wait(11)
            await cpuNote("resting on \(pg.rawValue)")
        }
        await breakSteps()
        note("your app's season-opening mark left as it was: \(UserDefaults.standard.string(forKey: "ha.seen.reveal") == realSeen ? "PASS" : "FAIL")")
        note("done")
        NSApp.terminate(nil)
    }

    /// Seconds of processor time this app has used so far.
    private static func cpuSeconds() -> Double {
        var u = rusage()
        getrusage(RUSAGE_SELF, &u)
        return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1_000_000
    }

    /// The window's toolbar and how much of its top the title bar or toolbar takes.
    private static func chrome(_ w: NSWindow) -> String {
        let top = Int(w.frame.height - w.contentLayoutRect.maxY)
        let items = w.toolbar.map { "\($0.items.count) items, \($0.isVisible ? "shown" : "hidden")" } ?? "none"
        return "toolbar \(items), title bar and toolbar take the top \(top) points"
    }

    /// A key press. `queued`: through the event queue like a real key (event monitors see it);
    /// otherwise handed straight to the app.
    private static func press(_ w: NSWindow, _ c: String, _ code: UInt16, _ mods: NSEvent.ModifierFlags, queued: Bool = false) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: w.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c,
                                        isARepeat: false, keyCode: code) {
                if queued { NSApp.postEvent(e, atStart: false) } else { NSApp.sendEvent(e) }
            }
        }
    }

    private static func textFields(in view: NSView?) -> [NSTextField] {
        guard let view else { return [] }
        return (view as? NSTextField).map { [$0] } ?? [] + view.subviews.flatMap { textFields(in: $0) }
    }
}
