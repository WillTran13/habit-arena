// The painted break scenes (break-scenes-v2, November 24, 2026): Will's painted art for the ten
// themes, cut into layers (apple/Art/BreakPaint, built by tools in docs/BREAK_PAINT.md) and moved
// here: jellyfish pulse, kelp and grass sway, koi swim under the lily pads, the aurora folds and
// shines in the lake, flames lick, fireflies blink, petals and snow fall, waves wash the sand,
// rain beads on the window.
//
// The same rules as the drawn scenes (docs/BREAK_RESEARCH.md): slow motion, soft edges, nothing
// sudden, no flashes; every loop fades in and out, so nothing pops. The sound's moments (FirePops,
// RainShower, BranchSnow) show here too. If a scene's art is missing from the app, the drawn
// scene (BreakScenes.swift) shows instead.
//
// Coordinates are pixels of the 2624 x 1632 painting ("frame pixels"); the painting fills the
// screen (aspect fill), so a wider or taller screen crops its edges.

import ArenaSound
import ImageIO
import SwiftUI

enum PaintedScenes {
    /// Draws the painted scene; false when its art is not in the app.
    static func draw(_ theme: BreakTheme, _ g: inout GraphicsContext, _ size: CGSize, _ t: Double, picture: Bool = false) -> Bool {
        // A picture of the scene (thumb.jpg, 576 x 360) for a small preview or when asked for one:
        // Settings > Break screen shows all ten, and ten scenes' art at once would be over a
        // gigabyte decoded; the card that offers a break (520 x 280) would hold a whole scene's art.
        if picture || (size.width <= 400 && size.height <= 260), let thumb = PaintBank.thumb(theme.rawValue) {
            let s = max(size.width / thumb.size.width, size.height / thumb.size.height)
            let w = thumb.size.width * s, h = thumb.size.height * s
            g.draw(thumb.image, in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
            return true
        }
        // The view breathes: a zoom of 1 to 2.2% over 97 seconds, too slow to see, enough to feel alive.
        let p = Painter(theme.rawValue, size, zoom: 1.012 + 0.01 * sin(Calm.tau * t / 97))
        guard p.ready else { return false }
        switch theme {
        case .petals: PetalsPaint.draw(p, &g, t)
        case .shore: ShorePaint.draw(p, &g, t)
        case .rain: RainPaint.draw(p, &g, t)
        case .aurora: AuroraPaint.draw(p, &g, t)
        case .fireflies: FirefliesPaint.draw(p, &g, t)
        case .deep: DeepPaint.draw(p, &g, t)
        case .dunes: DunesPaint.draw(p, &g, t)
        case .koi: KoiPaint.draw(p, &g, t)
        case .hearth: HearthPaint.draw(p, &g, t)
        case .snow: SnowPaint.draw(p, &g, t)
        }
        return true
    }

    /// The first layer of each scene: when it is in the app, the scene is.
    static let plates: [String: String] = [
        "petals": "plate.jpg", "shore": "plate_a.jpg", "rain": "city.jpg", "aurora": "plate.jpg", "fireflies": "plate.jpg",
        "deep": "plate.jpg", "dunes": "plate.jpg", "koi": "plate.jpg", "hearth": "plate_dark.jpg", "snow": "plate.jpg",
    ]
}

// MARK: - The art, loaded once

enum PaintBank {
    private static let lock = NSLock()
    private static var store: [String: Art?] = [:]
    /// The scenes whose art is held, most recent last. A painted scene holds 30 to 90 MB once
    /// decoded, so only the last three stay: the one on screen and the ones just before.
    private static var recent: [String] = []
    /// Each scene's small picture for previews (thumb.jpg, 576 x 360): kept, they are small.
    private static var thumbs: [String: Art?] = [:]
    /// Counts the purges. Art decoded across a purge is used once and not kept, and a preload
    /// stops there: a break that closes while its art still loads leaves none of it behind.
    private static var generation = 0

    struct Art {
        let image: Image
        let size: CGSize
        /// For a layer stored cropped: where it goes in the painting (frame pixels; place.json).
        var place: CGRect? = nil
    }
    /// Each scene's book of cropped layers (place.json): small, kept.
    private static var places: [String: [String: CGRect]] = [:]

    /// Decodes all of a scene's art ahead of time (off the main thread, while the break fades in),
    /// so its first frames do not wait on the files.
    static func preload(_ scene: String) {
        let urls = Bundle.main.urls(forResourcesWithExtension: nil, subdirectory: "BreakPaint/" + scene) ?? []
        lock.lock(); let started = generation; lock.unlock()
        for u in urls where ["png", "jpg"].contains(u.pathExtension) && u.lastPathComponent != "thumb.jpg" {
            lock.lock(); let purged = generation != started; lock.unlock()
            if purged { return }
            _ = get(scene, u.lastPathComponent)
        }
    }

    /// One layer or sprite from BreakPaint/<scene>/<file> in the app's resources; nil when missing.
    static func get(_ scene: String, _ file: String) -> Art? {
        let key = scene + "/" + file
        lock.lock()
        let started = generation
        if recent.last != scene {
            recent.removeAll { $0 == scene }
            recent.append(scene)
            if recent.count > 3 {
                let gone = recent.removeFirst() + "/"
                store = store.filter { !$0.key.hasPrefix(gone) }
            }
        }
        if let hit = store[key] { lock.unlock(); return hit }
        lock.unlock()
        // Decoded outside the lock, so a frame never waits while another file is being decoded.
        let made = load(scene, file)
        lock.lock(); defer { lock.unlock() }
        if let hit = store[key] { return hit }
        guard generation == started else { return made }   // the break closed meanwhile
        store[key] = .some(made)
        return made
    }

    /// A scene's preview picture, or nil when the app has none.
    static func thumb(_ scene: String) -> Art? {
        lock.lock()
        if let hit = thumbs[scene] { lock.unlock(); return hit }
        lock.unlock()
        let made = load(scene, "thumb.jpg")
        lock.lock(); defer { lock.unlock() }
        thumbs[scene] = .some(made)
        return made
    }

    /// Lets the scenes' art go when the break screen closes: the app runs all day, and a break's
    /// art is not needed again until the next break (whose screen fades in while it loads).
    static func purge() {
        lock.lock(); defer { lock.unlock() }
        generation += 1
        store.removeAll()
        recent.removeAll()
    }

    private static func load(_ scene: String, _ file: String) -> Art? {
        let name = (file as NSString).deletingPathExtension, ext = (file as NSString).pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "BreakPaint/" + scene),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return Art(image: Image(decorative: cg, scale: 1), size: CGSize(width: cg.width, height: cg.height),
                   place: placement(scene, file))
    }

    /// Where a layer stored cropped goes in the painting (BreakPaint/<scene>/place.json, made by
    /// tools/breakpaint/place.py); nil for a whole one.
    private static func placement(_ scene: String, _ file: String) -> CGRect? {
        lock.lock()
        if let book = places[scene] { lock.unlock(); return book[file] }
        lock.unlock()
        var book: [String: CGRect] = [:]
        if let url = Bundle.main.url(forResource: "place", withExtension: "json", subdirectory: "BreakPaint/" + scene),
           let data = try? Data(contentsOf: url),
           let read = try? JSONDecoder().decode([String: [Double]].self, from: data) {
            for (name, v) in read where v.count == 4 { book[name] = CGRect(x: v[0], y: v[1], width: v[2], height: v[3]) }
        }
        lock.lock(); places[scene] = book; lock.unlock()
        return book[file]
    }
}

// MARK: - The painter

/// Maps frame pixels to the canvas and draws layers and sprites, still or moving.
struct Painter {
    static let frameW = 2624.0, frameH = 1632.0
    /// Where a narrow screen looks across the painting (0 its left edge ... 1 its right): toward the moon or the sun.
    static let focus: [String: Double] = ["dunes": 0.85, "fireflies": 0.8, "shore": 0.8, "deep": 0.6]
    let scene: String
    let size: CGSize
    let s: CGFloat, ox: CGFloat, oy: CGFloat

    init(_ scene: String, _ size: CGSize, zoom: Double = 1) {
        self.scene = scene
        self.size = size
        s = max(size.width / Self.frameW, size.height / Self.frameH) * CGFloat(zoom)
        // On a screen narrower than the painting (one turned on its side), keep what matters in view.
        ox = (size.width - Self.frameW * s) * CGFloat(Self.focus[scene] ?? 0.5)
        oy = (size.height - Self.frameH * s) / 2
    }

    var ready: Bool { PaintedScenes.plates[scene].flatMap { PaintBank.get(scene, $0) } != nil }

