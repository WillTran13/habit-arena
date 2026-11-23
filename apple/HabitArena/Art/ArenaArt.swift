// The match screen's art (UI passes U3 and U3b, November 22, 2026), from static/js/art.js
// and app.css: League's rule, gold metal frames the information and the Champion's own
// magic IS the information. The dial: a gold frame with a dark channel; the magic flows
// clockwise with a bright head and a smoky trail; the win diamond sits where the match
// starts to count; 4 gems light up as the magic passes them. Below it, 4 stages: one
// Hextech crystal grows into a crowned cluster, each with its own glow, building to the 4th.

import SwiftUI

let A_CREAM = RGB(hex: "#F0E6D2"), A_GOLD = RGB(hex: "#C8AA6E"), A_GOLD_LO = RGB(hex: "#785A28")
let A_GOLD_DK = RGB(hex: "#463714"), A_GREY = RGB(hex: "#A09B8C"), A_VOID = RGB(hex: "#010A13")

/// stageStates() in art.js: done, charging (with fill 0...1), or locked.
enum StageState: Equatable { case done, charge, lock }
func stageStates(_ progress: Double) -> [StageState] {
    let p = max(0, min(1, progress))
    return (0..<4).map { i in
        let f = p * 4 - Double(i)
        if p >= 1 || f >= 1 { return .done }
        if f >= 0 { return .charge }
        return .lock
    }
}

// MARK: - The stage crystals

enum StageIconArt {
    /// One quartz point: a light facet, a shade facet, and the edges.
    static func shard(_ cx: Double, _ top: Double, _ base: Double, _ w: Double, _ lean: Double = 0) -> (f1: Path, f2: Path, line: Path) {
        let sh = top + w * 1.15
        var f1 = Path(), f2 = Path(), line = Path()
        f1.move(to: CGPoint(x: cx, y: top)); f1.addLine(to: CGPoint(x: cx - w, y: sh)); f1.addLine(to: CGPoint(x: cx - w, y: base)); f1.addLine(to: CGPoint(x: cx, y: base)); f1.closeSubpath()
        f2.move(to: CGPoint(x: cx, y: top)); f2.addLine(to: CGPoint(x: cx + w, y: sh)); f2.addLine(to: CGPoint(x: cx + w, y: base)); f2.addLine(to: CGPoint(x: cx, y: base)); f2.closeSubpath()
        line.move(to: CGPoint(x: cx - w, y: base)); line.addLine(to: CGPoint(x: cx - w, y: sh)); line.addLine(to: CGPoint(x: cx, y: top))
        line.addLine(to: CGPoint(x: cx + w, y: sh)); line.addLine(to: CGPoint(x: cx + w, y: base))
        line.move(to: CGPoint(x: cx, y: top)); line.addLine(to: CGPoint(x: cx, y: base))
        line.move(to: CGPoint(x: cx - w, y: sh)); line.addLine(to: CGPoint(x: cx, y: sh + w * 0.5)); line.addLine(to: CGPoint(x: cx + w, y: sh))
        if lean != 0 {
            let c = CGPoint(x: cx, y: base)
            return (f1.rotated(lean, about: c), f2.rotated(lean, about: c), line.rotated(lean, about: c))
        }
        return (f1, f2, line)
    }

    static func spark(_ x: Double, _ y: Double, _ r: Double) -> Path {
        var p = Path()
        let pts = [(x, y - r), (x + r * 0.3, y - r * 0.3), (x + r, y), (x + r * 0.3, y + r * 0.3), (x, y + r), (x - r * 0.3, y + r * 0.3), (x - r, y), (x - r * 0.3, y - r * 0.3)]
        p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        p.closeSubpath()
        return p
    }

    struct Parts {
        var shards: [(f1: Path, f2: Path, line: Path)] = []
        var lines: [Path] = []
        var sparks: [Path] = []
        var halo: Path? = nil
        var base: Path? = nil
    }

