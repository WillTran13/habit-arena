// The Recall break, redesigned on November 23, 2026: a calm full-screen scene in place of the
// hourglass. Pink petals drift on a slow wind over a dusk sky, a faint light breathes at six
// breaths a minute, the timer is small (a break is not a match), and one calm line at a time
// shows near the bottom, never repeating until every line has been shown.
//
// Why it looks and moves like this:
//  - Slow, gently moving nature (leaves, petals, water) holds attention without effort. That is
//    "soft fascination", which lets tired directed attention rest (Kaplan 1995, attention
//    restoration theory). In one study a nature-video break lowered skin conductance, a stress
//    signal, more than a blank screen did (Frontiers in Psychology, 2021).
//  - Slow breathing near 6 breaths a minute lowers stress (Zaccaro et al. 2018). The glow moves
//    at that pace, so faintly that it never asks to be followed.
//  - Breaks of 10 minutes or less raise vigor and lower fatigue (Albulescu et al. 2022).
// So: slow motion, soft edges, low contrast, no flashes, nothing sudden. Reduce Motion and
// snapshots get one still frame.

import AppKit
import ArenaSound
import AudioToolbox
import AVFoundation
import SwiftUI

// MARK: - The art

/// The calm scene: a dusk sky, slow glows, ribbons of wind, pink petals at three depths and
/// light motes. A small surface (the card that offers a break) gets fewer petals.
struct BreakScene: View {
    var still = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { ctx in
            let t = still ? 47.0 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
            Canvas(opaque: true) { g, size in BreakArt.draw(&g, size, t) }
        }
        .drawingGroup(opaque: true)   // drawn on the graphics card: a full screen at 30 frames a second
        .accessibilityHidden(true)
    }
}

enum BreakArt {
    struct Petal {
        var rank: Int               // the order it was made in; a small surface draws the first few
        var x0, y0: Double          // start, as shares of the width and height
        var depth: Int              // 0 far, 1 middle, 2 near
        var size: Double            // points
        var sway, swayRate, swayPhase: Double
        var bob, bobRate, bobPhase: Double
        var spin, rot0, wobble, wobblePhase: Double
        var flip, flipPhase: Double
        var tint: Int
    }

    struct Mote { var x0, y0, size, rise, phase: Double }

    /// The same petals every time (a fixed seed): the scene never jumps between visits.
    static let petals: [Petal] = {
        var g = Seeded(41)
        let made = (0..<84).map { i -> Petal in
            let r = g.next()
            let depth = r < 0.38 ? 0 : r < 0.78 ? 1 : 2
            return Petal(rank: i, x0: g.next(), y0: g.next(), depth: depth,
                         size: [9.0, 15.0, 24.0][depth] * (0.8 + 0.4 * g.next()),
                         sway: 0.015 + 0.035 * g.next(), swayRate: 0.18 + 0.32 * g.next(), swayPhase: g.next() * 6.283,
                         bob: 0.01 + 0.025 * g.next(), bobRate: 0.15 + 0.3 * g.next(), bobPhase: g.next() * 6.283,
                         spin: (g.next() - 0.5) * 0.9, rot0: g.next() * 6.283, wobble: 0.3 + 0.5 * g.next(), wobblePhase: g.next() * 6.283,
                         flip: 0.25 + 0.8 * g.next(), flipPhase: g.next() * 6.283, tint: Int(g.next() * 4) % 4)
        }
        return made.sorted { $0.depth < $1.depth }   // far petals are drawn first
    }()

    static let motes: [Mote] = {
        var g = Seeded(7)
        return (0..<34).map { _ in Mote(x0: g.next(), y0: g.next(), size: 1.2 + 2.2 * g.next(), rise: 0.004 + 0.008 * g.next(), phase: g.next() * 6.283) }
    }()

    struct Bokeh { var x0, y0, size, drift, alpha, phase: Double; var tint: Int }

    static let bokeh: [Bokeh] = {
        var g = Seeded(19)
        return (0..<7).map { _ in
            Bokeh(x0: g.next(), y0: g.next(), size: 0.05 + 0.07 * g.next(), drift: 0.003 + 0.004 * g.next(),
                  alpha: 0.035 + 0.04 * g.next(), phase: g.next() * 6.283, tint: Int(g.next() * 4) % 4)
        }
    }()