    func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: ox + CGFloat(x) * s, y: oy + CGFloat(y) * s) }
    func r(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
        CGRect(x: ox + CGFloat(x) * s, y: oy + CGFloat(y) * s, width: CGFloat(w) * s, height: CGFloat(h) * s)
    }
    func len(_ v: Double) -> CGFloat { CGFloat(v) * s }
    var full: CGRect { r(0, 0, Self.frameW, Self.frameH) }
    func art(_ f: String) -> PaintBank.Art? { PaintBank.get(scene, f) }
    /// Where a layer the size of the painting goes: all of it, or, for one stored cropped to what
    /// it holds (place.json), its place in it.
    func at(_ f: String) -> CGRect {
        guard let pl = art(f)?.place else { return full }
        return r(Double(pl.minX), Double(pl.minY), Double(pl.width), Double(pl.height))
    }

    /// A sprite's height for a width, in frame pixels.
    func aspectH(_ f: String, _ w: Double) -> Double {
        guard let a = art(f), a.size.width > 0 else { return w }
        return w * Double(a.size.height / a.size.width)
    }
    func aspectW(_ f: String, _ h: Double) -> Double {
        guard let a = art(f), a.size.height > 0 else { return h }
        return h * Double(a.size.width / a.size.height)
    }
    /// The rectangle of a sprite standing on `bottom`, centred on `cx`, `h` tall (frame pixels).
    func standing(_ f: String, cx: Double, bottom: Double, h: Double) -> CGRect {
        let w = aspectW(f, h)
        return r(cx - w / 2, bottom - h, w, h)
    }

    func draw(_ g: inout GraphicsContext, _ f: String, _ rect: CGRect, alpha: Double = 1, blend: GraphicsContext.BlendMode = .normal) {
        guard alpha > 0.002, let a = art(f) else { return }
        var c = g
        c.opacity = alpha
        c.blendMode = blend
        c.draw(a.image, in: rect)
    }

    /// Draws a sprite through a distortion (PaintShaders.metal). The layer is held to the sprite's
    /// rectangle and as far again as the distortion reaches: nothing of the sprite can land
    /// outside that, and the shader then works on the sprite's part of the screen, not all of it.
    func distort(_ g: inout GraphicsContext, _ f: String, _ rect: CGRect, _ shader: Shader, reach: CGSize,
                 alpha: Double = 1, blend: GraphicsContext.BlendMode = .normal, tint: Color? = nil) {
        guard alpha > 0.002, let a = art(f) else { return }
        var c = g
        c.opacity = alpha
        c.blendMode = blend
        c.clip(to: Path(rect.insetBy(dx: -reach.width - 2, dy: -reach.height - 2)))
        c.drawLayer { l in
            l.addFilter(.distortionShader(shader, maxSampleOffset: reach))
            if let tint { l.addFilter(.colorMultiply(tint)) }
            l.draw(a.image, in: rect)
        }
    }

    /// A plant rooted at its bottom edge, bending in the wind. `amp` in frame pixels at the top.
    func sway(_ g: inout GraphicsContext, _ f: String, _ rect: CGRect, amp: Double, phase: Double, wave: Double = 2.2,
              power: Double = 1.6, alpha: Double = 1, tint: Color? = nil) {
        let sh = ShaderLibrary.paintSway(.float4(rect.minX, rect.minY, rect.width, rect.height), .float(len(amp)),
                                         .float(Calm.wrap(phase)), .float(wave), .float(power))
        distort(&g, f, rect, sh, reach: CGSize(width: len(abs(amp)) * 1.6 + 2, height: 1), alpha: alpha, tint: tint)
    }

    func box(_ rect: CGRect) -> Shader.Argument { .float4(rect.minX, rect.minY, rect.width, rect.height) }

    /// A soft round light (Ink.glow) at frame pixels.
    func glow(_ g: inout GraphicsContext, _ x: Double, _ y: Double, _ radius: Double, _ color: Color, _ a: Double,
              blend: GraphicsContext.BlendMode = .plusLighter) {
        guard a > 0.002 else { return }
        var c = g
        c.blendMode = blend
        Ink.glow(&c, p(x, y), len(radius), color, a)
    }

    func dot(_ g: inout GraphicsContext, _ x: Double, _ y: Double, _ radius: Double, _ color: Color) {
        let c = p(x, y), rr = max(0.4, len(radius))
        g.fill(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr)), with: .color(color))
    }

    func vignette(_ g: inout GraphicsContext, _ strength: Double) { Ink.vignette(&g, size, strength) }

    /// A bright star: a soft glow and a faint cross, breathing.
    func flare(_ g: inout GraphicsContext, _ x: Double, _ y: Double, _ r: Double, _ a: Double, _ color: Color = Ink.rgb(0.92, 0.95, 1)) {
        guard a > 0.01 else { return }
        glow(&g, x, y, r * 4, color, 0.25 * a)
        var c = g
        c.blendMode = .plusLighter
        let at = p(x, y), l = len(r * 7), w = max(0.5, len(r * 0.35))
        for (dx, dy) in [(1.0, 0.0), (0.0, 1.0)] {
            var path = Path()
            path.move(to: CGPoint(x: at.x - l * dx, y: at.y - l * dy)); path.addLine(to: CGPoint(x: at.x + l * dx, y: at.y + l * dy))
            c.stroke(path, with: .linearGradient(Gradient(stops: [.init(color: color.opacity(0), location: 0), .init(color: color.opacity(0.35 * a), location: 0.5),
                                                                   .init(color: color.opacity(0), location: 1)]),
                                                 startPoint: CGPoint(x: at.x - l * dx, y: at.y - l * dy), endPoint: CGPoint(x: at.x + l * dx, y: at.y + l * dy)),
                     lineWidth: w)
        }
        dot(&g, x, y, r * 0.6, color.opacity(0.9 * a))
    }
}

/// Twinkling stars for a sky: tiny dots, a few brighter ones with a flare.
struct StarField {
    struct Star { var x, y, r, a, speed, phase: Double }
    let stars: [Star]
    init(_ seed: UInt64, _ n: Int, x: ClosedRange<Double> = 0...2624, y: ClosedRange<Double>) {
        var s = Scatter(seed)
        stars = (0..<n).map { _ in Star(x: s.range(x.lowerBound, x.upperBound), y: s.range(y.lowerBound, y.upperBound),
                                        r: s.range(1.1, 2.8), a: s.range(0.2, 0.65), speed: s.range(0.3, 1.3), phase: s.range(0, 6.3)) }
    }
    func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double, flares: Int = 0, scale: Double = 1) {
        for (k, st) in stars.enumerated() {
            let tw = 0.6 + 0.4 * sin(t * st.speed + st.phase)
            if k < flares { p.flare(&g, st.x, st.y, 2.2, st.a * tw * scale) }
            else { p.dot(&g, st.x, st.y, st.r, Ink.rgb(0.92, 0.95, 1, st.a * tw * scale)) }
        }
    }
}

/// Small shared motions.
enum Calm {
    static let tau = 2 * Double.pi
    /// 0 ... 1 and back over `period` seconds, smoothly.
    static func breath(_ t: Double, _ period: Double, _ phase: Double = 0) -> Double { 0.5 - 0.5 * cos(tau * (t / period + phase)) }
    static func wave(_ t: Double, _ period: Double, _ phase: Double = 0) -> Double { sin(tau * (t / period + phase)) }
    /// A phase for a shader, wrapped to a few turns. Shaders count in Float, which near the end of
    /// a day (the scene clock reaches 86,400 s) steps in 0.008 to 0.03: motion would stutter.
    /// `turns` is a whole number of turns for every multiple of the phase the shader uses (for a
    /// shader that also uses 0.63 x phase, 100 turns: 63 is whole too), so the wrap is unseen.
    static func wrap(_ x: Double, turns: Double = 1) -> Double {
        let span = tau * turns
        return x - (x / span).rounded(.down) * span
    }
    /// A loop's position 0 ... 1 and how visible it is (fades at both ends, so nothing pops).
    static func loop(_ t: Double, _ period: Double, _ phase: Double, edge: Double = 0.08) -> (u: Double, a: Double) {
        let u = Ink.frac(t / period + phase)
        return (u, Ink.smooth(0, edge, u) * (1 - Ink.smooth(1 - edge, 1, u)))
    }
}

/// Seeded points, so every run draws the same scene.
struct Scatter {
    var rng: Seeded
    init(_ seed: UInt64) { rng = Seeded(seed) }
    mutating func u() -> Double { rng.next() }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * rng.next() }
}

// MARK: - Deep: rays, kelp, three jellyfish, drifting specks

enum DeepPaint {
    struct Jelly { var cx, top, w, alpha, period, phase, driftX, driftY: Double }
    static let jellies: [Jelly] = [
        Jelly(cx: 2290, top: 230, w: 150, alpha: 0.5, period: 5.8, phase: 0.4, driftX: 26, driftY: 30),
        Jelly(cx: 1760, top: 380, w: 330, alpha: 0.8, period: 4.6, phase: 0.0, driftX: 40, driftY: 46),
        Jelly(cx: 762, top: 700, w: 345, alpha: 0.8, period: 5.2, phase: 0.55, driftX: 46, driftY: 52),
    ]
    struct Kelp { var file: String; var cx, bottom, h, amp, period, phase: Double }
    static let kelp: [Kelp] = [
        Kelp(file: "kelp0.png", cx: 250, bottom: 1660, h: 980, amp: 30, period: 9.5, phase: 0.0),
        Kelp(file: "kelp2.png", cx: 520, bottom: 1660, h: 700, amp: 24, period: 8.2, phase: 0.3),
        Kelp(file: "kelp1.png", cx: 2240, bottom: 1660, h: 1020, amp: 32, period: 10.4, phase: 0.6),
        Kelp(file: "kelp2.png", cx: 2470, bottom: 1660, h: 780, amp: 26, period: 8.8, phase: 0.85),
    ]
    struct Speck { var x, y, fall, sway, r, a, phase: Double }
    static let specks: [Speck] = {
        var s = Scatter(0xDEE9)
        return (0..<80).map { _ in Speck(x: s.range(0, 2624), y: s.u(), fall: s.range(0.006, 0.016), sway: s.range(8, 30),
                                         r: s.range(1.6, 4.2), a: s.range(0.12, 0.38), phase: s.u()) }
    }()
    static let bell = 0.262   // where the bell ends in jelly.png (0 top ... 1 bottom)