    static func parts(_ i: Int) -> Parts {
        func ground(_ x1: Double, _ x2: Double) -> Path { var p = Path(); p.move(to: CGPoint(x: x1, y: 34)); p.addLine(to: CGPoint(x: x2, y: 34)); return p }
        var o = Parts()
        switch i {
        case 0:
            o.shards = [shard(20, 10, 33, 5.6)]; o.lines = [ground(12, 28)]
        case 1:
            o.shards = [shard(13.5, 19, 33, 3.6, -16), shard(21, 7, 33, 5.2)]; o.lines = [ground(8, 30)]
        case 2:
            o.shards = [shard(11, 18, 33, 3.6, -20), shard(29, 18, 33, 3.6, 20), shard(20, 4, 33, 5.6)]
            o.lines = [ground(5, 35)]; o.sparks = [spark(32, 8, 2.2)]
        default:
            o.halo = SVGPath.path("M3 22 A17 17 0 0 1 37 22")
            o.shards = [shard(6, 24, 33, 2.4, -34), shard(34, 24, 33, 2.4, 34), shard(11.5, 15, 33, 3.6, -16), shard(28.5, 15, 33, 3.6, 16), shard(20, 1, 33, 5.8)]
            o.base = SVGPath.path("M4 33 L36 33 L33 38 L7 38 Z")
            o.sparks = [spark(20, -5, 3.4), spark(5, 9, 2.2), spark(35, 9, 2.2)]
        }
        return o
    }
}

/// One stage icon, drawn in the state's colors. `twinkle` (0...1) scales the sparks; `flow` moves the halo.
struct StageIcon: View {
    var index: Int
    var locked: Bool
    var magic: Magic
    var twinkle: Double = 1
    var flow: Double = 0
    var lineWidth: CGFloat = 1.5

