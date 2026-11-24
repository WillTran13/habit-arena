// The nine break scenes added on November 24, 2026 (docs/BREAK_THEMES.md), beside the petals
// (BreakScene.swift). Each is a slow, low-contrast moving picture drawn in a Canvas at 30 frames
// a second on the graphics card. The rules from docs/BREAK_RESEARCH.md hold for all of them:
//  - Slow, continuous motion (soft fascination); nothing sudden, no flashes. A rare event (a
//    shooting star, a ripple) fades in and out over seconds.
//  - One element on a 10-second cycle, near 6 breaths a minute (a wave, a glow, a swell).
//  - Ridges, shores and tree lines are fractal noise of mid-range roughness (dimension about 1.4).
//  - Three depths that move at different speeds; dark enough for a dim room; a soft vignette.
//  - Fixed seeds: a scene looks the same on every visit. `t` is seconds; a still frame passes a
//    fixed t.

import ArenaSound
import SwiftUI

/// Draws a theme's scene: the petals (BreakScene.swift) or one of the nine below.
enum BreakScenes {
    static func draw(_ theme: BreakTheme, _ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        switch theme {
        case .petals: BreakArt.draw(&g, size, t)
        case .shore: ShoreArt.draw(&g, size, t)
        case .rain: RainArt.draw(&g, size, t)
        case .aurora: AuroraArt.draw(&g, size, t)
        case .fireflies: FirefliesArt.draw(&g, size, t)
        case .deep: DeepArt.draw(&g, size, t)
        case .dunes: DunesArt.draw(&g, size, t)
        case .koi: KoiArt.draw(&g, size, t)
        case .hearth: HearthArt.draw(&g, size, t)
        case .snow: SnowArt.draw(&g, size, t)
        }
    }
}

// MARK: - Shared drawing helpers

enum Ink {
    static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color { Color(red: r, green: g, blue: b).opacity(a) }

    static func frac(_ x: Double) -> Double { x - x.rounded(.down) }

    /// A soft round light.
    static func glow(_ g: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ color: Color, _ a: Double) {
        guard r > 0.5 else { return }
        g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
               with: .radialGradient(Gradient(stops: [.init(color: color.opacity(a), location: 0), .init(color: color.opacity(a * 0.42), location: 0.42),
                                                      .init(color: color.opacity(0), location: 1)]),
                                     center: c, startRadius: 0, endRadius: r))
    }

    /// A vertical gradient over the whole canvas.
    static func sky(_ g: inout GraphicsContext, _ size: CGSize, _ stops: [(Color, Double)]) {
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: stops.map { .init(color: $0.0, location: $0.1) }),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    /// A soft dark edge that keeps the eye near the middle.
    static func vignette(_ g: inout GraphicsContext, _ size: CGSize, _ strength: Double = 0.45) {
        let w = size.width, h = size.height
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [.clear, Color.black.opacity(strength)]), center: CGPoint(x: w / 2, y: h / 2),
            startRadius: min(w, h) * 0.35, endRadius: max(w, h) * 0.75))
    }

    /// A ridge line in 0 ... 1: smooth noise over several octaves, each half as wide and 0.62 as
    /// tall, so its roughness is in the fractal range people find restful.
    static func ridge(seed: UInt64, points: Int = 180, octaves: Int = 5, start: Double = 2) -> [Double] {
        var g = Seeded(seed)
        var vals = [Double](repeating: 0, count: points)
        var amp = 1.0, freq = start
        for _ in 0..<octaves {
            let knots = (0...(Int(freq) + 2)).map { _ in g.next() - 0.5 }
            for i in 0..<points {
                let x = Double(i) / Double(points - 1) * freq
                let k = Int(x), f = x - Double(k)
                let s = f * f * (3 - 2 * f)
                vals[i] += amp * (knots[k] * (1 - s) + knots[k + 1] * s)
            }
            amp *= 0.62
            freq *= 2
        }
        let lo = vals.min() ?? 0, hi = vals.max() ?? 1
        return vals.map { ($0 - lo) / max(1e-9, hi - lo) }
    }

    /// The land below a ridge line: top = base - height * ridge value, filled to the bottom.
    static func land(_ g: inout GraphicsContext, _ size: CGSize, _ r: [Double], base: CGFloat, height: CGFloat,
                     shift: Double = 0, fill: GraphicsContext.Shading) {
        let w = size.width, h = size.height
        var p = Path()
        p.move(to: CGPoint(x: 0, y: h))
        let n = r.count
        for i in 0..<n {
            let u = Double(i) / Double(n - 1)
            let j = Int(frac(u + shift) * Double(n - 1))
            p.addLine(to: CGPoint(x: w * u, y: base - height * r[j]))
        }
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        g.fill(p, with: fill)
    }

    /// Stars that twinkle slowly; `turn` rotates the sky about a point (radians).
    struct Star { var x, y, size, phase, rate, warmth: Double }

    static func stars(seed: UInt64, count: Int) -> [Star] {
        var g = Seeded(seed)
        return (0..<count).map { _ in
            Star(x: g.next(), y: g.next(), size: 0.5 + 1.6 * pow(g.next(), 3), phase: g.next() * 6.283, rate: 0.2 + 0.5 * g.next(), warmth: g.next())
        }
    }

    static func drawStars(_ g: inout GraphicsContext, _ size: CGSize, _ stars: [Star], _ t: Double, top: Double, bottom: Double,
                          alpha: Double = 1, pivot: CGPoint? = nil, turn: Double = 0) {
        let w = size.width, h = size.height
        let c = cos(turn), s = sin(turn)
        for st in stars {
            var x = st.x * w * 1.4 - w * 0.2, y = top * h + st.y * (bottom - top) * h * 1.4 - h * 0.1
            if let pv = pivot {
                let dx = x - pv.x, dy = y - pv.y
                x = pv.x + dx * c - dy * s
                y = pv.y + dx * s + dy * c
            }
            guard x > -4, x < w + 4, y > -4, y < bottom * h else { continue }
            let a = alpha * (0.45 + 0.35 * sin(t * st.rate + st.phase)) * (0.5 + 0.5 * st.size / 2.1)
            let col = rgb(0.86 + 0.14 * st.warmth, 0.88 + 0.06 * st.warmth, 1 - 0.12 * st.warmth)
            let r = st.size
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(col.opacity(a)))
            if st.size > 1.4 { glow(&g, CGPoint(x: x, y: y), r * 4, col, a * 0.25) }
        }
    }
}

// MARK: - Shore at sunset