    static let tints: [(Double, Double, Double)] = [(1.0, 0.80, 0.86), (0.99, 0.72, 0.80), (0.98, 0.86, 0.91), (1.0, 0.68, 0.77)]

    /// How many petals and motes a surface gets: about one petal per 26,000 square points.
    static func counts(_ size: CGSize) -> (petals: Int, motes: Int, bokeh: Int) {
        let area = Double(size.width * size.height)
        return (min(petals.count, max(14, Int(area / 26_000))), min(motes.count, max(8, Int(area / 50_000))),
                min(bokeh.count, max(2, Int(area / 250_000))))
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        let n = counts(size)
        // 1. A dusk sky: deep plum above, dusky rose low down.
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: [.init(color: Color(red: 0.07, green: 0.05, blue: 0.13), location: 0),
                             .init(color: Color(red: 0.14, green: 0.08, blue: 0.18), location: 0.55),
                             .init(color: Color(red: 0.24, green: 0.12, blue: 0.19), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        // 2. Glows that drift over minutes.
        let big = max(w, h)
        glow(&g, CGPoint(x: w * (0.28 + 0.03 * sin(t / 23)), y: h * (0.80 + 0.02 * sin(t / 31))), big * 0.55, (0.98, 0.55, 0.68), 0.30)
        glow(&g, CGPoint(x: w * (0.76 + 0.025 * sin(t / 29 + 1)), y: h * (0.90 + 0.02 * sin(t / 37))), big * 0.45, (1.0, 0.72, 0.55), 0.20)
        glow(&g, CGPoint(x: w * (0.62 + 0.03 * sin(t / 41 + 2)), y: h * (0.16 + 0.02 * sin(t / 27))), big * 0.5, (0.62, 0.50, 0.95), 0.14)
        // 3. The breathing light: 6 breaths a minute, too faint to demand attention.
        let breath = sin(2 * .pi * t / 10)
        glow(&g, CGPoint(x: w * 0.5, y: h * 0.5), min(w, h) * 0.42 * (1 + 0.025 * breath), (1.0, 0.78, 0.84), 0.065 + 0.012 * breath)
        // 4. Ribbons of wind: wide, soft bands that flow slowly.
        for k in 0..<3 { ribbon(&g, w, h, t, k) }
        // 5. Petals, far ones first.
        for p in petals where p.rank < n.petals { petal(&g, w, h, t, p) }
        // 6. Warm motes of light rising very slowly, each with a small bright core.
        for m in motes.prefix(n.motes) {
            let y = frac(m.y0 - m.rise * t) * h
            let x = (m.x0 + 0.01 * sin(t * 0.2 + m.phase)) * w
            let a = 0.25 + 0.3 * (0.5 + 0.5 * sin(t * 0.6 + m.phase))
            let r = m.size * 3.2
            let warm = Color(red: 1, green: 0.86, blue: 0.74)
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                   with: .radialGradient(Gradient(stops: [.init(color: warm.opacity(a), location: 0), .init(color: warm.opacity(a * 0.35), location: 0.3),
                                                          .init(color: warm.opacity(0), location: 1)]),
                                         center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
        }
        // 7. Out-of-focus discs drifting close to the eye: the glow of petals too near to see.
        for b in bokeh.prefix(n.bokeh) {
            let ux = b.x0 + b.drift * t + 0.02 * sin(t * 0.07 + b.phase)
            let uy = b.y0 + b.drift * 0.6 * t + 0.03 * sin(t * 0.05 + b.phase)
            let r = min(w, h) * b.size
            let x = (frac(ux) * 1.3 - 0.15) * w
            let y = (frac(uy) * 1.3 - 0.15) * h
            let a = b.alpha * (0.75 + 0.25 * sin(t * 0.13 + b.phase))
            let (cr, cg, cb) = tints[b.tint]
            let c = Color(red: cr, green: cg, blue: cb)
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                   with: .radialGradient(Gradient(stops: [.init(color: c.opacity(a * 0.8), location: 0), .init(color: c.opacity(a), location: 0.72),
                                                          .init(color: c.opacity(0), location: 1)]),
                                         center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
        }
        // 8. A soft vignette keeps the eye near the middle.
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [.clear, Color.black.opacity(0.45)]), center: CGPoint(x: w / 2, y: h / 2),
            startRadius: min(w, h) * 0.35, endRadius: big * 0.75))
    }

    private static func glow(_ g: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ rgb: (Double, Double, Double), _ a: Double) {
        let color = Color(red: rgb.0, green: rgb.1, blue: rgb.2)
        g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
               with: .radialGradient(Gradient(stops: [.init(color: color.opacity(a), location: 0), .init(color: color.opacity(a * 0.45), location: 0.45),
                                                      .init(color: color.opacity(0), location: 1)]),
                                     center: c, startRadius: 0, endRadius: r))
    }

