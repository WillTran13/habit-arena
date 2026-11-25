// The game art. Rank crests are Will's own paintings (apple/Art/ranks, cut out and lined up
// by apple/Art/rank_emblems.py). Marks, the streak flame, shield pips, the Ember gem and the
// art deco rays are drawn with the paths of static/js/art.js and gem.js.
// No Riot assets: every picture and shape is the app's own.

import SwiftUI

let TIER_ORDER = ["Iron", "Bronze", "Silver", "Gold", "Platinum", "Emerald", "Diamond", "Master", "Grandmaster", "Challenger"]

struct TierMetal { let hi: RGB, mid: RGB, lo: RGB, gem0: RGB, gem1: RGB }

let TIER_METAL: [String: TierMetal] = {
    func m(_ hi: String, _ mid: String, _ lo: String, _ g0: String, _ g1: String) -> TierMetal {
        TierMetal(hi: RGB(hex: hi), mid: RGB(hex: mid), lo: RGB(hex: lo), gem0: RGB(hex: g0), gem1: RGB(hex: g1))
    }
    return [
        "Iron": m("#D3D6DB", "#80868E", "#3C4047", "#C7CDD4", "#5D646C"),
        "Bronze": m("#EDC59A", "#A9713F", "#56341B", "#F6D2A9", "#8F552A"),
        "Silver": m("#F6F8FA", "#AAB5C2", "#56606E", "#E6EEF7", "#7F8FA5"),
        "Gold": m("#FDEFC6", "#D3AF63", "#7A5B26", "#FFF4CF", "#C38C2E"),
        "Platinum": m("#DDF6F0", "#7CC0B5", "#2C6862", "#D2FFF6", "#3DA595"),
        "Emerald": m("#BDF3D4", "#42AF7D", "#134F36", "#A6F8CB", "#118657"),
        "Diamond": m("#E6F0FF", "#88AAE6", "#2C4886", "#F3F8FF", "#5B8DE6"),
        "Master": m("#EEDDFF", "#A67DDB", "#472A74", "#F5EAFF", "#9C62E8"),
        "Grandmaster": m("#FFDCD2", "#C8716B", "#5B242F", "#FFE4DA", "#D2574E"),
        "Challenger": m("#FFF7DA", "#E3C06B", "#76561A", "#EBFDFF", "#56CBE4"),
    ]
}()

/// One glint on a rank emblem. The table RANK_GLINTS is in RankEmblemData.swift.
struct RankGlint { let x: Double, y: Double, phase: Double, amp: Double }