/// A beach at sunset: a low sun, long soft clouds, a calm sea that glitters under the sun, and a
/// wave that slides up the sand and back every ten seconds.
enum ShoreArt {
    struct Cloud { var x, y, w, h, speed, alpha: Double }
    static let clouds: [Cloud] = {
        var g = Seeded(101)
        return (0..<6).map { _ in Cloud(x: g.next(), y: 0.12 + 0.3 * g.next(), w: 0.25 + 0.3 * g.next(), h: 0.015 + 0.02 * g.next(),
                                        speed: 0.0012 + 0.0016 * g.next(), alpha: 0.12 + 0.12 * g.next()) }
    }()
    static let glitter: [(Double, Double, Double)] = {
        var g = Seeded(102)
        return (0..<70).map { _ in (g.next(), g.next(), g.next() * 6.283) }
    }()

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        let horizon = h * 0.56
        Ink.sky(&g, size, [(Ink.rgb(0.10, 0.09, 0.22), 0), (Ink.rgb(0.30, 0.20, 0.38), 0.32), (Ink.rgb(0.78, 0.46, 0.46), 0.5),
                           (Ink.rgb(0.98, 0.66, 0.48), 0.56), (Ink.rgb(0.98, 0.66, 0.48), 1)])
        // The sun, low, with a wide warm glow.
        let sun = CGPoint(x: w * 0.62, y: horizon - h * 0.03)
        Ink.glow(&g, sun, max(w, h) * 0.5, Ink.rgb(1, 0.62, 0.42), 0.32)
        Ink.glow(&g, sun, h * 0.12, Ink.rgb(1, 0.85, 0.62), 0.55)
        g.fill(Path(ellipseIn: CGRect(x: sun.x - h * 0.045, y: sun.y - h * 0.045, width: h * 0.09, height: h * 0.09)), with: .color(Ink.rgb(1, 0.9, 0.74, 0.9)))
        // Long thin clouds drifting right.
        for c in clouds {
            let x = (Ink.frac(c.x + c.speed * t) * 1.6 - 0.3) * w
            let rect = CGRect(x: x - c.w * w / 2, y: c.y * h, width: c.w * w, height: c.h * h)
            g.fill(Path(ellipseIn: rect), with: .linearGradient(Gradient(colors: [Ink.rgb(1, 0.72, 0.62, c.alpha), Ink.rgb(0.6, 0.4, 0.55, c.alpha * 0.6)]),
                                                               startPoint: CGPoint(x: rect.midX, y: rect.maxY), endPoint: CGPoint(x: rect.midX, y: rect.minY)))
        }
        // The sea, darker toward the shore.
        let shore = h * 0.8
        g.fill(Path(CGRect(x: 0, y: horizon, width: w, height: shore - horizon)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.42, 0.30, 0.42), Ink.rgb(0.16, 0.16, 0.30), Ink.rgb(0.10, 0.14, 0.24)]),
            startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: shore)))
        // The sun's path on the water: short strokes that glitter slowly.
        for (u, v, ph) in glitter {
            let y = horizon + (shore - horizon) * pow(v, 1.6)
            let spread = (0.02 + 0.12 * pow(v, 1.6)) * w
            let x = sun.x + (u - 0.5) * 2 * spread
            let a = max(0, sin(t * 0.9 + ph)) * (0.5 - 0.3 * v)
            let len = (8 + 30 * v) * (0.6 + 0.4 * u)
            g.fill(Path(CGRect(x: x - len / 2, y: y, width: len, height: 1 + 1.5 * v)), with: .color(Ink.rgb(1, 0.86, 0.66, a)))
        }
        // Swell lines coming in, wider apart as they near.
        for k in 0..<9 {
            let p = Ink.frac(Double(k) / 9 + t / 60)
            let y = horizon + (shore - horizon) * pow(p, 1.8)
            var path = Path()
            for i in 0...40 {
                let x = w * Double(i) / 40
                let yy = y + sin(Double(i) * 0.7 + t * 0.3 + Double(k)) * (1 + 3 * p)
                if i == 0 { path.move(to: CGPoint(x: x, y: yy)) } else { path.addLine(to: CGPoint(x: x, y: yy)) }
            }
            g.stroke(path, with: .color(Ink.rgb(0.95, 0.78, 0.72, 0.05 + 0.08 * p)), lineWidth: 1 + 1.5 * p)
        }
        // The sand.
        g.fill(Path(CGRect(x: 0, y: shore, width: w, height: h - shore)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.46, 0.34, 0.34), Ink.rgb(0.30, 0.22, 0.24), Ink.rgb(0.20, 0.15, 0.18)]),
            startPoint: CGPoint(x: 0, y: shore), endPoint: CGPoint(x: 0, y: h)))
        // The wave: slides up over 4 seconds, rests, slides back; a new one every 10 seconds.
        let phase = Ink.frac(t / 10)
        let reach = phase < 0.4 ? sin(phase / 0.4 * .pi / 2) : 1 - pow((phase - 0.4) / 0.6, 0.8)
        let edge = shore + (h * 0.13) * reach
        var front = Path()
        front.move(to: CGPoint(x: 0, y: shore - 2))
        var edgePts: [CGPoint] = []
        for i in 0...60 {
            let x = w * Double(i) / 60
            let y = edge + h * 0.012 * sin(Double(i) * 0.45 + t * 0.2) + h * 0.008 * sin(Double(i) * 1.3 - t * 0.15)
            edgePts.append(CGPoint(x: x, y: y))
        }
        for p in edgePts { front.addLine(to: p) }
        front.addLine(to: CGPoint(x: w, y: shore - 2))
        front.closeSubpath()
        g.fill(front, with: .linearGradient(Gradient(colors: [Ink.rgb(0.32, 0.30, 0.42, 0.85), Ink.rgb(0.55, 0.48, 0.56, 0.5)]),
                                            startPoint: CGPoint(x: 0, y: shore), endPoint: CGPoint(x: 0, y: edge)))
        var foam = Path()
        for (k, p) in edgePts.enumerated() { if k == 0 { foam.move(to: p) } else { foam.addLine(to: p) } }
        let foamA = 0.25 + 0.35 * (phase < 0.45 ? 1 : max(0, 1 - (phase - 0.45) / 0.5))
        g.stroke(foam, with: .color(Ink.rgb(1, 0.94, 0.9, foamA)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        g.stroke(foam, with: .color(Ink.rgb(1, 0.9, 0.86, foamA * 0.3)), style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
        // The wet sand shines after the water leaves.
        if phase > 0.4 {
            let wet = shore + h * 0.13 * (1 - pow(min(1, (phase - 0.4) / 0.35), 2) * 0.4)
            g.fill(Path(CGRect(x: 0, y: edge, width: w, height: max(0, wet - edge))),
                   with: .color(Ink.rgb(0.98, 0.70, 0.55, 0.06 * (1 - (phase - 0.4) / 0.6))))
        }
        Ink.vignette(&g, size, 0.4)
    }
}

// MARK: - Night rain on a window

/// Rain on a window at night: the city's lights out of focus behind the glass, drops that cling,
/// and now and then one that slides down, leaving a trail.
enum RainArt {
    struct Light { var x, y, r, a, phase: Double; var tint: Int }
    struct Drop { var x, y, r: Double }
    struct Runner { var x, speed, phase, r, start: Double }
    static let lights: [Light] = {
        var g = Seeded(201)
        return (0..<26).map { _ in Light(x: g.next(), y: 0.25 + 0.6 * g.next(), r: 0.02 + 0.06 * g.next(), a: 0.10 + 0.18 * g.next(),
                                         phase: g.next() * 6.283, tint: Int(g.next() * 4) % 4) }
    }()
    static let tints: [(Double, Double, Double)] = [(1.0, 0.70, 0.36), (0.98, 0.82, 0.55), (0.45, 0.75, 0.85), (0.95, 0.45, 0.40)]
    static let drops: [Drop] = {
        var g = Seeded(202)
        return (0..<170).map { _ in Drop(x: g.next(), y: g.next(), r: 1.2 + 4.5 * pow(g.next(), 2.2)) }
    }()
    static let runners: [Runner] = {
        var g = Seeded(203)
        return (0..<14).map { _ in Runner(x: g.next(), speed: 0.012 + 0.03 * g.next(), phase: g.next() * 6.283, r: 3 + 3 * g.next(), start: g.next()) }
    }()

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.05, 0.06, 0.11), 0), (Ink.rgb(0.08, 0.09, 0.15), 0.5), (Ink.rgb(0.12, 0.10, 0.14), 1)])
        // The city, out of focus.
        for l in lights {
            let (r, gg, b) = tints[l.tint]
            let a = l.a * (0.85 + 0.15 * sin(t * 0.25 + l.phase))
            let c = CGPoint(x: (l.x + 0.004 * sin(t * 0.03 + l.phase)) * w, y: l.y * h)
            let rad = l.r * max(w, h)
            g.fill(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: 2 * rad, height: 2 * rad)),
                   with: .radialGradient(Gradient(stops: [.init(color: Ink.rgb(r, gg, b, a * 0.7), location: 0), .init(color: Ink.rgb(r, gg, b, a), location: 0.75),
                                                          .init(color: Ink.rgb(r, gg, b, 0), location: 1)]),
                                         center: c, startRadius: 0, endRadius: rad))
        }
        // The breath of fog on the glass, a little stronger low down.
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Ink.rgb(0.7, 0.75, 0.85, 0.02), Ink.rgb(0.7, 0.75, 0.85, 0.07)]),
                                                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        // Drops that cling: a dark rim and a light that catches the top.
        for d in drops {
            let x = d.x * w, y = d.y * h, r = d.r
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 1.1, width: 2 * r, height: 2.2 * r)), with: .color(Ink.rgb(0.02, 0.03, 0.06, 0.35)))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 0.8, y: y - r * 0.9, width: 1.6 * r, height: 1.8 * r)), with: .color(Ink.rgb(0.55, 0.6, 0.72, 0.16)))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 0.45, y: y - r * 0.75, width: r * 0.6, height: r * 0.5)), with: .color(Ink.rgb(1, 0.95, 0.88, 0.3)))
        }
        // Runners: each slides, pauses and slides again, leaving a faint trail.
        for rn in runners {
            let cycle = 1 / rn.speed
            let local = Ink.frac(t / cycle + rn.start)
            let stick = 0.5 + 0.5 * sin(t * 0.7 + rn.phase)
            let y = (local + 0.03 * stick) * 1.2 * h - 0.1 * h
            let x = rn.x * w + 6 * sin(local * 9 + rn.phase)
            let trailTop = max(0, y - h * 0.25)
            g.fill(Path(CGRect(x: x - rn.r * 0.35, y: trailTop, width: rn.r * 0.7, height: max(0, y - trailTop))),
                   with: .linearGradient(Gradient(colors: [Ink.rgb(0.6, 0.65, 0.78, 0), Ink.rgb(0.6, 0.65, 0.78, 0.12)]),
                                         startPoint: CGPoint(x: x, y: trailTop), endPoint: CGPoint(x: x, y: y)))
            let r = rn.r
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 1.25, width: 2 * r, height: 2.5 * r)), with: .color(Ink.rgb(0.02, 0.03, 0.06, 0.4)))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 0.8, y: y - r, width: 1.6 * r, height: 2 * r)), with: .color(Ink.rgb(0.6, 0.65, 0.78, 0.2)))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 0.4, y: y - r * 0.85, width: r * 0.55, height: r * 0.5)), with: .color(Ink.rgb(1, 0.95, 0.88, 0.35)))
        }
        Ink.vignette(&g, size, 0.5)
    }
}

