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
    static func draw(_ theme: BreakTheme, _ g: inout GraphicsContext, _ size: CGSize, _ t: Double, picture: Bool = false) {
        // The painted scene (PaintedScenes.swift) when its art is in the app, or its picture when
        // one is asked for; the drawn one if not.
        if PaintedScenes.draw(theme, &g, size, t, picture: picture) { return }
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

    /// A light from each scene for the break screen's progress line: the petals' pink, the
    /// sunset's peach, the aurora's green, the campfire's ember, and so on.
    static func accent(_ theme: BreakTheme) -> Color {
        switch theme {
        case .petals: Color(red: 1, green: 0.78, blue: 0.86).opacity(0.75)
        case .shore: Color(red: 1, green: 0.8, blue: 0.62).opacity(0.7)
        case .rain: Color(red: 0.78, green: 0.84, blue: 0.96).opacity(0.6)
        case .aurora: Color(red: 0.5, green: 0.95, blue: 0.7).opacity(0.65)
        case .fireflies: Color(red: 0.86, green: 1, blue: 0.5).opacity(0.65)
        case .deep: Color(red: 0.55, green: 0.82, blue: 1).opacity(0.65)
        case .dunes: Color(red: 0.95, green: 0.86, blue: 0.86).opacity(0.6)
        case .koi: Color(red: 1, green: 0.85, blue: 0.9).opacity(0.65)
        case .hearth: Color(red: 1, green: 0.62, blue: 0.32).opacity(0.75)
        case .snow: Color(red: 0.92, green: 0.94, blue: 1).opacity(0.65)
        }
    }
}

// MARK: - Shared drawing helpers

enum Ink {
    static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color { Color(red: r, green: g, blue: b).opacity(a) }

    static func frac(_ x: Double) -> Double { x - x.rounded(.down) }

    /// 0 below `a`, 1 above `b`, an S-curve between.
    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let u = max(0, min(1, (x - a) / (b - a)))
        return u * u * (3 - 2 * u)
    }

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
    /// tall. Drawn 60 to 135 points tall, its smallest bumps are a few points, so on screen a bare
    /// ridge measures close to a smooth line (dimension 1.0, tools/scene_fractal.py); trees on it
    /// bring a skyline toward the 1.3 people rest with (docs/BREAK_RESEARCH.md, section 7).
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
            // Unshifted, point i is r[i]. (frac(u) wrapped the last point, u = 1, back to r[0],
            // and the ridge jumped there: a light sliver at the right edge of every hill line.)
            let j = shift == 0 ? i : min(n - 1, Int(frac(u + shift) * Double(n - 1)))
            p.addLine(to: CGPoint(x: w * u, y: base - height * r[j]))
        }
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        g.fill(p, with: fill)
    }

    /// A pine line: small triangles standing on a ridge, so it reads as forest.
    static func pines(_ g: inout GraphicsContext, _ size: CGSize, _ r: [Double], base: CGFloat, height: CGFloat, treeH: CGFloat, color: Color, seed: UInt64) {
        land(&g, size, r, base: base, height: height, fill: .color(color))
        var rng = Seeded(seed)
        let w = size.width
        var p = Path()
        let count = Int(w / (treeH * 0.45))
        // Where the ground under a tree's foot.
        func ground(_ x: Double) -> Double {
            let k = max(0, min(r.count - 1, Int((x / w * Double(r.count - 1)).rounded())))
            return base - height * r[k] + 2
        }
        for _ in 0..<count {
            let u = rng.next()
            let j = Int(u * Double(r.count - 1))
            let x = w * u, y = base - height * r[j] + 2
            let th = treeH * (0.6 + 0.6 * rng.next())
            let half = th * 0.22
            // Each corner of the foot reaches down to the ground at its own place, so a tree on a
            // slope stands on it (a flat foot left one corner hanging over the downhill side).
            p.move(to: CGPoint(x: x, y: y - th))
            p.addLine(to: CGPoint(x: x + half, y: max(y, ground(x + half))))
            p.addLine(to: CGPoint(x: x - half, y: max(y, ground(x - half))))
            p.closeSubpath()
        }
        g.fill(p, with: .color(color))
    }

    /// A wood's edge: round crowns on short trunks along a ridge, so it reads as trees, not rock.
    static func crowns(_ g: inout GraphicsContext, _ size: CGSize, _ r: [Double], base: CGFloat, height: CGFloat, crown: CGFloat, color: Color, seed: UInt64) {
        land(&g, size, r, base: base, height: height * 0.5, fill: .color(color))
        var rng = Seeded(seed)
        let w = size.width
        var p = Path()
        let count = Int(w / (crown * 0.55))
        for _ in 0..<count {
            let u = rng.next()
            let j = Int(u * Double(r.count - 1))
            let top = base - height * 0.5 * r[j]
            let rad = crown * (0.5 + 0.7 * rng.next())
            let cy = top - rad * (0.3 + 0.9 * rng.next())
            p.addEllipse(in: CGRect(x: w * u - rad, y: cy - rad, width: 2 * rad, height: 2 * rad))
            p.addRect(CGRect(x: w * u - rad * 0.06, y: cy, width: rad * 0.12, height: top - cy + 2))
        }
        g.fill(p, with: .color(color))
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
        // Its disc stays under 85% white (BREAK_RESEARCH section 1: dark enough for a dim room; it
        // measured 90%).
        g.fill(Path(ellipseIn: CGRect(x: sun.x - h * 0.045, y: sun.y - h * 0.045, width: h * 0.09, height: h * 0.09)), with: .color(Ink.rgb(0.96, 0.82, 0.66, 0.88)))
        // Long thin clouds drifting right.
        for c in clouds {
            let x = (Ink.frac(c.x + c.speed * t) * 1.6 - 0.3) * w
            let rect = CGRect(x: x - c.w * w / 2, y: c.y * h, width: c.w * w, height: c.h * h)
            g.fill(Path(ellipseIn: rect), with: .linearGradient(Gradient(colors: [Ink.rgb(1, 0.72, 0.62, c.alpha), Ink.rgb(0.6, 0.4, 0.55, c.alpha * 0.6)]),
                                                               startPoint: CGPoint(x: rect.midX, y: rect.maxY), endPoint: CGPoint(x: rect.midX, y: rect.minY)))
        }
        // Now and then three gulls glide across, far off, their wings beating slowly (in the air
        // for 42 of every 70 seconds).
        let flight = Ink.frac(t / 70)
        if flight < 0.6 {
            let u = flight / 0.6
            for k in 0..<3 {
                let kk = Double(k)
                let x = w * (-0.1 + 1.2 * u) - w * 0.035 * kk
                let y = h * (0.2 + 0.03 * kk + 0.015 * sin(u * 6 + kk))
                let s = h * (0.012 - 0.002 * kk)
                let flap = sin(t * 2.6 + kk * 1.7)
                var b = Path()
                b.move(to: CGPoint(x: x - s * 1.6, y: y - s * 0.5 * flap))
                b.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - s * 0.8, y: y - s * (0.4 + 0.6 * flap)))
                b.addQuadCurve(to: CGPoint(x: x + s * 1.6, y: y - s * 0.5 * flap), control: CGPoint(x: x + s * 0.8, y: y - s * (0.4 + 0.6 * flap)))
                g.stroke(b, with: .color(Ink.rgb(0.22, 0.15, 0.24, 0.5)), style: StrokeStyle(lineWidth: max(1, s * 0.22), lineCap: .round, lineJoin: .round))
            }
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
        for i in 0...140 {
            let u = Double(i) / 140
            let y = edge + h * (0.007 * sin(u * 9.1 + t * 0.2) + 0.004 * sin(u * 23.7 - t * 0.15) + 0.0025 * sin(u * 51 + t * 0.3 + phase * 4))
            edgePts.append(CGPoint(x: w * u, y: y))
        }
        for p in edgePts { front.addLine(to: p) }
        front.addLine(to: CGPoint(x: w, y: shore - 2))
        front.closeSubpath()
        g.fill(front, with: .linearGradient(Gradient(colors: [Ink.rgb(0.32, 0.30, 0.42, 0.85), Ink.rgb(0.55, 0.48, 0.56, 0.5)]),
                                            startPoint: CGPoint(x: 0, y: shore), endPoint: CGPoint(x: 0, y: edge)))
        var foam = Path()
        for (k, p) in edgePts.enumerated() { if k == 0 { foam.move(to: p) } else { foam.addLine(to: p) } }
        let foamA = 0.25 + 0.35 * (phase < 0.45 ? 1 : max(0, 1 - (phase - 0.45) / 0.5))
        g.stroke(foam, with: .color(Ink.rgb(1, 0.9, 0.86, foamA * 0.12)), style: StrokeStyle(lineWidth: 22, lineCap: .round, lineJoin: .round))
        g.stroke(foam, with: .color(Ink.rgb(1, 0.92, 0.88, foamA * 0.3)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
        g.stroke(foam, with: .color(Ink.rgb(1, 0.95, 0.92, foamA * 0.8)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        // The wet sand shines after the water leaves.
        if phase > 0.4 {
            let wet = shore + h * 0.13 * (1 - pow(min(1, (phase - 0.4) / 0.35), 2) * 0.4)
            g.fill(Path(CGRect(x: 0, y: edge, width: w, height: max(0, wet - edge))),
                   with: .color(Ink.rgb(0.98, 0.70, 0.55, 0.06 * (1 - (phase - 0.4) / 0.6))))
            // For a moment the wet sand mirrors the sun: a warm streak below it that fades as
            // the sand dries.
            let r = (wet - edge) * 0.5
            if r > 2 {
                var mirror = g
                mirror.translateBy(x: sun.x, y: (edge + wet) / 2)
                mirror.scaleBy(x: 0.45, y: 1)
                let a = 0.24 * (1 - (phase - 0.4) / 0.6)
                mirror.fill(Path(ellipseIn: CGRect(x: -r * 1.6, y: -r, width: r * 3.2, height: 2 * r)),
                            with: .radialGradient(Gradient(colors: [Ink.rgb(1, 0.84, 0.62, a), Ink.rgb(1, 0.72, 0.52, a * 0.4), Ink.rgb(1, 0.72, 0.52, 0)]),
                                                  center: .zero, startRadius: 0, endRadius: r * 1.6))
            }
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
        return (0..<240).map { _ in Drop(x: g.next(), y: g.next(), r: 1.6 + 5.5 * pow(g.next(), 2)) }
    }()
    static let runners: [Runner] = {
        var g = Seeded(203)
        return (0..<14).map { _ in Runner(x: g.next(), speed: 0.012 + 0.03 * g.next(), phase: g.next() * 6.283, r: 3 + 3 * g.next(), start: g.next()) }
    }()
    struct Streak { var x, speed, phase, length, rank: Double }
    /// The rain falling beyond the glass; `rank` decides how heavy the shower must be for it to show.
    static let streaks: [Streak] = {
        var g = Seeded(204)
        return (0..<110).enumerated().map { i, _ in
            // Far off across the street, so it crosses the screen in one and a half to three
            // seconds: soft and slow enough for a calm screen (SPEC 4v), still clearly rain.
            Streak(x: g.next(), speed: 0.35 + 0.3 * g.next(), phase: g.next(), length: 0.025 + 0.03 * g.next(), rank: Double(i) / 110)
        }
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
        // The rain beyond the glass, out of focus, falling through the city's light: more of it
        // as the shower grows, less as it eases, as you hear it on the window (RainShower, on
        // the scene's clock).
        let heavy = (RainShower.intensity(t) - 0.24) / 0.76
        g.drawLayer { layer in
            layer.addFilter(.blur(radius: max(1, w * 0.0012)))
            var falling = Path()
            for s in streaks {
                // Each fall decides at its top whether it falls, by the shower then: a streak
                // never appears or vanishes in mid-air.
                let fall = s.phase + s.speed * t
                let n = fall.rounded(.down)
                guard (RainShower.intensity((n - s.phase) / s.speed) - 0.24) / 0.76 * 1.05 > s.rank else { continue }
                let p = fall - n
                let y = (p * 1.3 - 0.15) * h, x = (s.x + 0.12 * p) * w
                let len = s.length * h
                falling.move(to: CGPoint(x: x, y: y))
                falling.addLine(to: CGPoint(x: x - len * 0.12 * w / (1.3 * h), y: y - len))   // along its fall
            }
            layer.stroke(falling, with: .color(Ink.rgb(0.78, 0.82, 0.92, 0.13 * (0.6 + 0.4 * heavy))), lineWidth: 1.5)
        }
        // The breath of fog on the glass, a little stronger low down; it comes and goes on a
        // 10-second cycle (6 breaths a minute, BREAK_RESEARCH section 1).
        let fog = 0.85 + 0.3 * (0.5 + 0.5 * sin(2 * .pi * t / 10))
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Ink.rgb(0.7, 0.75, 0.85, 0.02 * fog), Ink.rgb(0.7, 0.75, 0.85, 0.07 * fog)]),
                                                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        // Drops that cling: a dark rim and a light that catches the top.
        for d in drops {
            let x = d.x * w, y = d.y * h, r = d.r
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 1.1, width: 2 * r, height: 2.2 * r)), with: .color(Ink.rgb(0.02, 0.03, 0.06, 0.35)))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 0.8, y: y - r * 0.9, width: 1.6 * r, height: 1.8 * r)), with: .color(Ink.rgb(0.55, 0.6, 0.72, 0.22)))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 0.45, y: y - r * 0.75, width: r * 0.6, height: r * 0.5)), with: .color(Ink.rgb(1, 0.95, 0.88, 0.45)))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 0.5, y: y + r * 0.35, width: r, height: r * 0.45)), with: .color(Ink.rgb(1, 0.85, 0.6, 0.1)))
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
        // The window's frame: a slim dark cross (off to the side, clear of the break screen's line),
        // its edges catching a little of the city's light.
        let mx = w * 0.8, my = h * 0.34, bar = h * 0.02
        let wood = Ink.rgb(0.025, 0.025, 0.04, 0.94)
        g.fill(Path(CGRect(x: mx - bar / 2, y: 0, width: bar, height: h)), with: .color(wood))
        g.fill(Path(CGRect(x: 0, y: my - bar / 2, width: w, height: bar)), with: .color(wood))
        g.fill(Path(CGRect(x: mx - bar / 2, y: 0, width: 1.5, height: h)), with: .color(Ink.rgb(1, 0.85, 0.7, 0.1)))
        g.fill(Path(CGRect(x: 0, y: my + bar / 2 - 1.5, width: w, height: 1.5)), with: .color(Ink.rgb(1, 0.85, 0.7, 0.12)))
        Ink.vignette(&g, size, 0.5)
    }
}

