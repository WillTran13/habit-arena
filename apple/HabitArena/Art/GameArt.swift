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
                lit(t, picture, at)
            } else if small || reduce || snap {
                ZStack { Crest.image(picture); Crest.image("Rank\(t)Glow").blendMode(.plusLighter).opacity(0.38 * glowGain) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                    // each rank starts a little later, so a row of crests does not flash as one
                    lit(t, picture, tl.date.timeIntervalSinceReferenceDate + Double(TIER_ORDER.firstIndex(of: t) ?? 0) * 0.6)
                }
            }
        }
        .frame(width: side, height: side)
        .frame(width: size, height: (size * 140 / 120).rounded())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tier)
    }

    private static func image(_ name: String) -> some View { Image(name).resizable().interpolation(.high) }

    /// The emblem with its three lights, at the moment now (in seconds).
    private func lit(_ t: String, _ picture: String, _ now: Double) -> some View {
        let sweep = now.truncatingRemainder(dividingBy: Crest.sweepEvery) / Crest.sweepTakes
        let at = -0.35 + 2.1 * sweep
        return ZStack {
            Crest.image(picture)
            Crest.image("Rank\(t)Glow").blendMode(.plusLighter).opacity((0.38 + 0.30 * sin(2 * .pi * now / Crest.breathEvery)) * glowGain)
            if sweep < 1 {
                Crest.image("Rank\(t)Gloss")
                    .mask { ZStack { Crest.band(at, 0.16, 0.22); Crest.band(at - 0.07, 0.035, 0.46) } }
                    .blendMode(.plusLighter)
            }
            Canvas { ctx, sz in Crest.glints(&ctx, sz, tier: t, beat: now / Crest.breathEvery) }
                .blendMode(.plusLighter)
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
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { flicker = true }
        }
        .accessibilityHidden(true)
    }
}

/// The diamond marks under a crest (marks in art.js).
struct Marks: View {
    var on: Int
    var total: Int = 4
    var large = false
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: large ? 11 : 7) {
            ForEach(0..<max(0, total), id: \.self) { i in
                let lit = i < on
                Rectangle()
                    .fill(lit ? AnyShapeStyle(LinearGradient(colors: [p.goldTop, p.gold.color, p.goldBottom], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.clear))
                    .frame(width: large ? 13 : 9, height: large ? 13 : 9)
                    .overlay(Rectangle().strokeBorder(lit ? p.goldHi.color : p.gold.color(0.55), lineWidth: 1))
                    .shadow(color: lit ? p.goldHi.color(0.55) : .clear, radius: 4)
                    .rotationEffect(.degrees(45))
            }
        }
        .padding(.horizontal, 2)
        .accessibilityLabel("\(on) of \(total) marks")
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