// MARK: - Aurora

/// The northern lights over a still lake: curtains of green with a violet edge that fold and drift,
/// stars, dark mountains, and the lights again in the water.
enum AuroraArt {
    static let stars = Ink.stars(seed: 301, count: 220)
    static let far = Ink.ridge(seed: 302, octaves: 6, start: 3)
    static let near = Ink.ridge(seed: 303, octaves: 5, start: 2)

    static func band(_ k: Int, _ u: Double, _ t: Double) -> Double {
        let kk = Double(k)
        return 0.28 + 0.07 * kk + 0.06 * sin(u * 5.1 + t * 0.05 + kk * 1.7) + 0.035 * sin(u * 11.7 - t * 0.08 + kk) + 0.015 * sin(u * 23 + t * 0.13)
    }

    static func curtains(_ g: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ t: Double, mirror: CGFloat?) {
        let colors: [(Double, Double, Double)] = [(0.35, 1.0, 0.62), (0.30, 0.95, 0.75), (0.55, 0.9, 0.55)]
        for k in 0..<3 {
            let rays = 64
            let (cr, cg, cb) = colors[k]
            for i in 0..<rays {
                let u = (Double(i) + 0.5) / Double(rays)
                let baseY = band(k, u, t) * h
                let height = h * (0.16 + 0.08 * sin(u * 7 + t * 0.07 + Double(k)) + 0.05 * sin(u * 17 - t * 0.11))
                let shimmer = 0.5 + 0.5 * sin(u * 40 + t * 0.6 + Double(k) * 2)
                let a = (0.05 + 0.07 * shimmer) * (0.6 + 0.4 * sin(t * 0.09 + Double(k)))
                let x = w * (u + 0.01 * sin(t * 0.1 + u * 9))
                let width = w / Double(rays) * 1.8
                var rect = CGRect(x: x - width / 2, y: baseY - height, width: width, height: height)
                var top = Ink.rgb(0.75, 0.45, 0.95, 0), bottom = Ink.rgb(cr, cg, cb, a)
                var start = CGPoint(x: x, y: rect.minY), end = CGPoint(x: x, y: rect.maxY)
                if let m = mirror {   // the reflection: upside down below the shore line, fainter
                    rect = CGRect(x: rect.minX, y: 2 * m - rect.maxY, width: rect.width, height: rect.height)
                    top = Ink.rgb(0.75, 0.45, 0.95, 0)
                    bottom = Ink.rgb(cr, cg, cb, a * 0.45)
                    start = CGPoint(x: x, y: rect.maxY)
                    end = CGPoint(x: x, y: rect.minY)
                }
                let mid = Ink.rgb(0.6, 0.5, 0.95, a * 0.35)
                g.fill(Path(rect), with: .linearGradient(Gradient(stops: [.init(color: top, location: 0), .init(color: mid, location: 0.55), .init(color: bottom, location: 1)]),
                                                         startPoint: start, endPoint: end))
            }
        }
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        let shoreY = h * 0.66
        Ink.sky(&g, size, [(Ink.rgb(0.02, 0.03, 0.08), 0), (Ink.rgb(0.03, 0.07, 0.12), 0.5), (Ink.rgb(0.05, 0.12, 0.15), 0.66), (Ink.rgb(0.02, 0.04, 0.07), 1)])
        Ink.drawStars(&g, size, stars, t, top: 0, bottom: 0.66, alpha: 0.9)
        Ink.glow(&g, CGPoint(x: w * 0.5, y: h * 0.42), max(w, h) * 0.6, Ink.rgb(0.2, 0.7, 0.5), 0.08 + 0.015 * sin(2 * .pi * t / 10))
        curtains(&g, w, h, t, mirror: nil)
        Ink.land(&g, size, far, base: shoreY, height: h * 0.16, fill: .color(Ink.rgb(0.05, 0.08, 0.12)))
        Ink.land(&g, size, near, base: shoreY + 2, height: h * 0.08, fill: .color(Ink.rgb(0.02, 0.04, 0.06)))
        // The lake: dark water, the lights mirrored, slow ripple lines.
        g.fill(Path(CGRect(x: 0, y: shoreY, width: w, height: h - shoreY)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.03, 0.07, 0.10), Ink.rgb(0.01, 0.03, 0.05)]), startPoint: CGPoint(x: 0, y: shoreY), endPoint: CGPoint(x: 0, y: h)))
        var water = g
        water.clip(to: Path(CGRect(x: 0, y: shoreY, width: w, height: h - shoreY)))
        curtains(&water, w, h, t, mirror: shoreY)
        for k in 0..<10 {
            let y = shoreY + (h - shoreY) * (Double(k) + Ink.frac(t / 14)) / 10
            g.fill(Path(CGRect(x: 0, y: y, width: w, height: 1)), with: .color(Ink.rgb(0.6, 0.9, 0.8, 0.025)))
        }
        Ink.vignette(&g, size, 0.45)
    }
}