// MARK: - Aurora

/// The northern lights over a still lake: soft curtains of green with a violet edge that fold and
/// drift, fine rays moving along them, stars, dark mountains, and the lights again in the water.
enum AuroraArt {
    static let stars = Ink.stars(seed: 301, count: 260)
    static let far = Ink.ridge(seed: 302, octaves: 6, start: 3)
    static let near = Ink.ridge(seed: 303, octaves: 5, start: 2)

    /// The lower edge of curtain k at u (0 ... 1 across), as a share of the height.
    static func edge(_ k: Int, _ u: Double, _ t: Double) -> Double {
        let kk = Double(k)
        return 0.30 + 0.075 * kk + 0.055 * sin(u * 4.6 + t * 0.045 + kk * 1.7) + 0.03 * sin(u * 10.3 - t * 0.07 + kk)
            + 0.012 * sin(u * 21 + t * 0.11 + kk * 2)
    }

    /// How tall curtain k is at u (share of the height).
    static func tall(_ k: Int, _ u: Double, _ t: Double) -> Double {
        let kk = Double(k)
        return 0.15 + 0.06 * sin(u * 6.3 + t * 0.06 + kk) + 0.04 * sin(u * 13.7 - t * 0.09 + kk * 3)
    }

    static func curtains(_ g: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ t: Double, mirror: CGFloat?, fade: Double) {
        let colors: [(Double, Double, Double)] = [(0.32, 1.0, 0.62), (0.28, 0.92, 0.78), (0.5, 0.95, 0.55)]
        let n = 96
        for k in 0..<3 {
            let (cr, cg, cb) = colors[k]
            let strength = (0.75 + 0.25 * sin(t * 0.08 + Double(k) * 2)) * fade
            // Soft overlapping columns (three wide), so the light is smooth, not striped.
            for i in 0..<n {
                let u = (Double(i) + 0.5) / Double(n)
                let base = edge(k, u, t) * h
                let height = tall(k, u, t) * h
                let pulse = 0.5 + 0.5 * sin(u * 9 + t * 0.35 + Double(k) * 2)
                let a = (0.04 + 0.032 * pulse) * strength
                let x = w * u
                let width = w / Double(n) * 3
                var rect = CGRect(x: x - width / 2, y: base - height, width: width, height: height * 1.04)
                var start = CGPoint(x: x, y: rect.minY), end = CGPoint(x: x, y: rect.maxY)
                if let m = mirror {
                    rect = CGRect(x: rect.minX, y: 2 * m - rect.maxY, width: rect.width, height: rect.height)
                    start = CGPoint(x: x, y: rect.maxY)
                    end = CGPoint(x: x, y: rect.minY)
                }
                g.fill(Path(rect), with: .linearGradient(Gradient(stops: [
                    .init(color: Ink.rgb(0.72, 0.45, 0.95, 0), location: 0),
                    .init(color: Ink.rgb(0.62, 0.5, 0.95, a * 0.5), location: 0.45),
                    .init(color: Ink.rgb(cr, cg, cb, a), location: 0.86),
                    .init(color: Ink.rgb(cr, cg, cb, a * 0.2), location: 1)]), startPoint: start, endPoint: end))
            }
            // The bright lower hem.
            var hem = Path()
            for i in 0...120 {
                let u = Double(i) / 120
                var y = edge(k, u, t) * h
                if let m = mirror { y = 2 * m - y }
                if i == 0 { hem.move(to: CGPoint(x: 0, y: y)) } else { hem.addLine(to: CGPoint(x: w * u, y: y)) }
            }
            g.stroke(hem, with: .color(Ink.rgb(cr, cg, cb, 0.05 * strength)), style: StrokeStyle(lineWidth: h * 0.03, lineCap: .round, lineJoin: .round))
            g.stroke(hem, with: .color(Ink.rgb(0.8, 1, 0.85, 0.07 * strength)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            // Fine rays that travel slowly along the curtain.
            for i in 0..<70 {
                // Unevenly spaced, as real rays are (evenly spaced ones read as a barcode).
                let u = Ink.frac(Double(i) / 70 + 0.011 * sin(Double(i) * 12.9898 + Double(k) * 4.1) + t * 0.002 * (k % 2 == 0 ? 1 : -1))
                let base = edge(k, u, t) * h
                let height = tall(k, u, t) * h * 0.85
                let a = 0.08 * strength * (0.5 + 0.5 * sin(Double(i) * 2.3 + t * 0.5))
                var y0 = base - height, y1 = base
                if let m = mirror { y0 = 2 * m - base + height; y1 = 2 * m - base }
                var p = Path()
                p.move(to: CGPoint(x: w * u, y: y0))
                p.addLine(to: CGPoint(x: w * u, y: y1))
                g.stroke(p, with: .linearGradient(Gradient(colors: [Ink.rgb(0.8, 1, 0.9, 0), Ink.rgb(0.8, 1, 0.9, a)]),
                                                  startPoint: CGPoint(x: 0, y: mirror == nil ? y0 : y1), endPoint: CGPoint(x: 0, y: mirror == nil ? y1 : y0)),
                         lineWidth: 2)
            }
        }
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        let shoreY = h * 0.68
        Ink.sky(&g, size, [(Ink.rgb(0.02, 0.03, 0.08), 0), (Ink.rgb(0.03, 0.07, 0.12), 0.5), (Ink.rgb(0.05, 0.13, 0.16), 0.68), (Ink.rgb(0.02, 0.04, 0.07), 1)])
        Ink.drawStars(&g, size, stars, t, top: 0, bottom: 0.68, alpha: 0.9)
        Ink.glow(&g, CGPoint(x: w * 0.5, y: h * 0.45), max(w, h) * 0.6, Ink.rgb(0.2, 0.75, 0.5), 0.07 + 0.015 * sin(2 * .pi * t / 10))
        // The curtains in a layer with a light blur, so the columns and the rays melt into light
        // (sharp, they showed as stripes and a barcode).
        g.drawLayer { layer in
            layer.addFilter(.blur(radius: max(1, w * 0.0035)))
            curtains(&layer, w, h, t, mirror: nil, fade: 1)
        }
        Ink.land(&g, size, far, base: shoreY, height: h * 0.15, fill: .linearGradient(Gradient(colors: [Ink.rgb(0.07, 0.11, 0.15), Ink.rgb(0.03, 0.05, 0.08)]),
                                                                                       startPoint: CGPoint(x: 0, y: shoreY - h * 0.15), endPoint: CGPoint(x: 0, y: shoreY)))
        // The near shore wears a spruce line, as in most photographs of the northern lights. Its
        // small trees give the skyline the fine edge a bare ridge lacks: dimension 1.16 to 1.30
        // (tools/scene_fractal.py; docs/BREAK_RESEARCH.md, section 7).
        Ink.pines(&g, size, near, base: shoreY + 2, height: h * 0.07, treeH: h * 0.05, color: Ink.rgb(0.015, 0.03, 0.045), seed: 305)
        // The lake: dark water, the lights mirrored and softened, slow ripple lines.
        g.fill(Path(CGRect(x: 0, y: shoreY, width: w, height: h - shoreY)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.03, 0.08, 0.11), Ink.rgb(0.01, 0.03, 0.05)]), startPoint: CGPoint(x: 0, y: shoreY), endPoint: CGPoint(x: 0, y: h)))
        var water = g
        water.clip(to: Path(CGRect(x: 0, y: shoreY, width: w, height: h - shoreY)))
        water.drawLayer { layer in   // softer still in the water
            layer.addFilter(.blur(radius: max(1, w * 0.008)))
            curtains(&layer, w, h, t, mirror: shoreY, fade: 0.45)
        }
        // The still water mirrors the mountains too, dim and soft; they hide the lights' mirror
        // where they stand in front of them, as they do in the sky.
        water.drawLayer { layer in
            layer.addFilter(.blur(radius: max(1, w * 0.003)))
            layer.translateBy(x: 0, y: 2 * shoreY)
            layer.scaleBy(x: 1, y: -1)
            Ink.land(&layer, size, far, base: shoreY, height: h * 0.15, fill: .color(Ink.rgb(0.045, 0.075, 0.105, 0.85)))
            Ink.pines(&layer, size, near, base: shoreY + 2, height: h * 0.07, treeH: h * 0.05, color: Ink.rgb(0.012, 0.025, 0.04, 0.9), seed: 305)
        }
        for k in 0..<12 {
            let y = shoreY + (h - shoreY) * (Double(k) + Ink.frac(t / 14)) / 12
            g.fill(Path(CGRect(x: 0, y: y, width: w, height: 1)), with: .color(Ink.rgb(0.6, 0.9, 0.8, 0.02)))
        }
        Ink.vignette(&g, size, 0.45)
    }
}