/// A rank crest: the painted emblem of the tier, with light moving over it. size is the
/// width in points; the height follows (120:140).
///
/// Every emblem picture has the same ring in the same place (apple/Art/rank_emblems.py), so
/// all ranks line up. Wings, horns and crowns reach past the ring: a high rank looks larger
/// and may draw a little outside its frame.
///
/// A small crest, a snapshot and Reduce Motion get the still emblem. The rest get three
/// lights: a sheen that sweeps across, gems that breathe, and glints that twinkle.
struct Crest: View {
    var tier: String
    var size: CGFloat = 72
    var simple: Bool? = nil
    /// A fixed moment of the lights, in seconds: for a still picture of the shine.
    var at: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.snapshotting) private var snap
    @Environment(\.palette) private var palette
    /// The lights play when the crest comes into view and when the pointer comes onto it, for
    /// `liveFor` seconds, then rest on a still moment between two sweeps. They played without end:
    /// a page of crests kept the window drawing 30 times a second, about half of one core on
    /// Champions (found November 25, 2026).
    @State private var live = true
    @State private var wake = 0
    private static let liveFor = 10.0
    /// The still moment: after a sweep, before the next one.
    private static let rest = 3.6

    /// The ring's share of the emblem picture (RING in apple/Art/rank_emblems.py).
    private static let ringInPicture: CGFloat = 0.56
    private static let sweepEvery = 5.0, sweepTakes = 2.0, breathEvery = 3.0
    /// Added light turns a light page white around the emblem, so the glow is weaker there.
    private var glowGain: Double { palette.isLight ? 0.4 : 1 }

    var body: some View {
        let t = TIER_METAL[tier] != nil ? tier : "Iron"
        let small = simple ?? (size < 46)
        // The ring takes more of a small crest, so the mask stays readable.
        let side = (size * (small ? 0.80 : 0.70) / Crest.ringInPicture).rounded()
        let picture = side <= 100 ? "Rank\(t)Small" : "Rank\(t)"
        Group {
            if let at {
                layers(t, picture, side, now: at, aura: true)
            } else if small || reduce || snap {
                layers(t, picture, side, now: nil, aura: !small)
            } else if !live {
                layers(t, picture, side, now: Crest.rest, aura: true)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                    // each rank starts a little later, so a row of crests does not flash as one
                    layers(t, picture, side, now: tl.date.timeIntervalSinceReferenceDate + Double(TIER_ORDER.firstIndex(of: t) ?? 0) * 0.6, aura: true)
                }
            }
        }
        .animation(.easeInOut(duration: 0.8), value: live)
        .onHover { inside in
            if inside, at == nil, !(small || reduce || snap) { live = true; wake += 1 }
        }
        .task(id: wake) {
            guard at == nil, !(small || reduce || snap) else { return }
            try? await Task.sleep(for: .seconds(Crest.liveFor))
            if !Task.isCancelled { live = false }
        }
        .frame(width: side, height: side)
        .frame(width: size, height: (size * 140 / 120).rounded())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tier)
    }

    private static func image(_ name: String) -> some View { Image(name).resizable().interpolation(.high) }

    /// The emblem and its lights at the moment now (in seconds); nil is the still emblem.
    /// From Gold up, CrestFX adds the rank's own lights: behind the emblem (aura, rays), so
    /// the mask is never washed out, and small moving lights in front.
    private func layers(_ t: String, _ picture: String, _ side: CGFloat, now: Double?, aura: Bool) -> some View {
        let wide = (side * CrestFX.reach).rounded()
        let special = aura && CrestFX.color(t) != nil
        let level = now.map { CrestFX.glowLevel(t, $0) } ?? 0.38
        return ZStack {
            if special {
                Canvas { ctx, sz in CrestFX.back(&ctx, sz, tier: t, now: now ?? CrestFX.stillMoment) }
                    .frame(width: wide, height: wide).allowsHitTesting(false)
            }
            Crest.image(picture).frame(width: side, height: side)
            Crest.image("Rank\(t)Glow").blendMode(.plusLighter).opacity(level * glowGain).frame(width: side, height: side)
            if let now {
                let sweep = now.truncatingRemainder(dividingBy: Crest.sweepEvery) / Crest.sweepTakes
                if sweep < 1 {
                    let at = -0.35 + 2.1 * sweep
                    Crest.image("Rank\(t)Gloss")
                        .mask { ZStack { Crest.band(at, 0.16, 0.22); Crest.band(at - 0.07, 0.035, 0.46) } }
                        .blendMode(.plusLighter).frame(width: side, height: side)
                }
                Canvas { ctx, sz in Crest.glints(&ctx, sz, tier: t, beat: now / Crest.breathEvery) }
                    .blendMode(.plusLighter).frame(width: side, height: side)
                if special {
                    Canvas { ctx, sz in CrestFX.front(&ctx, sz, tier: t, now: now) }
                        .blendMode(.plusLighter).opacity(glowGain)
                        .frame(width: wide, height: wide).allowsHitTesting(false)
                }
            }
        }
    }

    /// One band of the sheen, as a mask. The sheen travels down and to the right. centre runs
    /// from before the picture (below 0) to after it (above 1.4); width is the band's softness.
    private static func band(_ centre: Double, _ width: Double, _ power: Double) -> LinearGradient {
        // The gradient line is twice as long as the picture's diagonal run, so a band that
        // is half outside the picture still has room for all its stops.
        let c = (centre / 1.4 + 0.5) / 2, w = width / 1.4 / 2
        let bell: [(Double, Double)] = [(-2, 0), (-1.5, 0.105), (-1, 0.37), (-0.5, 0.78), (0, 1), (0.5, 0.78), (1, 0.37), (1.5, 0.105), (2, 0)]
        return LinearGradient(stops: bell.map { .init(color: .white.opacity($0.1 * power), location: min(1, max(0, c + $0.0 * w))) },
                              startPoint: UnitPoint(x: -0.437, y: -0.550), endPoint: UnitPoint(x: 1.311, y: 1.650))
    }

    /// The four-point glints. beat counts loops; each glint peaks once per loop at its own phase.
    private static func glints(_ ctx: inout GraphicsContext, _ sz: CGSize, tier: String, beat: Double) {
        let r = sz.width * 0.05
        let light = Color(red: 1, green: 0.97, blue: 0.9)
        for glint in RANK_GLINTS[tier] ?? [] {
            let k = pow(max(0, sin(2 * .pi * (beat + glint.phase))), 6) * glint.amp
            if k < 0.02 { continue }
            func blob(_ sx: CGFloat, _ sy: CGFloat, _ alpha: Double) {
                var g = ctx
                g.translateBy(x: glint.x * sz.width, y: glint.y * sz.height)
                g.scaleBy(x: sx, y: sy)
                g.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)),
                       with: .radialGradient(Gradient(colors: [light.opacity(alpha), light.opacity(0)]), center: .zero, startRadius: 0, endRadius: r))
            }
            blob(0.4, 0.4, k); blob(1.1, 0.1, 0.8 * k); blob(0.1, 1.1, 0.8 * k)
        }
    }
}