    struct Fish { var dx, dy, phase: Double }
    static let school: [Fish] = {
        var s = Scatter(0xF15C)
        return (0..<14).map { _ in Fish(dx: s.range(-140, 140), dy: s.range(-50, 50), phase: s.u()) }
    }()

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "plate.jpg", p.full)
        // The surface moves: the top of the painting seen through a slow ripple.
        if let plate = p.art("plate.jpg") {
            var c = g
            c.clip(to: Path(p.r(-40, -40, 2704, 400)))
            c.clipToLayer { m in
                m.fill(Path(p.r(0, -40, 2624, 360)), with: .linearGradient(Gradient(colors: [.white, .white, .clear]),
                                                                          startPoint: p.p(0, 0), endPoint: p.p(0, 320)))
            }
            c.drawLayer { l in
                l.addFilter(.distortionShader(ShaderLibrary.paintRipple(.float(p.len(5)), .float(Calm.tau / p.len(70)), .float(Calm.wrap(t * 0.8, turns: 10))),
                                              maxSampleOffset: CGSize(width: p.len(8), height: p.len(3))))
                l.draw(plate.image, in: p.full)
            }
        }
        // A far school of small fish crossing slowly, rising and dipping together.
        let (su, sa) = Calm.loop(t, 75, 0.3, edge: 0.15)
        let sx = -300 + su * 3300, sy = 560 + 60 * sin(su * 7)
        for f in school {
            let x = sx + f.dx + 12 * sin(t * 0.7 + f.phase * 9), y = sy + f.dy + 8 * sin(t * 0.9 + f.phase * 7)
            let c = p.p(x, y), l = p.len(26), w = p.len(8)
            let wag = sin(t * 6 + f.phase * 20) * 0.3
            var body = Path(ellipseIn: CGRect(x: c.x - l / 2, y: c.y - w / 2, width: l, height: w))
            body.move(to: CGPoint(x: c.x - l * 0.45, y: c.y))
            body.addLine(to: CGPoint(x: c.x - l * 0.8, y: c.y - w * (0.7 + wag)))
            body.addLine(to: CGPoint(x: c.x - l * 0.8, y: c.y + w * (0.7 - wag)))
            body.closeSubpath()
            g.fill(body, with: .color(Ink.rgb(0.05, 0.14, 0.22, 0.4 * sa)))
        }
        // Light rays from the surface, each breathing on its own slow time.
        let focal = p.p(1230, -260)
        for k in 0..<6 {
            let ang = -0.42 + 0.17 * Double(k) + 0.02 * Calm.wave(t, 37, Double(k) * 0.13)
            let spread = 0.035 + 0.012 * Double(k % 3)
            let reach = p.len(2100)
            let a = 0.045 * Calm.breath(t, k == 2 ? 10 : 11 + 2.7 * Double(k), Double(k) * 0.21)
            var path = Path()
            path.move(to: focal)
            path.addLine(to: CGPoint(x: focal.x + reach * sin(ang - spread), y: focal.y + reach * cos(ang - spread)))
            path.addLine(to: CGPoint(x: focal.x + reach * sin(ang + spread), y: focal.y + reach * cos(ang + spread)))
            path.closeSubpath()
            var c = g
            c.blendMode = .plusLighter
            c.fill(path, with: .linearGradient(Gradient(colors: [Ink.rgb(0.7, 0.9, 1, a), Ink.rgb(0.5, 0.8, 1, 0)]),
                                               startPoint: focal, endPoint: CGPoint(x: focal.x, y: focal.y + reach * 0.8)))
        }
        jelly(p, &g, t, jellies[0])
        for k in kelp {
            p.sway(&g, k.file, p.standing(k.file, cx: k.cx, bottom: k.bottom, h: k.h), amp: k.amp,
                   phase: Calm.tau * (t / k.period + k.phase), wave: 2.4, power: 1.5)
        }
        p.draw(&g, "near.png", p.at("near.png"))
        jelly(p, &g, t, jellies[1])
        jelly(p, &g, t, jellies[2])
        // Bubbles from two vents in the floor: a thin trickle, and in most 10 seconds a cluster,
        // heard as it leaves its vent (DeepBubbles, on the scene's clock).
        func bubble(_ k: Int, _ v: Double, _ wobble: Double, _ a0: Double) {
            let a = a0 * min(1, v * 12)   // it fades in as it leaves the vent, never pops
            let x = 2624 * (0.3 + 0.45 * Double(k)) + 14 * sin(v * 12 + wobble)
            let y = 1560 - 1500 * v
            let r = 6 + 9 * v
            let c = p.p(x, y), rr = p.len(r)
            g.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr)),
                     with: .color(Ink.rgb(0.8, 0.95, 1, a * (1 - v))), lineWidth: max(0.6, p.len(2)))
            p.dot(&g, x - r * 0.35, y - r * 0.35, r * 0.22, Ink.rgb(1, 1, 1, 0.6 * a * (1 - v)))
        }
        for k in 0..<2 {
            for i in 0..<3 { bubble(k, Ink.frac(t / 9 + Double(i) / 3 + Double(k) * 0.37), Double(i), 0.22) }
        }
        for cl in DeepBubbles.clusters(from: t - 10.6, to: t + 0.001) {
            var rng = Seeded(UInt64(abs(Int((cl.at * 10).rounded()))) &+ 507)
            for _ in 0..<cl.count {
                let delay = 1.5 * rng.next(), wobble = rng.next() * 6.283
                let v = (t - cl.at - delay) / 9
                guard v >= 0, v < 1 else { continue }
                bubble(cl.vent, v, wobble, 0.45)
            }
        }
        // Tiny plankton lit near the jellyfish, glinting on and off.
        for k in 0..<36 {
            var sr = Scatter(UInt64(k) &+ 0x91A7)
            let j = jellies[1 + k % 2]
            let x = j.cx + sr.range(-260, 260) + 20 * sin(t * 0.2 + Double(k)), y = j.top + sr.range(-80, 600) + 15 * sin(t * 0.17 + Double(k) * 2)
            let a = pow(max(0, sin(Calm.tau * (t / sr.range(3, 7) + sr.u()))), 4)
            p.glow(&g, x, y, 7, Ink.rgb(0.7, 0.85, 1), 0.35 * a)
        }
        // Marine snow: specks sinking slowly, swaying, fading at both ends.
        for sp in specks {
            let u = Ink.frac(sp.y + sp.fall * t)
            let x = sp.x + sp.sway * sin(t * 0.3 + sp.phase * 9)
            let y = -20 + u * 1680
            p.dot(&g, x, y, sp.r, Ink.rgb(0.8, 0.92, 1, sp.a * sin(Double.pi * u)))
        }
        p.vignette(&g, 0.4)
    }

    static func jelly(_ p: Painter, _ g: inout GraphicsContext, _ t: Double, _ j: Jelly) {
        let beat = Calm.tau * (t / j.period + j.phase)
        // The bell squeezes quickly and opens slowly; the jellyfish rises a little on each squeeze.
        let squeeze = pow(max(0, sin(beat)), 1.6) - 0.35 * pow(max(0, -sin(beat)), 1.2)
        let pulse = -0.06 * squeeze
        let h = p.aspectH("jelly.png", j.w)
        let cx = j.cx + j.driftX * sin(t / 53 * Calm.tau + j.phase * 7)
        let top = j.top + j.driftY * sin(t / 71 * Calm.tau + j.phase * 5) - 10 * sin(beat - 0.9)
        let rect = p.r(cx - j.w / 2, top, j.w, h)
        p.glow(&g, cx, top + h * bell * 0.55, j.w * 0.95, Ink.rgb(0.75, 0.62, 1), j.alpha * (0.035 + 0.03 * max(0, squeeze)))
        let sh = ShaderLibrary.paintJelly(p.box(rect), .float(bell), .float(pulse), .float(p.len(j.w * 0.05)), .float(Calm.wrap(t * 1.05 + j.phase * 6, turns: 100)))
        // Its light shifts slowly between lavender and a cooler blue, as living light does.
        let hue = Calm.breath(t, 17, j.phase)
        p.distort(&g, "jelly.png", rect, sh, reach: CGSize(width: rect.width * 0.2 + 4, height: rect.height * 0.05 + 4),
                  alpha: j.alpha, blend: .screen, tint: Ink.rgb(1 - 0.18 * hue, 0.92 + 0.04 * hue, 1))
    }
}

// MARK: - Koi: two koi swim figure-eights under the lily pads; the water moves; rings spread

enum KoiPaint {
    /// `lo` ... `hi`: how near the surface it rises (0 deep ... 1 just under it). `ink`: drawn in
    /// black and white (the small koi).
    struct Fish { var file: String; var length, cx, cy, ax, ay, period, phase, dir: Double; var lo = 0.0, hi = 1.0; var ink = false }
    /// The two big koi keep to their own halves of the pond (the gold one the upper left, the
    /// red-and-white one the lower right), so they seldom meet (within 220 px 2.1% of the time with
    /// the rocks' steering, 1.4% before it, against 19% when they shared the middle); when they do, the red-and-white
    /// one, drawn on top, is also the nearer one, so the picture never contradicts itself.
    static let fish: [Fish] = [
        Fish(file: "koi_gold.png", length: 390, cx: 1080, cy: 610, ax: 440, ay: 230, period: 68, phase: 0.0, dir: 1, lo: 0, hi: 0.6),
        Fish(file: "koi_kohaku.png", length: 410, cx: 1510, cy: 970, ax: 450, ay: 240, period: 86, phase: 0.37, dir: -1, lo: 0.4, hi: 1),
        // The small one is black and white (November 30, 2026; it was a second gold one): the
        // red-and-white art, its red turned black and mirrored, so its marks are its own.
        Fish(file: "koi_kohaku.png", length: 280, cx: 1460, cy: 690, ax: 720, ay: 250, period: 104, phase: 0.71, dir: 1, ink: true),
    ]

    /// The two rocks above the water, in painting pixels (in pads.png, drawn over the koi). The koi
    /// steer around them (November 30, 2026: the gold one swam under the upper rock 23% of the time).
    static let rocks: [(x: Double, y: Double)] = [(607, 413), (2154, 1321)]
    /// How far a path bends away at a rock, and how far out the bend reaches (painting pixels).
    /// Measured over 6,000 s: every koi's body keeps at least 75 px from the rocks' painted edge, and
    /// its turns stay slow (at most 33 degrees a second; 17 before).
    static let rockPush = 180.0, rockReach = 550.0

    /// A point of a koi's path, bent away from the rocks: a smooth push that fades with distance,
    /// so a koi turns well before a rock and curves around it, never into it.
    static func steer(_ x: Double, _ y: Double) -> (Double, Double) {
        var x = x, y = y
        for r in rocks {
            let dx = x - r.x, dy = y - r.y, d = (dx * dx + dy * dy).squareRoot()
            guard d > 1e-6 else { continue }
            let k = rockPush * exp(-(d / rockReach) * (d / rockReach)) / d
            x += dx * k
            y += dy * k
        }
        return (x, y)
    }

    /// The small koi's colors: its green becomes its grey, so white stays white and red turns black.
    static let ink: ColorMatrix = {
        var m = ColorMatrix()
        m.r1 = 0; m.r2 = 1
        m.b2 = 1; m.b3 = 0
        return m
    }()

    /// Where a koi is along its path. Its pace swells and eases between 55% and 145% of the mean
    /// (glide, then stroke), and never drops to zero, so a koi never drifts backward.
    static func place(_ f: Fish, _ t: Double) -> Double {
        // The swell's slope is 0.45 of the mean pace at most: amplitude 0.45 * 31 / period turns.
        (Calm.tau * (t / f.period + f.phase) + 0.45 * 31 / f.period * sin(Calm.tau * t / 31 + f.phase * 9)) * f.dir
    }

    static func pose(_ f: Fish, _ t: Double) -> (x: Double, y: Double, angle: Double) {
        func at(_ a: Double) -> (Double, Double) { steer(f.cx + f.ax * sin(a), f.cy + f.ay * 0.5 * sin(2 * a)) }
        let (x, y) = at(place(f, t))
        // It faces the way it actually moves: the step it takes in the next tenth of a second.
        let (x2, y2) = at(place(f, t + 0.1))
        // The sprite faces up (-y); turn it to face where it swims.
        return (x, y, atan2(y2 - y, x2 - x) + Double.pi / 2)
    }

    /// How near the surface a koi swims at `t`: 0 deep ... 1 just under it.
    static func near(_ f: Fish, _ t: Double) -> Double {
        f.lo + (f.hi - f.lo) * Calm.breath(t, 37 + 9 * f.phase, f.phase * 3)
    }

    /// Where a koi's nose is at `t`, in painting pixels.
    static func nose(_ f: Fish, _ t: Double) -> (x: Double, y: Double) {
        let ps = pose(f, t), half = f.length * (0.95 + 0.1 * near(f, t)) / 2
        return (ps.x + half * sin(ps.angle), ps.y - half * cos(ps.angle))
    }

    /// The floating petals (copies of six of the petals scene's, so the pond holds its own art).
    static let petalNames = [3, 8, 13, 18, 23, 4].map { String(format: "petal%02d.png", $0) }

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        // The pond floor seen through moving water. The still plate goes under it first: near the
        // screen's edges the ripple reads a pixel or two beyond the painting.
        p.draw(&g, "plate.jpg", p.full)
        if let plate = p.art("plate.jpg") {
            g.drawLayer { l in
                l.addFilter(.distortionShader(ShaderLibrary.paintRipple(.float(p.len(2.2)), .float(Calm.tau / p.len(150)), .float(Calm.wrap(t * 1.1, turns: 10))),
                                              maxSampleOffset: CGSize(width: p.len(4), height: p.len(2))))
                l.draw(plate.image, in: p.full)
            }
        }
        // The small koi swims deeper: under the others, a little dimmer and softer.
        koi(p, &g, t, fish[2], shadow: false, deep: true)
        // Sunlight netted by the ripples, moving on the pond floor.
        if let net = p.art("caustics.png") {
            var c = g
            c.blendMode = .plusLighter
            c.opacity = 0.1 + 0.06 * Calm.breath(t, 10)
            c.drawLayer { l in
                l.addFilter(.distortionShader(ShaderLibrary.paintRipple(.float(p.len(9)), .float(Calm.tau / p.len(260)), .float(Calm.wrap(t * 0.5, turns: 10))),
                                              maxSampleOffset: CGSize(width: p.len(14), height: p.len(5))))
                l.draw(net.image, in: p.at("caustics.png"))
            }
        }
        for f in fish.prefix(2) { koi(p, &g, t, f, shadow: true) }
        for f in fish.prefix(2) { koi(p, &g, t, f, shadow: false) }
        // Rings where a big koi touches the surface with its nose: each opens and fades, never
        // blinks. The pads float over them, as they would.
        for k in 0..<3 {
            let period = 13.0 + 3 * Double(k)
            let u = Ink.frac(t / period + Double(k) * 0.37)
            guard u < 0.55 else { continue }
            // The ring began when this cycle began, at the nose of the koi nearest the surface then,
            // if it was near enough. One of the three watches the gold koi alone, which keeps
            // deeper: it too breaks the surface now and then.
            let t0 = t - u * period
            let f = k == 1 ? fish[0] : (near(fish[0], t0) > near(fish[1], t0) ? fish[0] : fish[1])
            guard near(f, t0) > 0.5 else { continue }
            let at = nose(f, t0), v = u / 0.55
            for ring in 0..<2 {
                let rr = (40 + 210 * v) * (1 - 0.3 * Double(ring))
                let a = 0.16 * sin(Double.pi * v) * (1 - 0.4 * Double(ring))
                let c = p.p(at.x, at.y)
                g.stroke(Path(ellipseIn: CGRect(x: c.x - p.len(rr), y: c.y - p.len(rr * 0.82), width: p.len(2 * rr), height: p.len(1.64 * rr))),
                         with: .color(Ink.rgb(0.9, 1, 0.97, a)), lineWidth: max(0.6, p.len(2.2)))
            }
        }
        p.draw(&g, "pads.png", p.at("pads.png"))
        // The lotus flowers glow softly, each on its own breath.
        for (k, l) in [(2310.0, 230.0), (2490.0, 590.0), (315.0, 1340.0)].enumerated() {
            p.glow(&g, l.0, l.1, 120, Ink.rgb(1, 0.82, 0.9), 0.05 + 0.05 * Calm.breath(t, 9 + 2 * Double(k), Double(k) * 0.3))
        }
        // Fallen petals carried across the pond by a slow current, turning as they go.
        for k in 0..<6 {
            let (u, a) = Calm.loop(t, 95 + 17 * Double(k), Double(k) * 0.29, edge: 0.12)
            guard a > 0.01, let art = p.art(petalNames[k]) else { continue }
            let x = -100 + u * 2850, y = 300 + 190 * Double(k) + 60 * sin(u * 5 + Double(k))
            var c = g
            let at = p.p(x, y)
            c.translateBy(x: at.x, y: at.y)
            c.rotate(by: .radians(Double(k) + t * 0.05 * (k % 2 == 0 ? 1 : -1)))
            c.opacity = 0.85 * a
            let w = p.len(54), h = w * art.size.height / art.size.width
            c.draw(art.image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        }
        p.vignette(&g, 0.35)
    }