// MARK: - Fireflies

/// A summer night at the edge of a wood: a soft moon, far wooded hills and tree lines at two
/// depths, tall grass that sways, and fireflies drifting and glowing on and off.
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
    static let farTrees = Ink.ridge(seed: 403, octaves: 4, start: 3)
    static let nearTrees = Ink.ridge(seed: 404, octaves: 4, start: 2)
    static let hills = Ink.ridge(seed: 409, octaves: 5, start: 3)
    static let stars = Ink.stars(seed: 405, count: 90)
    /// A few fireflies close to the eye, out of focus.
    static let near: [Fly] = {
        var g = Seeded(408)
        return (0..<5).map { _ in
            Fly(x: 0.08 + 0.84 * g.next(), y: 0.62 + 0.28 * g.next(), ax: 0.05 + 0.08 * g.next(), ay: 0.03 + 0.04 * g.next(),
                fx: 0.02 + 0.03 * g.next(), fy: 0.03 + 0.04 * g.next(), px: g.next() * 6.283, py: g.next() * 6.283,
                period: 6 + 6 * g.next(), offset: g.next(), depth: g.next())
        }
    }()

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.03, 0.05, 0.10), 0), (Ink.rgb(0.05, 0.09, 0.13), 0.55), (Ink.rgb(0.04, 0.08, 0.08), 1)])
        Ink.drawStars(&g, size, stars, t, top: 0, bottom: 0.45, alpha: 0.6)
        let moon = CGPoint(x: w * 0.78, y: h * 0.17)
        Ink.glow(&g, moon, h * 0.35, Ink.rgb(0.75, 0.85, 1), 0.10)
        Ink.glow(&g, moon, h * 0.10, Ink.rgb(0.85, 0.9, 1), 0.2)   // the halo close around it
        g.fill(Path(ellipseIn: CGRect(x: moon.x - h * 0.035, y: moon.y - h * 0.035, width: h * 0.07, height: h * 0.07)), with: .color(Ink.rgb(0.93, 0.95, 1, 0.85)))
        // Its seas, faint.
        for (dx, dy, r) in [(-0.012, -0.008, 0.012), (0.01, 0.006, 0.009), (-0.004, 0.014, 0.007)] {
            g.fill(Path(ellipseIn: CGRect(x: moon.x + h * (dx - r), y: moon.y + h * (dy - r * 0.85), width: h * 2 * r, height: h * 1.7 * r)),
                   with: .color(Ink.rgb(0.68, 0.74, 0.86, 0.35)))
        }
        // A farther plane, paler toward the sky's color: low wooded hills, small crowns along
        // their ridge. It gives the wood depth, and its edge the fine detail a real one has
        // (tools/scene_fractal.py: 1.10 to 1.14; about 1.3 relaxes most).
        Ink.crowns(&g, size, hills, base: h * 0.53, height: h * 0.18, crown: h * 0.012, color: Ink.rgb(0.038, 0.069, 0.094), seed: 411)
        // The moon (up to the right) rims the crowns facing it: a lighter copy, a hair up and to
        // the right, shows only along their edges.
        var farRim = g
        farRim.translateBy(x: h * 0.002, y: -h * 0.002)
        Ink.crowns(&farRim, size, farTrees, base: h * 0.62, height: h * 0.16, crown: h * 0.04, color: Ink.rgb(0.16, 0.22, 0.27, 0.6), seed: 406)
        Ink.crowns(&g, size, farTrees, base: h * 0.62, height: h * 0.16, crown: h * 0.04, color: Ink.rgb(0.035, 0.065, 0.075), seed: 406)
        // Mist over the meadow, breathing slowly.
        let mist = 0.06 + 0.02 * sin(2 * .pi * t / 10)
        g.fill(Path(CGRect(x: 0, y: h * 0.52, width: w, height: h * 0.2)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.5, 0.6, 0.65, 0), Ink.rgb(0.5, 0.6, 0.65, mist), Ink.rgb(0.5, 0.6, 0.65, 0)]),
            startPoint: CGPoint(x: 0, y: h * 0.52), endPoint: CGPoint(x: 0, y: h * 0.72)))
        var nearRim = g
        nearRim.translateBy(x: h * 0.003, y: -h * 0.003)
        Ink.crowns(&nearRim, size, nearTrees, base: h * 0.75, height: h * 0.12, crown: h * 0.065, color: Ink.rgb(0.2, 0.27, 0.32, 0.7), seed: 407)
        Ink.crowns(&g, size, nearTrees, base: h * 0.75, height: h * 0.12, crown: h * 0.065, color: Ink.rgb(0.015, 0.035, 0.035), seed: 407)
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
        // A few fireflies close to the eye, in front of the grass and out of focus: soft discs of
        // light that glow and fade more slowly than the far ones.
        for f in near {
            let p = Ink.frac(t / f.period + f.offset)
            let on = p < 0.42 ? sin(p / 0.42 * .pi) : 0
            if on < 0.01 { continue }
            let x = (f.x + f.ax * sin(t * f.fx + f.px)) * w
            let y = (f.y + f.ay * sin(t * f.fy + f.py)) * h
            let r = h * (0.016 + 0.014 * f.depth)
            let c = Ink.rgb(0.86, 1, 0.5)
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                   with: .radialGradient(Gradient(stops: [.init(color: c.opacity(0.2 * on), location: 0), .init(color: c.opacity(0.16 * on), location: 0.7),
                                                          .init(color: c.opacity(0), location: 1)]),
                                         center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
            Ink.glow(&g, CGPoint(x: x, y: y), r * 2.6, c, 0.06 * on)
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
    static let reef = Ink.ridge(seed: 506, octaves: 6, start: 6)

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.10, 0.36, 0.48), 0), (Ink.rgb(0.04, 0.17, 0.30), 0.45), (Ink.rgb(0.02, 0.07, 0.16), 1)])
        // A far reef, nearly the water's own blue, behind the light: water fades what is far
        // (depth, docs/BREAK_RESEARCH.md section 6; and a finer skyline, section 7).
        Ink.land(&g, size, reef, base: h * 0.9, height: h * 0.16, fill: .color(Ink.rgb(0.022, 0.085, 0.165)))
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
        // Jellyfish: a bell that slowly pulses, trailing threads. The smaller ones are farther off:
        // the water fades them.
        for j in jellies {
            var g = g
            g.opacity = 0.55 + 0.45 * max(0, min(1, (j.size - 0.035) / 0.03))
            let p = Ink.frac(t / j.period + j.phase)
            let squeeze = 1 - 0.12 * sin(p * 2 * .pi)
            let x = (j.x + 0.03 * sin(t * 0.05 + j.phase * 6)) * w
            let y = (Ink.frac(j.y - j.drift * t * 0.5) * 0.7 + 0.15) * h
            let r = j.size * w
            Ink.glow(&g, CGPoint(x: x, y: y), r * 3, Ink.rgb(0.8, 0.55, 1), 0.10)
            // The bell: a dome whose underside curves up into it, lit from within, a fine bright rim.
            var dome = Path()
            dome.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            var bell = dome
            bell.addQuadCurve(to: CGPoint(x: x - r, y: y), control: CGPoint(x: x, y: y - r * 0.45))
            bell.closeSubpath()
            var c = g
            c.translateBy(x: x, y: y)
            c.scaleBy(x: squeeze, y: 1 / squeeze)
            c.translateBy(x: -x, y: -y)
            c.fill(bell, with: .radialGradient(Gradient(colors: [Ink.rgb(0.97, 0.88, 1, 0.45), Ink.rgb(0.78, 0.62, 0.98, 0.2), Ink.rgb(0.62, 0.46, 0.92, 0.1)]),
                                               center: CGPoint(x: x, y: y - r * 0.55), startRadius: 0, endRadius: r * 1.15))
            c.stroke(dome, with: .color(Ink.rgb(0.96, 0.9, 1, 0.32)), lineWidth: max(1, r * 0.04))
            // Two oral arms, soft ribbons under the bell.
            for k in 0..<2 {
                var arm = Path()
                let x0 = x + r * (k == 0 ? -0.12 : 0.12)
                arm.move(to: CGPoint(x: x0, y: y - r * 0.2))
                for i in 1...10 {
                    let v = Double(i) / 10
                    arm.addLine(to: CGPoint(x: x0 + r * 0.18 * sin(v * 4 + t * 0.6 + Double(k) * 2), y: y - r * 0.2 + r * 1.9 * v))
                }
                c.stroke(arm, with: .color(Ink.rgb(0.9, 0.78, 1, 0.22)), style: StrokeStyle(lineWidth: max(1.5, r * 0.11), lineCap: .round, lineJoin: .round))
            }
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
        // Bubbles from two vents in the floor: a thin trickle, and in most 10 seconds a cluster,
        // heard as it leaves its vent (DeepBubbles, on the scene's clock).
        func bubble(_ k: Int, _ p: Double, _ wobble: Double, _ a: Double) {
            let x = w * (0.3 + 0.45 * Double(k)) + 6 * sin(p * 12 + wobble)
            let y = h * (0.95 - 0.9 * p)
            let r = 1.5 + 2.5 * p
            g.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Ink.rgb(0.8, 0.95, 1, a * (1 - p))), lineWidth: 1)
        }
        for k in 0..<2 {
            for i in 0..<3 { bubble(k, Ink.frac(t / 9 + Double(i) / 3 + Double(k) * 0.37), Double(i), 0.22) }
        }
        for c in DeepBubbles.clusters(from: t - 10.6, to: t + 0.001) {
            var rng = Seeded(UInt64(abs(Int((c.at * 10).rounded()))) &+ 507)
            for _ in 0..<c.count {
                // Over a second and a half, as the sound has them, each rising for 9 seconds.
                let delay = 1.5 * rng.next(), wobble = rng.next() * 6.283
                let p = (t - c.at - delay) / 9
                guard p >= 0, p < 1 else { continue }
                bubble(c.vent, p, wobble, 0.3)
            }
        }
        Ink.vignette(&g, size, 0.5)
    }
}