/// The rank's own lights, from Gold up. Iron, Bronze and Silver have none.
///
/// - Gold: a gold aura, gold sparks rise.
/// - Platinum: a teal aura, three lights circle the ring.
/// - Emerald: a green aura, fireflies drift and blink.
/// - Diamond: an ice aura, ice shards fall, the cracks flash like lightning.
/// - Master: a violet aura with slow rays behind the crown, violet wisps rise.
/// - Grandmaster: a red aura and red eyes that beat like a heart, embers fly up.
/// - Challenger: a constant long radiance (two ray wheels and a wave that spreads out),
///   two comets circle the ring, gold sparks rise.
///
/// Both pictures are drawn on a square that is `reach` times the emblem picture, same centre.
enum CrestFX {
    static let reach: CGFloat = 1.7
    /// The moment a still picture shows (between two heartbeats).
    static let stillMoment = 0.8

    static func color(_ tier: String) -> Color? {
        switch tier {
        case "Gold": return Color(red: 1.0, green: 0.80, blue: 0.36)
        case "Platinum": return Color(red: 0.36, green: 0.90, blue: 0.84)
        case "Emerald": return Color(red: 0.30, green: 0.90, blue: 0.52)
        case "Diamond": return Color(red: 0.62, green: 0.84, blue: 1.0)
        case "Master": return Color(red: 0.72, green: 0.48, blue: 1.0)
        case "Grandmaster": return Color(red: 1.0, green: 0.20, blue: 0.28)
        case "Challenger": return Color(red: 1.0, green: 0.84, blue: 0.45)
        default: return nil
        }
    }

