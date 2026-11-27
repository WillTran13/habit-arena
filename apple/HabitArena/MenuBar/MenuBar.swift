// The menu bar item (plan section 2): the app's mark (the star in the ring, from the app icon)
// with today's daily streak when idle, the time left during a match, and a petal with the time
// left during a Recall break. Click it: the panel with status, Now, Up next, Vitality and
// Capture. Plus the Capture panel (like Spotlight, also from the global shortcut Option+Cmd+K),
// the Dock ring and the Dock menu.

import AppKit
import ArenaCore
import Carbon.HIToolbox
import SwiftUI

/// The status item. It is one template image (see MenuBarIcon): macOS drops a symbol put
/// inside a Text in a status item, and tints a template image to the menu bar's own ink.
/// It reads MenuTicker, not a TimelineView: a TimelineView in a menu bar
/// label redraws in a tight loop at launch (the app hung and grew to 38 GB).
struct MenuBarLabel: View {
    var model: AppModel
    var body: some View {
        let _ = BootTrace.once("menu bar label")
        // The demo copy puts a "D" box before the crest (DemoLook), so the two never look alike.
        let demo = model.mode != .real
        let streak = model.state.at("daily_streak.current").i
        if model.state["active_match"].on, let n = model.matchNumbers(at: MenuTicker.shared.now) {
            if model.matchPaused {
                Image(nsImage: MenuBarIcon.image(text: Fmt.clock(n.left), paused: true, demo: demo))
                    .accessibilityLabel("Habit Arena, \(model.t("mac.status_paused", ["name": n.m["champion_name"].str, "time": Fmt.clock(max(0, n.left))]))")
            } else {
                Image(nsImage: MenuBarIcon.image(text: n.left > 0 ? Fmt.clock(n.left) : "00:00", demo: demo))
                    .accessibilityLabel("Habit Arena, \(n.m["champion_name"].str), \(Fmt.clock(max(0, n.left)))")
            }
        } else if let r = model.recall, let s = r.started {
            // A break shows a petal, not the mark, so it never looks like a match.
            let left = Double(r.minutes * 60) - MenuTicker.shared.now.timeIntervalSince(s)
            Image(nsImage: MenuBarIcon.image(text: left > 0 ? Fmt.clock(left) : "✓", petal: true, demo: demo))
                .accessibilityLabel("Habit Arena, \(model.breakTitle(r)), \(Fmt.clock(max(0, left)))")
        } else if model.recall != nil {
            Image(nsImage: MenuBarIcon.image(text: model.t("recall.menu_ready"), petal: true, demo: demo))
                .accessibilityLabel("Habit Arena, \(model.t("recall.menu_ready"))")
        } else {
            Image(nsImage: MenuBarIcon.image(text: "\(streak)", demo: demo))
                .accessibilityLabel("Habit Arena, \(model.t("mac.status_streak", ["n": streak]))")
        }
    }
}

/// The menu bar picture: the app icon's crest and a short text, drawn black on clear and marked
/// as a template, so macOS paints it in the menu bar's ink (dark on a light menu bar, light on a
/// dark one, and white when the panel is open). The crest is the app icon's mark: a four-point
/// star in a ring broken at the compass points. A paused match adds two pause bars; a Recall
/// break shows a petal instead of the mark, so a break never looks like a match.
enum MenuBarIcon {
    static let height: CGFloat = 18