    static func koi(_ p: Painter, _ g: inout GraphicsContext, _ t: Double, _ f: Fish, shadow: Bool, deep: Bool = false) {
        guard let art = p.art(f.file) else { return }
        let ps = pose(f, t)
        // Each koi rises toward the surface and sinks again: nearer, it looks a little bigger and
        // its shadow falls farther and darker on the floor.
        let near = deep ? 0 : Self.near(f, t)
        let l = p.len(f.length * (0.95 + 0.1 * near)), w = l * art.size.width / art.size.height
        var c = g
        let at = p.p(ps.x + (shadow ? 14 + 24 * near : 0), ps.y + (shadow ? 20 + 34 * near : 0))
        c.translateBy(x: at.x, y: at.y)
        c.rotate(by: .radians(ps.angle))
        if f.ink { c.scaleBy(x: -1, y: 1) }
        let rect = CGRect(x: -w / 2, y: -l / 2, width: w, height: l)
        let beat = t * Calm.tau / (2.2 + f.length / 400) + f.phase * 9 + 1.6 * sin(Calm.tau * t / 31 + f.phase * 9)
        let sh = ShaderLibrary.paintSwim(p.box(rect), .float(w * 0.16), .float(Calm.wrap(beat)))
        // The layer is held to the koi (and its shadow's blur): the shader works on its pixels only.
        let blur = shadow ? p.len(7 + 5 * near) : (deep ? p.len(2.5) : 0)
        c.clip(to: Path(rect.insetBy(dx: -w * 0.2 - 4 - 3 * blur, dy: -4 - 3 * blur)))
        c.drawLayer { layer in
            layer.addFilter(.distortionShader(sh, maxSampleOffset: CGSize(width: w * 0.2 + 2, height: 1)))
            if f.ink && !shadow { layer.addFilter(.colorMatrix(Self.ink)) }
            if shadow {
                layer.addFilter(.colorMultiply(.black))
                layer.addFilter(.blur(radius: p.len(7 + 5 * near)))
                layer.opacity = 0.22 + 0.12 * near
            }
            if deep {
                layer.addFilter(.blur(radius: p.len(2.5)))
                layer.addFilter(.colorMultiply(Ink.rgb(0.74, 0.86, 0.84)))
                layer.opacity = 0.75
            }
            layer.draw(art.image, in: rect)
        }
    }
}

// MARK: - Aurora: curtains fold and shine, mirrored in the lake; stars twinkle

enum AuroraPaint {
    struct Star { var x, y, r, a, speed, phase: Double }
    static let stars: [Star] = {
        var s = Scatter(0xA0A0)
        return (0..<110).map { _ in Star(x: s.range(0, 2624), y: s.range(10, 620), r: s.range(1.2, 3.0), a: s.range(0.25, 0.7),
                                         speed: s.range(0.4, 1.4), phase: s.range(0, 6.3)) }
    }()
    static let horizon = 1004.0   // the lake's far shore, where the reflection turns

    static func curtains(_ p: Painter, _ g: inout GraphicsContext, _ t: Double, _ scale: Double) {
        let shift = 40 * sin(t / 60 * Calm.tau)
        // Drawn from above the top edge: the folds pull from above it, and must find light there.
        let rect = p.r(-60 + shift, -80, 2744, p.aspectH("curtain.png", 2744))
        let sh = ShaderLibrary.paintCurtain(.float(p.len(16)), .float(Calm.tau / p.len(1100)), .float(Calm.wrap(t * 0.22, turns: 10)))
        let a1 = (0.42 + 0.26 * Calm.breath(t, 26)) * scale
        let a2 = (0.2 + 0.3 * Calm.breath(t, 34, 0.45)) * scale
        p.distort(&g, "curtain.png", rect, sh, reach: CGSize(width: p.len(10), height: p.len(26)), alpha: a1, blend: .screen)
        let sh2 = ShaderLibrary.paintCurtain(.float(p.len(20)), .float(Calm.tau / p.len(800)), .float(Calm.wrap(-t * 0.17 + 2, turns: 10)))
        // The second curtain turns pinker now and then, as an aurora's lower fringe does.
        let pink = Ink.smooth(0.55, 1, Calm.breath(t, 73, 0.2))
        p.distort(&g, "curtain_faint.png", rect.offsetBy(dx: p.len(-50 * sin(t / 47 * Calm.tau)), dy: 0), sh2,
                  reach: CGSize(width: p.len(12), height: p.len(32)), alpha: a2, blend: .screen,
                  tint: Ink.rgb(1, 1 - 0.35 * pink, 1 - 0.1 * pink))
        // A fine, quicker shimmer running along the folds: the curtain seen through a fast small ripple.
        let sh3 = ShaderLibrary.paintCurtain(.float(p.len(5)), .float(Calm.tau / p.len(140)), .float(Calm.wrap(t * 0.9, turns: 10)))
        p.distort(&g, "curtain.png", rect, sh3, reach: CGSize(width: p.len(4), height: p.len(9)),
                  alpha: (0.05 + 0.06 * Calm.breath(t, 11)) * scale, blend: .screen)
    }

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "plate.jpg", p.full)
        for (k, st) in stars.enumerated() {
            let tw = 0.65 + 0.35 * sin(t * st.speed + st.phase)
            if k < 5 { p.flare(&g, st.x, st.y, 2, st.a * tw) } else { p.dot(&g, st.x, st.y, st.r, Ink.rgb(0.9, 0.95, 1, st.a * tw)) }
        }
        curtains(p, &g, t, 1)
        p.draw(&g, "land.png", p.at("land.png"))
        // The snow on the peaks catches the aurora as it brightens.
        p.draw(&g, "peaks.png", p.at("peaks.png"), alpha: 0.1 + 0.12 * Calm.breath(t, 26) + 0.08 * Calm.breath(t, 10), blend: .plusLighter)
        // The reflection: the curtains flipped about the far shore, rippled, only on the water.
        if let mask = p.art("lake_mask.png") {
            var c = g
            c.clip(to: Path(p.r(330, 990, 2000, 500)))   // the lake's bounds (lake_mask.png: 354 ... 2307, 1008 ... 1473)
            c.clipToLayer { m in m.draw(mask.image, in: p.at("lake_mask.png")) }
            c.drawLayer { r in
                let yh = p.p(0, horizon).y
                r.addFilter(.distortionShader(ShaderLibrary.paintRipple(.float(p.len(6)), .float(Calm.tau / p.len(40)), .float(Calm.wrap(t * 0.9, turns: 10))),
                                              maxSampleOffset: CGSize(width: p.len(10), height: p.len(3))))
                r.translateBy(x: 0, y: 2 * yh)
                r.scaleBy(x: 1, y: -1)
                curtains(p, &r, t, 0.4)
                // The far mountains and trees hide the sky in the water as they do in the air: their
                // mirror image takes the curtains out of the reflection (the plate paints their own).
                var e = r
                e.addFilter(.blur(radius: p.len(4)))
                p.draw(&e, "land.png", p.at("land.png"), blend: .destinationOut)
            }
        }
        // Mist drifting low over the water.
        if let fog = p.art("mist.png") {
            var c = g
            c.opacity = 0.07 + 0.04 * Calm.breath(t, 31)
            let w = 3000.0, h = w * Double(fog.size.height / fog.size.width)
            c.draw(fog.image, in: p.r(-300 + 180 * sin(t / 80 * Calm.tau), 1060 - h / 2, w, h))
        }
        p.draw(&g, "near.png", p.at("near.png"))
        p.vignette(&g, 0.3)
    }
}

// MARK: - Dunes: the moon breathes over the sand, stars twinkle, sand drifts on the wind