    /// A fixed "random" number from 0 to 1 for light i, use k.
    private static func rnd(_ i: Int, _ k: Int) -> Double {
        let x = sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
    private static func frac(_ x: Double) -> Double { x - x.rounded(.down) }
    private static func wave(_ turns: Double) -> Double { sin(2 * .pi * turns) }

    /// A heartbeat: two beats close together, then a rest. 0 at rest, 1 on the first beat.
    static func heartbeat(_ now: Double) -> Double {
        let p = frac(now / 1.6)
        func beat(_ at: Double) -> Double { exp(-pow((p - at) / 0.07, 2)) }
        return min(1, beat(0) + beat(1) + 0.6 * beat(0.22))
    }

    /// How bright the emblem's own glow map is (gems, eyes, cracks).
    static func glowLevel(_ tier: String, _ now: Double) -> Double {
        switch tier {
        case "Diamond":
            // a short burst of lightning, then calm
            if frac(now / 3.7) < 0.16 { return 0.35 + 0.9 * rnd(Int(now * 16) % 9973, 3) }
            return 0.38 + 0.30 * wave(now / 3)
        case "Grandmaster": return 0.30 + 0.70 * heartbeat(now)
        case "Challenger": return 0.55 + 0.08 * wave(now / 6)
        default: return 0.38 + 0.30 * wave(now / 3)
        }
    }

    // MARK: Behind the emblem

    static func back(_ ctx: inout GraphicsContext, _ sz: CGSize, tier: String, now: Double) {
        guard let color = color(tier) else { return }
        let c = CGPoint(x: sz.width / 2, y: sz.height / 2), u = Double(sz.width / reach)
        var level = 0.26 + 0.12 * wave(now / 3), radius = 0.56
        switch tier {
        case "Diamond": level = 0.30 + 0.10 * wave(now / 4); radius = 0.62
        case "Master": level = 0.32 + 0.10 * wave(now / 3.5); radius = 0.64
        case "Grandmaster": level = 0.22 + 0.30 * heartbeat(now); radius = 0.60
        case "Challenger": level = 0.46 + 0.04 * wave(now / 6); radius = 0.84
        default: break
        }
        let r = radius * u
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                 with: .radialGradient(Gradient(stops: [.init(color: color.opacity(level), location: 0), .init(color: color.opacity(level * 0.85), location: 0.5),
                                                        .init(color: color.opacity(level * 0.35), location: 0.75), .init(color: color.opacity(0), location: 1)]),
                                       center: c, startRadius: 0, endRadius: r))

        /// A wheel of rays that start behind the ring. Each ray grows and shrinks slowly.
        func rays(_ n: Int, turnEvery: Double, length: Double, width: Double, alpha: Double, shift: Double) {
            let r0 = 0.24 * u
            for i in 0..<n {
                let a = 2 * .pi * (Double(i) / Double(n) + now / turnEvery + shift)
                let r1 = length * u * (0.82 + 0.18 * wave(now / 5 + Double(i) * 0.37))
                func pt(_ ang: Double, _ rad: Double) -> CGPoint { CGPoint(x: c.x + sin(ang) * rad, y: c.y - cos(ang) * rad) }
                var p = Path(); p.move(to: pt(a - width, r0)); p.addLine(to: pt(a, r1)); p.addLine(to: pt(a + width, r0)); p.closeSubpath()
                ctx.fill(p, with: .radialGradient(Gradient(colors: [color.opacity(alpha), color.opacity(0)]), center: c, startRadius: r0, endRadius: r1))
            }
        }
        if tier == "Master" { rays(12, turnEvery: 48, length: 0.66, width: 0.07, alpha: 0.20, shift: 0) }
        if tier == "Challenger" {
            rays(16, turnEvery: 70, length: 0.84, width: 0.05, alpha: 0.30, shift: 0)
            rays(16, turnEvery: -110, length: 0.70, width: 0.035, alpha: 0.20, shift: 0.031)
            // a wave of light that leaves the ring and fades
            let p = frac(now / 4), wr = (0.30 + 0.50 * p) * u
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - wr, y: c.y - wr, width: 2 * wr, height: 2 * wr)),
                       with: .color(Color(red: 1, green: 0.95, blue: 0.80).opacity(0.35 * (1 - p) * (1 - p))), lineWidth: 0.02 * u * (1 + p))
        }
    }

    // MARK: In front of the emblem (added light)

    static func front(_ ctx: inout GraphicsContext, _ sz: CGSize, tier: String, now: Double) {
        guard let color = color(tier) else { return }
        let c = CGPoint(x: sz.width / 2, y: sz.height / 2), u = Double(sz.width / reach)
        let white = Color(red: 1, green: 0.98, blue: 0.92)

        func blob(_ x: Double, _ y: Double, _ r: Double, _ col: Color, _ alpha: Double, sx: Double = 1, sy: Double = 1) {
            if alpha < 0.02 || r <= 0 { return }
            var g = ctx
            g.translateBy(x: c.x + x * u, y: c.y + y * u)
            g.scaleBy(x: sx, y: sy)
            let rr = r * u
            g.fill(Path(ellipseIn: CGRect(x: -rr, y: -rr, width: 2 * rr, height: 2 * rr)),
                   with: .radialGradient(Gradient(colors: [col.opacity(min(1, alpha)), col.opacity(0)]), center: .zero, startRadius: 0, endRadius: rr))
        }
        /// A small four-point star.
        func spark(_ x: Double, _ y: Double, _ r: Double, _ col: Color, _ alpha: Double) {
            blob(x, y, r * 0.9, col, alpha)
            blob(x, y, r * 0.4, white, alpha)
            blob(x, y, r * 2.2, col, alpha * 0.8, sy: 0.12)
            blob(x, y, r * 2.2, col, alpha * 0.8, sx: 0.12)
        }
        /// Lights that travel one way and fade in and out. dy below 0 is up.
        func stream(_ n: Int, seed: Int, slow: Double, fast: Double, spread: Double, from: Double, dy: Double, sway: Double,
                    draw: (Int, Double, Double, Double) -> Void) {
            for j in 0..<n {
                let i = j + seed
                let t = frac(now / (fast + (slow - fast) * rnd(i, 1)) + rnd(i, 2))
                let x = (rnd(i, 3) - 0.5) * spread + sway * wave(t * 1.5 + rnd(i, 4))
                draw(i, x, from + dy * t, sin(.pi * t))
            }
        }
        /// A light that circles the ring with a tail behind it.
        func comet(turnEvery: Double, shift: Double, tail: Int, size: Double, col: Color) {
            for j in 0..<tail {
                let k = Double(j) / Double(tail)
                let a = 2 * .pi * (now / turnEvery + shift) - (turnEvery > 0 ? 1 : -1) * Double(j) * 0.04
                blob(sin(a) * 0.285, -cos(a) * 0.285, size * (1 - 0.6 * k), j == 0 ? white : col, (1 - k) * (1 - k) * 0.85)
            }
        }

        switch tier {
        case "Gold":
            stream(9, seed: 0, slow: 6, fast: 3.5, spread: 0.80, from: 0.36, dy: -0.80, sway: 0.03) { i, x, y, a in
                spark(x, y, 0.012 + 0.012 * rnd(i, 5), color, 0.9 * a)
            }
        case "Platinum":
            for k in 0..<3 { comet(turnEvery: 8, shift: Double(k) / 3, tail: 10, size: 0.018, col: color) }
            stream(6, seed: 20, slow: 8, fast: 5, spread: 0.70, from: 0.34, dy: -0.70, sway: 0.02) { i, x, y, a in
                blob(x, y, 0.016 + 0.01 * rnd(i, 5), color, 0.5 * a)
            }
        case "Emerald":
            for i in 0..<10 {
                let x = (rnd(i, 3) - 0.5) * 0.90 + 0.06 * wave(now / (4 + 3 * rnd(i, 1)) + rnd(i, 2))
                let y = (rnd(i, 4) - 0.5) * 0.80 + 0.05 * wave(now / (5 + 3 * rnd(i, 5)) + rnd(i, 6))
                let blink = pow(max(0, wave(now / (2.2 + 2 * rnd(i, 7)) + rnd(i, 8))), 2)
                blob(x, y, 0.022, color, 0.8 * blink)
                blob(x, y, 0.007, white, blink)
            }
        case "Diamond":
            stream(12, seed: 40, slow: 7, fast: 4, spread: 1.0, from: -0.42, dy: 0.84, sway: 0.025) { i, x, y, a in
                let twinkle = 0.5 + 0.5 * wave(now * 1.7 + rnd(i, 6))
                spark(x, y, 0.009 + 0.010 * rnd(i, 5), color, a * twinkle)
            }
        case "Master":
            stream(8, seed: 60, slow: 7, fast: 4.5, spread: 0.85, from: 0.40, dy: -0.85, sway: 0.05) { i, x, y, a in
                blob(x, y, 0.030 + 0.022 * rnd(i, 5), color, 0.5 * a)
            }
            stream(5, seed: 80, slow: 5, fast: 3, spread: 0.50, from: -0.10, dy: -0.38, sway: 0.02) { i, x, y, a in
                spark(x, y, 0.010, Color(red: 1, green: 0.86, blue: 0.5), 0.8 * a)
            }
        case "Grandmaster":
            stream(14, seed: 100, slow: 3.2, fast: 1.8, spread: 0.85, from: 0.38, dy: -0.90, sway: 0.04) { i, x, y, a in
                let flicker = 0.6 + 0.4 * wave(now * 5 + rnd(i, 6))
                let ember = rnd(i, 7) < 0.4 ? Color(red: 1, green: 0.55, blue: 0.2) : color
                blob(x, y, 0.008 + 0.009 * rnd(i, 5), ember, a * flicker)
            }
        case "Challenger":
            comet(turnEvery: 6, shift: 0, tail: 14, size: 0.022, col: color)
            comet(turnEvery: -6, shift: 0.5, tail: 14, size: 0.022, col: color)
            stream(12, seed: 120, slow: 7, fast: 4, spread: 1.15, from: 0.50, dy: -1.05, sway: 0.03) { i, x, y, a in
                spark(x, y, 0.010 + 0.012 * rnd(i, 5), color, 0.85 * a)
            }
        default: break
        }
    }
}