    /// A band of light along a slow wave, drawn as three soft strokes.
    private static func ribbon(_ g: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ t: Double, _ k: Int) {
        let base = h * (0.30 + 0.22 * Double(k))
        let amp = h * (0.05 + 0.02 * Double(k))
        let speed = 0.045 + 0.015 * Double(k)
        var path = Path()
        let steps = 48
        for i in 0...steps {
            let u = Double(i) / Double(steps)
            let x = w * (-0.1 + 1.2 * u)
            let y = base + amp * sin(2 * .pi * (u * (0.7 + 0.15 * Double(k))) + t * speed + Double(k) * 1.7)
                + amp * 0.4 * sin(2 * .pi * u * 1.9 - t * speed * 0.7)
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        let tint = k == 1 ? Color(red: 1, green: 0.75, blue: 0.84) : Color(red: 0.85, green: 0.70, blue: 1)
        for (width, alpha) in [(h * 0.16, 0.018), (h * 0.08, 0.025), (h * 0.025, 0.035)] {
            g.stroke(path, with: .color(tint.opacity(alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
    }

    private static func petal(_ g: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ t: Double, _ p: Petal) {
        let speed = [0.5, 0.75, 1.0][p.depth]
        // The wind: a steady drift to the right and down, a sway, and slow gusts all petals share.
        let gust = 0.05 * sin(t * 0.045 + Double(p.depth)) + 0.02 * sin(t * 0.11)
        let ux = p.x0 + 0.011 * speed * t + p.sway * sin(p.swayRate * t + p.swayPhase) + gust * speed
        let uy = p.y0 + 0.009 * speed * t + p.bob * sin(p.bobRate * t + p.bobPhase)
        let m = 0.06                                         // petals leave and enter just off screen
        let x = (frac(ux) * (1 + 2 * m) - m) * w
        let y = (frac(uy) * (1 + 2 * m) - m) * h
        let face = abs(cos(p.flip * t + p.flipPhase))       // tumbling: it shows its edge, then its face
        let angle = p.rot0 + p.spin * t + p.wobble * sin(0.4 * t + p.wobblePhase)
        let alpha = [0.32, 0.58, 0.88][p.depth] * (0.7 + 0.3 * face)
        let (r, gg, b) = tints[p.tint]
        var c = g
        c.translateBy(x: x, y: y)
        c.rotate(by: .radians(angle))
        c.scaleBy(x: p.size * (0.22 + 0.78 * face), y: p.size)
        c.fill(petalPath, with: .radialGradient(
            Gradient(stops: [.init(color: Color(red: 1, green: 0.95, blue: 0.97).opacity(alpha), location: 0),
                             .init(color: Color(red: r, green: gg, blue: b).opacity(alpha), location: 0.55),
                             .init(color: Color(red: r * 0.92, green: gg * 0.82, blue: b * 0.86).opacity(alpha), location: 1)]),
            center: CGPoint(x: 0, y: 0.18), startRadius: 0, endRadius: 0.62))
        if p.depth == 2 {
            // a faint glow around the near petals
            c.fill(Path(ellipseIn: CGRect(x: -0.9, y: -0.9, width: 1.8, height: 1.8)),
                   with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.8, blue: 0.88).opacity(0.08 * face), .clear]),
                                         center: .zero, startRadius: 0, endRadius: 0.9))
        }
    }

    /// A cherry blossom petal in a unit box: a soft teardrop with a small notch at its round end.
    static let petalPath: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0.45))
        p.addCurve(to: CGPoint(x: 0.35, y: -0.16), control1: CGPoint(x: 0.26, y: 0.31), control2: CGPoint(x: 0.4, y: 0.06))
        p.addCurve(to: CGPoint(x: 0.09, y: -0.43), control1: CGPoint(x: 0.32, y: -0.33), control2: CGPoint(x: 0.21, y: -0.44))
        p.addLine(to: CGPoint(x: 0, y: -0.31))
        p.addLine(to: CGPoint(x: -0.09, y: -0.43))
        p.addCurve(to: CGPoint(x: -0.35, y: -0.16), control1: CGPoint(x: -0.21, y: -0.44), control2: CGPoint(x: -0.32, y: -0.33))
        p.addCurve(to: CGPoint(x: 0, y: 0.45), control1: CGPoint(x: -0.4, y: 0.06), control2: CGPoint(x: -0.26, y: 0.31))
        p.closeSubpath()
        return p
    }()

    static func frac(_ x: Double) -> Double { x - x.rounded(.down) }
}

