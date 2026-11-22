// The game art of static/js/art.js and gem.js, drawn with the same paths: rank crests,
// marks, the streak flame, shield pips, the Ember gem and the art deco rays.
// No Riot assets: every shape is the app's own.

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

private let SHAPES = [
    "hex": "M60 18 L104 43 L104 97 L60 122 L16 97 L16 43 Z",
    "shield": "M60 16 L100 28 L98 72 C96 97 82 112 60 124 C38 112 24 97 22 72 L20 28 Z",
    "oct": "M40 22 L80 22 L106 48 L106 92 L80 118 L40 118 L14 92 L14 48 Z",
    "emerald": "M44 14 L76 14 L94 32 L94 108 L76 126 L44 126 L26 108 L26 32 Z",
    "diamond": "M60 10 L106 70 L60 130 L14 70 Z",
]
private let TIER_SHAPE = ["Iron": "hex", "Bronze": "hex", "Silver": "shield", "Gold": "shield", "Platinum": "oct", "Emerald": "emerald",
                          "Diamond": "diamond", "Master": "shield", "Grandmaster": "shield", "Challenger": "shield"]

func crestShape(_ tier: String) -> String { SHAPES[TIER_SHAPE[tier] ?? "hex"] ?? SHAPES["hex"]! }

/// A rank crest. size is the width in points; the height follows (120:140).
struct Crest: View {
    var tier: String
    var size: CGFloat = 72
    var simple: Bool? = nil

    var body: some View {
        Canvas { ctx, sz in Crest.draw(&ctx, sz, tier: tier, small: simple ?? (size < 46)) }
            .frame(width: size, height: (size * 140 / 120).rounded())
            .accessibilityLabel(tier)
    }

    static func draw(_ ctx: inout GraphicsContext, _ sz: CGSize, tier tierIn: String, small: Bool) {
        let t = TIER_METAL[tierIn] != nil ? tierIn : "Iron"
        let m = TIER_METAL[t]!
        let idx = TIER_ORDER.firstIndex(of: t) ?? 0
        let s = min(sz.width / 132, sz.height / 152)
        ctx.translateBy(x: (sz.width - 132 * s) / 2, y: (sz.height - 152 * s) / 2)
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: 6, y: 6)
        let metalStops: [Gradient.Stop] = [.init(color: m.hi.color, location: 0), .init(color: m.mid.color, location: 0.45), .init(color: m.lo.color, location: 1)]
        func metal(_ p: Path) -> GraphicsContext.Shading { boxLinear(metalStops, p, x2: 0.35, y2: 1) }
        func fill(_ d: String, _ transform: CGAffineTransform = .identity) {
            let p = SVGPath.path(d).applying(transform)
            ctx.fill(p, with: metal(p))
        }
        let c = CGPoint(x: 60, y: 70)
        if t == "Challenger" && !small {
            for i in 0..<20 {
                let a = Double(i) / 20 * .pi * 2, w = i % 2 == 1 ? 0.07 : 0.11
                let r1 = 44.0, r2 = i % 2 == 1 ? 64.0 : 72.0
                func pt(_ ang: Double, _ r: Double) -> CGPoint { CGPoint(x: 60 + sin(ang) * r, y: 70 - cos(ang) * r) }
                var p = Path(); p.move(to: pt(a - w, r1)); p.addLine(to: pt(a, r2)); p.addLine(to: pt(a + w, r1)); p.closeSubpath()
                var g = ctx; g.opacity = 0.9; g.fill(p, with: metal(p))
            }
        }
        if idx >= 3 && !small {
            let wingPaths = idx >= 6
                ? ["M18 46 L0 40 L6 50 L18 52 Z", "M18 58 L-2 56 L5 66 L18 66 Z", "M19 70 L4 72 L10 80 L21 79 Z"]
                : ["M19 50 L4 47 L9 55 L19 56 Z", "M19 62 L2 62 L8 70 L20 69 Z"]
            let mirror = CGAffineTransform(translationX: 120, y: 0).scaledBy(x: -1, y: 1)
            for d in wingPaths { fill(d); fill(d, mirror) }
        }
        if t == "Diamond" && !small { fill("M60 0 L66 12 L54 12 Z M60 140 L66 128 L54 128 Z") }
        if t == "Emerald" && !small { fill("M60 2 L70 14 L50 14 Z") }
        if t == "Bronze" && !small { fill("M50 14 L60 6 L70 14 Z") }
        if t == "Grandmaster" && !small { fill("M23 44 L-4 26 L18 60 Z"); fill("M97 44 L124 26 L102 60 Z") }