enum DunesPaint {
    struct Star { var x, y, r, a, speed, phase: Double }
    static let stars: [Star] = {
        var s = Scatter(0xD0E5)
        return (0..<70).map { _ in Star(x: s.range(0, 2624), y: s.range(10, 900), r: s.range(1.1, 2.6), a: s.range(0.2, 0.6),
                                         speed: s.range(0.3, 1.1), phase: s.range(0, 6.3)) }
    }()
    struct Grain { var y, speed, len, a, phase, lift: Double }
    static let grains: [Grain] = {
        var s = Scatter(0x5A4D)
        return (0..<46).map { _ in Grain(y: s.range(1080, 1600), speed: s.range(0.025, 0.06), len: s.range(14, 40), a: s.range(0.05, 0.14),
                                          phase: s.u(), lift: s.range(6, 26)) }
    }()

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "plate.jpg", p.full)
        // The Milky Way glows and dims slowly, as if the air cleared and hazed.
        p.draw(&g, "milkyway.png", p.at("milkyway.png"), alpha: 0.12 + 0.22 * Calm.breath(t, 23), blend: .plusLighter)
        for (k, st) in stars.enumerated() {
            let tw = 0.65 + 0.35 * sin(t * st.speed + st.phase)
            if k < 6 { p.flare(&g, st.x, st.y, 2.2, st.a * tw) } else { p.dot(&g, st.x, st.y, st.r, Ink.rgb(0.95, 0.95, 1, st.a * tw)) }
        }
        // Now and then a slow shooting star crosses high up, fading in and out (never a flash), on
        // the scene's clock (ShootingStars): the music rings a soft glint as it passes.
        for star in ShootingStars.stars(from: t - ShootingStars.seconds, to: t + 0.001) {
            let u = (t - star.at) / ShootingStars.seconds
            guard u >= 0, u < 1 else { continue }
            let x0 = 300 + 1600 * star.x, y0 = 80 + 340 * star.y, len = 260 + 160 * star.length
            let a = sin(Double.pi * u) * 0.5
            let head = p.p(x0 + len * u, y0 + len * 0.35 * u), tail = p.p(x0 + len * max(0, u - 0.35), y0 + len * 0.35 * max(0, u - 0.35))
            var path = Path(); path.move(to: tail); path.addLine(to: head)
            var c = g
            c.blendMode = .plusLighter
            c.stroke(path, with: .linearGradient(Gradient(colors: [Ink.rgb(0.9, 0.92, 1, 0), Ink.rgb(0.95, 0.96, 1, a)]), startPoint: tail, endPoint: head),
                     style: StrokeStyle(lineWidth: max(0.8, p.len(2.4)), lineCap: .round))
        }
        let mx = 2120 + 10 * sin(t / 90 * Calm.tau), my = 560 + 8 * sin(t / 70 * Calm.tau)
        p.glow(&g, mx, my, 700, Ink.rgb(0.9, 0.85, 1), 0.03 + 0.02 * Calm.breath(t, 17))
        p.glow(&g, mx, my, 360, Ink.rgb(1, 0.93, 0.78), 0.05 + 0.035 * Calm.breath(t, 10))
        let mw = 330.0
        p.draw(&g, "moon.png", p.r(mx - mw / 2, my - mw / 2, mw, p.aspectH("moon.png", mw)))
        p.draw(&g, "land.png", p.at("land.png"))
        // Veils of blown sand drifting low over the dunes.
        for k in 0..<5 {
            let (u, a) = Calm.loop(t, 70 + 13 * Double(k), Double(k) * 0.23, edge: 0.25)
            let cx = -500 + u * 3600, cy = 1160 + 85 * Double(k) + 20 * sin(t / 17 + Double(k))
            var c = g
            let at = p.p(cx, cy)
            c.translateBy(x: at.x, y: at.y)
            c.scaleBy(x: 9, y: 1)
            Ink.glow(&c, .zero, p.len(70), Ink.rgb(0.93, 0.87, 0.92), 0.07 * a)
        }
        // Sand lifted by the wind, streaming over the dunes and settling.
        for gr in grains {
            let (u, a) = Calm.loop(t, 1 / gr.speed, gr.phase, edge: 0.2)
            let x = -100 + u * 2850
            let y = gr.y - gr.lift * sin(Double.pi * u)
            let a0 = p.p(x, y), a1 = p.p(x + gr.len, y - gr.len * 0.08)
            var path = Path(); path.move(to: a0); path.addLine(to: a1)
            g.stroke(path, with: .color(Ink.rgb(0.95, 0.9, 0.95, gr.a * a)), style: StrokeStyle(lineWidth: max(0.6, p.len(2.2)), lineCap: .round))
        }
        p.vignette(&g, 0.35)
    }
}

// MARK: - Fireflies: mist drifts, grass sways, fireflies wander and blink

enum FirefliesPaint {
    struct Fly { var x, y, ax, ay, px, py, size, blink, phase: Double; var sprite: Int }
    static func flies(_ seed: UInt64, _ n: Int, y: ClosedRange<Double>, size: ClosedRange<Double>) -> [Fly] {
        var s = Scatter(seed)
        return (0..<n).map { _ in
            Fly(x: s.range(80, 2540), y: s.range(y.lowerBound, y.upperBound), ax: s.range(40, 130), ay: s.range(25, 75),
                px: s.range(17, 41), py: s.range(13, 33), size: s.range(size.lowerBound, size.upperBound), blink: s.range(4.5, 9.5),
                phase: s.u(), sprite: Int(s.u() * 16) % 16)
        }
    }
    static let far = flies(0xF1F1, 34, y: 820...1400, size: 50...110)
    static let near = flies(0xF2F2, 7, y: 1200...1580, size: 130...200)
    static let glowNames = (0..<16).map { String(format: "glow%02d.png", $0) }

    /// Where the trees behind the meadow meet the sky, in painting pixels (measured on the plate;
    /// between about x 700 and 1800 only low hills, near row 1000).
    static func treetops(_ x: Double) -> Double {
        let at: [(x: Double, y: Double)] = [(100, 580), (250, 640), (400, 688), (550, 818), (700, 885), (850, 996), (1750, 872),
                                            (1900, 777), (2050, 768), (2200, 669), (2350, 673), (2500, 584)]
        guard x > at[0].x else { return at[0].y }
        for (a, b) in zip(at, at.dropFirst()) where x <= b.x { return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x) }
        return at[at.count - 1].y
    }

    static func fly(_ p: Painter, _ g: inout GraphicsContext, _ t: Double, _ f: Fly) {
        let x = f.x + f.ax * sin(Calm.tau * t / f.px + f.phase * 6)
        let y = f.y + f.ay * sin(Calm.tau * t / f.py + f.phase * 4)
        // Fireflies near each other fall into step a little, so blinks travel across the meadow.
        let on = pow(max(0, sin(Calm.tau * (t / f.blink + 0.6 * f.phase + 0.4 * f.x / 2624))), 1.8)
        let a = 0.06 + 0.64 * on
        p.glow(&g, x, y, f.size * 0.9, Ink.rgb(0.8, 1, 0.45), 0.07 * a)
        p.draw(&g, glowNames[f.sprite], p.r(x - f.size / 2, y - f.size / 2, f.size, f.size), alpha: a, blend: .plusLighter)
    }

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "plate.jpg", p.full)
        // The moon's halo breathes (kept faint: the moon is near the 85% light limit already).
        p.glow(&g, 2034, 310, 620, Ink.rgb(0.8, 0.85, 1), 0.02 + 0.02 * Calm.breath(t, 17))
        p.glow(&g, 2034, 310, 300, Ink.rgb(0.95, 0.97, 1), 0.02 + 0.03 * Calm.breath(t, 10))
        let fw = 3400.0, fh = p.aspectH("fog.png", fw)
        p.draw(&g, "fog.png", p.r(-400 + 220 * sin(t / 95 * Calm.tau), 1130 - fh / 2, fw, fh), alpha: 0.12)
        for f in far { fly(p, &g, t, f) }
        // Now and then one rises over the trees at the meadow's sides, slowly, and fades into the
        // night. Only to their tops: higher, or over the low hills between them, it would read as a star.
        for k in 0..<3 {
            let (u, a) = Calm.loop(t, 21 + 7 * Double(k), Double(k) * 0.33, edge: 0.2)
            var sr = Scatter(UInt64(abs(Int((t / (21 + 7 * Double(k)) + Double(k) * 0.33).rounded(.down)))) &+ UInt64(k) &* 97)
            let x0 = sr.u() < 0.5 ? sr.range(150, 480) : sr.range(1950, 2450)
            let x = x0 + 50 * sin(u * 5 + Double(k)), y = 1000 - (1000 - treetops(x0) - 30) * u
            p.draw(&g, glowNames[(k * 5) % 16], p.r(x - 35, y - 35, 70, 70), alpha: 0.7 * a * (1 - 0.7 * u), blend: .plusLighter)
        }
        p.draw(&g, "fog.png", p.r(-700 - 260 * sin(t / 123 * Calm.tau), 1250 - fh / 2, fw, fh), alpha: 0.08)
        let nh = p.aspectH("grass_near.png", 2724)
        p.sway(&g, "grass_near.png", p.r(-50, 1645 - nh, 2724, nh), amp: 14, phase: t * Calm.tau / 6.5 + 1, wave: 7, power: 1.4)
        g.drawLayer { l in
            l.addFilter(.blur(radius: p.len(2.5)))
            for f in near { fly(p, &l, t, f) }
        }
        p.vignette(&g, 0.4)
    }
}

// MARK: - Hearth: the firelight flickers, the flames lick, embers climb, logs pop with the sound

enum HearthPaint {
    static let fx = 1312.0, base = 1372.0
    static let sky = StarField(0x4E47, 40, x: 600...1950, y: 10...400)
    struct Ember { var dx, rise, life, sway, r, phase: Double }
    static let embers: [Ember] = {
        var s = Scatter(0xE3BE)
        return (0..<18).map { _ in Ember(dx: s.range(-50, 50), rise: s.range(220, 420), life: s.range(3, 5.5), sway: s.range(10, 34),
                                          r: s.range(1.6, 3.2), phase: s.u()) }
    }()

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "plate_dark.jpg", p.full)
        let flick = 0.6 * sin(t * 2.1) + 0.3 * sin(t * 3.7 + 1) + 0.1 * sin(t * 7.3 + 2)
        let lit = 0.9 + 0.07 * flick
        p.draw(&g, "plate_lit.jpg", p.full, alpha: lit)
        // Stars, only where the sky shows between the trees.
        if let mask = p.art("sky.png") {
            var c = g
            c.clipToLayer { m in m.draw(mask.image, in: p.at("sky.png")) }
            sky.draw(p, &c, t, flares: 2)
        }
        // Air shimmering in the heat above the fire: the same firelit painting, seen through a
        // quick ripple (lit as much as the rest, so only the shimmer shows).
        if let dark = p.art("plate_dark.jpg"), let bright = p.art("plate_lit.jpg") {
            var c = g
            let r = p.r(fx - 170, base - 640, 340, 480)
            c.clip(to: Path(r.insetBy(dx: -p.len(8), dy: -p.len(8))))
            c.clipToLayer { m in
                m.fill(Path(ellipseIn: r), with: .radialGradient(Gradient(colors: [.white, .clear]), center: p.p(fx, base - 330),
                                                                startRadius: 0, endRadius: p.len(220)))
            }
            c.drawLayer { l in
                l.addFilter(.distortionShader(ShaderLibrary.paintRipple(.float(p.len(3)), .float(Calm.tau / p.len(46)), .float(Calm.wrap(-t * 4, turns: 10))),
                                              maxSampleOffset: CGSize(width: p.len(5), height: p.len(2))))
                l.draw(dark.image, in: p.full)
                var b = l
                b.opacity = lit
                b.draw(bright.image, in: p.full)
            }
        }
        // A faint column of smoke, lit from below.
        for k in 0..<8 {
            let (u, a) = Calm.loop(t, 11, Double(k) / 8, edge: 0.15)
            let x = fx + 40 * sin(u * 4 + Double(k)) + 90 * u * u, y = base - 260 - 620 * u
            p.glow(&g, x, y, 50 + 110 * u, Ink.rgb(0.75, 0.62, 0.55), 0.06 * a * (1 - u), blend: .normal)
        }
        p.glow(&g, fx, base - 90, 620, Ink.rgb(1, 0.55, 0.2), 0.09 + 0.025 * flick)
        p.glow(&g, fx, base - 70, 170, Ink.rgb(1, 0.6, 0.3), 0.07 + 0.03 * flick)
        // The embers' bed glows and dims on a 10-second breath under the flicker.
        p.glow(&g, fx, base - 20, 260, Ink.rgb(1, 0.45, 0.15), 0.03 + 0.04 * Calm.breath(t, 10))
        // Four painted flames, each melting into the next, licking upward.
        let rate = 1.5, u = t * rate
        let i = Int(u.rounded(.down)) % 4, f = Ink.smooth(0.2, 0.8, Ink.frac(u))
        let h = 262 + 10 * sin(t * 2.3)
        for (k, a) in [(i, 1 - f), ((i + 1) % 4, f)] {
            let name = "flame\(k).png"
            let rect = p.standing(name, cx: fx, bottom: base, h: h)
            let sh = ShaderLibrary.paintFlame(p.box(rect), .float(p.len(9)), .float(Calm.wrap(t * 3.1 + Double(k), turns: 10)), .float(1 + 0.04 * sin(t * 2.7)))
            // Tinted a little warmer and lower, so the white core stays under 85% (tools/scene_light.py).
            p.distort(&g, name, rect, sh, reach: CGSize(width: p.len(16), height: rect.height * 0.08), alpha: a,
                      tint: Ink.rgb(0.92, 0.8, 0.66))
        }
        for e in embers {
            let (v, a) = Calm.loop(t, e.life, e.phase, edge: 0.15)
            let x = fx + e.dx + e.sway * sin(v * 6 + e.phase * 9) * v
            let y = base - 120 - e.rise * v
            p.glow(&g, x, y, 10, Ink.rgb(1, 0.6, 0.25), 0.25 * a * (1 - v))
            p.dot(&g, x, y, e.r, Ink.rgb(1, 0.82, 0.5, 0.85 * a * (1 - v)))
        }
        // Pops, when the fire's sound pops (FirePops, on the scene's clock).
        for pop in FirePops.pops(from: t - 3, to: t + 0.001) {
            let age = t - pop.at
            var rng = Seeded(UInt64(abs(Int((pop.at * 10).rounded()))) &+ 811)
            for _ in 0..<Int(6 + 8 * pop.size) {
                let vx = (rng.next() - 0.5) * 160, vy = 160 + 220 * rng.next(), life = 1.4 + 1.3 * rng.next()
                guard age < life else { continue }
                let x = fx + vx * (age - 0.15 * age * age)
                let y = base - 150 - vy * (age - 0.18 * age * age)
                let a = pow(1 - age / life, 1.5)
                p.glow(&g, x, y, 12, Ink.rgb(1, 0.62, 0.28), 0.3 * a)
                p.dot(&g, x, y, 2.4, Ink.rgb(1, 0.86, 0.58, 0.95 * a))
            }
        }
        p.vignette(&g, 0.45)
    }
}