    static func image(text: String, resting: Bool = false, paused: Bool = false, petal: Bool = false, demo: Bool = false) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let words = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.black])
        let size = text.isEmpty ? .zero : words.size()
        let crest: CGFloat = 14, gap: CGFloat = text.isEmpty ? 0 : 5
        let bars: CGFloat = paused ? 9 : 0
        // The demo copy: a small box with a "D" before everything (DemoLook).
        let lead: CGFloat = demo ? 16 : 0
        let width = ceil(lead + crest + bars + gap + size.width)
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            NSColor.black.set()
            if demo {
                let box = NSBezierPath(roundedRect: NSRect(x: 0.75, y: 2.75, width: 11.5, height: 12.5), xRadius: 2.5, yRadius: 2.5)
                box.lineWidth = 1.5
                box.stroke()
                let d = NSAttributedString(string: "D", attributes: [.font: NSFont.systemFont(ofSize: 9, weight: .bold), .foregroundColor: NSColor.black])
                let ds = d.size()
                d.draw(at: NSPoint(x: 6.5 - ds.width / 2, y: 9 - ds.height / 2))
            }
            let t = NSAffineTransform()
            t.translateX(by: lead, yBy: 0)
            t.concat()
            if petal { drawPetal() } else { drawCrest(hollow: resting) }
            if paused {
                for x in [crest + 3, crest + 7] {
                    NSBezierPath(roundedRect: NSRect(x: x, y: 4.5, width: 2.2, height: 9), xRadius: 0.8, yRadius: 0.8).fill()
                }
            }
            if !text.isEmpty {
                words.draw(at: NSPoint(x: crest + bars + gap, y: ((height - size.height) / 2).rounded()))
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// The app icon's mark (apple/Art/logo.py, the "small" drawing): a four-point star in a ring
    /// broken at the four compass points, with a bead in each break. Resting: the star is hollow.
    private static func drawCrest(hollow: Bool) {
        // logo.py draws in a 1000 box around (500, 500); the ring's outer edge spans 840 of it.
        let crest: CGFloat = 14
        let k = crest / 840
        let center = NSPoint(x: crest / 2, y: height / 2)
        func at(_ r: CGFloat, _ degrees: CGFloat) -> NSPoint {
            let a = degrees * .pi / 180
            return NSPoint(x: center.x + r * k * cos(a), y: center.y + r * k * sin(a))
        }
        let ring: CGFloat = 372, thick: CGFloat = 96, bead: CGFloat = 60, clear: CGFloat = 46
        let gap = (bead + clear) / ring * 180 / .pi   // half of each break, in degrees
        for side in 0..<4 {
            let g = CGFloat(side) * 90
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: ring * k, startAngle: g + gap, endAngle: g + 90 - gap, clockwise: false)
            arc.lineWidth = thick * k
            arc.lineCapStyle = .butt
            arc.stroke()
            let p = at(ring, g)
            NSBezierPath(ovalIn: NSRect(x: p.x - bead * k, y: p.y - bead * k, width: 2 * bead * k, height: 2 * bead * k)).fill()
        }
        let star = NSBezierPath()
        for side in 0..<4 {
            let g = CGFloat(side) * 90
            let tip = at(296, g)
            if side == 0 { star.move(to: tip) } else { star.line(to: tip) }
            star.line(to: at(112, g + 45))
        }
        star.close()
        if hollow {
            star.lineWidth = 1
            star.lineJoinStyle = .miter
            star.stroke()
        } else {
            star.fill()
        }
    }

    /// One cherry blossom petal, tilted as if it is drifting: a soft teardrop with a small
    /// notch at its round end.
    private static func drawPetal() {
        let petal = NSBezierPath()
        func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }
        petal.move(to: pt(7, 1.4))
        petal.curve(to: pt(11.9, 11.2), controlPoint1: pt(10.6, 3.6), controlPoint2: pt(12.6, 7.6))
        petal.curve(to: pt(8.3, 15.4), controlPoint1: pt(11.5, 13.9), controlPoint2: pt(9.9, 15.6))
        petal.line(to: pt(7, 13.5))
        petal.line(to: pt(5.7, 15.4))
        petal.curve(to: pt(2.1, 11.2), controlPoint1: pt(4.1, 15.6), controlPoint2: pt(2.5, 13.9))
        petal.curve(to: pt(7, 1.4), controlPoint1: pt(1.4, 7.6), controlPoint2: pt(3.4, 3.6))
        petal.close()
        var t = AffineTransform(translationByX: 7, byY: 8.6)
        t.rotate(byDegrees: -24)
        t.translate(x: -7, y: -8.6)
        petal.transform(using: t)
        petal.fill()
        // the petal's middle vein, cut out of the fill, so it reads as a petal and not a drop
        NSGraphicsContext.current?.compositingOperation = .clear
        let vein = NSBezierPath()
        vein.move(to: pt(7, 4.2))
        vein.curve(to: pt(7, 11.4), controlPoint1: pt(7.4, 6.6), controlPoint2: pt(7.3, 9.2))
        vein.transform(using: t)
        vein.lineWidth = 0.9
        vein.lineCapStyle = .round
        vein.stroke()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
    }
}

/// Once a second, for the menu bar label only. Only a label that shows a clock reads `now`,
/// so the idle label (flame and streak) redraws only when the state changes.
@MainActor @Observable
final class MenuTicker {
    static let shared = MenuTicker()
    var now = Date()
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { _ in
            Task { @MainActor in MenuTicker.shared.now = Date() }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)   // keeps ticking while a menu is open
        timer = t
    }
}