// MARK: - Fireflies

/// A summer night at the edge of a wood: a soft moon, tree lines at two depths, tall grass that
/// sways, and fireflies drifting and glowing on and off.
enum FirefliesArt {
    struct Fly { var x, y, ax, ay, fx, fy, px, py, period, offset, depth: Double }
    static let flies: [Fly] = {
        var g = Seeded(401)
        return (0..<48).map { _ in
            Fly(x: g.next(), y: 0.35 + 0.55 * g.next(), ax: 0.03 + 0.06 * g.next(), ay: 0.02 + 0.04 * g.next(),
                fx: 0.03 + 0.05 * g.next(), fy: 0.04 + 0.06 * g.next(), px: g.next() * 6.283, py: g.next() * 6.283,
                period: 3 + 5 * g.next(), offset: g.next(), depth: g.next())
        }
    }()
    struct Blade { var x, height, lean, sway, phase, shade: Double }
    static let blades: [Blade] = {
        var g = Seeded(402)
        return (0..<170).map { _ in Blade(x: g.next(), height: 0.06 + 0.14 * g.next(), lean: (g.next() - 0.5) * 0.4, sway: 0.01 + 0.02 * g.next(),
                                          phase: g.next() * 6.283, shade: g.next()) }
    }()
    static let farTrees = Ink.ridge(seed: 403, octaves: 6, start: 6)
    static let nearTrees = Ink.ridge(seed: 404, octaves: 5, start: 4)
    static let stars = Ink.stars(seed: 405, count: 90)

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.03, 0.05, 0.10), 0), (Ink.rgb(0.05, 0.09, 0.13), 0.55), (Ink.rgb(0.04, 0.08, 0.08), 1)])
        Ink.drawStars(&g, size, stars, t, top: 0, bottom: 0.45, alpha: 0.6)
        let moon = CGPoint(x: w * 0.78, y: h * 0.17)
        Ink.glow(&g, moon, h * 0.35, Ink.rgb(0.75, 0.85, 1), 0.10)
        g.fill(Path(ellipseIn: CGRect(x: moon.x - h * 0.035, y: moon.y - h * 0.035, width: h * 0.07, height: h * 0.07)), with: .color(Ink.rgb(0.93, 0.95, 1, 0.85)))
        Ink.land(&g, size, farTrees, base: h * 0.62, height: h * 0.2, fill: .color(Ink.rgb(0.03, 0.06, 0.07)))
        // Mist over the meadow, breathing slowly.
        let mist = 0.06 + 0.02 * sin(2 * .pi * t / 10)
        g.fill(Path(CGRect(x: 0, y: h * 0.52, width: w, height: h * 0.2)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.5, 0.6, 0.65, 0), Ink.rgb(0.5, 0.6, 0.65, mist), Ink.rgb(0.5, 0.6, 0.65, 0)]),
            startPoint: CGPoint(x: 0, y: h * 0.52), endPoint: CGPoint(x: 0, y: h * 0.72)))
        Ink.land(&g, size, nearTrees, base: h * 0.74, height: h * 0.14, fill: .color(Ink.rgb(0.015, 0.035, 0.035)))
        g.fill(Path(CGRect(x: 0, y: h * 0.74, width: w, height: h * 0.26)), with: .color(Ink.rgb(0.015, 0.035, 0.03)))
        // Fireflies: far ones small and dim; each glows for about a second, then rests.
        for f in flies {
            let x = (f.x + f.ax * sin(t * f.fx + f.px) + 0.02 * sin(t * 0.21 + f.py)) * w
            let y = (f.y + f.ay * sin(t * f.fy + f.py)) * h
            let p = Ink.frac(t / f.period + f.offset)
            let on = p < 0.28 ? sin(p / 0.28 * .pi) : 0
            let sz = 1.2 + 2.2 * f.depth
            let gold = Ink.rgb(0.86, 1, 0.42)
            Ink.glow(&g, CGPoint(x: x, y: y), sz * 9, gold, 0.05 + 0.4 * on)
            g.fill(Path(ellipseIn: CGRect(x: x - sz / 2, y: y - sz / 2, width: sz, height: sz)), with: .color(Ink.rgb(1, 1, 0.75, 0.15 + 0.8 * on)))
        }
        // Tall grass in front, swaying.
        for b in blades {
            let x0 = b.x * w, y0 = h
            let sway = b.sway * sin(t * 0.5 + b.phase) + 0.01 * sin(t * 0.21)
            let tip = CGPoint(x: x0 + (b.lean + sway * 3) * h * b.height * 2, y: h - b.height * h * 1.9)
            var p = Path()
            p.move(to: CGPoint(x: x0 - 2, y: y0))
            p.addQuadCurve(to: tip, control: CGPoint(x: x0 + (b.lean * 0.5 + sway) * h * b.height, y: h - b.height * h))
            p.addQuadCurve(to: CGPoint(x: x0 + 2, y: y0), control: CGPoint(x: x0 + (b.lean * 0.5 + sway) * h * b.height + 2, y: h - b.height * h))
            g.fill(p, with: .color(Ink.rgb(0.02 + 0.03 * b.shade, 0.05 + 0.05 * b.shade, 0.04 + 0.03 * b.shade)))
        }
        Ink.vignette(&g, size, 0.5)
    }
}

// MARK: - Deep blue