/// One petal as a shape, for small marks (the break pill, the offer card).
struct PetalShape: Shape {
    func path(in r: CGRect) -> Path {
        BreakArt.petalPath.applying(CGAffineTransform(translationX: r.midX, y: r.midY).scaledBy(x: r.width, y: r.height))
    }
}

/// A small, fixed random source, so every run draws the same calm scene.
struct Seeded {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 11) / Double(UInt64(1) << 53)
    }
}

// MARK: - The calm lines

/// The calm lines (locales/en.json recall.tips), one at a time. The order is shuffled once and
/// kept, so no line comes back until every line has been shown; then a new order starts.
@MainActor
enum BreakTips {
    static func all(_ model: AppModel) -> [String] {
        model.words.value("recall.tips").list.map(\.str).filter { !$0.isEmpty }
    }

    /// The first line, for snapshots: drawing never moves your place in the order.
    static func sample(_ model: AppModel) -> String { all(model).first ?? "" }

    static func next(_ model: AppModel) -> String {
        let lines = all(model)
        guard !lines.isEmpty else { return "" }
        let d = UserDefaults.standard
        let key = model.stateKey("tips")
        var order = (d.array(forKey: key + ".order") as? [Int]) ?? []
        var at = d.integer(forKey: key + ".next")
        if order.count != lines.count || at >= order.count || order.contains(where: { $0 < 0 || $0 >= lines.count }) {
            let last = order.indices.contains(at - 1) ? order[at - 1] : -1
            order = Array(lines.indices).shuffled()
            if order.count > 1, order[0] == last { order.swapAt(0, Int.random(in: 1..<order.count)) }   // no repeat across the seam
            at = 0
        }
        d.set(order, forKey: key + ".order")
        d.set(at + 1, forKey: key + ".next")
        return lines[order[at]]
    }
}

// MARK: - The full-screen break