/// The weekly streak flame: it grows with the streak; 0 is an unlit outline.
struct Flame: View {
    var weeks: Int
    var base: CGFloat = 22
    @State var flicker = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var scale: CGFloat { weeks <= 0 ? 0.85 : weeks < 3 ? 0.9 : weeks < 6 ? 1.05 : weeks < 12 ? 1.2 : 1.35 }

    var body: some View {
        let w = (base * scale).rounded(), h = (base * scale * 1.25).rounded()
        Canvas { ctx, sz in
            ctx.scaleBy(x: sz.width / 32, y: sz.height / 40)
            let outer = SVGPath.path("M16 2 C20 10 28 14 28 25 C28 33 22.5 38 16 38 C9.5 38 4 33 4 25 C4 18 9 15 10 9 C12 13 13 15 14.5 16 C15 11 14 6 16 2 Z")
            if weeks <= 0 { ctx.stroke(outer, with: .color(Color(hex: "#5E667B")), lineWidth: 1.5); return }
            let o: [Gradient.Stop] = [.init(color: Color(hex: "#FFE9AE"), location: 0), .init(color: Color(hex: "#E2A04C"), location: 0.55), .init(color: Color(hex: "#A9502A"), location: 1)]
            if weeks >= 12 {
                let blaze = SVGPath.path("M24 6 C26 11 30 13 29.5 18 C29 21 27 22 25.5 21.5 C27 17 24 12 24 6 Z")
                var g = ctx; g.opacity = 0.85; g.fill(blaze, with: boxLinear(o, blaze))
            }
            ctx.fill(outer, with: boxLinear(o, outer))
            let inner = SVGPath.path("M16 18 C18.5 22 22 24 22 28.5 C22 32 19.4 34.5 16 34.5 C12.6 34.5 10 32 10 28.5 C10 25 12.5 23.5 13.5 20.5 C14.5 22.5 15.2 23 15.6 23.5 C16 21.5 15.6 20 16 18 Z")
            ctx.fill(inner, with: boxLinear([.init(color: Color(hex: "#FFF8E2"), location: 0), .init(color: Color(hex: "#F0C46E"), location: 1)], inner))
        }
        .frame(width: w, height: h)
        .scaleEffect(x: flicker ? 0.97 : 1, y: flicker ? 1.04 : 1, anchor: UnitPoint(x: 0.5, y: 0.9))
        .onAppear {
            guard weeks > 0, !reduce else { return }
            // A few breaths when it comes into view, then it rests (an odd count ends where the
            // state is, so it never jumps). It flickered without end: the window drew 60 to 120
            // times a second for it, about a third of one core on Today (found November 25, 2026).
            withAnimation(.easeInOut(duration: 1.6).repeatCount(5, autoreverses: true)) { flicker = true }
        }
        .accessibilityHidden(true)
    }
}