/// Under the sea: light from the surface in slow shafts, drifting specks, jellyfish that pulse
/// gently, a small school of fish gliding past, kelp swaying, bubbles rising.
enum DeepArt {
    struct Speck { var x, y, size, drift, fall, phase: Double }
    static let specks: [Speck] = {
        var g = Seeded(501)
        return (0..<90).map { _ in Speck(x: g.next(), y: g.next(), size: 0.6 + 2 * pow(g.next(), 2), drift: (g.next() - 0.5) * 0.004,
                                         fall: 0.002 + 0.004 * g.next(), phase: g.next() * 6.283) }
    }()
    struct Jelly { var x, y, size, period, phase, drift: Double }
    static let jellies: [Jelly] = {
        var g = Seeded(502)
        return (0..<3).map { _ in Jelly(x: 0.15 + 0.7 * g.next(), y: 0.3 + 0.45 * g.next(), size: 0.035 + 0.03 * g.next(), period: 4 + 2 * g.next(),
                                        phase: g.next(), drift: 0.004 + 0.004 * g.next()) }
    }()
    struct Fish { var dx, dy, size, phase: Double }
    static let school: [Fish] = {
        var g = Seeded(503)
        return (0..<14).map { _ in Fish(dx: (g.next() - 0.5) * 0.16, dy: (g.next() - 0.5) * 0.08, size: 0.012 + 0.008 * g.next(), phase: g.next() * 6.283) }
    }()
    struct Kelp { var x, height, phase, width: Double }
    static let kelp: [Kelp] = {
        var g = Seeded(504)
        return (0..<11).map { _ in Kelp(x: g.next(), height: 0.2 + 0.25 * g.next(), phase: g.next() * 6.283, width: 4 + 6 * g.next()) }
    }()
    static let floor = Ink.ridge(seed: 505, octaves: 5, start: 3)

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.10, 0.36, 0.48), 0), (Ink.rgb(0.04, 0.17, 0.30), 0.45), (Ink.rgb(0.02, 0.07, 0.16), 1)])
        // Shafts of light from the surface, swaying and breathing slowly.
        for k in 0..<7 {
            let kk = Double(k)
            let x = w * (0.1 + 0.13 * kk + 0.02 * sin(t * 0.05 + kk))
            let a = 0.035 + 0.03 * sin(t * 0.12 + kk * 1.3) + 0.01 * sin(2 * .pi * t / 10)
            let topW = w * 0.03, botW = w * 0.12
            let lean = w * 0.08 * sin(kk) + w * 0.02 * sin(t * 0.04 + kk)
            var p = Path()
            p.move(to: CGPoint(x: x - topW / 2, y: 0))
            p.addLine(to: CGPoint(x: x + topW / 2, y: 0))
            p.addLine(to: CGPoint(x: x + lean + botW / 2, y: h * 0.85))
            p.addLine(to: CGPoint(x: x + lean - botW / 2, y: h * 0.85))
            p.closeSubpath()
            g.fill(p, with: .linearGradient(Gradient(colors: [Ink.rgb(0.75, 0.95, 1, max(0, a)), Ink.rgb(0.6, 0.9, 1, 0)]),
                                            startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x, y: h * 0.85)))
        }
        // The surface, far above: slow bright ripples.
        for k in 0..<5 {
            var p = Path()
            let y0 = h * (0.015 + 0.012 * Double(k))
            for i in 0...50 {
                let x = w * Double(i) / 50
                let y = y0 + h * 0.006 * sin(Double(i) * 0.6 + t * 0.4 + Double(k) * 2)
                if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
            }
            g.stroke(p, with: .color(Ink.rgb(0.8, 1, 1, 0.08)), lineWidth: 2)
        }
        // Drifting specks.
        for s in specks {
            let x = Ink.frac(s.x + s.drift * t + 0.01 * sin(t * 0.1 + s.phase)) * w
            let y = Ink.frac(s.y + s.fall * t) * h
            g.fill(Path(ellipseIn: CGRect(x: x - s.size, y: y - s.size, width: 2 * s.size, height: 2 * s.size)), with: .color(Ink.rgb(0.75, 0.9, 1, 0.18)))
        }
        // The school: a loose group gliding across over a minute and a half, each fish a little apart.
        let lap = Ink.frac(t / 95)
        let cx = (-0.25 + 1.5 * lap) * w, cy = h * (0.42 + 0.06 * sin(t * 0.07))
        for f in school {
            let x = cx + f.dx * w + 0.01 * w * sin(t * 0.5 + f.phase)
            let y = cy + f.dy * h + 0.008 * h * sin(t * 0.4 + f.phase)
            let s = f.size * w
            let wag = 0.25 * sin(t * 3 + f.phase)
            var c = g
            c.translateBy(x: x, y: y)
            var body = Path(ellipseIn: CGRect(x: -s, y: -s * 0.32, width: 2 * s, height: s * 0.64))
            body.move(to: CGPoint(x: -s * 0.9, y: 0))
            body.addLine(to: CGPoint(x: -s * 1.6, y: -s * (0.35 + wag)))
            body.addLine(to: CGPoint(x: -s * 1.6, y: s * (0.35 - wag)))
            body.closeSubpath()
            c.fill(body, with: .color(Ink.rgb(0.05, 0.16, 0.26, 0.55)))
        }
        // Jellyfish: a bell that slowly pulses, trailing threads.
        for j in jellies {
            let p = Ink.frac(t / j.period + j.phase)
            let squeeze = 1 - 0.12 * sin(p * 2 * .pi)
            let x = (j.x + 0.03 * sin(t * 0.05 + j.phase * 6)) * w
            let y = (Ink.frac(j.y - j.drift * t * 0.5) * 0.7 + 0.15) * h
            let r = j.size * w
            Ink.glow(&g, CGPoint(x: x, y: y), r * 3, Ink.rgb(0.8, 0.55, 1), 0.10)
            var bell = Path()
            bell.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            bell.closeSubpath()
            var c = g
            c.translateBy(x: x, y: y)
            c.scaleBy(x: squeeze, y: 1 / squeeze)
            c.translateBy(x: -x, y: -y)
            c.fill(bell, with: .linearGradient(Gradient(colors: [Ink.rgb(0.9, 0.75, 1, 0.35), Ink.rgb(0.7, 0.55, 0.95, 0.12)]),
                                               startPoint: CGPoint(x: x, y: y - r), endPoint: CGPoint(x: x, y: y)))
            for k in 0..<5 {
                var th = Path()
                let x0 = x + r * (-0.7 + 0.35 * Double(k))
                th.move(to: CGPoint(x: x0, y: y))
                for i in 1...12 {
                    let v = Double(i) / 12
                    th.addLine(to: CGPoint(x: x0 + r * 0.25 * sin(v * 5 + t * 0.8 + Double(k)), y: y + r * 2.6 * v))
                }
                g.stroke(th, with: .color(Ink.rgb(0.85, 0.7, 1, 0.14)), lineWidth: 1.2)
            }
        }
        // The floor, kelp swaying.
        Ink.land(&g, size, floor, base: h * 0.97, height: h * 0.14, fill: .color(Ink.rgb(0.015, 0.05, 0.09)))
        for k in kelp {
            var p = Path()
            let x0 = k.x * w
            p.move(to: CGPoint(x: x0, y: h))
            for i in 1...16 {
                let v = Double(i) / 16
                let sway = sin(t * 0.35 + k.phase + v * 2) * v * w * 0.025
                p.addLine(to: CGPoint(x: x0 + sway, y: h - k.height * h * v))
            }
            g.stroke(p, with: .color(Ink.rgb(0.03, 0.14, 0.12, 0.85)), style: StrokeStyle(lineWidth: k.width, lineCap: .round, lineJoin: .round))
        }
        // Bubbles rising in two thin streams.
        for k in 0..<2 {
            for i in 0..<9 {
                let p = Ink.frac(t / 9 + Double(i) / 9 + Double(k) * 0.37)
                let x = w * (0.3 + 0.45 * Double(k)) + 6 * sin(p * 12 + Double(i))
                let y = h * (0.95 - 0.9 * p)
                let r = 1.5 + 2.5 * p
                g.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Ink.rgb(0.8, 0.95, 1, 0.25 * (1 - p))), lineWidth: 1)
            }
        }
        Ink.vignette(&g, size, 0.5)
    }
}

// MARK: - Desert stars

/// A desert at night: the sky turning slowly around the pole, the Milky Way, smooth dunes with
/// moonlit edges, and once in a while a slow, soft shooting star.
enum DunesArt {
    static let stars = Ink.stars(seed: 601, count: 320)
    static let milky: [(Double, Double, Double)] = {
        var g = Seeded(602)
        return (0..<260).map { _ in
            let u = g.next()
            let spread = (g.next() + g.next() + g.next() - 1.5) * 0.09
            return (u, spread, 0.3 + 0.9 * pow(g.next(), 3))
        }
    }()