/// The menu bar panel (plan section 2), top to bottom: who you are this week (streaks, Embers,
/// wins), Now (the match, the break, or Start match), Up next, Vitality, Capture, and a footer.
/// It paints its own art deco surface: the app's text is light ink, and on the system's glass
/// it was unreadable in light mode and faint in dark mode. Nothing here depends on the Mac's
/// appearance or the wallpaper behind the panel.
struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.openWindow) private var openWindow
    @State var capture = ""
    @State var careHover: String?
    /// The energy for a match started here (Low is the warm-up). Medium each time the panel opens.
    @State var energy = "medium"
    /// The three outcomes, shown under the match after Finish.
    @State var finishing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 16) {
                now
                upNext
                care
                captureBox
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
            footer
        }
        .frame(width: 340)
        .background(PanelSurface())
        .environment(\.colorScheme, model.palette.scheme)
        .onAppear { energy = "medium" }
        // A new match (from here or from the window) starts with the outcomes folded away.
        .onChange(of: model.state["active_match"]["id"].str) { _, _ in finishing = false }
    }

    // MARK: Header: the week at a glance

    private var header: some View {
        let s = model.state
        let wins = model.activeChampions.reduce(0) { $0 + $1["wins_this_week"].i }
        let goal = model.activeChampions.reduce(0) { $0 + $1["effective_weekly_goal"].i }
        let weeks = s.at("weekly_streak.current").i
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Text("HABIT ARENA").font(.display(13, bold: true)).tracking(2).foregroundStyle(p.goldHi.color)
                Spacer()
                if !model.canWrite {
                    Chip(tone: .hex) { Image(systemName: "eye"); Text(model.t("mac.shadow_title")) }
                        .help(model.t("mac.shadow_body"))
                }
            }
            HStack(alignment: .top, spacing: 0) {
                stat("\(s.at("daily_streak.current").i)", model.t("board.daily_streak")) {
                    Image(systemName: "flame.fill").font(.system(size: 13)).foregroundStyle(p.gold.color)
                }
                stat("\(weeks)", model.t("board.weekly_streak")) { Flame(weeks: weeks, base: 15) }
                stat(grouped(s.at("embers.balance").i), model.t("rewards.embers")) { EmberGem(size: 13) }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(model.t("mac.status_wins", ["n": wins, "goal": goal]))
                    .font(.body(12.5, .medium)).monospacedDigit().foregroundStyle(p.slate.color)
                Meter(value: goal > 0 ? Double(wins) / Double(goal) : 0, height: 4)
            }
        }
        .padding(16)
        .background(p.rail.color.opacity(0.55))
        .overlay(alignment: .bottom) { Rectangle().fill(p.line).frame(height: 1) }
    }

    private func stat<Icon: View>(_ value: String, _ label: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                icon().frame(width: 18, height: 18)
                Text(value).font(.body(18, .semibold)).monospacedDigit().foregroundStyle(p.ivory.color)
            }
            Text(label).font(.body(11.5)).foregroundStyle(p.faint.color).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Now: the match, the break, or Start match
    // Everything here works in place: starting a match, finishing it and starting a break never
    // open the window or take you out of the app you are in. Only "Back to match", "Show break"
    // and "Open Habit Arena" bring the app forward.

    private var now: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            if let v = model.victory {
                result(v)
            } else if let n = model.matchNumbers(at: ctx.date) {
                let color = Magic.of(n.m["champion_color"].string).bright.color
                DecoFrame(tone: .hex, padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 14) {
                            PanelRing(progress: n.progress, color: color, text: Fmt.clock(n.left), done: n.left <= 0)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(n.m["champion_name"].str).font(.body(14, .semibold)).foregroundStyle(p.ivory.color).lineLimit(1)
                                Text(n.m["task_title"].on ? n.m["task_title"].str : model.t("match.no_quest"))
                                    .font(.body(12.5)).foregroundStyle(p.slate.color).lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                        HStack(spacing: 8) {
                            Button(model.t("match.resume")) { open(); model.arenaOpen = true }.arenaButton(.plain, .sm)
                            // Icon only: the panel is narrow, and the symbol says it.
                            Button { Task { await model.togglePause() } } label: {
                                Image(systemName: model.matchPaused ? "play.fill" : "pause.fill").font(.system(size: 11))
                            }
                            .arenaButton(model.matchPaused ? .gold : .plain, .sm)
                            .help("\(model.matchPaused ? model.t("match.resume_menu") : model.t("match.pause_menu")) (\u{2325}\u{2318}P)")
                            .accessibilityLabel(model.matchPaused ? model.t("match.resume_menu") : model.t("match.pause_menu"))
                            .writes(model)
                            if n.elapsed >= model.minWinSeconds {
                                Button(model.t("match.finish")) { withAnimation(.easeOut(duration: 0.15)) { finishing.toggle() } }
                                    .arenaButton(finishing ? .plain : .gold, .sm).writes(model)
                            }
                        }
                        if finishing && n.elapsed >= model.minWinSeconds { outcomes }
                    }
                }
            } else if let r = model.recall, let st = r.started {
                let total = Double(max(1, r.minutes) * 60)
                let left = max(0, total - ctx.date.timeIntervalSince(st))
                DecoFrame(tone: .custom(Color(red: 1, green: 0.76, blue: 0.85).opacity(0.4)), padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)) {
                    HStack(spacing: 14) {
                        PanelRing(progress: 1 - left / total, color: Color(red: 1, green: 0.76, blue: 0.85), text: left > 0 ? Fmt.clock(left) : model.t("recall.ready"), done: left <= 0)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(model.breakTitle(r)).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                            HStack(spacing: 8) {
                                if left <= 0 {
                                    // A free break's Done writes nothing: it works in shadow mode too (it was
                                    // disabled there, with the shadow-mode tip).
                                    Button(model.t("recall.done")) { Task { await model.finishRecall() } }.arenaButton(.gold, .sm)
                                        .modifier(WritesModifier(canWrite: model.canWrite || !AppModel.doneWrites(r), tip: model.t("mac.shadow_tip")))
                                }
                                Button(model.t("recall.show")) { model.recallOpen = true }.arenaButton(.plain, .sm)
                            }
                            // Mute and volume for the break's music, with its screen hidden too.
                            if left > 0 { BreakSoundControl(width: 90) }
                        }
                        Spacer(minLength: 0)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    if let r = model.recall {
                        // A break earned but not started: start it from here, or let it go.
                        DecoFrame(tone: .custom(Color(red: 1, green: 0.76, blue: 0.85).opacity(0.4)), padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
                            HStack(spacing: 12) {
                                PetalShape().fill(Color(red: 1, green: 0.76, blue: 0.85)).frame(width: 13, height: 16).rotationEffect(.degrees(-24))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.t("recall.menu_ready")).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                                    Text(model.t("recall.minutes", ["min": r.minutes])).font(.body(12)).foregroundStyle(p.slate.color)
                                }
                                Spacer(minLength: 0)
                                Button(model.t("recall.start_short")) { model.startRecall() }.arenaButton(.gold, .sm)
                                Button { model.skipRecall() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)) }
                                    .arenaButton(.ghost, .sm).help(model.t("recall.skip")).accessibilityLabel(model.t("recall.skip"))
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center) {
                            sectionLabel(model.t("home.start_match"))
                            Spacer(minLength: 8)
                            PanelEnergyPicker(energy: $energy)
                        }
                        VStack(spacing: 2) {
                            ForEach(Array(model.activeChampions.prefix(5)), id: \.self["id"].str) { c in
                                PanelChampionRow(champion: c, energy: energy, minutes: model.matchMinutes(c, energy)) {
                                    let lvl = energy
                                    Task { await model.quickMatch(champion: c["id"].str, energy: lvl) }
                                }
                                .writes(model)
                            }
                        }
                    }
                    if model.recall == nil { FreeBreakRow() }
                }
            }
        }
    }

    /// Finish from here: the three outcomes, one click each. The note, the blocker and
    /// completing the quest stay in the app's own form (Finish in the arena).
    private var outcomes: some View {
        HStack(spacing: 6) {
            ForEach(["shipped", "progress", "stuck"], id: \.self) { k in
                Button(model.t("outcomes.\(k)")) {
                    finishing = false
                    Task { await model.finishMatch(outcome: k, note: "", blocker: "", complete: false) }
                }
                .arenaButton(.plain, .sm)
                .help(model.t("outcomes.\(k)_desc"))
                .writes(model)
            }
        }
        .transition(.opacity)
    }

    /// A finished match: the win and its LP (or why it does not count), a promotion, and
    /// Continue, which offers the break here (the full-screen scene opens only from Show break).
    private func result(_ v: JSON) -> some View {
        let win = v["is_win"].on
        let nr = v["new_rank"]
        return DecoFrame(tone: .hex, padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(win ? model.t("victory.title") : model.t("outcomes.abandoned"))
                        .font(.display(17, bold: true)).foregroundStyle(p.goldHi.color)
                    Spacer(minLength: 8)
                    Text(win ? model.t("victory.lp", ["lp": v["lp_earned"].i]) : model.t("victory.no_lp"))
                        .font(.body(15, .semibold)).monospacedDigit().foregroundStyle(win ? p.gold.color : p.faint.color)
                }
                if v["is_promoted"].on {
                    Text(v["is_apex_promotion"].on ? model.t("victory.apex", ["tier": nr["tier"].str])
                         : v["is_tier_promotion"].on ? model.t("victory.tier", ["tier": nr["tier"].str])
                         : model.t("victory.promotion", ["rank": nr["display_name"].str]))
                        .font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
                }
                if !win {
                    Text(model.t("victory.not_win")).font(.body(12.5)).foregroundStyle(p.slate.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Button(model.t("victory.continue")) { model.finishVictory(showBreak: false) }.arenaButton(.gold, .sm)
                    if let id = model.victoryActionID {
                        Button { model.victory = nil; Task { await model.undo(id) } } label: {
                            HStack(spacing: 5) { Image(systemName: "arrow.uturn.backward"); Text(model.t("common.undo")) }
                        }
                        .arenaButton(.ghost, .sm).writes(model)
                    }
                }
            }
        }
    }

    // MARK: Up next

    @ViewBuilder private var upNext: some View {
        let quests = Array(model.state["open_tasks"].list.prefix(3))
        if !quests.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                sectionLabel(model.t("home.up_next"))
                ForEach(quests, id: \.self["id"].str) { q in
                    PanelQuestRow(quest: q) { Task { await model.completeQuest(q["id"].str) } }
                        .writes(model)
                }
            }
        }
    }

    // MARK: Vitality: one tile per care action; the line under it names the one under the pointer

    private var care: some View {
        let s = model.state
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                sectionLabel(model.t("vitality.title"))
                Spacer()
                Text(model.t("board.balance_value", ["cp": Int(s.at("balance.cp_percent").n.rounded())]))
                    .font(.body(12, .medium)).monospacedDigit().foregroundStyle(p.sageInk)
                    .help(model.t("board.balance"))
            }
            HStack(spacing: 6) {
                ForEach(model.careActions, id: \.0) { key, symbol in
                    PanelCareTile(symbol: symbol, points: model.rules.at("care_points.\(key)").i, name: model.t("care_actions.\(key)"),
                                  hover: Binding(get: { careHover == key }, set: { careHover = $0 ? key : (careHover == key ? nil : careHover) })) {
                        Task { await model.logCare(key) }
                    }
                    .writes(model)
                }
            }
            Group {
                if let key = careHover {
                    Text(model.t("mac.care_hover", ["action": model.t("care_actions.\(key)"), "cp": model.rules.at("care_points.\(key)").i])).foregroundStyle(p.ivory.color)
                } else {
                    Text(model.t("vitality.today", ["cp": s.at("balance.today_cp").i, "cap": s.at("balance.daily_cp_cap").i])).foregroundStyle(p.faint.color)
                }
            }
            .font(.body(12)).monospacedDigit().lineLimit(1)
        }
    }

    // MARK: Capture

    private var captureBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionLabel(model.t("nav.capture"))
                Spacer()
                Text("⌥⌘K").font(.body(11.5, .medium)).foregroundStyle(p.faint.color).help(model.t("mac.key_global"))
            }
            ArenaField(placeholder: model.t("capture.placeholder"), text: $capture) {
                let text = capture.trimmingCharacters(in: .whitespacesAndNewlines)
                // Return in an empty field does nothing (it used to bring a red "Type a quest
                // first." toast, in the main window, away from the panel).
                guard !text.isEmpty else { return }
                capture = ""
                Task { _ = await model.capture(text) }
            }
            .disabled(!model.canWrite)
            .help(model.canWrite ? "" : model.t("mac.shadow_tip"))
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 2) {
            Button { open() } label: {
                HStack(spacing: 7) { Image(systemName: "macwindow"); Text(model.t("mac.open_app")) }
            }
            .arenaButton(.ghost, .sm)
            Spacer()
            PanelSettingsButton(label: model.t("nav.settings"))
            IconButton(symbol: "power", label: model.t("mac.quit")) { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(p.rail.color.opacity(0.55))
        .overlay(alignment: .top) { Rectangle().fill(p.lineSoft).frame(height: 1) }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).font(.body(12, .semibold)).foregroundStyle(p.slate.color)
    }

    private func open() {
        openWindow(id: "main")
        NSApp.activate()
    }
}