// MARK: - Petals: trees sway, the branch rocks, petals turn and fall at two depths

enum PetalsPaint {
    struct Tree { var file: String; var cx, bottom, h, period, phase: Double }
    /// The trees grow on the hedges' islands: each trunk ends some 45 px below the hedge's top
    /// there (1298, 1299, 1302 and 1313 in the plate), so the leaves hide its foot.
    static let trees: [Tree] = [
        Tree(file: "tree0.png", cx: 409, bottom: 1345, h: 430, period: 10, phase: 0),
        Tree(file: "tree2.png", cx: 836, bottom: 1345, h: 330, period: 8.5, phase: 0.3),
        Tree(file: "tree3.png", cx: 1707, bottom: 1350, h: 290, period: 9, phase: 0.6),
        Tree(file: "tree1.png", cx: 2073, bottom: 1360, h: 440, period: 11, phase: 0.8),
    ]
    struct Glint { var x, y, period, phase: Double }
    /// Glints on the lake: along the far strip of water, between the hedges, and in front of them.
    static let glints: [Glint] = {
        var s = Scatter(0x1A4E)
        let zones: [(x0: Double, x1: Double, y0: Double, y1: Double, n: Int)] = [
            (40, 2580, 1271, 1289, 12), (1000, 1330, 1310, 1450, 8), (620, 1880, 1478, 1600, 12)]
        return zones.flatMap { z in
            (0..<z.n).map { _ in Glint(x: s.range(z.x0, z.x1), y: s.range(z.y0, z.y1), period: s.range(5, 11), phase: s.u()) }
        }
    }()
    static let petalNames = (0..<24).map { String(format: "petal%02d.png", $0) }
    struct Petal { var x, z, period, phase, spin, flip, sway: Double; var sprite: Int }
    static let petals: [Petal] = {
        var s = Scatter(0x9E7A)
        return (0..<40).map { _ in
            let z = s.u()
            return Petal(x: s.range(-300, 2300), z: z, period: 30 - 12 * z + s.range(-3, 3), phase: s.u(), spin: s.range(-0.8, 0.8),
                         flip: s.range(0.6, 1.6), sway: s.range(30, 90), sprite: Int(s.u() * 24) % 24)
        }
    }()

    static func petal(_ p: Painter, _ g: inout GraphicsContext, _ t: Double, _ pe: Petal) {
        let (u, a) = Calm.loop(t, pe.period, pe.phase, edge: 0.05)
        // A steady drift, and the gusts the garden's chimes ring with (PetalWind, on the scene's clock).
        let x = pe.x + 520 * u + PetalWind.gust(t, depth: 2 * pe.z) * 2624 + pe.sway * sin(u * 9 + pe.phase * 7)
        let y = -80 + u * 1800
        let size = 26 + 46 * pe.z
        guard let art = p.art(petalNames[pe.sprite]) else { return }
        var c = g
        let at = p.p(x, y)
        c.translateBy(x: at.x, y: at.y)
        c.rotate(by: .radians(pe.phase * 6 + t * pe.spin))
        let face = cos(t * pe.flip + pe.phase * 5)
        c.scaleBy(x: 0.25 + 0.75 * abs(face), y: 1)
        c.opacity = a * (0.6 + 0.4 * pe.z)
        let w = p.len(size), h = w * art.size.height / art.size.width
        let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
        // In the dusk light, a shade darker than the sprite, so a near petal's sheen stays under 85%.
        var body = c
        body.addFilter(.colorMultiply(Ink.rgb(0.92, 0.9, 0.93)))
        body.draw(art.image, in: rect)
        // The petal catches the low sun as it turns to face it: a soft sheen, never a flash.
        let shine = pow(max(0, face), 6) * (0.4 + 0.6 * pe.z)
        if shine > 0.02 {
            var l = c
            l.blendMode = .plusLighter
            l.opacity = a * 0.22 * shine
            l.addFilter(.colorMultiply(Ink.rgb(1, 0.85, 0.75)))
            l.draw(art.image, in: rect)
        }
    }

    struct Mote { var x, y, rise, sway, r, phase: Double }
    static let motes: [Mote] = {
        var s = Scatter(0x3077)
        return (0..<34).map { _ in Mote(x: s.range(0, 2624), y: s.range(500, 1500), rise: s.range(60, 160), sway: s.range(20, 60),
                                         r: s.range(1.6, 3.4), phase: s.u()) }
    }()

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "plate.jpg", p.full)
        // A shade of dusk over the painting, so the sun's glow below can breathe under 85% light.
        g.fill(Path(p.full), with: .color(Ink.rgb(0.16, 0.1, 0.2, 0.1)))
        // The low sun behind the hills: its glow breathes, warming the sky and the far water.
        p.glow(&g, 1300, 930, 1100, Ink.rgb(1, 0.72, 0.6), 0.03 + 0.03 * Calm.breath(t, 10))
        p.glow(&g, 1300, 950, 420, Ink.rgb(1, 0.8, 0.65), 0.02 + 0.02 * Calm.breath(t, 9, 0.3))
        // The lake's glints and the rings of petals touching it, kept to the water (water.png):
        // never on the hedges or the bushes.
        if let water = p.art("water.png") {
            var w = g
            w.clipToLayer { m in m.draw(water.image, in: p.at("water.png")) }
            // Glints, slow and soft.
            for gl in glints {
                let a = pow(max(0, sin(Calm.tau * (t / gl.period + gl.phase))), 3)
                guard a > 0.01 else { continue }
                var path = Path(); path.move(to: p.p(gl.x - 18, gl.y)); path.addLine(to: p.p(gl.x + 18, gl.y))
                w.stroke(path, with: .color(Ink.rgb(1, 0.85, 0.8, 0.22 * a)), style: StrokeStyle(lineWidth: max(0.6, p.len(2)), lineCap: .round))
            }
            // Now and then a petal touches the lake and a ring spreads: between the hedges, or in front of them.
            for k in 0..<3 {
                let period = 9.0 + 2.3 * Double(k)
                let cycle = (t / period + Double(k) * 0.31).rounded(.down)
                var sr = Scatter(UInt64(abs(Int(cycle))) &* 13 &+ UInt64(k) &+ 0x71C)
                let between = sr.u() < 0.4
                let x = between ? sr.range(1040, 1290) : sr.range(720, 1800), y = between ? sr.range(1330, 1440) : sr.range(1495, 1590)
                let v = Ink.frac(t / period + Double(k) * 0.31)
                guard v < 0.6 else { continue }
                let s = v / 0.6, rr = 12 + 70 * s, c = p.p(x, y)
                w.stroke(Path(ellipseIn: CGRect(x: c.x - p.len(rr), y: c.y - p.len(rr * 0.22), width: p.len(2 * rr), height: p.len(rr * 0.44))),
                         with: .color(Ink.rgb(1, 0.88, 0.88, 0.22 * sin(Double.pi * s))), lineWidth: max(0.6, p.len(1.6)))
            }
        }
        for tr in trees {
            p.sway(&g, tr.file, p.standing(tr.file, cx: tr.cx, bottom: tr.bottom, h: tr.h), amp: 3 + 4 * PetalWind.strength(t),
                   phase: Calm.tau * (t / tr.period + tr.phase),
                   wave: 1.5, power: 1.8, tint: Ink.rgb(0.86, 0.8, 0.88))
        }
        p.draw(&g, "hedges.png", p.at("hedges.png"))
        // Two birds glide home far off, now and then.
        let (bu, ba) = Calm.loop(t, 64, 0.15, edge: 0.2)
        if ba > 0.01 {
            for k in 0..<2 {
                let x = -100 + bu * 2900 - Double(k) * 90, y = 560 - 120 * bu + Double(k) * 30
                let beat = sin(t * 2.6 + Double(k) * 2) * 0.6
                let c = p.p(x, y), span = p.len(16)
                var b = Path()
                b.move(to: CGPoint(x: c.x - span, y: c.y - span * (0.25 + 0.35 * beat)))
                b.addQuadCurve(to: c, control: CGPoint(x: c.x - span * 0.5, y: c.y - span * 0.45))
                b.addQuadCurve(to: CGPoint(x: c.x + span, y: c.y - span * (0.25 + 0.35 * beat)), control: CGPoint(x: c.x + span * 0.5, y: c.y - span * 0.45))
                g.stroke(b, with: .color(Ink.rgb(0.3, 0.22, 0.32, 0.5 * ba)), style: StrokeStyle(lineWidth: max(0.8, p.len(2.2)), lineCap: .round))
            }
        }
        for pe in petals where pe.z < 0.55 { petal(p, &g, t, pe) }
        // The branch rocks from its root at the top left.
        let bw = 1560.0, bh = p.aspectH("branch.png", bw)
        var c = g
        let pivot = p.p(-20, 120)
        c.translateBy(x: pivot.x, y: pivot.y)
        let gust = 0.6 + 0.8 * PetalWind.strength(t)
        c.rotate(by: .radians(gust * (0.009 * sin(t / 11 * Calm.tau) + 0.004 * sin(t / 6.7 * Calm.tau + 1))))
        c.translateBy(x: -pivot.x, y: -pivot.y)
        p.draw(&c, "branch.png", p.r(-30, -30, bw, bh))
        for pe in petals where pe.z >= 0.55 { petal(p, &g, t, pe) }
        // Motes of pollen in the warm air, rising and fading.
        for m in motes {
            let (u, a) = Calm.loop(t, 16 + 10 * m.phase, m.phase, edge: 0.3)
            let x = m.x + m.sway * sin(t * 0.3 + m.phase * 9), y = m.y - m.rise * u
            p.glow(&g, x, y, m.r * 3, Ink.rgb(1, 0.88, 0.78), 0.25 * a)
        }
        p.vignette(&g, 0.3)
    }
}