    static func dune(_ g: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, base: Double, amp: Double, freq: Double, phase: Double,
                     fill: Color, rim: Color) {
        var p = Path(), edge = Path()
        p.move(to: CGPoint(x: 0, y: h))
        for i in 0...80 {
            let u = Double(i) / 80
            let y = h * (base - amp * (0.5 + 0.5 * sin(u * freq + phase)) - amp * 0.3 * sin(u * freq * 2.3 + phase * 1.7))
            let pt = CGPoint(x: w * u, y: y)
            p.addLine(to: pt)
            if i == 0 { edge.move(to: pt) } else { edge.addLine(to: pt) }
        }
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        g.fill(p, with: .color(fill))
        g.stroke(edge, with: .color(rim), lineWidth: 1.5)
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.02, 0.02, 0.07), 0), (Ink.rgb(0.05, 0.05, 0.14), 0.55), (Ink.rgb(0.16, 0.11, 0.20), 0.72)])
        // The sky turns: one turn in about two hours, around a pole above the frame.
        let pivot = CGPoint(x: w * 0.35, y: -h * 0.6)
        let turn = t * 2 * .pi / 7200
        // The Milky Way: a band of faint light and dust.
        var band = g
        band.translateBy(x: pivot.x, y: pivot.y)
        band.rotate(by: .radians(turn))
        band.translateBy(x: -pivot.x, y: -pivot.y)
        for k in 0..<6 {
            let u = Double(k) / 5
            let c = CGPoint(x: w * (-0.1 + 1.2 * u), y: h * (0.62 - 0.55 * u))
            Ink.glow(&band, c, max(w, h) * 0.16, Ink.rgb(0.75, 0.72, 0.95), 0.05)
        }
        for (u, spread, b) in milky {
            let x = w * (-0.1 + 1.2 * u) + spread * w * 0.6
            let y = h * (0.62 - 0.55 * u) + spread * h
            band.fill(Path(ellipseIn: CGRect(x: x - 0.7, y: y - 0.7, width: 1.4, height: 1.4)), with: .color(Ink.rgb(0.95, 0.93, 1, 0.25 * b)))
        }
        Ink.drawStars(&g, size, stars, t, top: 0, bottom: 0.72, alpha: 1, pivot: pivot, turn: turn)
        // A rare shooting star: slow, soft, about once a minute.
        let cycle = 70.0
        let k = (t / cycle).rounded(.down)
        let p = (t - k * cycle) / 2.4
        if p < 1 {
            var rng = Seeded(UInt64(abs(k) + 7))
            let x0 = w * (0.2 + 0.6 * rng.next()), y0 = h * (0.08 + 0.25 * rng.next())
            let dx = w * 0.18, dy = h * 0.08
            let head = CGPoint(x: x0 + dx * p, y: y0 + dy * p)
            let tail = CGPoint(x: head.x - dx * 0.35, y: head.y - dy * 0.35)
            var s = Path()
            s.move(to: tail)
            s.addLine(to: head)
            let a = sin(p * .pi) * 0.5
            g.stroke(s, with: .linearGradient(Gradient(colors: [Ink.rgb(1, 1, 1, 0), Ink.rgb(1, 0.97, 0.9, a)]), startPoint: tail, endPoint: head), lineWidth: 1.6)
        }
        // A low warm glow where the sun went down long ago.
        Ink.glow(&g, CGPoint(x: w * 0.2, y: h * 0.75), max(w, h) * 0.5, Ink.rgb(0.55, 0.3, 0.45), 0.12)
        dune(&g, w, h, base: 0.80, amp: 0.10, freq: 4.2, phase: 0.6, fill: Ink.rgb(0.10, 0.08, 0.16), rim: Ink.rgb(0.55, 0.48, 0.72, 0.25))
        dune(&g, w, h, base: 0.90, amp: 0.12, freq: 3.1, phase: 2.2 + 0.02 * sin(t / 40), fill: Ink.rgb(0.07, 0.05, 0.11), rim: Ink.rgb(0.62, 0.52, 0.78, 0.3))
        dune(&g, w, h, base: 1.02, amp: 0.14, freq: 2.2, phase: 4.1, fill: Ink.rgb(0.04, 0.03, 0.07), rim: Ink.rgb(0.7, 0.58, 0.85, 0.35))
        Ink.vignette(&g, size, 0.4)
    }
}

// MARK: - Koi pond

/// A pond seen from above: koi gliding in slow curves under the surface, lily pads, a few lotus
/// flowers, the light moving on the water, and rings that spread when a fish touches the surface.
enum KoiArt {
    struct Koi { var ax, ay, fx, fy, px, py, size: Double; var tint: Int }
    static let koi: [Koi] = {
        var g = Seeded(701)
        return (0..<7).map { _ in Koi(ax: 0.25 + 0.15 * g.next(), ay: 0.2 + 0.15 * g.next(), fx: 0.012 + 0.012 * g.next(), fy: 0.015 + 0.015 * g.next(),
                                      px: g.next() * 6.283, py: g.next() * 6.283, size: 0.035 + 0.02 * g.next(), tint: Int(g.next() * 3) % 3) }
    }()
    struct Pad { var x, y, r, rot: Double }
    static let pads: [Pad] = {
        var g = Seeded(702)
        return (0..<9).map { _ in Pad(x: g.next(), y: g.next(), r: 0.035 + 0.03 * g.next(), rot: g.next() * 6.283) }
    }()
    static let lights: [(Double, Double, Double)] = {
        var g = Seeded(703)
        return (0..<40).map { _ in (g.next(), g.next(), g.next() * 6.283) }
    }()

    static func fishPoint(_ k: Koi, _ t: Double) -> CGPoint {
        CGPoint(x: 0.5 + k.ax * sin(t * k.fx * 2 * .pi + k.px), y: 0.5 + k.ay * sin(t * k.fy * 2 * .pi + k.py))
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [Ink.rgb(0.06, 0.20, 0.20), Ink.rgb(0.03, 0.11, 0.12), Ink.rgb(0.01, 0.05, 0.06)]),
            center: CGPoint(x: w * 0.5, y: h * 0.45), startRadius: 0, endRadius: max(w, h) * 0.8))
        // Light moving on the water.
        for (x0, y0, ph) in lights {
            let x = (x0 + 0.02 * sin(t * 0.2 + ph)) * w, y = (y0 + 0.02 * cos(t * 0.17 + ph)) * h
            let a = 0.04 + 0.04 * sin(t * 0.5 + ph)
            var p = Path()
            p.move(to: CGPoint(x: x - 30, y: y))
            p.addQuadCurve(to: CGPoint(x: x + 30, y: y + 6 * sin(ph)), control: CGPoint(x: x, y: y - 14))
            g.stroke(p, with: .color(Ink.rgb(0.7, 0.95, 0.9, max(0, a))), lineWidth: 2)
        }
        // Koi under the surface, with a soft shadow.
        let tints: [((Double, Double, Double), (Double, Double, Double))] = [((0.98, 0.45, 0.18), (1, 0.95, 0.9)), ((1, 0.95, 0.9), (0.95, 0.35, 0.2)), ((0.95, 0.62, 0.2), (0.15, 0.12, 0.12))]
        for k in koi {
            let now = fishPoint(k, t), ahead = fishPoint(k, t + 0.5)
            let x = now.x * w, y = now.y * h
            let angle = atan2((ahead.y - now.y) * h, (ahead.x - now.x) * w)
            let s = k.size * min(w, h) * 1.6
            let wag = 0.22 * sin(t * 2.4 + k.px)
            var c = g
            c.translateBy(x: x + 6, y: y + 8)
            c.rotate(by: .radians(angle))
            let body = koiPath(s, wag)
            c.fill(body, with: .color(Color.black.opacity(0.18)))
            var f = g
            f.translateBy(x: x, y: y)
            f.rotate(by: .radians(angle))
            let (main, mark) = tints[k.tint]
            f.fill(body, with: .color(Ink.rgb(main.0, main.1, main.2, 0.78)))
            f.fill(Path(ellipseIn: CGRect(x: -s * 0.1, y: -s * 0.14, width: s * 0.45, height: s * 0.28)), with: .color(Ink.rgb(mark.0, mark.1, mark.2, 0.7)))
        }
        // Rings where a fish touched the surface: one every few seconds, spreading for six.
        for i in 0..<4 {
            let period = 6.0
            let tt = t + Double(i) * period / 4 * 3.3
            let n = (tt / period).rounded(.down)
            let p = (tt - n * period) / period
            var rng = Seeded(UInt64(abs(n) * 4 + Double(i) + 3))
            let c = CGPoint(x: w * (0.15 + 0.7 * rng.next()), y: h * (0.15 + 0.7 * rng.next()))
            for r in 0..<3 {
                let rad = (20 + 160 * p) * (1 - 0.18 * Double(r))
                g.stroke(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad * 0.9, width: 2 * rad, height: 1.8 * rad)),
                         with: .color(Ink.rgb(0.8, 1, 0.95, 0.12 * (1 - p) * (1 - 0.3 * Double(r)))), lineWidth: 1.5)
            }
        }
        // Lily pads and a few lotus flowers, drifting very slowly.
        for (k, pad) in pads.enumerated() {
            let x = (pad.x + 0.01 * sin(t * 0.05 + pad.rot)) * w, y = (pad.y + 0.01 * cos(t * 0.04 + pad.rot)) * h
            let r = pad.r * min(w, h) * 1.4
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .radians(pad.rot + 0.25), endAngle: .radians(pad.rot - 0.25 + 2 * .pi), clockwise: false)
            p.closeSubpath()
            g.fill(p, with: .radialGradient(Gradient(colors: [Ink.rgb(0.28, 0.48, 0.24, 0.95), Ink.rgb(0.16, 0.34, 0.16, 0.95)]),
                                            center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
            if k % 4 == 1 {
                for j in 0..<6 {
                    let a = Double(j) * .pi / 3 + t * 0.02
                    var c = g
                    c.translateBy(x: x + r * 0.2, y: y - r * 0.1)
                    c.rotate(by: .radians(a))
                    c.fill(Path(ellipseIn: CGRect(x: -r * 0.12, y: -r * 0.45, width: r * 0.24, height: r * 0.45)), with: .color(Ink.rgb(0.98, 0.86, 0.9, 0.85)))
                }
                Ink.glow(&g, CGPoint(x: x + r * 0.2, y: y - r * 0.1), r * 0.5, Ink.rgb(1, 0.9, 0.6), 0.35)
            }
        }
        Ink.vignette(&g, size, 0.55)
    }

    /// A koi from above, nose to the right: a long tapered body and a tail that sways.
    static func koiPath(_ s: Double, _ wag: Double) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: s * 0.55, y: 0))
        p.addCurve(to: CGPoint(x: -s * 0.45, y: s * 0.08 + wag * s * 0.3), control1: CGPoint(x: s * 0.45, y: s * 0.2), control2: CGPoint(x: -s * 0.1, y: s * 0.17))
        p.addLine(to: CGPoint(x: -s * 0.85, y: s * 0.22 + wag * s))
        p.addLine(to: CGPoint(x: -s * 0.75, y: wag * s))
        p.addLine(to: CGPoint(x: -s * 0.85, y: -s * 0.22 + wag * s))
        p.addLine(to: CGPoint(x: -s * 0.45, y: -s * 0.08 + wag * s * 0.3))
        p.addCurve(to: CGPoint(x: s * 0.55, y: 0), control1: CGPoint(x: -s * 0.1, y: -s * 0.17), control2: CGPoint(x: s * 0.45, y: -s * 0.2))
        p.closeSubpath()
        return p
    }
}