/// The panel's own surface: the app's deep lacquer with its soft top glow. Opaque on purpose.
struct PanelSurface: View {
    @Environment(\.palette) private var p
    var body: some View {
        ZStack {
            p.abyss.color
            RadialGradient(colors: [p.pageGlow.color(p.pageGlowAlpha), .clear], center: UnitPoint(x: 0.85, y: -0.05), startRadius: 0, endRadius: 360)
        }
        .ignoresSafeArea()
    }
}

/// The match or break ring: progress around, the time inside (gold when it is over).
struct PanelRing: View {
    var progress: Double
    var color: Color
    var text: String
    var done: Bool
    @Environment(\.palette) private var p
    var body: some View {
        ZStack {
            Circle().stroke(p.track.color, lineWidth: 5)
            Circle().trim(from: 0, to: max(0, min(1, progress)))
                .stroke(done ? p.gold.color : color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(text).font(.body(13, .semibold)).monospacedDigit().foregroundStyle(done ? p.goldHi.color : p.ivory.color)
                .minimumScaleFactor(0.7).lineLimit(1).padding(.horizontal, 6)
        }
        .frame(width: 62, height: 62)
    }
}

/// One Champion to start a match on: its color, its name, this week's wins as pips, and the
/// minutes the match runs at the energy picked above.
struct PanelChampionRow: View {
    var champion: JSON
    var energy: String
    var minutes: Int
    var action: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.isEnabled) private var enabled
    @State var hover = false
    var body: some View {
        let wins = champion["wins_this_week"].i
        let goal = champion["effective_weekly_goal"].on ? champion["effective_weekly_goal"].i : champion["weekly_goal"].i
        Button(action: action) {
            HStack(spacing: 10) {
                Dot(color: Color(hex: champion["color"].str), size: 9)
                Text(champion["name"].str).font(.body(13.5, .medium)).foregroundStyle(p.ivory.color).lineLimit(1)
                Spacer(minLength: 8)
                if goal > 0 && goal <= 7 {
                    HStack(spacing: 3) {
                        ForEach(0..<goal, id: \.self) { i in
                            Circle().fill(i < wins ? p.gold.color : p.track.color).frame(width: 6, height: 6)
                        }
                    }
                } else {
                    Text("\(wins)/\(goal)").font(.body(12)).monospacedDigit().foregroundStyle(p.faint.color)
                }
                Text(model.t("match.energy_minutes", ["min": minutes])).font(.body(12, .medium)).monospacedDigit()
                    .foregroundStyle(hover && enabled ? p.goldHi.color : p.faint.color)
                    .frame(minWidth: 44, alignment: .trailing)
                Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(hover && enabled ? p.goldHi.color : p.goldLo.color)
                    .frame(width: 14).opacity(enabled ? 1 : 0.3)
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(hover && enabled ? p.gold.color(0.07) : .clear, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(hover && enabled ? p.lineStrong : .clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.98))
        .onHover { hover = $0 }
        .help(model.t("mac.status_wins", ["n": wins, "goal": goal]))
        .accessibilityLabel("\(model.t("home.start_match")): \(champion["name"].str), \(model.t("match.energy_\(energy)")), \(model.t("match.energy_minutes", ["min": minutes]))")
    }
}

/// Low, Medium, High: the energy check of Match Found (SPEC 4e), here in the panel. Low is the
/// warm-up; Medium is the Champion's own length, picked each time the panel opens.
struct PanelEnergyPicker: View {
    @Binding var energy: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 2) {
            ForEach(["low", "medium", "high"], id: \.self) { lvl in
                let on = energy == lvl
                Button { energy = lvl } label: {
                    Text(model.t("match.energy_\(lvl)")).font(.body(11.5, on ? .semibold : .medium))
                        .foregroundStyle(on ? p.goldInk.color : p.slate.color)
                        .padding(.horizontal, 9).frame(height: 22)
                        .background(on ? p.gold.color : .clear, in: RoundedRectangle(cornerRadius: 2))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(depth: 0.94))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.t("match.energy"))
        .help(model.t("match.energy"))
    }
}

/// One open quest; the circle completes it (it shows the check under the pointer).
struct PanelQuestRow: View {
    var quest: JSON
    var complete: () -> Void
    @Environment(\.palette) private var p
    @Environment(\.isEnabled) private var enabled
    @State var hover = false
    var body: some View {
        HStack(spacing: 10) {
            Button(action: complete) {
                Image(systemName: hover && enabled ? "checkmark.circle" : "circle")
                    .font(.system(size: 14)).foregroundStyle(p.gold.color).opacity(enabled ? 1 : 0.4)
                    .frame(width: 18, height: 18).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(depth: 0.85))
            .onHover { hover = $0 }
            .accessibilityLabel(quest["title"].str)
            Text(quest["title"].str).font(.body(13)).foregroundStyle(p.ivory.color).lineLimit(1)
            if quest["is_main_quest"].on {
                Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(p.gold.color)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 28)
    }
}

/// A care action as a small tile: its symbol and its CP. The panel names it under the row.
struct PanelCareTile: View {
    var symbol: String
    var points: Int
    var name: String
    @Binding var hover: Bool
    var action: () -> Void
    @Environment(\.palette) private var p
    @Environment(\.isEnabled) private var enabled
    @State var busy = false
    var body: some View {
        let on = hover && enabled
        Button {
            busy = true
            action()
            busy = false
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(p.sage.color)
                Text("+\(points)").font(.body(11.5, .semibold)).monospacedDigit().foregroundStyle(p.sageInk)
            }
            .opacity(enabled ? 1 : 0.45)
            .frame(maxWidth: .infinity).frame(height: 50)
            .background(on ? p.sage.color(0.1) : p.lacquer.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? p.sage.color(0.5) : p.lineSoft, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.94))
        .disabled(busy)
        .onHover { hover = $0 }
        .help(name)
        .accessibilityLabel(name)
    }
}

/// Settings as an icon, the same size and hover as IconButton.
struct PanelSettingsButton: View {
    var label: String
    @Environment(\.palette) private var p
    @State var hover = false
    var body: some View {
        SettingsLink {
            Image(systemName: "gearshape")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 32, height: 32)
                .foregroundStyle(hover ? p.ivory.color : p.slate.color)
                .background(hover ? p.ivory.color(0.06) : .clear, in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.88))
        .onHover { hover = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: - Capture panel (floating, like Spotlight)

/// It opens like Spotlight (Option+Cmd+K, centered in the upper third, the text field ready)
/// and closes like Spotlight: Escape, the shortcut again, Enter, a click anywhere outside it
/// (another app, the desktop, or this app's own window), or switching apps with Cmd+Tab.
/// Escape and Enter give the focus back to the app you were in; a click outside leaves the
/// focus where you clicked.
@MainActor
final class CapturePanel {
    static let shared = CapturePanel()
    private var panel: NSPanel?
    private var previous: NSRunningApplication?
    private var watchers: [Any] = []          // event monitors
    private var observers: [NSObjectProtocol] = []

    var isOpen: Bool { panel?.isVisible == true }

    func toggle(_ model: AppModel) { if isOpen { close() } else { show(model) } }

    func show(_ model: AppModel) {
        if panel == nil {
            let p = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 230), styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                             backing: .buffered, defer: false)
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isFloatingPanel = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isMovableByWindowBackground = true
            p.backgroundColor = .clear
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel = p
        }
        guard let panel else { return }
        let front = NSWorkspace.shared.frontmostApplication
        previous = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        panel.contentView = NSHostingView(rootView: CaptureView(close: { [weak self] in self?.close() })
            .environment(model).environment(\.palette, model.palette).preferredColorScheme(model.palette.scheme))
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: f.midX - 310, y: f.maxY - f.height * 0.28 - 115))
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
        watchOutside(panel)
    }

    /// Closes the panel. `returnFocus`: give the focus back to the app that was in front
    /// before (Escape, Enter, the shortcut); not after a click elsewhere.
    func close(returnFocus: Bool = true) {
        stopWatching()
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
        if returnFocus, let previous, !previous.isTerminated { previous.activate() }
        previous = nil
    }

    private func watchOutside(_ panel: NSPanel) {
        stopWatching()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        // A click in another app or on the desktop.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { _ in
            Task { @MainActor in CapturePanel.shared.close(returnFocus: false) }
        }) { watchers.append(m) }
        // A click in one of this app's own windows (the main window, the menu bar panel).
        if let m = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak panel] event in
            if event.window !== panel {
                Task { @MainActor in CapturePanel.shared.close(returnFocus: false) }
            }
            return event
        }) { watchers.append(m) }
        // Cmd+Tab or any other switch away from this app.
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in CapturePanel.shared.close(returnFocus: false) }
        })
    }

    private func stopWatching() {
        watchers.forEach { NSEvent.removeMonitor($0) }
        watchers.removeAll()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
    }
}