// MARK: - Rain: the city glows beyond the glass, beads gather, drops run, with the shower's sound

enum RainPaint {
    static let glass = (x0: 140.0, y0: 110.0, x1: 2483.0, y1: 1467.0)
    struct Bead { var x, y, r, period, phase: Double }
    static let beads: [Bead] = {
        var s = Scatter(0xB3AD)
        return (0..<240).map { _ in Bead(x: s.range(glass.x0, glass.x1), y: s.range(glass.y0, glass.y1), r: pow(s.u(), 2.0) * 16 + 4.5,
                                          period: s.range(18, 46), phase: s.u()) }
    }()
    struct Runner { var x, period, phase, len, wobble: Double; var rank: Double }
    static let runners: [Runner] = {
        var s = Scatter(0x7A11)
        return (0..<16).map { _ in Runner(x: s.range(glass.x0 + 20, glass.x1 - 20), period: s.range(7, 16), phase: s.u(),
                                           len: s.range(60, 220), wobble: s.range(4, 14), rank: s.u()) }
    }()
    struct Streak { var x, y, len, a: Double; var rank: Double }
    static let streaks: [Streak] = {
        var s = Scatter(0x57EA)
        // From x -200 to 3000: each falls 300 px to the left, so the whole width gets its share.
        return (0..<176).map { _ in Streak(x: s.range(-200, 3000), y: s.u(), len: s.range(40, 110), a: s.range(0.05, 0.13), rank: s.u()) }
    }()
    struct Bokeh { var x, y, r, period, phase: Double; var warm: Bool }
    static let bokeh: [Bokeh] = {
        var s = Scatter(0xB0CE)
        return (0..<16).map { _ in Bokeh(x: s.range(100, 2500), y: s.range(820, 1550), r: s.range(40, 90), period: s.range(9, 21),
                                          phase: s.u(), warm: s.u() < 0.6) }
    }()

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "city.jpg", p.full)
        for b in bokeh {
            let c = b.warm ? Ink.rgb(1, 0.72, 0.42) : Ink.rgb(0.55, 0.85, 1)
            p.glow(&g, b.x + 25 * sin(t / 31 + b.phase * 7), b.y + 10 * sin(t / 23 + b.phase * 5), b.r, c, 0.12 * Calm.breath(t, b.period, b.phase))
        }
        // Far below, now and then a car's lights glide along a street, out of focus.
        for k in 0..<3 {
            let (u, a) = Calm.loop(t, 26 + 9 * Double(k), Double(k) * 0.41, edge: 0.25)
            let dir = k % 2 == 0 ? 1.0 : -1.0
            let x = dir > 0 ? -150 + u * 2900 : 2750 - u * 2900, y = 1440 + 45 * Double(k)
            let c = k == 1 ? Ink.rgb(1, 0.35, 0.3) : Ink.rgb(1, 0.92, 0.75)
            p.glow(&g, x, y, 55, c, 0.12 * a)
            p.glow(&g, x + 70 * dir, y, 55, c, 0.12 * a)
        }
        let heavy = max(0, min(1, (RainShower.intensity(t) - 0.24) / 0.76))
        // Rain falling beyond the glass, heavier as the shower grows (RainShower, on the scene's clock).
        for st in streaks {
            let on = gate(st.rank, 0.3 + 0.7 * heavy)
            guard on > 0 else { continue }
            let u = Ink.frac(st.y + t * 0.55 * (110 / st.len))
            // It falls the way its streak leans (a drop's blur lies along its path).
            let y = -120 + u * 1900, x = st.x - 0.16 * y
            var path = Path()
            path.move(to: p.p(x, y)); path.addLine(to: p.p(x - st.len * 0.16, y + st.len))
            g.stroke(path, with: .color(Ink.rgb(0.75, 0.82, 0.95, st.a * on)), style: StrokeStyle(lineWidth: max(0.5, p.len(1.6)), lineCap: .round))
        }
        // A faint mist on the glass.
        g.fill(Path(p.r(glass.x0, glass.y0, glass.x1 - glass.x0, glass.y1 - glass.y0)), with: .color(Ink.rgb(0.1, 0.12, 0.16, 0.16)))
        // Beads land softly, sit, and dry; more of them in a heavier shower.
        for (n, b) in beads.enumerated() {
            let on = gate(Double(n) / Double(beads.count), 0.45 + 0.55 * heavy)
            guard on > 0 else { continue }
            let (_, a) = Calm.loop(t, b.period, b.phase, edge: 0.06)
            bead(p, &g, b.x, b.y, b.r, a * on)
        }
        // Drops that grow heavy run down the glass, leaving a thin trail.
        for rn in runners {
            let on = gate(rn.rank, 0.35 + 0.65 * heavy)
            guard on > 0 else { continue }
            let (u, a0) = Calm.loop(t, rn.period, rn.phase, edge: 0.06)
            let a = a0 * on
            let eased = u * u * (1.6 - 0.6 * u)
            let y = glass.y0 + eased * (glass.y1 - glass.y0)
            let x = rn.x + rn.wobble * sin(y / 90 + rn.phase * 7)
            var trail = Path()
            trail.move(to: p.p(x, max(glass.y0, y - rn.len)))
            trail.addLine(to: p.p(x, y))
            g.stroke(trail, with: .linearGradient(Gradient(colors: [Ink.rgb(0.8, 0.88, 1, 0), Ink.rgb(0.8, 0.88, 1, 0.14 * a)]),
                                                  startPoint: p.p(x, y - rn.len), endPoint: p.p(x, y)),
                     style: StrokeStyle(lineWidth: max(0.7, p.len(2.6)), lineCap: .round))
            bead(p, &g, x, y, 10, a)
        }
        // Condensation gathers low on each pane.
        // (The panes, in painting pixels: x from, x to, bottom; the frame covers their edges.)
        for pane in [(140.0, 1819.0, 1049.0), (1874.0, 2484.0, 1049.0), (140.0, 1819.0, 1467.0), (1874.0, 2484.0, 1467.0)] {
            g.fill(Path(p.r(pane.0, pane.2 - 140, pane.1 - pane.0, 140)), with: .linearGradient(
                Gradient(colors: [Ink.rgb(0.7, 0.75, 0.85, 0), Ink.rgb(0.7, 0.75, 0.85, 0.06 + 0.03 * Calm.breath(t, 19))]),
                startPoint: p.p(0, pane.2 - 140), endPoint: p.p(0, pane.2)))
        }
        // A warm lamp in the room behind you, faintly reflected in the glass.
        p.glow(&g, 420, 1150, 520, Ink.rgb(1, 0.75, 0.45), 0.03 + 0.02 * Calm.breath(t, 10))
        p.draw(&g, "window.png", p.full)
        p.vignette(&g, 0.3)
    }

    /// How much of something ranked `rank` shows while the shower lets in everything under `limit`:
    /// it fades over a small band, so a drop never pops in or out as the shower changes.
    static func gate(_ rank: Double, _ limit: Double) -> Double { Ink.smooth(0, 0.05, limit - rank) }

    static func bead(_ p: Painter, _ g: inout GraphicsContext, _ x: Double, _ y: Double, _ r: Double, _ a: Double) {
        guard a > 0.01 else { return }
        let c = p.p(x, y), rr = max(0.6, p.len(r)), ry = rr * 1.12
        let rect = CGRect(x: c.x - rr, y: c.y - ry, width: 2 * rr, height: 2 * ry)
        // A bead is a small lens: lighter where it gathers the city's light, a dark rim, a glint.
        g.fill(Path(ellipseIn: rect), with: .radialGradient(
            Gradient(stops: [.init(color: Ink.rgb(0.8, 0.86, 1, 0.16 * a), location: 0), .init(color: Ink.rgb(0.7, 0.78, 0.95, 0.08 * a), location: 0.55),
                             .init(color: Ink.rgb(0.02, 0.03, 0.06, 0.45 * a), location: 0.88), .init(color: Ink.rgb(0.02, 0.03, 0.06, 0), location: 1)]),
            center: CGPoint(x: c.x, y: c.y + ry * 0.25), startRadius: 0, endRadius: ry))
        g.fill(Path(ellipseIn: CGRect(x: c.x - rr * 0.5, y: c.y + ry * 0.35, width: rr, height: ry * 0.45)),
               with: .color(Ink.rgb(1, 0.85, 0.65, 0.12 * a)))
        let hr = rr * 0.34
        g.fill(Path(ellipseIn: CGRect(x: c.x - rr * 0.38 - hr / 2, y: c.y - ry * 0.45 - hr / 2, width: hr, height: hr)),
               with: .color(Ink.rgb(1, 1, 1, 0.55 * a)))
    }
}

// MARK: - Shore: waves wash in and out, clouds drift, the sun's path glitters