// MARK: - Campfire

/// A campfire under the stars: flames that lean and lick, embers rising and fading, the warm light
/// on the ground around it, dark trees at the edges.
enum HearthArt {
    struct Ember { var x, rise, sway, phase, life, size: Double }
    static let embers: [Ember] = {
        var g = Seeded(801)
        return (0..<44).map { _ in Ember(x: (g.next() - 0.5) * 0.08, rise: 0.04 + 0.05 * g.next(), sway: 0.01 + 0.03 * g.next(), phase: g.next(),
                                         life: 4 + 5 * g.next(), size: 1 + 1.8 * g.next()) }
    }()
    static let stars = Ink.stars(seed: 802, count: 110)
    static let trees = Ink.ridge(seed: 803, octaves: 6, start: 5)

    static func flame(_ g: inout GraphicsContext, _ base: CGPoint, _ width: Double, _ height: Double, _ lean: Double, _ color: Color, _ a: Double) {
        var p = Path()
        p.move(to: CGPoint(x: base.x - width / 2, y: base.y))
        p.addCurve(to: CGPoint(x: base.x + lean, y: base.y - height),
                   control1: CGPoint(x: base.x - width * 0.55, y: base.y - height * 0.45),
                   control2: CGPoint(x: base.x + lean * 0.6 - width * 0.15, y: base.y - height * 0.75))
        p.addCurve(to: CGPoint(x: base.x + width / 2, y: base.y),
                   control1: CGPoint(x: base.x + lean * 0.6 + width * 0.15, y: base.y - height * 0.75),
                   control2: CGPoint(x: base.x + width * 0.55, y: base.y - height * 0.45))
        p.closeSubpath()
        g.fill(p, with: .linearGradient(Gradient(colors: [color.opacity(a), color.opacity(a * 0.5), color.opacity(0)]),
                                        startPoint: base, endPoint: CGPoint(x: base.x + lean, y: base.y - height)))
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.02, 0.02, 0.06), 0), (Ink.rgb(0.05, 0.04, 0.09), 0.6), (Ink.rgb(0.07, 0.04, 0.05), 1)])
        Ink.drawStars(&g, size, stars, t, top: 0, bottom: 0.55, alpha: 0.7)
        Ink.land(&g, size, trees, base: h * 0.62, height: h * 0.28, fill: .color(Ink.rgb(0.015, 0.015, 0.03)))
        let base = CGPoint(x: w * 0.5, y: h * 0.8)
        // The fire's light: a slow, small flicker, never a flash.
        let flick = 1 + 0.05 * sin(t * 1.3) + 0.03 * sin(t * 2.9 + 1) + 0.02 * sin(2 * .pi * t / 10)
        Ink.glow(&g, base, max(w, h) * 0.55 * flick, Ink.rgb(1, 0.45, 0.15), 0.22)
        g.fill(Path(CGRect(x: 0, y: h * 0.74, width: w, height: h * 0.26)), with: .color(Ink.rgb(0.05, 0.03, 0.03)))
        g.fill(Path(ellipseIn: CGRect(x: base.x - w * 0.4, y: base.y - h * 0.07, width: w * 0.8, height: h * 0.2)),
               with: .radialGradient(Gradient(colors: [Ink.rgb(1, 0.5, 0.2, 0.3 * flick), Ink.rgb(1, 0.45, 0.15, 0)]),
                                     center: CGPoint(x: base.x, y: base.y + h * 0.03), startRadius: 0, endRadius: w * 0.4))
        // Stones around the fire.
        for k in 0..<9 {
            let a = Double(k) / 9 * 2 * .pi
            let x = base.x + cos(a) * w * 0.075, y = base.y + h * 0.012 + sin(a) * h * 0.022
            let r = h * (0.016 + 0.004 * sin(Double(k) * 3))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 1.3, y: y - r, width: r * 2.6, height: r * 2)), with: .color(Ink.rgb(0.12, 0.08, 0.08)))
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r)), with: .color(Ink.rgb(0.6, 0.3, 0.15, 0.22 * flick)))
        }
        // Logs.
        for (dx, rot) in [(-0.02, -0.25), (0.02, 0.3), (0.0, 0.05)] {
            var c = g
            c.translateBy(x: base.x + w * dx, y: base.y - h * 0.008)
            c.rotate(by: .radians(rot))
            c.fill(Path(roundedRect: CGRect(x: -w * 0.06, y: -h * 0.012, width: w * 0.12, height: h * 0.024), cornerRadius: h * 0.01), with: .color(Ink.rgb(0.16, 0.08, 0.05)))
            c.fill(Path(roundedRect: CGRect(x: -w * 0.05, y: -h * 0.012, width: w * 0.1, height: h * 0.006), cornerRadius: h * 0.003),
                   with: .color(Ink.rgb(1, 0.45, 0.12, 0.35 * flick)))
        }
        // Flames: outer red, then orange, then a yellow core; each leans and licks on its own.
        let layers: [(Color, Double, Double, Double)] = [(Ink.rgb(0.95, 0.25, 0.08), 0.5, 1.0, 1.0), (Ink.rgb(1, 0.5, 0.12), 0.65, 0.8, 0.78),
                                                         (Ink.rgb(1, 0.82, 0.35), 0.75, 0.55, 0.5)]
        for (k, (color, a, hs, ws)) in layers.enumerated() {
            for j in 0..<4 {
                let jj = Double(j), kk = Double(k)
                let x = base.x + w * 0.035 * (jj - 1.5) * ws
                let hh = h * 0.22 * hs * (0.75 + 0.12 * sin(t * (1.1 + 0.3 * jj) + jj * 2 + kk) + 0.08 * sin(t * 2.3 + jj * 5 + kk * 3)) * (1 - 0.18 * abs(jj - 1.5))
                let lean = w * 0.012 * sin(t * 0.7 + jj + kk) + w * 0.006 * sin(t * 1.9 + jj * 3)
                flame(&g, CGPoint(x: x, y: base.y), w * 0.045 * ws, hh, lean, color, a)
            }
        }
        // Embers rising, swaying, fading.
        for e in embers {
            let p = Ink.frac(t / e.life + e.phase)
            let x = base.x + e.x * w + e.sway * w * sin(p * 6 + e.phase * 6) * p
            let y = base.y - h * 0.08 - e.rise * h * 9 * p
            let a = (1 - p) * (0.5 + 0.5 * sin(t * 3 + e.phase * 9))
            Ink.glow(&g, CGPoint(x: x, y: y), e.size * 5, Ink.rgb(1, 0.6, 0.25), 0.25 * a)
            g.fill(Path(ellipseIn: CGRect(x: x - e.size / 2, y: y - e.size / 2, width: e.size, height: e.size)), with: .color(Ink.rgb(1, 0.82, 0.5, 0.9 * a)))
        }
        Ink.vignette(&g, size, 0.55)
    }
}