/// What each full-screen window shows: the scene, and on the main screen a small timer, one
/// calm line and quiet controls (they fade when the mouse rests). Esc hides it; the break goes on.
struct BreakOverlay: View {
    var primary = true
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.snapshotting) private var snap
    @State private var tip: String?
    @State private var lastMove = Date()
    @State private var soundOn = true

    var body: some View {
        ZStack {
            BreakScene(still: reduce || snap)
            if primary, let r = model.recall, r.started != nil {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ZStack {
                        Text(tip ?? (snap ? BreakTips.sample(model) : " "))
                            .font(.system(size: 21, weight: .regular, design: .serif))
                            .foregroundStyle(Color(red: 1, green: 0.94, blue: 0.95).opacity(0.88))
                            .multilineTextAlignment(.center)
                            .lineSpacing(5)
                            .frame(maxWidth: 640)
                            .shadow(color: .black.opacity(0.4), radius: 14)
                            .id(tip ?? "")
                            .transition(.opacity)
                    }
                    .padding(.horizontal, 40)
                    .padding(.bottom, 34)
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in controls(r, ctx.date) }
                }
                .padding(.bottom, 52)
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onContinuousHover { _ in if Date().timeIntervalSince(lastMove) > 0.5 { lastMove = Date() } }
        .onAppear { soundOn = BreakAmbience.isOn(model) }
        .task(id: primary) { await rotateTips() }
        .task { await restCursor() }
    }

    private func controls(_ r: Recall, _ now: Date) -> some View {
        let total = Double(max(1, r.minutes) * 60)
        let left = r.started.map { max(0, total - now.timeIntervalSince($0)) } ?? total
        let over = left <= 0
        let awake = snap || over || now.timeIntervalSince(lastMove) < 4
        let cp = model.rules.at("care_points.recall_break_finished").int ?? 2
        let sound = model.t(soundOn ? "recall.sound_off" : "recall.sound_on")
        return VStack(spacing: 0) {
            Text(over ? model.t("recall.over") : Fmt.clock(left))
                .font(.system(size: 26, weight: .light)).monospacedDigit()
                .foregroundStyle(over ? p.goldHi.color : Color.white.opacity(0.8))
            Capsule().fill(Color.white.opacity(0.12)).frame(width: 140, height: 2)
                .overlay(alignment: .leading) {
                    Capsule().fill(Color(red: 1, green: 0.78, blue: 0.86).opacity(0.75))
                        .frame(width: 140 * min(1, max(0, 1 - left / total)), height: 2)
                }
                .padding(.top, 10)
            Text(r.kind == "long" ? model.t("recall.long_title") : model.t("recall.title"))
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.45))
                .padding(.top, 9)
            HStack(spacing: 10) {
                if over {
                    Button { Task { await model.finishRecall() } } label: {
                        HStack(spacing: 6) { Image(systemName: "checkmark"); Text(model.t("recall.done_cp", ["cp": cp])) }
                    }
                    .arenaButton(.gold, .sm).keyboardShortcut(.defaultAction).writes(model)
                } else {
                    Button(model.t("recall.skip")) { model.skipRecall() }.arenaButton(.ghost, .sm)
                }
                Button { model.recallOpen = false } label: { HStack(spacing: 6) { Text(model.t("common.hide")); Kbd(key: "esc") } }
                    .arenaButton(.ghost, .sm).keyboardShortcut(.cancelAction)
                Button {
                    soundOn.toggle()
                    BreakAmbience.set(soundOn, model)
                } label: { Image(systemName: soundOn ? "speaker.wave.2" : "speaker.slash").frame(width: 16) }
                    .arenaButton(.ghost, .sm).help(sound).accessibilityLabel(sound)
            }
            .padding(.top, 22)
            .opacity(awake ? 1 : 0.25)
            .animation(.easeInOut(duration: 0.8), value: awake)
        }
    }

    /// A new calm line every rules match.break_tip_seconds, fading across.
    private func rotateTips() async {
        guard primary, !snap else { return }
        let every = Double(max(10, model.rules.at("match.break_tip_seconds").int ?? 45))
        while !Task.isCancelled {
            let next = BreakTips.next(model)
            withAnimation(.easeInOut(duration: 2.5)) { tip = next }
            try? await Task.sleep(for: .seconds(every))
        }
    }

    /// The pointer hides while the mouse rests, and comes back when it moves.
    private func restCursor() async {
        guard !snap else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(2))
            if Date().timeIntervalSince(lastMove) > 4 { NSCursor.setHiddenUntilMouseMoves(true) }
        }
    }
}

/// The full-screen break: one opaque window per screen, above other apps and the menu bar, on
/// every Space. The main screen gets the timer and the line; the others only the scene. It steps
/// aside when you switch to another app or another window of this app takes the keyboard (the
/// capture panel, a sheet); the break keeps running in the menu bar.
@MainActor
enum BreakWindow {
    private static var windows: [BreakPanel] = []
    private static var watchers: [NSObjectProtocol] = []
    private static var watchTask: Task<Void, Never>?
    /// The app you were in when the break screen came up. It gets the keyboard back when the
    /// screen closes, so this app's main window does not land on top of your work.
    private static var previous: NSRunningApplication?
    static var isShown: Bool { !windows.isEmpty }