// MARK: - Desert stars

/// A desert at night: the sky turning slowly around the pole, the Milky Way with its dark lane, a
/// thin moon low in the west, three fields of dunes lit from the moon's side (the far ones paler in
/// the haze, sand blowing off the near brinks in gusts), and once in a while a slow, soft shooting
/// star.
enum DunesArt {
    static let stars = Ink.stars(seed: 601, count: 420)
    static let milky: [(Double, Double, Double)] = {
        var g = Seeded(602)
        return (0..<520).map { _ in
            let u = g.next()
            let spread = (g.next() + g.next() + g.next() - 1.5) * 0.09
            return (u, spread, 0.3 + 0.9 * pow(g.next(), 3))
        }
    }()

    /// One dune seen from the side: a steep slip face on its left, the wind's side long and
    /// gentle on its right, and a sharp brink between them. Shares of the width; height 0 to 1.
    struct Crest { var x, height, left, right: Double }

    static func crests(seed: UInt64, count: Int) -> [Crest] {
        var g = Seeded(seed)
        let step = 1.3 / Double(count)
        return (0..<count).map { i in
            let span = step * (0.95 + 0.7 * g.next())
            return Crest(x: -0.15 + step * (Double(i) + 0.2 + 0.6 * g.next()), height: 0.42 + 0.58 * g.next(), left: span * (0.24 + 0.14 * g.next()), right: span)
        }
    }

    /// Far, middle and near.
    static let fields: [[Crest]] = [crests(seed: 611, count: 6), crests(seed: 612, count: 4), crests(seed: 613, count: 3)]

    /// How high a field of dunes stands at `u` (a share of the width), about 0 to 1.
    static func height(_ cs: [Crest], _ u: Double, swell: Double) -> Double {
        var best = 0.0
        for c in cs {
            let d = u - c.x
            if d >= 0 { if d < c.right { best = max(best, c.height * (1 - pow(d / c.right, 1.3))) } }
            else if -d < c.left { best = max(best, c.height * pow(1 + d / c.left, 1.15)) }
        }
        return 0.12 * (0.5 + 0.5 * sin(u * 5.1 + swell)) + 0.88 * best
    }