        let shape = SVGPath.path(crestShape(t))
        ctx.fill(shape, with: metal(shape))
        ctx.stroke(shape, with: .color(m.lo.color), lineWidth: 1.2)
        var rim = ctx; rim.opacity = 0.7
        rim.stroke(shape.scaled(0.92, about: c), with: .color(m.hi.color), lineWidth: 1 * 0.92)
        let panel = shape.scaled(0.74, about: c)
        ctx.fill(panel, with: boxLinear([.init(color: Color(hex: "#1D2944"), location: 0), .init(color: Color(hex: "#0B111F"), location: 1)], panel))
        ctx.stroke(panel, with: .color(m.lo.color), lineWidth: 1.6 * 0.74)
        if !small && idx >= 2 {
            var g = ctx; g.opacity = 0.35
            g.stroke(SVGPath.path("M60 34 V54 M60 86 V106 M48 40 L56 52 M72 40 L64 52 M48 100 L56 88 M72 100 L64 88"), with: .color(m.mid.color), lineWidth: 1)
        }
        if t == "Platinum" && !small {
            var g = ctx; g.opacity = 0.55
            g.stroke(SVGPath.path("M60 38 L65 60 L88 54 L68 70 L88 86 L65 80 L60 102 L55 80 L32 86 L52 70 L32 54 L55 60 Z"), with: .color(m.hi.color), lineWidth: 1)
        }
        if idx >= 7 {
            let d = t == "Master" ? "M38 26 L40 6 L50 16 L60 0 L70 16 L80 6 L82 26 Z"
                : "M32 27 L30 8 L41 18 L46 3 L54 15 L60 -2 L66 15 L74 3 L79 18 L90 8 L88 27 Z"
            let p = SVGPath.path(d)
            ctx.fill(p, with: metal(p))
            ctx.stroke(p, with: .color(m.lo.color), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
        }
        let gem = SVGPath.path(t == "Emerald" ? "M52 52 L68 52 L74 58 L74 82 L68 88 L52 88 L46 82 L46 58 Z" : "M60 48 L75 70 L60 92 L45 70 Z")
        ctx.fill(gem, with: boxRadial([.init(color: .white.opacity(0.95), location: 0), .init(color: m.gem0.color, location: 0.25),
                                       .init(color: m.gem1.color, location: 1)], gem, cx: 0.38, cy: 0.3, r: 0.9))
        ctx.stroke(gem, with: .color(m.hi.color), lineWidth: 1)
        if !small {
            var g = ctx; g.opacity = t == "Emerald" ? 0.35 : 0.38
            g.stroke(SVGPath.path(t == "Emerald" ? "M52 58 L68 58 M52 82 L68 82 M46 70 L74 70" : "M45 70 L75 70 M60 48 L54 70 L60 92 L66 70 Z"),
                     with: .color(.white), lineWidth: 0.8)
        }
        if t == "Challenger" {
            let core = Path(ellipseIn: CGRect(x: 53, y: 63, width: 14, height: 14))
            ctx.fill(core, with: .radialGradient(Gradient(stops: [.init(color: Color(hex: "#F2FEFF"), location: 0), .init(color: Color(hex: "#74D7EA"), location: 0.5),
                                                                 .init(color: Color(hex: "#74D7EA", 0), location: 1)]), center: c, startRadius: 0, endRadius: 7))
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