final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) {
        MainActor.assumeIsolated { CapturePanel.shared.close() }
    }
}

struct CaptureView: View {
    var close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var text = ""
    @State var preview: JSON = .null
    @FocusState private var focused: Bool
    @Environment(\.snapshotting) private var snap

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 18, weight: .medium)).foregroundStyle(p.gold.color)
                if snap {
                    Text(text.isEmpty ? model.t("capture.placeholder") : text).font(.body(19)).foregroundStyle(text.isEmpty ? p.placeholder.color : p.ivory.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField("", text: $text, prompt: Text(model.t("capture.placeholder")).foregroundStyle(p.placeholder.color))
                        .textFieldStyle(.plain).font(.body(19)).foregroundStyle(p.ivory.color)
                        .focused($focused)
                        .accessibilityLabel(model.t("capture.title"))
                        .onSubmit { submit() }
                        .onChange(of: text) { _, new in Task { await updatePreview(new) } }
                }
                Kbd(key: "Enter")
            }
            .padding(.horizontal, 20).frame(height: 62)
            if preview["title"].on {
                Divider().overlay(p.lineSoft)
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                    GridRow {
                        Text(model.t("capture.goes_to")).foregroundStyle(p.faint.color)
                        if let c = model.champion(preview["champion_id"].str) { HStack(spacing: 6) { Dot(color: Color(hex: c["color"].str)); Text(c["name"].str) } } else { Text("") }
                    }
                    GridRow {
                        Text(model.t("quests.title")).foregroundStyle(p.faint.color)
                        HStack(spacing: 8) { Text(preview["title"].str); if preview["is_main_quest"].on { Chip(model.t("capture.main"), tone: .gold) } }
                    }
                    GridRow {
                        Text(model.t("capture.due")).foregroundStyle(p.faint.color)
                        if preview["due_date"].on { Text(Fmt.shortDate(preview["due_date"].str)) } else { Text(model.t("capture.no_due")).foregroundStyle(p.faint.color) }
                    }
                }
                .font(.body(13.5)).foregroundStyle(p.ivory.color)
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
            Divider().overlay(p.lineSoft)
            Text(model.canWrite ? model.t("capture.hint") : model.t("mac.shadow_tip")).font(.body(12.5)).foregroundStyle(p.faint.color)
                .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .frame(width: 620)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .onAppear { focused = true; text = ""; preview = .null }
        .onExitCommand { close() }
    }

    private func updatePreview(_ t: String) async {
        try? await Task.sleep(for: .milliseconds(160))
        guard t == text else { return }
        if t.trimmingCharacters(in: .whitespaces).isEmpty { preview = .null; return }
        preview = await model.engine?.capturePreview(t, model.state["champions"].list) ?? .null
    }

    private func submit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { close(); return }
        Task {
            if await model.capture(t) { text = ""; preview = .null; close() }
        }
    }
}