    /// A field of dunes in moonlight. The moon is low on the right: the long faces turned to it
    /// are lit, brightest at the brink and fading down the slope; the slip faces stay in shadow.
    /// Up close, fine wind ripples follow the slope.
    static func field(_ g: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ cs: [Crest], base: Double, amp: Double, swell: Double,
                      shadow: (Color, Color), lit: Color, rim: Color, ripples: Bool) {
        func y(_ u: Double) -> Double { h * (base - amp * height(cs, u, swell: swell)) }
        var body = Path(), outline = Path()
        body.move(to: CGPoint(x: 0, y: h))
        var top = h
        for i in 0...160 {
            let u = Double(i) / 160
            let pt = CGPoint(x: w * u, y: y(u))
            top = min(top, pt.y)
            body.addLine(to: pt)
            if i == 0 { outline.move(to: pt) } else { outline.addLine(to: pt) }
        }
        body.addLine(to: CGPoint(x: w, y: h))
        body.closeSubpath()
        g.fill(body, with: .linearGradient(Gradient(colors: [shadow.0, shadow.1]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: h * (base + 0.1))))
        var inside = g
        inside.clip(to: body)
        for c in cs {
            // The lit face runs from the brink down to where the ground starts to rise again.
            let n = 28
            var slope: [CGPoint] = []
            for k in 0...n {
                let u = c.x + c.right * Double(k) / Double(n)
                if k > 1, y(u) < slope[slope.count - 1].y - 0.5 { break }
                slope.append(CGPoint(x: w * u, y: y(u)))
            }
            guard let brink = slope.first, let foot = slope.last, slope.count > 2 else { continue }
            let drop = h * amp * c.height * 1.2
            var face = Path()
            face.move(to: brink)
            for pt in slope.dropFirst() { face.addLine(to: pt) }
            // Down from the foot and back up to the brink: a curved face, narrowing below, so it
            // meets the next dune's shaded slip face along a curve, not a straight cut.
            let bottom = CGPoint(x: brink.x + (foot.x - brink.x) * 0.3, y: brink.y + drop)
            face.addQuadCurve(to: bottom, control: CGPoint(x: foot.x - (foot.x - brink.x) * 0.1, y: foot.y + drop * 0.6))
            face.addQuadCurve(to: brink, control: CGPoint(x: brink.x + (foot.x - brink.x) * 0.12, y: brink.y + drop * 0.4))
            face.closeSubpath()
            inside.fill(face, with: .linearGradient(Gradient(colors: [lit, lit.opacity(0.35), lit.opacity(0)]),
                                                    startPoint: brink, endPoint: CGPoint(x: brink.x, y: brink.y + drop)))
            if ripples {
                for k in 1...5 {
                    var line = Path()
                    let off = h * 0.011 * Double(k) * (1 + 0.25 * Double(k))
                    let end = max(2, slope.count - k * 3)
                    for (i, pt) in slope.prefix(end).enumerated() {
                        let q = CGPoint(x: pt.x + w * 0.004 * Double(k), y: pt.y + off)
                        if i == 0 { line.move(to: q) } else { line.addLine(to: q) }
                    }
                    inside.stroke(line, with: .color(Color.white.opacity(0.035)), lineWidth: 1)
                }
            }
            // The brink catches the most light.
            var edge = Path()
            for (i, pt) in slope.prefix(max(2, slope.count / 3)).enumerated() {
                if i == 0 { edge.move(to: pt) } else { edge.addLine(to: pt) }
            }
            g.stroke(edge, with: .linearGradient(Gradient(colors: [rim, rim.opacity(0)]), startPoint: brink, endPoint: slope[max(1, slope.count / 3 - 1)]),
                     style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        g.stroke(outline, with: .color(rim.opacity(0.18)), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
    }

    /// Sand lifted off a brink by the wind, streaming to the left and settling: faint, in gusts.
    static func drift(_ g: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, _ cs: [Crest], base: Double, amp: Double, swell: Double, _ t: Double, _ a: Double) {
        for (i, c) in cs.enumerated() {
            let gust = Ink.smooth(0.35, 0.95, 0.5 + 0.5 * sin(t / 23 + Double(i) * 2.3 + c.x * 7))
            guard gust > 0.01 else { continue }
            let x0 = w * c.x, y0 = h * (base - amp * height(cs, c.x, swell: swell))
            for k in 0..<7 {
                let p = Ink.frac(t / 7 + Double(k) / 7 + c.height)
                let x = x0 - w * 0.07 * p, y = y0 - h * 0.012 * sin(.pi * p) + h * 0.018 * p * p
                let alpha = a * gust * sin(.pi * p) * (1 - 0.5 * p)
                var e = g
                e.translateBy(x: x, y: y)
                e.scaleBy(x: 3, y: 1)
                let r = h * (0.006 + 0.01 * p)
                e.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)),
                       with: .radialGradient(Gradient(colors: [Ink.rgb(0.95, 0.85, 0.85, alpha), Ink.rgb(0.95, 0.85, 0.85, 0)]), center: .zero, startRadius: 0, endRadius: r))
            }
        }
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.02, 0.02, 0.07), 0), (Ink.rgb(0.05, 0.05, 0.15), 0.45), (Ink.rgb(0.20, 0.13, 0.25), 0.7), (Ink.rgb(0.30, 0.18, 0.28), 0.78)])
        // The sky turns: one turn in about two hours, around a pole above the frame.
        let pivot = CGPoint(x: w * 0.35, y: -h * 0.6)
        let turn = t * 2 * .pi / 7200
        var band = g
        band.translateBy(x: pivot.x, y: pivot.y)
        band.rotate(by: .radians(turn))
        band.translateBy(x: -pivot.x, y: -pivot.y)
        // The Milky Way: a band of soft light and dust with a darker lane down its middle.
        for k in 0..<8 {
            let u = Double(k) / 7
            let c = CGPoint(x: w * (-0.1 + 1.2 * u), y: h * (0.66 - 0.6 * u))
            Ink.glow(&band, c, max(w, h) * (0.15 + 0.03 * sin(Double(k) * 1.7)), Ink.rgb(0.78, 0.74, 0.98), 0.14)
        }
        Ink.glow(&band, CGPoint(x: w * 0.26, y: h * 0.48), max(w, h) * 0.12, Ink.rgb(1, 0.9, 0.92), 0.09)   // its brighter core
        for (u, spread, b) in milky {
            let x = w * (-0.1 + 1.2 * u) + spread * w * 0.6
            let y = h * (0.66 - 0.6 * u) + spread * h
            band.fill(Path(ellipseIn: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6)), with: .color(Ink.rgb(0.96, 0.94, 1, 0.55 * b)))
        }
        var lane = Path()
        for i in 0...30 {
            let u = Double(i) / 30
            let pt = CGPoint(x: w * (-0.1 + 1.2 * u) + w * 0.01 * sin(u * 9), y: h * (0.66 - 0.6 * u) + h * 0.012 * sin(u * 7 + 1))
            if i == 0 { lane.move(to: pt) } else { lane.addLine(to: pt) }
        }
        band.stroke(lane, with: .color(Ink.rgb(0.03, 0.03, 0.08, 0.12)), style: StrokeStyle(lineWidth: h * 0.022, lineCap: .round, lineJoin: .round))
        Ink.drawStars(&g, size, stars, t, top: 0, bottom: 0.78, alpha: 1.1, pivot: pivot, turn: turn)
        // A rare shooting star: slow, soft, about once a minute and a half, on the scene's clock
        // (ShootingStars), so the music's glint rings as it passes.
        for star in ShootingStars.stars(from: t - ShootingStars.seconds, to: t + 0.001) {
            let p = (t - star.at) / ShootingStars.seconds
            guard p >= 0, p < 1 else { continue }
            let x0 = w * (0.2 + 0.6 * star.x), y0 = h * (0.08 + 0.25 * star.y)
            let dx = w * (0.14 + 0.08 * star.length), dy = h * 0.08
            let head = CGPoint(x: x0 + dx * p, y: y0 + dy * p)
            let tail = CGPoint(x: head.x - dx * 0.35, y: head.y - dy * 0.35)
            var s = Path()
            s.move(to: tail)
            s.addLine(to: head)
            let a = sin(p * .pi) * 0.55
            g.stroke(s, with: .linearGradient(Gradient(colors: [Ink.rgb(1, 1, 1, 0), Ink.rgb(1, 0.97, 0.9, a)]), startPoint: tail, endPoint: head), lineWidth: 1.6)
        }
        // A thin moon low in the west, and its light.
        let moon = CGPoint(x: w * 0.82, y: h * 0.56)
        Ink.glow(&g, moon, max(w, h) * 0.32, Ink.rgb(0.9, 0.82, 0.75), 0.10)
        let r = h * 0.022
        var crescent = Path(ellipseIn: CGRect(x: moon.x - r, y: moon.y - r, width: 2 * r, height: 2 * r))
        crescent = crescent.subtracting(Path(ellipseIn: CGRect(x: moon.x - r * 0.6, y: moon.y - r * 1.1, width: 2 * r, height: 2 * r)))
        g.fill(crescent, with: .color(Ink.rgb(1, 0.95, 0.85, 0.9)))
        // Mist on the horizon, thickening and thinning on a 10-second cycle (6 breaths a minute).
        let mist = 0.10 + 0.025 * sin(2 * .pi * t / 10)
        g.fill(Path(CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.16)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.6, 0.45, 0.6, 0), Ink.rgb(0.6, 0.45, 0.6, mist), Ink.rgb(0.6, 0.45, 0.6, 0)]),
            startPoint: CGPoint(x: 0, y: h * 0.62), endPoint: CGPoint(x: 0, y: h * 0.78)))
        // Three fields of dunes, far to near: the far ones paler in the haze, the near ones dark
        // with bright brinks; a veil of mist between them; sand blowing off the near brinks.
        field(&g, w, h, fields[0], base: 0.80, amp: 0.085, swell: 0.6, shadow: (Ink.rgb(0.22, 0.16, 0.26), Ink.rgb(0.12, 0.08, 0.16)),
              lit: Ink.rgb(0.52, 0.40, 0.48, 0.55), rim: Ink.rgb(0.95, 0.85, 0.86, 0.45), ripples: false)
        g.fill(Path(CGRect(x: 0, y: h * 0.76, width: w, height: h * 0.12)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.55, 0.42, 0.56, 0), Ink.rgb(0.55, 0.42, 0.56, 0.08), Ink.rgb(0.55, 0.42, 0.56, 0)]),
            startPoint: CGPoint(x: 0, y: h * 0.76), endPoint: CGPoint(x: 0, y: h * 0.88)))
        field(&g, w, h, fields[1], base: 0.90, amp: 0.11, swell: 2.2, shadow: (Ink.rgb(0.15, 0.10, 0.19), Ink.rgb(0.07, 0.05, 0.11)),
              lit: Ink.rgb(0.48, 0.36, 0.42, 0.6), rim: Ink.rgb(0.98, 0.86, 0.86, 0.6), ripples: false)
        drift(&g, w, h, fields[1], base: 0.90, amp: 0.11, swell: 2.2, t, 0.05)
        field(&g, w, h, fields[2], base: 1.02, amp: 0.13, swell: 4.1, shadow: (Ink.rgb(0.10, 0.07, 0.13), Ink.rgb(0.03, 0.02, 0.05)),
              lit: Ink.rgb(0.44, 0.32, 0.37, 0.65), rim: Ink.rgb(1, 0.88, 0.86, 0.7), ripples: true)
        drift(&g, w, h, fields[2], base: 1.02, amp: 0.13, swell: 4.1, t, 0.07)
        Ink.vignette(&g, size, 0.4)
    }
}

// MARK: - Koi pond

/// A pond seen from above: koi gliding in slow curves under the surface (some deeper and fainter),
/// lily pads with their veins and shadows, a few lotus flowers, light moving on the water, and
/// rings that spread where a fish touched the surface.
enum KoiArt {
    struct Koi { var ax, ay, fx, fy, px, py, size, depth: Double; var tint: Int }
    static let koi: [Koi] = {
        var g = Seeded(701)
        return (0..<8).map { _ in Koi(ax: 0.22 + 0.16 * g.next(), ay: 0.18 + 0.16 * g.next(), fx: 0.010 + 0.010 * g.next(), fy: 0.013 + 0.012 * g.next(),
                                      px: g.next() * 6.283, py: g.next() * 6.283, size: 0.055 + 0.03 * g.next(), depth: g.next(), tint: Int(g.next() * 4) % 4) }
    }()
    struct Pad { var x, y, r, rot: Double; var flower: Bool }
    static let pads: [Pad] = {
        var g = Seeded(702)
        return (0..<11).map { i in Pad(x: g.next(), y: g.next(), r: 0.022 + 0.026 * g.next(), rot: g.next() * 6.283, flower: i % 4 == 1) }
    }()
    static let lights: [(Double, Double, Double)] = {
        var g = Seeded(703)
        return (0..<80).map { _ in (g.next(), g.next(), g.next() * 6.283) }
    }()
    struct Floating { var x, y, turn, spin, size: Double }
    static let floating: [Floating] = {
        var g = Seeded(704)
        return (0..<6).map { _ in Floating(x: g.next(), y: g.next(), turn: g.next() * 6.283, spin: (g.next() - 0.5) * 0.05, size: 0.022 + 0.01 * g.next()) }
    }()
    /// Body color and two marks for each kind of koi.
    static let looks: [((Double, Double, Double), (Double, Double, Double))] = [
        ((0.96, 0.46, 0.16), (1, 0.95, 0.9)), ((1, 0.96, 0.92), (0.92, 0.32, 0.16)), ((0.95, 0.68, 0.22), (0.14, 0.12, 0.12)), ((0.98, 0.9, 0.78), (0.2, 0.18, 0.2))]