    static func show(_ model: AppModel) {
        if let first = windows.first {
            NSApp.activate()
            first.makeKeyAndOrderFront(nil)
            return
        }
        if previous == nil {
            let front = NSWorkspace.shared.frontmostApplication
            previous = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        }
        NSApp.activate()
        let main = NSScreen.main ?? NSScreen.screens.first
        let palette = model.palette.isLight ? Palette.base : model.palette
        var key: BreakPanel?
        for screen in NSScreen.screens {
            let primary = screen == main
            let w = BreakPanel(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.isOpaque = true
            w.backgroundColor = NSColor(red: 0.07, green: 0.05, blue: 0.12, alpha: 1)
            w.hasShadow = false
            w.isReleasedWhenClosed = false
            w.animationBehavior = .none
            w.acceptsMouseMovedEvents = true
            w.onEscape = { model.recallOpen = false }
            w.contentView = NSHostingView(rootView: BreakOverlay(primary: primary)
                .environment(model).environment(\.palette, palette).preferredColorScheme(.dark))
            w.setFrame(screen.frame, display: false)
            w.alphaValue = 0
            w.orderFrontRegardless()
            windows.append(w)
            if primary { key = w }
        }
        (key ?? windows.first)?.makeKeyAndOrderFront(nil)
        // A slow fade in: nothing on this screen arrives suddenly.
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 1.2
            for w in windows { w.animator().alphaValue = 1 }
        }
        BreakAmbience.start(model)
        // Watch a moment later, so the activation that opened it does not close it.
        watchTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            guard isShown, !Task.isCancelled else { return }
            let nc = NotificationCenter.default
            watchers = [
                nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
                    Task { @MainActor in model.recallOpen = false }
                },
                nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
                    let other = !(note.object is BreakPanel)
                    Task { @MainActor in if other { model.recallOpen = false } }
                },
                nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                    Task { @MainActor in
                        guard isShown else { return }
                        close(fade: false, giveBack: false)
                        show(model)
                    }
                },
            ]
        }
    }

    static func hide() { close(fade: true) }

    /// For the self-test: each window's size, level and state, and which one has the keyboard.
    static var summary: String {
        windows.map { w in
            "\(Int(w.frame.width))x\(Int(w.frame.height)) level \(w.level.rawValue) opaque \(w.isOpaque) alpha \(String(format: "%.2f", w.alphaValue))\(w.isKeyWindow ? " key" : "")"
        }.joined(separator: "; ")
    }
    static var count: Int { windows.count }

    /// `giveBack`: hand the keyboard back to the app you were in (Escape, Done). Never when
    /// you already went elsewhere (another app, or another window of this one), and not when
    /// the screens change and the windows are only drawn again.
    private static func close(fade: Bool, giveBack: Bool = true) {
        watchTask?.cancel()
        watchTask = nil
        for w in watchers { NotificationCenter.default.removeObserver(w) }
        watchers = []
        let back = previous
        if giveBack { previous = nil }
        guard !windows.isEmpty else { return }
        let closing = windows
        windows = []
        BreakAmbience.stop()
        for w in closing { w.onEscape = nil }
        if giveBack, let back, !back.isTerminated, NSApp.isActive,
           NSApp.keyWindow == nil || NSApp.keyWindow is BreakPanel {
            back.activate()
        }
        guard fade else {
            for w in closing { w.orderOut(nil); w.close() }
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.6
            for w in closing { w.animator().alphaValue = 0 }
        }, completionHandler: {
            Task { @MainActor in for w in closing { w.orderOut(nil); w.close() } }
        })
    }
}

/// A borderless window that can take the keyboard (for Esc and Return).
final class BreakPanel: NSWindow {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } else { super.keyDown(with: event) }
    }
}

// MARK: - Sound: a soft wind, and a bell when the break is over

/// A quiet wind made on the fly: noise through a soft band filter whose pitch and loudness rise
/// and fall with slow gusts, a little different in each ear. It fades in over two seconds, fades
/// out when the break ends or the screen hides, and a soft bell marks the end. It has its own
/// switch on the break screen (on unless you turn it off), apart from the app's chimes. Like
/// every sound in the app it plays as the Mac's sound effects (WindLoop, SoundPlayer).
@MainActor
enum BreakAmbience {
    private static var wind: WindLoop?
    private static var endTask: Task<Void, Never>?

    static func isOn(_ model: AppModel) -> Bool {
        UserDefaults.standard.object(forKey: model.stateKey("break.sound")) as? Bool ?? true
    }

    static func set(_ on: Bool, _ model: AppModel) {
        UserDefaults.standard.set(on, forKey: model.stateKey("break.sound"))
        if on { start(model) } else { stop() }
    }