    var body: some View {
        Canvas { ctx, sz in
            ctx.scaleBy(x: sz.width / 40, y: sz.height / 40)
            let parts = StageIconArt.parts(index)
            let stroke = locked ? A_GOLD.color : magic.pale.color
            let f1: GraphicsContext.Shading = .color(locked ? A_GOLD.color(0.12) : magic.pale.color)
            let f2: GraphicsContext.Shading = .color(locked ? A_GOLD.color(0.12) : magic.bright.color(0.55))
            let f3: GraphicsContext.Shading = .color(locked ? A_GOLD.color(0.12) : magic.mid.color(0.5))
            let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            if let halo = parts.halo {
                ctx.stroke(halo, with: .color(stroke), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [1.5, 3], dashPhase: -flow * 9))
            }
            for s in parts.shards { ctx.fill(s.f1, with: f1); ctx.fill(s.f2, with: f2); ctx.stroke(s.line, with: .color(stroke), style: style) }
            if let b = parts.base { ctx.fill(b, with: f3); ctx.stroke(b, with: .color(stroke), style: style) }
            for l in parts.lines { ctx.stroke(l, with: .color(stroke), style: style) }
            for (k, sp) in parts.sparks.enumerated() {
                let phase = locked ? 1 : max(0.35, abs(sin((twinkle + Double(k) * 0.34) * .pi)))
                let c = CGPoint(x: sp.boundingRect.midX, y: sp.boundingRect.midY)
                var g = ctx; g.opacity = locked ? 1 : phase
                g.fill(sp.scaled(locked ? 1 : 0.6 + 0.6 * phase, about: c), with: f1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One stage as a painted spell (the mage set Will picked, November 23, 2026): a spark, an orb,
/// a beam, a meteor (Assets: Stage1...4, full square tiles with their own dark background).
/// The paint's light is neutral white; it takes the Champion's color through the tint mask
/// (Stage1Tint...). `glow` (0...1) adds light in the shape of the spell's own light.
struct SpellIcon: View {
    var index: Int
    var locked: Bool
    var magic: Magic
    var glow: Double = 0

    var body: some View {
        let n = max(0, min(3, index)) + 1
        ZStack {
            Image("Stage\(n)").resizable().interpolation(.high)
            if !locked {
                Image("Stage\(n)Tint").resizable().interpolation(.high).renderingMode(.template)
                    .foregroundStyle(magic.bright.color)
                    .blendMode(.multiply)
                    .opacity(0.8)
                // A little light back on top, so the hottest parts stay near white.
                Image("Stage\(n)Tint").resizable().interpolation(.high).renderingMode(.template)
                    .foregroundStyle(magic.pale.color)
                    .blendMode(.plusLighter)
                    .opacity(0.18)
                if glow > 0 {
                    Image("Stage\(n)Tint").resizable().interpolation(.high).renderingMode(.template)
                        .foregroundStyle(magic.bright.color)
                        .blur(radius: 5)
                        .blendMode(.plusLighter)
                        .opacity(0.55 * glow)
                }
            }
        }
        .compositingGroup()
        .saturation(locked ? 0 : 1)
        .brightness(locked ? -0.08 : 0)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: - The dial

/// Everything the dial needs for one frame.
struct DialFrame {
    var progress: Double          // 0...1, from the clock
    var winAt: Double?            // where the match starts to count (nil for a warm-up)
    var counts: Bool              // the win is secured
    var magic: Magic
    var final: Bool               // last minute
    var t: Double                 // seconds, for breathing and pulses
    var burst: Double?            // seconds since the win burst started
    var full: Double?             // seconds since the full-match burst started
    var freshTick: Int?           // the newest tick, which flares
    var sunburst = false
}

enum ArenaDialArt {
    static let C: CGFloat = 270, R: CGFloat = 208, F: CGFloat = 246, TRAIL: CGFloat = 72

    static func pt(_ deg: CGFloat, _ r: CGFloat) -> CGPoint {
        CGPoint(x: C + sin(deg * .pi / 180) * r, y: C - cos(deg * .pi / 180) * r)
    }
    static func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: C - r, y: C - r, width: 2 * r, height: 2 * r)) }
    /// The arc from 12 o'clock clockwise to the progress point.
    static func arc(_ r: CGFloat, _ p: Double) -> Path {
        var path = Path()
        guard p > 0 else { return path }
        path.addArc(center: CGPoint(x: C, y: C), radius: r, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * min(1, p)), clockwise: false)
        return path
    }
    static func diamond(_ h: CGFloat, _ w: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -h)); p.addLine(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: -w, y: 0)); p.closeSubpath()
        return p
    }

    static func draw(_ ctx: inout GraphicsContext, _ sz: CGSize, _ f: DialFrame) {
        let s = min(sz.width, sz.height) / 540
        ctx.translateBy(x: (sz.width - 540 * s) / 2, y: (sz.height - 540 * s) / 2)
        ctx.scaleBy(x: s, y: s)
        let m = f.magic
        let center = CGPoint(x: C, y: C)
        let p = max(0, min(1, f.progress))
        let metal = Gradient(stops: [.init(color: Color(hex: "#F0E6D2"), location: 0), .init(color: Color(hex: "#C8AA6E"), location: 0.35),
                                     .init(color: Color(hex: "#785A28"), location: 0.7), .init(color: Color(hex: "#C8AA6E"), location: 1)])
        let metalShading = GraphicsContext.Shading.linearGradient(metal, startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 540, y: 540))

        // The core breathes (7 s).
        let breathe = 0.5 + 0.5 * sin(f.t * 2 * .pi / 7)
        var core = ctx
        core.opacity = 0.75 + 0.25 * breathe
        core.fill(circle(196), with: .radialGradient(Gradient(stops: [.init(color: m.bright.color(0.16), location: 0), .init(color: m.deep.color(0.12), location: 0.55),
                                                                     .init(color: m.deep.color(0), location: 1)]), center: center, startRadius: 0, endRadius: 196))
        ctx.stroke(circle(F), with: metalShading, lineWidth: 2)
        ctx.stroke(circle(238), with: .color(A_GOLD_LO.color), lineWidth: 1)

        // Ticks: they take the magic as the match runs; the newest one flares.
        let lit = Int(floor(p * 60))
        for i in 0..<60 where i % 15 != 0 {
            let big = i % 5 == 0
            var tick = Path()
            tick.move(to: pt(CGFloat(i) * 6, 238)); tick.addLine(to: pt(CGFloat(i) * 6, big ? 227 : 232))
            let on = i < lit
            if i == f.freshTick && on {
                var g = ctx
                g.addFilter(.shadow(color: m.pale.color(0.9), radius: 4))
                g.stroke(tick, with: .color(m.pale.color), lineWidth: 3)
            } else if on {
                ctx.stroke(tick, with: .color(big ? m.bright.color : m.bright.color(0.55)), lineWidth: big ? 2 : 1)
            } else {
                ctx.stroke(tick, with: .color(big ? A_GOLD.color : A_GOLD_DK.color), lineWidth: big ? 2 : 1)
            }
        }

        // The ring flares once at the win and at the full match.
        let flare = max(pulse(f.burst, 2.2), pulse(f.full, 2.4))
        if flare > 0 {
            var g = ctx; g.opacity = flare; g.addFilter(.blur(radius: 2.5))
            g.stroke(circle(252), with: .color(m.bright.color), lineWidth: 5)
        }

        // The dark channel and its two gold hairlines.
        ctx.stroke(circle(R), with: .color(Color(hex: "#020D18")), lineWidth: 26)
        ctx.stroke(circle(221), with: .color(A_GOLD.color(0.45)), lineWidth: 1)
        ctx.stroke(circle(195), with: .color(A_GOLD.color(0.3)), lineWidth: 1)

        // The magic: a soft glow, the flow, a hot core line.
        let surge = pulse(f.burst, 2.2)
        var glow = ctx
        glow.opacity = (f.final ? 0.55 : 0.32) + 0.4 * surge
        glow.addFilter(.blur(radius: 9))
        glow.stroke(arc(R, p), with: .color(m.bright.color), style: StrokeStyle(lineWidth: 18, lineCap: .butt))
        ctx.stroke(arc(R, p), with: .color(m.mid.color), style: StrokeStyle(lineWidth: 9, lineCap: .butt))
        var coreLine = ctx; coreLine.opacity = 0.35
        coreLine.stroke(arc(R, p), with: .color(m.pale.color), lineWidth: 1.5)

        // The 4 gems on the frame.
        for a in [0.0, 90, 180, 270] {
            var g = ctx
            let c = pt(CGFloat(a), F)
            g.translateBy(x: c.x, y: c.y); g.rotate(by: .degrees(a))
            g.fill(diamond(11, 8), with: .color(Color(hex: "#1E2328")))
            g.stroke(diamond(11, 8), with: metalShading, lineWidth: 2)
            let on = a == 0 || a / 360 < p
            if on {
                var gl = g; gl.addFilter(.shadow(color: m.bright.color, radius: 4))
                gl.fill(diamond(4.5, 3.2), with: .color(m.pale.color))
            } else {
                g.fill(diamond(4.5, 3.2), with: .color(A_GOLD.color))
            }
        }

        // The win diamond: where the match starts to count.
        if let w = f.winAt, w > 0, w < 1 {
            let c = pt(CGFloat(w * 360), F)
            let burst = pulse(f.burst, 1.8)
            if burst > 0 {
                var b = ctx
                b.translateBy(x: c.x, y: c.y)
                let k = 0.4 + 1.2 * (1 - burst)
                b.scaleBy(x: k, y: k)
                b.opacity = burst
                b.fill(Path(ellipseIn: CGRect(x: -84, y: -84, width: 168, height: 168)),
                       with: .radialGradient(Gradient(stops: [.init(color: .white.opacity(0.95), location: 0), .init(color: m.pale.color(0.8), location: 0.2),
                                                              .init(color: m.bright.color(0.35), location: 0.5), .init(color: m.bright.color(0), location: 1)]),
                                             center: .zero, startRadius: 0, endRadius: 84))
                var spokes = Path()
                for i in 0..<12 {
                    let a = Double(i) * 30 * .pi / 180, r2 = i % 2 == 1 ? 46.0 : 68.0
                    spokes.move(to: CGPoint(x: cos(a) * 20, y: sin(a) * 20)); spokes.addLine(to: CGPoint(x: cos(a) * r2, y: sin(a) * r2))
                }
                b.stroke(spokes, with: .color(m.pale.color), lineWidth: 1.6)
            }
            var g = ctx
            g.translateBy(x: c.x, y: c.y); g.rotate(by: .degrees(w * 360))
            if f.counts {
                var bl = g; bl.opacity = 0.7
                bl.fill(Path(ellipseIn: CGRect(x: -16, y: -16, width: 32, height: 32)),
                        with: .radialGradient(Gradient(stops: [.init(color: .white, location: 0), .init(color: m.pale.color(0.9), location: 0.25),
                                                               .init(color: m.bright.color(0.35), location: 0.6), .init(color: m.bright.color(0), location: 1)]),
                                              center: .zero, startRadius: 0, endRadius: 16))
                g.fill(diamond(12, 8), with: .color(m.bright.color))
                g.stroke(diamond(12, 8), with: .color(m.pale.color), lineWidth: 1.2)
            } else {
                g.fill(diamond(12, 8), with: .color(Color(hex: "#1E2328")))
                g.stroke(diamond(12, 8), with: .color(A_GOLD.color), lineWidth: 1.5)
            }
        }

        // The full-match burst at 12 o'clock.
        let fullBurst = pulse(f.full, 2.2)
        if fullBurst > 0 {
            var b = ctx
            b.translateBy(x: C, y: C - F)
            let k = 0.4 + 1.4 * (1 - fullBurst)
            b.scaleBy(x: k, y: k); b.opacity = fullBurst
            b.fill(Path(ellipseIn: CGRect(x: -120, y: -120, width: 240, height: 240)),
                   with: .radialGradient(Gradient(stops: [.init(color: .white.opacity(0.95), location: 0), .init(color: m.pale.color(0.8), location: 0.2),
                                                          .init(color: m.bright.color(0.35), location: 0.5), .init(color: m.bright.color(0), location: 1)]),
                                         center: .zero, startRadius: 0, endRadius: 120))
        }

        // The head: a bright gem with a bloom, and a smoky trail behind it.
        if p > 0 {
            var h = ctx
            h.translateBy(x: C, y: C); h.rotate(by: .degrees(p * 360)); h.translateBy(x: -C, y: -C)
            h.addFilter(.shadow(color: m.bright.color(0.9), radius: 6))
            let tf = min(1, p * 360 / TRAIL)
            let trail = Gradient(stops: [.init(color: m.pale.color, location: 0), .init(color: m.bright.color(0.85), location: 0.3), .init(color: m.mid.color(0), location: 1)])
            for (r, w, op) in [(CGFloat(199), CGFloat(3), 0.32), (217, 2.5, 0.32), (R, 9, 1.0)] {
                var path = Path()
                path.addArc(center: center, radius: r, startAngle: .degrees(-90), endAngle: .degrees(-90 - Double(TRAIL) * tf), clockwise: true)
                var tg = h; tg.opacity = op
                tg.stroke(path, with: .linearGradient(trail, startPoint: pt(0, r), endPoint: pt(-TRAIL, r)), style: StrokeStyle(lineWidth: w, lineCap: .round))
            }
            let pulseK = 1 + 0.18 * sin(f.t * 2 * .pi / (f.final ? 1 : 2.4))
            var bloom = h
            bloom.translateBy(x: C, y: C - R); bloom.scaleBy(x: pulseK, y: pulseK)
            bloom.fill(Path(ellipseIn: CGRect(x: -32, y: -32, width: 64, height: 64)),
                       with: .radialGradient(Gradient(stops: [.init(color: .white, location: 0), .init(color: m.pale.color(0.9), location: 0.25),
                                                              .init(color: m.bright.color(0.35), location: 0.6), .init(color: m.bright.color(0), location: 1)]),
                                             center: .zero, startRadius: 0, endRadius: 32))
            var gem = Path()
            gem.move(to: CGPoint(x: C, y: C - R - 13)); gem.addLine(to: CGPoint(x: C + 7, y: C - R)); gem.addLine(to: CGPoint(x: C, y: C - R + 13)); gem.addLine(to: CGPoint(x: C - 7, y: C - R)); gem.closeSubpath()
            h.fill(gem, with: .color(.white))
            h.stroke(gem, with: .color(m.pale.color), lineWidth: 1.5)
        }
        ctx.stroke(circle(178), with: .color(A_GOLD.color(0.16)), lineWidth: 1)
    }

    /// 1 at the start of a moment, easing to 0 over `length` seconds; 0 when there is none.
    static func pulse(_ since: Double?, _ length: Double) -> Double {
        guard let s = since, s >= 0, s < length else { return 0 }
        let x = s / length
        return x < 0.15 ? x / 0.15 : 1 - (x - 0.15) / 0.85
    }
}