// MARK: - The global shortcut (Option+Cmd+K; never Ctrl+Space, which switches input sources)

final class HotKey {
    static let shared = HotKey()
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var installed = false

    /// Option-Command-K: Capture from any app.
    func register(_ action: @escaping () -> Void) { register(id: 1, key: kVK_ANSI_K, action) }

    /// Option-Command-P: pause or resume the running match from any app.
    func registerPause(_ action: @escaping () -> Void) { register(id: 2, key: kVK_ANSI_P, action) }

    private func register(id: UInt32, key: Int, _ action: @escaping () -> Void) {
        handlers[id] = action
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
                var hk = EventHotKeyID()
                let got = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                            nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
                let which = got == noErr ? hk.id : 1
                DispatchQueue.main.async { HotKey.shared.handlers[which]?() }
                return noErr
            }, 1, &spec, nil, nil)
        }
        var ref: EventHotKeyRef?
        let hid = EventHotKeyID(signature: OSType(0x48414B31), id: id)   // "HAK1"
        RegisterEventHotKey(UInt32(key), UInt32(cmdKey | optionKey), hid, GetApplicationEventTarget(), 0, &ref)
        if let ref { refs[id] = ref }
    }
}

// MARK: - The Dock: the tile while a match or a break runs is in DockTile.swift