// MARK: - First snow

/// Snow falling at dusk over a pine forest: hills fading into blue, a far cabin with a warm window,
/// flakes at three depths drifting in a light wind.
enum SnowArt {
    struct Flake { var x, y, size, fall, sway, phase: Double; var depth: Int }
    static let flakes: [Flake] = {
        var g = Seeded(901)
        return (0..<200).map { _ in
            let r = g.next()
            let depth = r < 0.5 ? 0 : (r < 0.85 ? 1 : 2)
            return Flake(x: g.next(), y: g.next(), size: [1.2, 2.2, 3.6][depth] * (0.7 + 0.6 * g.next()), fall: [0.012, 0.02, 0.032][depth] * (0.8 + 0.4 * g.next()),
                         sway: 0.006 + 0.014 * g.next(), phase: g.next() * 6.283, depth: depth)
        }
    }()
    static let hills = Ink.ridge(seed: 902, octaves: 5, start: 2)
    static let farPines = Ink.ridge(seed: 903, octaves: 6, start: 9)
    static let nearPines = Ink.ridge(seed: 904, octaves: 6, start: 7)

    /// A pine line: small triangles along a ridge, so the trees stand up out of it.
    static func pines(_ g: inout GraphicsContext, _ size: CGSize, _ r: [Double], base: CGFloat, height: CGFloat, treeH: CGFloat, color: Color, seed: UInt64) {
        Ink.land(&g, size, r, base: base, height: height, fill: .color(color))
        var rng = Seeded(seed)
        let w = size.width
        var p = Path()
        let count = Int(w / (treeH * 0.45))
        for _ in 0..<count {
            let u = rng.next()
            let j = Int(u * Double(r.count - 1))
            let x = w * u, y = base - height * r[j] + 2
            let th = treeH * (0.6 + 0.6 * rng.next())
            p.move(to: CGPoint(x: x, y: y - th))
            p.addLine(to: CGPoint(x: x + th * 0.22, y: y))
            p.addLine(to: CGPoint(x: x - th * 0.22, y: y))
            p.closeSubpath()
        }
        g.fill(p, with: .color(color))
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.10, 0.13, 0.24), 0), (Ink.rgb(0.26, 0.28, 0.42), 0.5), (Ink.rgb(0.45, 0.42, 0.52), 0.68)])
        Ink.glow(&g, CGPoint(x: w * 0.3, y: h * 0.62), max(w, h) * 0.5, Ink.rgb(0.95, 0.7, 0.7), 0.10)
        Ink.land(&g, size, hills, base: h * 0.64, height: h * 0.12, fill: .color(Ink.rgb(0.55, 0.58, 0.70)))
        pines(&g, size, farPines, base: h * 0.70, height: h * 0.06, treeH: h * 0.07, color: Ink.rgb(0.30, 0.34, 0.45), seed: 905)
        // A far cabin with a warm window, breathing light.
        let cabin = CGPoint(x: w * 0.64, y: h * 0.735)
        let breath = 0.5 + 0.5 * sin(2 * .pi * t / 10)
        Ink.glow(&g, cabin, h * 0.09, Ink.rgb(1, 0.72, 0.4), 0.22 + 0.06 * breath)
        g.fill(Path(CGRect(x: cabin.x - h * 0.022, y: cabin.y - h * 0.012, width: h * 0.044, height: h * 0.024)), with: .color(Ink.rgb(0.18, 0.16, 0.2)))
        var roof = Path()
        roof.move(to: CGPoint(x: cabin.x - h * 0.028, y: cabin.y - h * 0.012))
        roof.addLine(to: CGPoint(x: cabin.x, y: cabin.y - h * 0.03))
        roof.addLine(to: CGPoint(x: cabin.x + h * 0.028, y: cabin.y - h * 0.012))
        roof.closeSubpath()
        g.fill(roof, with: .color(Ink.rgb(0.85, 0.88, 0.95)))
        g.fill(Path(CGRect(x: cabin.x - h * 0.008, y: cabin.y - h * 0.006, width: h * 0.01, height: h * 0.008)), with: .color(Ink.rgb(1, 0.8, 0.45, 0.9)))
        pines(&g, size, nearPines, base: h * 0.84, height: h * 0.07, treeH: h * 0.16, color: Ink.rgb(0.12, 0.15, 0.22), seed: 906)
        // The snowy ground.
        g.fill(Path(CGRect(x: 0, y: h * 0.84, width: w, height: h * 0.16)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.70, 0.74, 0.86), Ink.rgb(0.50, 0.54, 0.68)]), startPoint: CGPoint(x: 0, y: h * 0.84), endPoint: CGPoint(x: 0, y: h)))
        // Snow at three depths in a light, slowly changing wind.
        let wind = 0.01 * sin(t * 0.05) + 0.006 * sin(t * 0.13 + 1)
        for f in flakes {
            let speed = [0.6, 0.8, 1.0][f.depth]
            let x = Ink.frac(f.x + wind * t * speed + f.sway * sin(t * 0.4 + f.phase)) * w
            let y = Ink.frac(f.y + f.fall * t) * h * 1.05 - h * 0.02
            let a = [0.45, 0.7, 0.85][f.depth]
            let r = f.size
            if f.depth == 2 { Ink.glow(&g, CGPoint(x: x, y: y), r * 2.5, Ink.rgb(1, 1, 1), 0.12) }
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Ink.rgb(0.97, 0.98, 1, a)))
        }
        Ink.vignette(&g, size, 0.4)
    }
}