    static func fishPoint(_ k: Koi, _ t: Double) -> CGPoint {
        CGPoint(x: 0.5 + k.ax * sin(t * k.fx * 2 * .pi + k.px), y: 0.5 + k.ay * sin(t * k.fy * 2 * .pi + k.py))
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        let m = min(w, h)
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [Ink.rgb(0.07, 0.20, 0.21), Ink.rgb(0.04, 0.12, 0.13), Ink.rgb(0.015, 0.05, 0.06)]),
            center: CGPoint(x: w * 0.5, y: h * 0.45), startRadius: 0, endRadius: max(w, h) * 0.8))
        // Light in the water around the middle, rising and falling on a 10-second cycle (6 breaths
        // a minute, BREAK_RESEARCH section 1).
        Ink.glow(&g, CGPoint(x: w * 0.5, y: h * 0.45), max(w, h) * 0.45, Ink.rgb(0.25, 0.55, 0.5), 0.05 + 0.015 * sin(2 * .pi * t / 10))
        // Stones on the bottom, far below, blurred by the water.
        for k in 0..<14 {
            var rng = Seeded(UInt64(800 + k))
            let c = CGPoint(x: w * rng.next(), y: h * rng.next())
            Ink.glow(&g, c, m * (0.05 + 0.06 * rng.next()), Ink.rgb(0.2, 0.3, 0.26), 0.12)
        }
        // Koi under the surface, with depth as in a real pond. Their shadows lie on the bottom,
        // soft, and fall farther from the fish the nearer it swims to the surface. The deep fish
        // are smaller, softer and take on the water's color; the near ones are sharp.
        let order = koi.sorted(by: { $0.depth > $1.depth })
        g.drawLayer { below in
            below.addFilter(.blur(radius: m * 0.006))
            for k in order { koiShadow(&below, k, w, h, m, t) }
        }
        g.drawLayer { deep in
            deep.addFilter(.blur(radius: m * 0.0026))
            for k in order where k.depth > 0.5 { koiBody(&deep, k, w, h, m, t) }
        }
        for k in order where k.depth <= 0.5 { koiBody(&g, k, w, h, m, t) }
        // Light moving on the water, above the fish.
        for (x0, y0, ph) in lights {
            let x = (x0 + 0.02 * sin(t * 0.2 + ph)) * w, y = (y0 + 0.02 * cos(t * 0.17 + ph)) * h
            let a = 0.03 + 0.03 * sin(t * 0.5 + ph)
            var p = Path()
            let len = m * 0.025
            p.move(to: CGPoint(x: x - len, y: y))
            p.addQuadCurve(to: CGPoint(x: x + len, y: y + len * 0.2 * sin(ph)), control: CGPoint(x: x, y: y - len * 0.45))
            g.stroke(p, with: .color(Ink.rgb(0.75, 0.98, 0.92, max(0, a))), lineWidth: 1.6)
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
                let rad = m * (0.015 + 0.13 * p) * (1 - 0.18 * Double(r))
                g.stroke(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad * 0.92, width: 2 * rad, height: 1.84 * rad)),
                         with: .color(Ink.rgb(0.8, 1, 0.95, 0.11 * (1 - p) * (1 - 0.3 * Double(r)))), lineWidth: 1.4)
            }
        }
        // Petals fallen from the lotuses, carried across the pond by a slow current, turning.
        for f in floating {
            let x = (Ink.frac(f.x + 0.0016 * t + 0.012 * sin(t * 0.031 + f.turn)) * 1.2 - 0.1) * w
            let y = (Ink.frac(f.y + 0.0005 * t + 0.015 * sin(t * 0.023 + f.turn * 2)) * 1.2 - 0.1) * h
            let len = f.size * m, wid = len * 0.44
            var c = g
            c.translateBy(x: x, y: y)
            c.rotate(by: .radians(f.turn + f.spin * t))
            var petal = Path()
            petal.move(to: CGPoint(x: 0, y: len * 0.5))
            petal.addQuadCurve(to: CGPoint(x: 0, y: -len * 0.5), control: CGPoint(x: wid, y: 0))
            petal.addQuadCurve(to: CGPoint(x: 0, y: len * 0.5), control: CGPoint(x: -wid, y: 0))
            var shade = c
            shade.translateBy(x: len * 0.08, y: len * 0.12)
            shade.fill(petal, with: .color(Color.black.opacity(0.18)))
            c.fill(petal, with: .linearGradient(Gradient(colors: [Ink.rgb(1, 0.93, 0.95, 0.8), Ink.rgb(0.96, 0.68, 0.78, 0.8)]),
                                                startPoint: CGPoint(x: 0, y: len * 0.5), endPoint: CGPoint(x: 0, y: -len * 0.5)))
        }
        // Lily pads: a shadow on the water, the leaf with its notch, veins, a lighter rim.
        for pad in pads {
            let x = (pad.x + 0.008 * sin(t * 0.05 + pad.rot)) * w, y = (pad.y + 0.008 * cos(t * 0.04 + pad.rot)) * h
            let r = pad.r * m * 1.4
            let rot = pad.rot + 0.03 * sin(t * 0.07 + pad.rot)
            var leaf = Path()
            leaf.move(to: CGPoint(x: x, y: y))
            leaf.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .radians(rot + 0.22), endAngle: .radians(rot - 0.22 + 2 * .pi), clockwise: false)
            leaf.closeSubpath()
            var shadow = g
            shadow.translateBy(x: r * 0.12, y: r * 0.16)
            shadow.fill(leaf, with: .color(Color.black.opacity(0.25)))
            g.fill(leaf, with: .radialGradient(Gradient(colors: [Ink.rgb(0.22, 0.40, 0.22), Ink.rgb(0.14, 0.30, 0.16), Ink.rgb(0.11, 0.24, 0.13)]),
                                               center: CGPoint(x: x - r * 0.2, y: y - r * 0.25), startRadius: 0, endRadius: r * 1.2))
            var veins = Path()
            for j in 0..<9 {
                let a = rot + 0.45 + Double(j) * (2 * .pi - 0.9) / 8
                veins.move(to: CGPoint(x: x, y: y))
                veins.addLine(to: CGPoint(x: x + cos(a) * r * 0.92, y: y + sin(a) * r * 0.92))
            }
            g.stroke(veins, with: .color(Ink.rgb(0.08, 0.18, 0.1, 0.35)), lineWidth: 1)
            g.stroke(leaf, with: .color(Ink.rgb(0.35, 0.52, 0.3, 0.35)), lineWidth: 1.2)
            if pad.flower {
                let fc = CGPoint(x: x + r * 0.15, y: y - r * 0.1)
                Ink.glow(&g, fc, r * 0.9, Ink.rgb(1, 0.85, 0.9), 0.18)
                for layer in 0..<2 {
                    let count = 8
                    for j in 0..<count {
                        let a = Double(j) / Double(count) * 2 * .pi + Double(layer) * .pi / Double(count) + t * 0.015
                        var c = g
                        c.translateBy(x: fc.x, y: fc.y)
                        c.rotate(by: .radians(a))
                        let len = r * (layer == 0 ? 0.55 : 0.38), wid = r * (layer == 0 ? 0.2 : 0.16)
                        var petal = Path()
                        petal.move(to: .zero)
                        petal.addQuadCurve(to: CGPoint(x: 0, y: -len), control: CGPoint(x: wid, y: -len * 0.55))
                        petal.addQuadCurve(to: .zero, control: CGPoint(x: -wid, y: -len * 0.55))
                        c.fill(petal, with: .linearGradient(Gradient(colors: [Ink.rgb(1, 0.95, 0.96, 0.95), Ink.rgb(0.98, 0.7, 0.8, 0.95)]),
                                                            startPoint: .zero, endPoint: CGPoint(x: 0, y: -len)))
                    }
                }
                g.fill(Path(ellipseIn: CGRect(x: fc.x - r * 0.09, y: fc.y - r * 0.09, width: r * 0.18, height: r * 0.18)), with: .color(Ink.rgb(1, 0.85, 0.4)))
            }
        }
        Ink.vignette(&g, size, 0.55)
    }

    /// Where a koi is, where it heads, its size (deep fish look smaller) and its tail's sway.
    static func koiPose(_ k: Koi, _ w: Double, _ h: Double, _ m: Double, _ t: Double) -> (x: Double, y: Double, angle: Double, s: Double, wag: Double) {
        let now = fishPoint(k, t), ahead = fishPoint(k, t + 0.5)
        let angle = atan2((ahead.y - now.y) * h, (ahead.x - now.x) * w)
        return (now.x * w, now.y * h, angle, k.size * m * (0.82 + 0.22 * (1 - k.depth)), 0.2 * sin(t * 2.2 + k.px))
    }

    /// A koi's shadow on the bottom: the nearer the fish swims to the surface, the farther away
    /// its shadow falls (the light comes from the upper left).
    static func koiShadow(_ g: inout GraphicsContext, _ k: Koi, _ w: Double, _ h: Double, _ m: Double, _ t: Double) {
        let p = koiPose(k, w, h, m, t)
        let off = p.s * (0.1 + 0.32 * (1 - k.depth))
        var c = g
        c.translateBy(x: p.x + off * 0.7, y: p.y + off)
        c.rotate(by: .radians(p.angle))
        c.fill(koiPath(p.s, p.wag), with: .color(Color.black.opacity(0.13 + 0.07 * k.depth)))
    }

    /// A koi: fins, then the body, then its marks. A deep one takes on the water's color.
    static func koiBody(_ g: inout GraphicsContext, _ k: Koi, _ w: Double, _ h: Double, _ m: Double, _ t: Double) {
        let p = koiPose(k, w, h, m, t)
        let s = p.s
        let fade = 0.6 + 0.35 * (1 - k.depth)
        let water = (0.08, 0.24, 0.25), mix = 0.45 * k.depth
        func tone(_ c: (Double, Double, Double)) -> (Double, Double, Double) {
            (c.0 * (1 - mix) + water.0 * mix, c.1 * (1 - mix) + water.1 * mix, c.2 * (1 - mix) + water.2 * mix)
        }
        var f = g
        f.translateBy(x: p.x, y: p.y)
        f.rotate(by: .radians(p.angle))
        let main = tone(looks[k.tint].0), mark = tone(looks[k.tint].1)
        for side in [-1.0, 1.0] {
            var fin = Path()
            fin.move(to: CGPoint(x: s * 0.18, y: side * s * 0.1))
            fin.addQuadCurve(to: CGPoint(x: -s * 0.02, y: side * s * (0.3 + 0.04 * sin(t * 1.5 + k.py))), control: CGPoint(x: s * 0.2, y: side * s * 0.3))
            fin.addQuadCurve(to: CGPoint(x: s * 0.06, y: side * s * 0.1), control: CGPoint(x: s * 0.0, y: side * s * 0.18))
            f.fill(fin, with: .color(Ink.rgb(main.0, main.1, main.2, 0.45 * fade)))
        }
        let body = koiPath(s, p.wag)
        f.fill(body, with: .linearGradient(Gradient(colors: [Ink.rgb(main.0, main.1, main.2, 0.85 * fade), Ink.rgb(main.0 * 0.85, main.1 * 0.8, main.2 * 0.8, 0.85 * fade)]),
                                           startPoint: CGPoint(x: 0, y: -s * 0.15), endPoint: CGPoint(x: 0, y: s * 0.15)))
        var marks = f
        marks.clip(to: body)
        marks.fill(Path(ellipseIn: CGRect(x: -s * 0.05, y: -s * 0.16, width: s * 0.38, height: s * 0.22)), with: .color(Ink.rgb(mark.0, mark.1, mark.2, 0.75 * fade)))
        marks.fill(Path(ellipseIn: CGRect(x: -s * 0.42, y: -s * 0.02, width: s * 0.22, height: s * 0.16)), with: .color(Ink.rgb(mark.0, mark.1, mark.2, 0.6 * fade)))
    }

    /// A koi from above, nose to the right: a long tapered body and a tail that sways.
    static func koiPath(_ s: Double, _ wag: Double) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: s * 0.55, y: 0))
        p.addCurve(to: CGPoint(x: -s * 0.45, y: s * 0.07 + wag * s * 0.3), control1: CGPoint(x: s * 0.5, y: s * 0.17), control2: CGPoint(x: -s * 0.05, y: s * 0.16))
        p.addCurve(to: CGPoint(x: -s * 0.9, y: s * 0.2 + wag * s), control1: CGPoint(x: -s * 0.62, y: s * 0.04 + wag * s * 0.5), control2: CGPoint(x: -s * 0.8, y: s * 0.12 + wag * s))
        p.addLine(to: CGPoint(x: -s * 0.78, y: wag * s))
        p.addLine(to: CGPoint(x: -s * 0.9, y: -s * 0.2 + wag * s))
        p.addCurve(to: CGPoint(x: -s * 0.45, y: -s * 0.07 + wag * s * 0.3), control1: CGPoint(x: -s * 0.8, y: -s * 0.12 + wag * s), control2: CGPoint(x: -s * 0.62, y: -s * 0.04 + wag * s * 0.5))
        p.addCurve(to: CGPoint(x: s * 0.55, y: 0), control1: CGPoint(x: -s * 0.05, y: -s * 0.16), control2: CGPoint(x: s * 0.5, y: -s * 0.17))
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
    static let trees = Ink.ridge(seed: 803, octaves: 5, start: 3)
    static let farTrees = Ink.ridge(seed: 805, octaves: 6, start: 7)

    static func flame(_ g: inout GraphicsContext, _ base: CGPoint, _ width: Double, _ height: Double, _ lean: Double, _ color: Color, _ a: Double) {
        var p = Path()
        p.move(to: CGPoint(x: base.x - width / 2, y: base.y))
        p.addCurve(to: CGPoint(x: base.x + lean, y: base.y - height),
                   control1: CGPoint(x: base.x - width * 0.55, y: base.y - height * 0.45),
                   control2: CGPoint(x: base.x + lean * 0.6 - width * 0.15, y: base.y - height * 0.75))
        p.addCurve(to: CGPoint(x: base.x + width / 2, y: base.y),
                   control1: CGPoint(x: base.x + lean * 0.6 + width * 0.15, y: base.y - height * 0.75),
                   control2: CGPoint(x: base.x + width * 0.55, y: base.y - height * 0.45))
        // A rounded foot, so no flame stands on a ruled line.
        p.addQuadCurve(to: CGPoint(x: base.x - width / 2, y: base.y), control: CGPoint(x: base.x, y: base.y + width * 0.35))
        p.closeSubpath()
        g.fill(p, with: .linearGradient(Gradient(colors: [color.opacity(a), color.opacity(a * 0.5), color.opacity(0)]),
                                        startPoint: base, endPoint: CGPoint(x: base.x + lean, y: base.y - height)))
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.02, 0.02, 0.06), 0), (Ink.rgb(0.05, 0.04, 0.09), 0.6), (Ink.rgb(0.07, 0.04, 0.05), 1)])
        Ink.drawStars(&g, size, stars, t, top: 0, bottom: 0.55, alpha: 0.7)
        // A far tree line behind the near pines, paler with the distance: depth, and a finer
        // skyline (dimension 1.09 to 1.17, tools/scene_fractal.py; docs/BREAK_RESEARCH.md, section 7).
        Ink.pines(&g, size, farTrees, base: h * 0.63, height: h * 0.06, treeH: h * 0.08, color: Ink.rgb(0.032, 0.027, 0.062), seed: 806)
        Ink.pines(&g, size, trees, base: h * 0.66, height: h * 0.12, treeH: h * 0.22, color: Ink.rgb(0.015, 0.015, 0.03), seed: 804)
        let base = CGPoint(x: w * 0.5, y: h * 0.68)   // above the break screen's line and timer
        // The fire's light: a slow, small flicker, never a flash.
        let flick = 1 + 0.05 * sin(t * 1.3) + 0.03 * sin(t * 2.9 + 1) + 0.02 * sin(2 * .pi * t / 10)
        Ink.glow(&g, base, max(w, h) * 0.55 * flick, Ink.rgb(1, 0.45, 0.15), 0.22)
        let earth = Ink.rgb(0.05, 0.03, 0.03)
        g.fill(Path(CGRect(x: 0, y: h * 0.6, width: w, height: h * 0.4)),
               with: .linearGradient(Gradient(stops: [.init(color: earth.opacity(0), location: 0), .init(color: earth, location: 0.14), .init(color: earth, location: 1)]),
                                     startPoint: CGPoint(x: 0, y: h * 0.6), endPoint: CGPoint(x: 0, y: h)))
        var ground = g
        ground.translateBy(x: base.x, y: base.y + h * 0.03)
        ground.scaleBy(x: 1, y: 0.24)
        let reach = w * 0.42
        ground.fill(Path(ellipseIn: CGRect(x: -reach, y: -reach, width: 2 * reach, height: 2 * reach)),
                    with: .radialGradient(Gradient(colors: [Ink.rgb(1, 0.5, 0.2, 0.3 * flick), Ink.rgb(1, 0.45, 0.15, 0.08 * flick), Ink.rgb(1, 0.45, 0.15, 0)]),
                                          center: .zero, startRadius: 0, endRadius: reach))
        // Stones around the fire: the far ones now, the near ones after the flames.
        func stones(near: Bool) {
            for k in 0..<9 {
                let a = Double(k) / 9 * 2 * .pi
                guard (sin(a) >= 0) == near else { continue }
                let x = base.x + cos(a) * w * 0.075, y = base.y + h * 0.012 + sin(a) * h * 0.022
                let r = h * (0.016 + 0.004 * sin(Double(k) * 3))
                g.fill(Path(ellipseIn: CGRect(x: x - r * 1.3, y: y - r, width: r * 2.6, height: r * 2)), with: .color(Ink.rgb(0.12, 0.08, 0.08)))
                g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r)), with: .color(Ink.rgb(0.6, 0.3, 0.15, 0.22 * flick)))
            }
        }
        stones(near: false)
        // The bed of embers under the fire, glowing and breathing.
        var bed = g
        bed.translateBy(x: base.x, y: base.y)
        bed.scaleBy(x: 1, y: 0.3)
        let bedR = w * 0.06
        bed.fill(Path(ellipseIn: CGRect(x: -bedR, y: -bedR, width: 2 * bedR, height: 2 * bedR)),
                 with: .radialGradient(Gradient(colors: [Ink.rgb(1, 0.78, 0.4, 0.85 * flick), Ink.rgb(1, 0.4, 0.1, 0.5 * flick), Ink.rgb(0.6, 0.15, 0.05, 0)]),
                                       center: .zero, startRadius: 0, endRadius: bedR))
        // Flames: a soft halo, then outer red, orange, and a yellow core; each leans and licks on its own.
        let layers: [(Color, Double, Double, Double)] = [(Ink.rgb(0.95, 0.25, 0.08), 0.5, 1.0, 1.0), (Ink.rgb(1, 0.5, 0.12), 0.65, 0.8, 0.78),
                                                         (Ink.rgb(1, 0.82, 0.35), 0.75, 0.55, 0.5)]
        for (k, (color, a, hs, ws)) in layers.enumerated() {
            for j in 0..<4 {
                let jj = Double(j), kk = Double(k)
                let x = base.x + w * 0.035 * (jj - 1.5) * ws
                let hh = h * 0.22 * hs * (0.75 + 0.12 * sin(t * (1.1 + 0.3 * jj) + jj * 2 + kk) + 0.08 * sin(t * 2.3 + jj * 5 + kk * 3)) * (1 - 0.18 * abs(jj - 1.5))
                let lean = w * 0.012 * sin(t * 0.7 + jj + kk) + w * 0.006 * sin(t * 1.9 + jj * 3)
                if k == 0 { flame(&g, CGPoint(x: x, y: base.y + h * 0.004), w * 0.075, hh * 1.12, lean, Ink.rgb(1, 0.35, 0.1), 0.12) }
                flame(&g, CGPoint(x: x, y: base.y), w * 0.045 * ws, hh, lean, color, a)
            }
        }
        // The logs, in front of the flames' feet, lit along their tops.
        for (dx, rot) in [(-0.02, -0.25), (0.02, 0.3), (0.0, 0.05)] {
            var c = g
            c.translateBy(x: base.x + w * dx, y: base.y + h * 0.002)
            c.rotate(by: .radians(rot))
            c.fill(Path(roundedRect: CGRect(x: -w * 0.06, y: -h * 0.012, width: w * 0.12, height: h * 0.024), cornerRadius: h * 0.01), with: .color(Ink.rgb(0.16, 0.08, 0.05)))
            c.fill(Path(roundedRect: CGRect(x: -w * 0.05, y: -h * 0.012, width: w * 0.1, height: h * 0.006), cornerRadius: h * 0.003),
                   with: .color(Ink.rgb(1, 0.45, 0.12, 0.35 * flick)))
        }
        stones(near: true)
        // Smoke above the flames, rising slowly and leaning with a light wind: warm where the fire
        // lights it from below, grey and thin as it climbs.
        for k in 0..<9 {
            let p = Ink.frac(t / 18 + Double(k) / 9)
            let x = base.x + w * (0.045 * p * p + 0.008 * sin(t * 0.23 + Double(k) * 1.7))
            let y = base.y - h * 0.16 - h * 0.42 * p
            let warm = 1 - Ink.smooth(0, 0.45, p)
            let c = Ink.rgb(0.55 + 0.4 * warm, 0.55 + 0.02 * warm, 0.62 - 0.27 * warm)
            Ink.glow(&g, CGPoint(x: x, y: y), h * (0.025 + 0.07 * p), c, 0.075 * (1 - p) * min(1, p * 5) * (0.8 + 0.2 * flick))
        }
        // Pops: now and then a log pops and a puff of sparks flies up, on the moments the fire's
        // sound pops (FirePops, on the scene's clock).
        for pop in FirePops.pops(from: t - 3, to: t + 0.001) {
            let age = t - pop.at
            var rng = Seeded(UInt64(abs(Int((pop.at * 10).rounded()))) &+ 811)
            for _ in 0..<Int(5 + 6 * pop.size) {
                let vx = (rng.next() - 0.5) * 0.05, vy = 0.09 + 0.11 * rng.next(), life = 1.4 + 1.3 * rng.next()
                guard age < life else { continue }
                // Quick at first, slowing as they climb; they fade out as they cool.
                let x = base.x + w * vx * (age - 0.15 * age * age) + w * 0.004 * sin(age * 5 + vy * 40)
                let y = base.y - h * 0.09 - h * vy * (age - 0.18 * age * age)
                let a = pow(1 - age / life, 1.5)
                Ink.glow(&g, CGPoint(x: x, y: y), 7, Ink.rgb(1, 0.62, 0.28), 0.28 * a)
                g.fill(Path(ellipseIn: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6)), with: .color(Ink.rgb(1, 0.86, 0.58, 0.95 * a)))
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
    /// A few flakes close to the eye (`size` is a share of the height).
    static let near: [Flake] = {
        var g = Seeded(907)
        return (0..<6).map { _ in
            Flake(x: g.next(), y: g.next(), size: 0.012 + 0.01 * g.next(), fall: 0.05 + 0.025 * g.next(),
                  sway: 0.02 + 0.02 * g.next(), phase: g.next() * 6.283, depth: 3)
        }
    }()
    static let hills = Ink.ridge(seed: 902, octaves: 5, start: 2)
    static let farPines = Ink.ridge(seed: 903, octaves: 6, start: 9)
    static let nearPines = Ink.ridge(seed: 904, octaves: 6, start: 7)

    /// The near pine nearest `u` (a share of the width), as Ink.pines places them on this screen:
    /// its middle, and the top and foot of its crown, in points.
    static func nearTree(_ u: Double, _ w: Double, _ h: Double) -> (x: Double, top: Double, foot: Double) {
        let base = h * 0.84, height = h * 0.07, treeH = h * 0.16, r = nearPines
        var rng = Seeded(906)
        var best = (x: w * u, top: base - treeH, foot: base, d: Double.infinity)
        for _ in 0..<Int(w / (treeH * 0.45)) {
            let tu = rng.next()
            let j = Int(tu * Double(r.count - 1))
            let foot = base - height * r[j] + 2
            let th = treeH * (0.6 + 0.6 * rng.next())
            if abs(tu - u) < best.d { best = (w * tu, foot - th, foot, abs(tu - u)) }
        }
        return (best.x, best.top, best.foot)
    }

    static func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        guard w > 1, h > 1 else { return }
        Ink.sky(&g, size, [(Ink.rgb(0.10, 0.13, 0.24), 0), (Ink.rgb(0.26, 0.28, 0.42), 0.5), (Ink.rgb(0.45, 0.42, 0.52), 0.68)])
        Ink.glow(&g, CGPoint(x: w * 0.3, y: h * 0.62), max(w, h) * 0.5, Ink.rgb(0.95, 0.7, 0.7), 0.10)
        Ink.land(&g, size, hills, base: h * 0.64, height: h * 0.12, fill: .color(Ink.rgb(0.55, 0.58, 0.70)))
        Ink.pines(&g, size, farPines, base: h * 0.70, height: h * 0.06, treeH: h * 0.07, color: Ink.rgb(0.30, 0.34, 0.45), seed: 905)
        // A far cabin with a warm window, breathing light.
        let cabin = CGPoint(x: w * 0.79, y: h * 0.735)   // clear of the break screen's line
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
        Ink.glow(&g, CGPoint(x: cabin.x - h * 0.003, y: cabin.y - h * 0.002), h * 0.012, Ink.rgb(1, 0.8, 0.5), 0.35)
        // A chimney, and smoke rising slowly, leaning with the wind, thinning as it goes.
        let chimney = CGPoint(x: cabin.x + h * 0.013, y: cabin.y - h * 0.025)
        g.fill(Path(CGRect(x: chimney.x - h * 0.003, y: chimney.y - h * 0.004, width: h * 0.006, height: h * 0.01)), with: .color(Ink.rgb(0.16, 0.14, 0.18)))
        for k in 0..<7 {
            let p = Ink.frac(t / 14 + Double(k) / 7)
            let sx = chimney.x + h * (0.05 * p * p + 0.006 * sin(t * 0.3 + Double(k)))
            let sy = chimney.y - h * 0.006 - h * 0.11 * p
            Ink.glow(&g, CGPoint(x: sx, y: sy), h * (0.006 + 0.02 * p), Ink.rgb(0.82, 0.84, 0.9), 0.16 * (1 - p) * min(1, p * 6))
        }
        Ink.pines(&g, size, nearPines, base: h * 0.84, height: h * 0.07, treeH: h * 0.16, color: Ink.rgb(0.12, 0.15, 0.22), seed: 906)
        // The snowy ground.
        g.fill(Path(CGRect(x: 0, y: h * 0.84, width: w, height: h * 0.16)), with: .linearGradient(
            Gradient(colors: [Ink.rgb(0.70, 0.74, 0.86), Ink.rgb(0.50, 0.54, 0.68)]), startPoint: CGPoint(x: 0, y: h * 0.84), endPoint: CGPoint(x: 0, y: h)))
        // Now and then a pine sheds the snow from a branch: a small cascade and a soft puff, on
        // the side and at the moment you hear it (BranchSnow, on the scene's clock).
        for slide in BranchSnow.slides(from: t - 2.6, to: t + 0.001) {
            let age = t - slide.at
            let tree = nearTree(slide.x, w, h)
            let y0 = tree.top + (tree.foot - tree.top) * 0.3
            Ink.glow(&g, CGPoint(x: tree.x, y: y0 + h * 0.03 * age), h * (0.015 + 0.03 * age), Ink.rgb(0.95, 0.97, 1),
                     0.16 * slide.size * max(0, 1 - age / 1.8))
            var rng = Seeded(UInt64(abs(Int((slide.at * 10).rounded()))) &+ 911)
            for _ in 0..<Int(10 + 12 * slide.size) {
                let dx = (rng.next() - 0.5) * 0.025, v = 0.03 + 0.05 * rng.next(), life = 1.3 + 1.1 * rng.next(), r = 0.9 + 1.4 * rng.next()
                guard age < life else { continue }
                let x = tree.x + w * dx * (0.4 + age)
                let y = y0 + h * (v * age + 0.06 * age * age)
                guard y < h * 0.86 else { continue }   // it lands in the snow
                g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                       with: .color(Ink.rgb(0.96, 0.97, 1, 0.85 * pow(1 - age / life, 1.2))))
            }
        }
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
        // A few flakes close to the eye: big, soft, out of focus, and quicker past (about 16
        // seconds top to bottom, against a minute or more for the far ones).
        for f in near {
            let x = Ink.frac(f.x + wind * t * 1.6 + f.sway * sin(t * 0.3 + f.phase)) * w
            let y = Ink.frac(f.y + f.fall * t) * h * 1.2 - h * 0.1
            let r = f.size * h
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                   with: .radialGradient(Gradient(stops: [.init(color: Ink.rgb(1, 1, 1, 0.16), location: 0), .init(color: Ink.rgb(1, 1, 1, 0.13), location: 0.7),
                                                          .init(color: Ink.rgb(1, 1, 1, 0), location: 1)]),
                                         center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
        }
        Ink.vignette(&g, size, 0.4)
    }
}