@MainActor
enum DockMenu {
    static func make(_ model: AppModel) -> NSMenu {
        let menu = NSMenu()
        // Like the menu bar: a match starts in place, at the energy picked (no window comes up).
        // During a break no match starts: a calm line says how long it has left.
        if let left = model.breakSecondsLeft() {
            let item = NSMenuItem(title: model.t("mac.dock_on_break", ["min": max(1, Int((left / 60).rounded(.up)))]), action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        } else if !model.state["active_match"].on {
            for c in model.activeChampions.prefix(5) {
                let item = NSMenuItem(title: "\(model.t("home.start_match")): \(c["name"].str)", action: nil, keyEquivalent: "")
                let sub = NSMenu()
                for lvl in ["low", "medium", "high"] {
                    let title = model.t("mac.dock_energy", ["energy": model.t("match.energy_\(lvl)"), "min": model.matchMinutes(c, lvl)])
                    sub.addItem(ClosureMenuItem(title: title) { Task { await model.quickMatch(champion: c["id"].str, energy: lvl) } })
                }
                item.submenu = sub
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: model.t("nav.capture")) { CapturePanel.shared.show(model) })
        let care = NSMenuItem(title: model.t("vitality.title"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (key, _) in model.careActions { sub.addItem(ClosureMenuItem(title: model.t("care_actions.\(key)")) { Task { await model.logCare(key) } }) }
        care.submenu = sub
        menu.addItem(care)
        if let r = model.recall {
            let started = r.started != nil
            menu.addItem(ClosureMenuItem(title: model.t(started ? "recall.show" : "recall.start_short")) {
                if started { model.recallOpen = true } else { model.startRecall() }
            })
            if let st = r.started, Date().timeIntervalSince(st) < Double(r.minutes * 60), SoundPlayer.shared.isOn {
                let playing = BreakAmbience.state.playing
                menu.addItem(ClosureMenuItem(title: model.t(playing ? "recall.sound_off" : "recall.sound_on")) { BreakAmbience.set(!playing, model) })
            }
        } else if !model.state["active_match"].on {
            let item = NSMenuItem(title: model.t("recall.free_start"), action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for m in model.freeBreakMinutes {
                sub.addItem(ClosureMenuItem(title: model.t("recall.minutes", ["min": m])) { model.startFreeBreak(minutes: m) })
            }
            item.submenu = sub
            menu.addItem(item)
        }
        return menu
    }
}

final class ClosureMenuItem: NSMenuItem {
    private let run: () -> Void
    init(title: String, _ run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { run() }
}