/// The diamond marks under a crest (marks in art.js).
struct Marks: View {
    var on: Int
    var total: Int = 4
    var large = false
    /// How full the next mark is, 0 to 1 (rank revamp): a mark is about an hour and a half of
    /// work, so the next one fills from its center while you play.
    var partial: Double = 0
    @Environment(\.palette) private var p
    var body: some View {
        let side: CGFloat = large ? 13 : 9
        let fill = min(1, max(0, partial))
        HStack(spacing: large ? 11 : 7) {
            ForEach(0..<max(0, total), id: \.self) { i in
                let lit = i < on
                let growing = i == on && fill > 0.02
                Rectangle()
                    .fill(lit ? AnyShapeStyle(LinearGradient(colors: [p.goldTop, p.gold.color, p.goldBottom], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.clear))
                    .frame(width: side, height: side)
                    .overlay {
                        if growing {
                            Rectangle().fill(p.gold.color(0.75)).frame(width: side * fill, height: side * fill)
                        }
                    }
                    .overlay(Rectangle().strokeBorder(lit ? p.goldHi.color : p.gold.color(0.55), lineWidth: 1))
                    .shadow(color: lit ? p.goldHi.color(0.55) : .clear, radius: 4)
                    .rotationEffect(.degrees(45))
            }
        }
        .padding(.horizontal, 2)
        .accessibilityLabel(fill > 0.02 && on < total ? "\(on) of \(total) marks, next mark \(Int((fill * 100).rounded())) percent" : "\(on) of \(total) marks")
    }
}

/// Shield pips: free days that keep the daily streak.
struct ShieldPips: View {
    var available: Int
    var max: Int = 3
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max, id: \.self) { i in
                SVGShape(d: "M7 1 L13 3 V8 C13 11.5 10.5 14 7 15 C3.5 14 1 11.5 1 8 V3 Z", viewBox: CGSize(width: 14, height: 16))
                    .fill(i < available ? p.hex.color : p.hex.color(0.25))
                    .frame(width: 14, height: 16)
                    .shadow(color: i < available ? p.hex.color(0.5) : .clear, radius: 3)
            }
        }
        .accessibilityLabel("\(available) of \(max) shields")
    }
}

/// An SVG path as a SwiftUI shape, scaled from its viewBox to the frame.
struct SVGShape: Shape {
    var d: String
    var viewBox: CGSize
    func path(in rect: CGRect) -> Path {
        SVGPath.path(d).applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / viewBox.width, y: rect.height / viewBox.height))
    }
}