enum ShorePaint {
    struct Cloud { var file: String; var y, w, speed, phase, alpha: Double }
    static let clouds: [Cloud] = [
        Cloud(file: "cloud4.png", y: 150, w: 1250, speed: 4.0, phase: 0.1, alpha: 0.55),
        Cloud(file: "cloud2.png", y: 300, w: 1000, speed: 5.5, phase: 0.55, alpha: 0.5),
        Cloud(file: "cloud3.png", y: 430, w: 760, speed: 7.0, phase: 0.3, alpha: 0.45),
        Cloud(file: "cloud0.png", y: 230, w: 600, speed: 6.0, phase: 0.8, alpha: 0.45),
        Cloud(file: "cloud1.png", y: 470, w: 420, speed: 8.0, phase: 0.05, alpha: 0.4),
    ]
    struct Glint { var x, y, r, period, phase: Double }
    static let glints: [Glint] = {
        var s = Scatter(0x6117)
        return (0..<70).map { _ in
            let y = s.range(860, 1160), spread = 90 + (y - 860) * 0.9
            return Glint(x: 2140 + s.range(-spread, spread), y: y, r: s.range(5, 13), period: s.range(4.5, 9), phase: s.u())
        }
    }()

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "plate_a.jpg", p.full)
        // The wave the sound breaks with (BreakScenes' shore): up the sand over 4 seconds, a rest,
        // back down; a new one every 10 seconds. The two paintings differ in their foam and wet
        // sand, so easing between them moves the sea with it.
        let phase = Ink.frac(t / 10)
        let reach = phase < 0.4 ? sin(phase / 0.4 * .pi / 2) : 1 - pow((phase - 0.4) / 0.6, 0.8)
        p.draw(&g, "plate_b.jpg", p.full, alpha: reach)
        wave(p, &g, t, phase, reach)
        for cl in clouds {
            let span = 2624 + cl.w * 2
            let x = -cl.w + Ink.frac(cl.phase + t * cl.speed / span) * span
            p.draw(&g, cl.file, p.r(x, cl.y, cl.w, p.aspectH(cl.file, cl.w)), alpha: cl.alpha)
        }
        // The sun: a wide warm bloom and a close halo, breathing on their own times.
        p.glow(&g, 2160, 490, 900, Ink.rgb(1, 0.7, 0.5), 0.03 + 0.025 * Calm.breath(t, 15))
        p.glow(&g, 2160, 490, 260, Ink.rgb(1, 0.88, 0.65), 0.03 + 0.03 * Calm.breath(t, 9))
        // The sun's path shimmers: its sparkles seen through two slow ripples.
        if let path = p.art("glitter.png") {
            for k in 0..<2 {
                var c = g
                c.clip(to: Path(p.r(1760, 795, 780, 445)))   // where the sparkles are (glitter.png: 1778 ... 2521, 812 ... 1223)
                c.blendMode = .plusLighter
                c.opacity = 0.08 + 0.08 * Calm.breath(t, 3.7 + 1.9 * Double(k), Double(k) * 0.5)
                c.drawLayer { l in
                    l.addFilter(.distortionShader(ShaderLibrary.paintRipple(.float(p.len(4)), .float(Calm.tau / p.len(18)), .float(Calm.wrap(t * (1.3 + 0.4 * Double(k)), turns: 10))),
                                                  maxSampleOffset: CGSize(width: p.len(7), height: p.len(2))))
                    l.draw(path.image, in: p.at("glitter.png"))
                }
            }
        }
        // Now and then three gulls glide far off, wings beating slowly.
        let (gu, ga) = Calm.loop(t, 70, 0.4, edge: 0.2)
        if ga > 0.01 {
            for k in 0..<3 {
                let x = 2700 - gu * 3000 + Double(k) * 70, y = 330 + Double(k) * 26 + 18 * sin(gu * 9 + Double(k))
                let beat = sin(t * 3.2 + Double(k) * 1.7) * 0.6
                let c = p.p(x, y), span = p.len(20)
                var b = Path()
                b.move(to: CGPoint(x: c.x - span, y: c.y - span * (0.25 + 0.35 * beat)))
                b.addQuadCurve(to: c, control: CGPoint(x: c.x - span * 0.5, y: c.y - span * 0.45))
                b.addQuadCurve(to: CGPoint(x: c.x + span, y: c.y - span * (0.25 + 0.35 * beat)), control: CGPoint(x: c.x + span * 0.5, y: c.y - span * 0.45))
                g.stroke(b, with: .color(Ink.rgb(0.25, 0.2, 0.3, 0.55 * ga)), style: StrokeStyle(lineWidth: max(0.8, p.len(2.6)), lineCap: .round))
            }
        }
        for gl in glints {
            let a = pow(max(0, sin(Calm.tau * (t / gl.period + gl.phase))), 4)
            p.glow(&g, gl.x, gl.y, gl.r, Ink.rgb(1, 0.92, 0.75), 0.24 * a)
        }
        p.vignette(&g, 0.3)
    }
}

extension ShorePaint {
    /// A sheet of water sliding up the wet sand from the shoreline, its edge foaming.
    static func wave(_ p: Painter, _ g: inout GraphicsContext, _ t: Double, _ phase: Double, _ reach: Double) {
        let shore = 930.0, depth = 175.0
        let edge = shore + depth * reach
        var pts: [CGPoint] = []
        for i in 0...120 {
            let u = Double(i) / 120
            let y = edge + 12 * sin(u * 9.1 + t * 0.2) + 7 * sin(u * 23.7 - t * 0.15) + 4 * sin(u * 51 + t * 0.3 + phase * 4)
            pts.append(p.p(-20 + u * 2664, y))
        }
        var sheet = Path()
        sheet.move(to: p.p(-20, shore - 4))
        for q in pts { sheet.addLine(to: q) }
        sheet.addLine(to: p.p(2644, shore - 4))
        sheet.closeSubpath()
        g.fill(sheet, with: .linearGradient(Gradient(colors: [Ink.rgb(0.55, 0.55, 0.68, 0.22), Ink.rgb(0.75, 0.7, 0.78, 0.12)]),
                                            startPoint: p.p(0, shore), endPoint: p.p(0, edge)))
        var foam = Path()
        for (k, q) in pts.enumerated() { if k == 0 { foam.move(to: q) } else { foam.addLine(to: q) } }
        let foamA = 0.18 + 0.3 * (phase < 0.45 ? 1 : max(0, 1 - (phase - 0.45) / 0.5))
        var soft = g
        soft.addFilter(.blur(radius: p.len(2)))
        soft.stroke(foam, with: .color(Ink.rgb(0.96, 0.93, 0.95, foamA)), lineWidth: max(1, p.len(5)))
    }
}

// MARK: - Snow: clouds drift, smoke climbs from the cabin, snow falls at two depths, pines shed snow

enum SnowPaint {
    struct Flake { var x, y, fall, sway, r, a, phase: Double }
    static func flakes(_ seed: UInt64, _ n: Int, r: ClosedRange<Double>, fall: ClosedRange<Double>) -> [Flake] {
        var s = Scatter(seed)
        return (0..<n).map { _ in Flake(x: s.range(0, 1), y: s.u(), fall: s.range(fall.lowerBound, fall.upperBound), sway: s.range(10, 40),
                                         r: s.range(r.lowerBound, r.upperBound), a: s.range(0.4, 0.85), phase: s.u()) }
    }
    static let back = flakes(0x5B01, 120, r: 1.6...3.4, fall: 0.012...0.02)
    static let front = flakes(0x5B02, 36, r: 4.5...8, fall: 0.03...0.045)
    static let chimney = (x: 2042.0, y: 722.0)
    static let window = (x: 1942.0, y: 857.0)
    static let sky = StarField(0x5A75, 40, y: 20...330)
    struct Glint { var x, y, period, phase: Double }
    static let glints: [Glint] = {
        var s = Scatter(0x6C17)
        return (0..<60).map { _ in Glint(x: s.range(0, 2624), y: s.range(1150, 1620), period: s.range(4, 9), phase: s.u()) }
    }()

    static func fall(_ p: Painter, _ g: inout GraphicsContext, _ t: Double, _ fl: [Flake]) {
        let wind = 0.012 * sin(t * 0.05) + 0.006 * sin(t * 0.13 + 1)
        for f in fl {
            let u = Ink.frac(f.y + f.fall * t)
            let x = Ink.frac(f.x + wind * t * 0.3) * 2700 - 40 + f.sway * sin(t * 0.45 + f.phase * 9)
            p.dot(&g, x, -20 + u * 1680, f.r, Ink.rgb(0.97, 0.98, 1, f.a * min(1, sin(Double.pi * u) * 3)))
        }
    }

    static func draw(_ p: Painter, _ g: inout GraphicsContext, _ t: Double) {
        p.draw(&g, "plate.jpg", p.full)
        // Dusk: the snow a shade dimmer, so its brightest field stays under 85% (tools/scene_light.py).
        g.fill(Path(p.full), with: .color(Ink.rgb(0.05, 0.06, 0.12, 0.09)))
        sky.draw(p, &g, t, flares: 3, scale: 0.8)
        p.draw(&g, "cloud0.png", p.r(0 + 40 * sin(t / 140 * Calm.tau), 75, 970, p.aspectH("cloud0.png", 970)))
        p.draw(&g, "cloud1.png", p.r(1466 - 50 * sin(t / 170 * Calm.tau + 1), 64, 1158, p.aspectH("cloud1.png", 1158)))
        // Smoke from the cabin's chimney: puffs that rise, widen and thin out.
        for k in 0..<9 {
            let (u, a) = Calm.loop(t, 14, Double(k) / 9, edge: 0.12)
            let x = chimney.x + 70 * u * u + 12 * sin(u * 7 + Double(k))
            let y = chimney.y - 330 * u
            p.glow(&g, x, y, 14 + 60 * u, Ink.rgb(0.94, 0.95, 1), 0.26 * a * (1 - u), blend: .normal)
        }
        // The window's warm light rises and falls, like a fire inside, and spills on the snow.
        let fire = Calm.breath(t, 6.5) * 0.7 + 0.3 * Calm.breath(t, 2.3, 0.4)
        p.glow(&g, window.x, window.y, 90, Ink.rgb(1, 0.78, 0.45), 0.08 + 0.12 * fire)
        p.glow(&g, window.x, window.y, 260, Ink.rgb(1, 0.7, 0.4), 0.05 + 0.07 * fire)
        var spill = g
        let sc = p.p(window.x, window.y + 90)
        spill.translateBy(x: sc.x, y: sc.y)
        spill.scaleBy(x: 2.6, y: 1)
        Ink.glow(&spill, .zero, p.len(80), Ink.rgb(1, 0.72, 0.42), 0.05 + 0.04 * fire + 0.04 * Calm.breath(t, 10))
        // Now and then the wind lifts a veil of snow off the far hills.
        for k in 0..<3 {
            let (u, a) = Calm.loop(t, 47 + 11 * Double(k), Double(k) * 0.37, edge: 0.3)
            var c = g
            let at = p.p(-300 + u * 3200, 690 + 70 * Double(k))
            c.translateBy(x: at.x, y: at.y)
            c.scaleBy(x: 7, y: 1)
            Ink.glow(&c, .zero, p.len(60), Ink.rgb(0.95, 0.96, 1), 0.08 * a)
        }
        // The snow on the ground sparkles here and there, slowly (behind the pines, which stand on it).
        for gl in glints {
            let a = pow(max(0, sin(Calm.tau * (t / gl.period + gl.phase))), 5)
            p.glow(&g, gl.x, gl.y, 9, Ink.rgb(0.95, 0.97, 1), 0.45 * a)
        }
        fall(p, &g, t, back)
        let lh = 1020.0, rh = 800.0
        p.sway(&g, "pines0.png", p.standing("pines0.png", cx: 300, bottom: 1390, h: lh), amp: 4, phase: t * Calm.tau / 12, wave: 1.2, power: 2)
        p.sway(&g, "pines1.png", p.standing("pines1.png", cx: 2400, bottom: 1370, h: rh), amp: 4, phase: t * Calm.tau / 13 + 2, wave: 1.2, power: 2)
        // Now and then snow slides off a pine, when you hear it (BranchSnow, on the scene's clock).
        for slide in BranchSnow.slides(from: t - 2.6, to: t + 0.001) {
            let age = t - slide.at
            let left = slide.x < 0.5
            let tx = left ? 120 + 380 * (slide.x / 0.5) : 2180 + 400 * ((slide.x - 0.5) / 0.5)
            let y0 = left ? 700.0 : 860.0
            p.glow(&g, tx, y0 + 50 * age, 30 + 60 * age, Ink.rgb(0.95, 0.97, 1), 0.16 * slide.size * max(0, 1 - age / 1.8), blend: .normal)
            var rng = Seeded(UInt64(abs(Int((slide.at * 10).rounded()))) &+ 911)
            for _ in 0..<Int(10 + 12 * slide.size) {
                let dx = (rng.next() - 0.5) * 70, v = 50 + 80 * rng.next(), life = 1.3 + 1.1 * rng.next(), r = 1.8 + 2.6 * rng.next()
                guard age < life else { continue }
                p.dot(&g, tx + dx * (0.4 + age), y0 + v * age + 100 * age * age, r, Ink.rgb(0.96, 0.97, 1, 0.85 * pow(1 - age / life, 1.2)))
            }
        }
        g.drawLayer { l in
            l.addFilter(.blur(radius: p.len(1.8)))
            fall(p, &l, t, front)
        }
        p.vignette(&g, 0.3)
    }
}