    /// Starts the wind (if the break is not over and sound is on) and plans the bell.
    static func start(_ model: AppModel) {
        guard isOn(model), let r = model.recall, let started = r.started else { return }
        let left = Double(r.minutes * 60) - Date().timeIntervalSince(started)
        guard left > 1 else { return }
        if wind == nil {
            let w = WindLoop()
            w.start()
            wind = w
        }
        endTask?.cancel()
        endTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled, BreakWindow.isShown else { return }
            fadeOut()
            Sound.play(.breakEnd)
        }
    }

    static func stop() {
        endTask?.cancel()
        endTask = nil
        fadeOut()
    }

    /// For the self-test: four seconds of wind rendered offline (never played, so it can run at
    /// night), measured after the fade in. Expect about -32 dBFS on average, peaks near -18.
    static func offlineCheck() -> String {
        let rate = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return "no format" }
        let e = AVAudioEngine()
        let s = BreakWind(rate: rate)
        s.target = 1
        let node = makeNode(s, format: format)
        e.attach(node)
        e.connect(node, to: e.mainMixerNode, format: format)
        do {
            try e.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
            try e.start()
        } catch { return "could not start: \(error.localizedDescription)" }
        defer { e.stop() }
        guard let buf = AVAudioPCMBuffer(pcmFormat: e.manualRenderingFormat, frameCapacity: 4096) else { return "no buffer" }
        let total = Int(rate * 4), from = Int(rate * 2)
        var done = 0, sum = 0.0, n = 0, bad = 0
        var peak: Float = 0
        while done < total {
            let want = AVAudioFrameCount(min(4096, total - done))
            guard (try? e.renderOffline(want, to: buf)) == .success, let d = buf.floatChannelData, buf.frameLength > 0 else { break }
            for ch in 0..<Int(buf.format.channelCount) {
                for i in 0..<Int(buf.frameLength) {
                    let v = d[ch][i]
                    guard v.isFinite else { bad += 1; continue }
                    peak = max(peak, abs(v))
                    if done + i >= from { sum += Double(v * v); n += 1 }
                }
            }
            done += Int(buf.frameLength)
        }
        guard n > 0 else { return "nothing rendered" }
        let rms = (sum / Double(n)).squareRoot()
        func db(_ x: Double) -> String { x > 0 ? String(format: "%.1f", 20 * log10(x)) : "silent" }
        return "rms \(db(rms)) dBFS, peak \(db(Double(peak))) dBFS, \(bad) bad samples"
    }

    /// The wind stops: no new piece starts, and the one playing ends in its own fade (within
    /// four seconds).
    private static func fadeOut() {
        wind?.stop()
        wind = nil
    }

    /// Made outside the main actor: the audio thread calls this block.
    nonisolated private static func makeNode(_ s: BreakWind, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frames, list -> OSStatus in
            s.render(Int(frames), list)
            return noErr
        }
    }
}

/// The break wind's state (BreakAmbience). Only the audio thread changes it, except `target`,
/// the level a fade moves toward.
final class BreakWind: @unchecked Sendable {
    struct Band {
        var low: Float = 0, band: Float = 0
        /// One step of a state-variable filter; returns the band-pass output.
        mutating func run(_ x: Float, _ f: Float) -> Float {
            low += f * band
            let high = x - low - 1.1 * band
            band += f * high
            return band
        }
    }
    let rate: Double
    var target: Float = 0
    private var gain: Float = 0
    private var seed: UInt32 = 0x2545_F491
    private var left = Band(), right = Band()
    private var t: Double = 0

    init(rate: Double) { self.rate = rate }

    private func noise() -> Float {
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Float(seed) / Float(UInt32.max) * 2 - 1
    }

    /// One moment of the wind, both ears.
    private func next() -> (Float, Float) {
        // gusts: three slow waves with unrelated lengths, 0 to 1
        let g = 0.5 + 0.22 * sin(2 * .pi * t / 13) + 0.16 * sin(2 * .pi * t / 7.7 + 1.3) + 0.12 * sin(2 * .pi * t / 31 + 2.1)
        let f = Float(2 * sin(.pi * (260 + 440 * g) / rate))
        gain += (target - gain) * Float(1 / (rate * 0.9))      // about two seconds to fade fully
        let level = gain * Float(0.3 + 0.7 * g) * 0.32
        let l = left.run(noise(), f) * level
        let r = right.run(noise(), f) * level
        t += 1 / rate
        return (l, r)
    }