/// The app's logo (apple/Art/logo.py; Will's design, November 23, 2026): a four-point star in a
/// ring broken at the four compass points, with a bead in each break. Full: also the small points
/// and dots on the diagonals (30 points and up); small: ring, beads and a wider star. Flat theme
/// golds, so it follows the season; the star's points are lit half and half, like a compass rose.
struct LogoMark: View {
    var size: CGFloat = 32
    var full = true
    @Environment(\.palette) private var p

    /// logo.py's GEO, in its 1000 box around (500, 500).
    private struct Geo {
        var ring, thick, bead, clear, tip, waist: CGFloat
        var shard: [CGFloat]   // inner radius, middle radius, half width, tip radius (empty: none)
        var dot: [CGFloat]     // distance from the center, radius (empty: none)
    }
    private static let fullGeo = Geo(ring: 380, thick: 60, bead: 40, clear: 30, tip: 302, waist: 78,
                                     shard: [146, 184, 26, 244], dot: [286, 22])
    private static let smallGeo = Geo(ring: 372, thick: 96, bead: 60, clear: 46, tip: 296, waist: 112,
                                      shard: [], dot: [])

    var body: some View {
        let gold = p.gold.color, hi = p.goldHi.color
        let g = full ? Self.fullGeo : Self.smallGeo
        Canvas { ctx, sz in
            let k = min(sz.width, sz.height) / 1000
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            func at(_ r: CGFloat, _ degrees: CGFloat) -> CGPoint {
                let a = degrees * .pi / 180
                return CGPoint(x: c.x + r * k * cos(a), y: c.y + r * k * sin(a))
            }
            func tri(_ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint) -> Path {
                var t = Path()
                t.move(to: p1); t.addLine(to: p2); t.addLine(to: p3); t.closeSubpath()
                return t
            }
            func disc(_ m: CGPoint, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: m.x - r * k, y: m.y - r * k, width: 2 * r * k, height: 2 * r * k))
            }
            let gap = (g.bead + g.clear) / g.ring * 180 / .pi   // half of each break, in degrees
            for i in 0..<4 {
                let a = CGFloat(i) * 90
                var arc = Path()
                arc.addArc(center: c, radius: g.ring * k, startAngle: .degrees(Double(a + gap)),
                           endAngle: .degrees(Double(a + 90 - gap)), clockwise: false)
                ctx.stroke(arc, with: .color(gold), style: StrokeStyle(lineWidth: g.thick * k, lineCap: .butt))
                ctx.fill(disc(at(g.ring, a), g.bead), with: .color(gold))
                let d = a + 45   // the diagonal after this compass point
                if g.dot.count == 2 {
                    ctx.fill(disc(at(g.dot[0], d), g.dot[1]), with: .color(gold))
                }
                if g.shard.count == 4 {
                    let u = CGPoint(x: cos(d * .pi / 180), y: sin(d * .pi / 180))
                    let base = at(g.shard[0], d), mid = at(g.shard[1], d), tip = at(g.shard[3], d)
                    let w = g.shard[2] * k
                    let left = CGPoint(x: mid.x + u.y * w, y: mid.y - u.x * w)
                    let right = CGPoint(x: mid.x - u.y * w, y: mid.y + u.x * w)
                    ctx.fill(tri(base, left, tip), with: .color(hi))
                    ctx.fill(tri(base, tip, right), with: .color(gold))
                }
            }
            for i in 0..<4 {   // north, east, south, west: seen from the center, the left half is lit
                let a = CGFloat(i) * 90 - 90
                let tip = at(g.tip, a)
                ctx.fill(tri(c, at(g.waist, a - 45), tip), with: .color(hi))
                ctx.fill(tri(c, tip, at(g.waist, a + 45)), with: .color(gold))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The Ember: a cut flame-crystal, the reward currency's mark. Fixed colors in every season.
struct EmberGem: View {
    var size: CGFloat = 16
    var large: Bool? = nil

    private static let FLAME = "M33.5 3 C35.5 11 42.5 15.5 46.5 23.5 C50.5 31.5 50 41.5 45 49 C41 55.5 36.5 58.5 32 58.5 C27 58.5 21.5 55.5 18.5 50 C14.5 43 14.5 34 18.5 27 C20.5 31 23 33 26 34 C24 26 26.5 16 33.5 3 Z"
    private static let CORE = "M32 30 C35 36 39.5 40 39.5 46 C39.5 51.5 36 54.5 32 54.5 C28 54.5 24.5 51.5 24.5 46 C24.5 41 28.5 37 32 30 Z"

    var body: some View {
        let big = large ?? (size >= 28)
        Canvas { ctx, sz in
            ctx.scaleBy(x: sz.width / 64, y: sz.height / 64)
            let flame = SVGPath.path(EmberGem.FLAME)
            let deep: [Gradient.Stop] = [.init(color: Color(hex: "#E2541A"), location: 0), .init(color: Color(hex: "#8F2108"), location: 1)]
            let warm: [Gradient.Stop] = [.init(color: Color(hex: "#FFB02E"), location: 0), .init(color: Color(hex: "#F0620F"), location: 1)]
            let core: [Gradient.Stop] = [.init(color: Color(hex: "#FFFBEA"), location: 0), .init(color: Color(hex: "#FFE17A"), location: 0.45), .init(color: Color(hex: "#FFB02E", 0), location: 1)]
            var g = ctx
            g.clip(to: flame)
            if big {
                let tl = SVGPath.path("M33.5 0 L13 22 L32 37 Z"), tr = SVGPath.path("M33.5 0 L53 22 L32 37 Z")
                g.fill(tl, with: boxLinear([.init(color: Color(hex: "#FFD166"), location: 0), .init(color: Color(hex: "#F28A12"), location: 1)], tl, x2: 1, y2: 1))
                g.fill(tr, with: boxLinear([.init(color: Color(hex: "#FFE9A8"), location: 0), .init(color: Color(hex: "#FFB627"), location: 1)], tr, x1: 1, y1: 0, x2: 0, y2: 1))
                let bl = SVGPath.path("M13 22 L13 62 L32 62 L32 37 Z"), br = SVGPath.path("M53 22 L53 62 L32 62 L32 37 Z")
                g.fill(bl, with: boxLinear(deep, bl))
                g.fill(br, with: boxLinear(warm, br, x2: 1, y2: 1))
                let c = SVGPath.path(EmberGem.CORE)
                g.fill(c, with: boxRadial(core, c, cx: 0.5, cy: 0.62, r: 0.55))
                var l = g; l.opacity = 0.45
                l.stroke(SVGPath.path("M32 37 L33.5 0 M32 37 L13 22 M32 37 L53 22 M32 37 V62"), with: .color(Color(hex: "#FFF3CF")), lineWidth: 0.7)
            } else {
                let all = Path(CGRect(x: 0, y: 0, width: 64, height: 64))
                g.fill(all, with: boxLinear(warm, all, x2: 1, y2: 1))
                var d = g; d.opacity = 0.85
                let left = Path(CGRect(x: 0, y: 0, width: 32, height: 64))
                d.fill(left, with: boxLinear(deep, left))
                let c = SVGPath.path(EmberGem.CORE)
                g.fill(c, with: boxRadial(core, c, cx: 0.5, cy: 0.62, r: 0.55))
            }
            ctx.stroke(flame, with: .color(Color(hex: big ? "#6E1C08" : "#7A1F0A")), style: StrokeStyle(lineWidth: big ? 1.8 : 3, lineJoin: .round))
            if big {
                ctx.fill(SVGPath.path("M29 12.5 C25.2 18.5 23.6 25 24.6 31.5 C25.6 25.5 26.9 19.5 29 12.5 Z"), with: .color(Color(hex: "#FFFDF3", 0.95)))
            } else {
                var h = ctx; h.opacity = 0.9
                h.stroke(SVGPath.path("M27.5 17 C25.5 22 24.5 26 25.5 30"), with: .color(Color(hex: "#FFF8E1")), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The faint art deco sunburst behind full-screen moments.
struct Rays: View {
    var count = 48
    var alpha: Double = 0.07
    var body: some View {
        Canvas { ctx, sz in
            let side = max(sz.width, sz.height)
            let s = side / 1000
            ctx.translateBy(x: sz.width / 2, y: sz.height / 2)
            ctx.scaleBy(x: s, y: s)
            var lines = Path()
            for i in 0..<count {
                let a = Double(i) / Double(count) * .pi * 2
                lines.move(to: .zero); lines.addLine(to: CGPoint(x: cos(a) * 900, y: sin(a) * 900))
            }
            ctx.stroke(lines, with: .color(Color(hex: "#C8AA6E", alpha)), lineWidth: 1 / s)
            for r in [250.0, 330, 420] {
                ctx.stroke(Path(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)), with: .color(Color(hex: "#C8AA6E", alpha + 0.01)), lineWidth: 1 / s)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