    /// For an audio engine (the self-test renders the wind offline this way).
    func render(_ frames: Int, _ list: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        for i in 0..<frames {
            let (l, r) = next()
            if buffers.count >= 2 {
                buffers[0].mData?.assumingMemoryBound(to: Float.self)[i] = l
                buffers[1].mData?.assumingMemoryBound(to: Float.self)[i] = r
            } else if let b = buffers.first {
                b.mData?.assumingMemoryBound(to: Float.self)[i] = (l + r) / 2
            }
        }
    }

    /// The next `frames` of the wind (the pieces WindLoop plays).
    func render(_ frames: Int) -> StereoBuffer {
        var l = [Float](repeating: 0, count: frames), r = l
        for i in 0..<frames { (l[i], r[i]) = next() }
        return StereoBuffer(left: l, right: r)
    }
}

/// The break wind as the Mac's sound effects, like every sound in the app (SoundPlayer): it
/// opens no audio device, so it does not pull AirPods over from your iPhone. Pieces of one
/// endless wind (BreakWind) play one after another: each is four seconds long, starts three
/// seconds after the one before, and fades in over the second in which the one before fades
/// out. Both carry the same samples in that second, so the seam cannot be heard.
@MainActor
final class WindLoop {
    static let piece = 3.0, overlap = 1.0
    private let wind = BreakWind(rate: soundRate)
    private let folder: URL
    private var tail: StereoBuffer?
    private var task: Task<Void, Never>?
    private var live: [(id: SystemSoundID, url: URL, ends: Date)] = []
    private var count = 0

    init() { folder = SoundPlayer.shared.folder.appendingPathComponent("wind", isDirectory: true) }

    func start() {
        wind.target = 1
        task = Task { @MainActor [weak self] in
            let clock = ContinuousClock()
            var due = clock.now
            while !Task.isCancelled {
                guard let self else { return }
                self.playNext()
                due = due + .seconds(WindLoop.piece)
                try? await clock.sleep(until: due)
            }
        }
    }

    /// No new piece starts; the ones playing end in their own fade. Their files go once they end.
    func stop() {
        task?.cancel()
        task = nil
        let gone = live
        live = []
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(WindLoop.piece + WindLoop.overlap + 1))
            for p in gone {
                AudioServicesDisposeSystemSoundID(p.id)
                try? FileManager.default.removeItem(at: p.url)
            }
        }
    }

    private func playNext() {
        let n = Int(WindLoop.piece * soundRate), o = Int(WindLoop.overlap * soundRate)
        let head = tail ?? wind.render(o)
        let fresh = wind.render(n)
        var l = head.left + fresh.left, r = head.right + fresh.right
        tail = StereoBuffer(left: Array(fresh.left.suffix(o)), right: Array(fresh.right.suffix(o)))
        for i in 0..<o {   // fade in over the first second, out over the last
            let g = Float(i) / Float(o)
            l[i] *= g
            r[i] *= g
            l[l.count - o + i] *= 1 - g
            r[r.count - o + i] *= 1 - g
        }
        count += 1
        let url = folder.appendingPathComponent("wind-\(count).wav")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard (try? WAV.data(StereoBuffer(left: l, right: r)).write(to: url)) != nil else { return }
        var id: SystemSoundID = 0
        guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == noErr else { return }
        var ui: UInt32 = 0
        AudioServicesSetProperty(kAudioServicesPropertyIsUISound, UInt32(MemoryLayout<SystemSoundID>.size), &id,
                                 UInt32(MemoryLayout<UInt32>.size), &ui)
        AudioServicesPlaySystemSound(id)
        let now = Date()
        live.append((id, url, now.addingTimeInterval(WindLoop.piece + WindLoop.overlap)))
        // Pieces that ended a while ago: let go of them and their files.
        live.removeAll { p in
            guard p.ends.addingTimeInterval(1) < now else { return false }
            AudioServicesDisposeSystemSoundID(p.id)
            try? FileManager.default.removeItem(at: p.url)
            return true
        }
    }
}
