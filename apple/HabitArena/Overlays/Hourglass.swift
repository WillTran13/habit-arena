// The Recall break clock: an hourglass between two Greek columns. The sand falls from the top
// bulb to the bottom over the break; a thin stream and a few grains move while it runs; when
// the break is over, the sand glows gold. Behind it, a soft sage glow breathes slowly
// (4 seconds in, 6 seconds out) so the eyes have something calm to follow.

import SwiftUI

struct Hourglass: View {
    /// How much of the break is done, 0...1.
    var done: Double
    /// The sand is falling (the break is running and not over).
    var flowing: Bool
    /// The break is over: the sand glows.
    var finished: Bool
    /// A clock for the stream and the grains (seconds; any start).
    var t: Double
    @Environment(\.palette) private var p

    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 160, y: size.height / 240)
            let a = max(0, min(1, 1 - done))          // sand still in the top bulb
            let glass = Self.glass

            // The glass: a faint fill under the sand.
            ctx.fill(glass, with: .color(p.ivory.color(0.035)))

            let sand = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [p.goldHi.color, p.gold.color, p.goldLo.color]),
                startPoint: CGPoint(x: 80, y: 0), endPoint: CGPoint(x: 80, y: 240))

            ctx.drawLayer { layer in
                if finished { layer.addFilter(.shadow(color: p.gold.color(0.85), radius: 9)) }
                layer.clip(to: glass)
                // The top bulb: a level that falls faster as the bulb narrows, with a small crater
                // over the neck while the sand runs.
                if a > 0.001 {
                    let level = 120 - 90 * pow(a, 0.55)
                    let dip = flowing ? 7 * min(1, a * 5) : 0
                    var top = Path()
                    top.move(to: CGPoint(x: 0, y: level))
                    top.addLine(to: CGPoint(x: 48, y: level))
                    top.addQuadCurve(to: CGPoint(x: 112, y: level), control: CGPoint(x: 80, y: level + dip * 2))
                    top.addLine(to: CGPoint(x: 160, y: level))
                    top.addLine(to: CGPoint(x: 160, y: 120))
                    top.addLine(to: CGPoint(x: 0, y: 120))
                    top.closeSubpath()
                    layer.fill(top, with: sand)
                }
                // The bottom bulb: a mound that grows.
                let d = 1 - a
                if d > 0.001 {
                    let peak = 226 - 90 * pow(d, 0.6)
                    let edge = min(226, peak + 18 * min(1, d * 5))
                    var pile = Path()
                    pile.move(to: CGPoint(x: 0, y: 240))
                    pile.addLine(to: CGPoint(x: 0, y: edge))
                    pile.addQuadCurve(to: CGPoint(x: 160, y: edge), control: CGPoint(x: 80, y: 2 * peak - edge))
                    pile.addLine(to: CGPoint(x: 160, y: 240))
                    pile.closeSubpath()
                    layer.fill(pile, with: sand)
                }
                // The stream and its grains.
                if flowing && a > 0.001 {
                    let floor = 226 - 90 * pow(d, 0.6)
                    var stream = Path()
                    stream.move(to: CGPoint(x: 80, y: 116))
                    stream.addLine(to: CGPoint(x: 80, y: floor))
                    layer.stroke(stream, with: .color(p.gold.color(0.85)), lineWidth: 1.4)
                    let fall = max(1, floor - 120)
                    for i in 0..<7 {
                        let y = 120 + (t * 70 + Double(i) * fall / 7).truncatingRemainder(dividingBy: fall)
                        let x = 80 + sin(Double(i) * 2.3 + t * 3) * 0.9
                        layer.fill(Path(ellipseIn: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2)), with: .color(p.goldHi.color(0.9)))
                    }
                }
            }

            // The glass edge and its two highlights.
            ctx.stroke(glass, with: .color(p.ivory.color(0.38)), lineWidth: 1.4)
            var shine = Path()
            shine.move(to: CGPoint(x: 40, y: 28)); shine.addQuadCurve(to: CGPoint(x: 50, y: 84), control: CGPoint(x: 36, y: 58))
            shine.move(to: CGPoint(x: 40, y: 212)); shine.addQuadCurve(to: CGPoint(x: 50, y: 156), control: CGPoint(x: 36, y: 182))
            ctx.stroke(shine, with: .color(p.ivory.color(0.2)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

            // The frame: two plates and two fluted columns with small capitals.
            let metal = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [p.goldHi.color, p.gold.color, p.goldLo.color]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 160, y: 0))
            for y in [CGFloat(0), 228] {
                ctx.fill(Path(roundedRect: CGRect(x: 0, y: y, width: 160, height: 12), cornerRadius: 2.5), with: metal)
                ctx.fill(Path(CGRect(x: 4, y: y + (y == 0 ? 9 : 1), width: 152, height: 1.2)), with: .color(p.goldInk.color(0.35)))
            }
            for x in [CGFloat(9), 141] {
                ctx.fill(Path(CGRect(x: x - 3, y: 12, width: 16, height: 6)), with: metal)      // capital
                ctx.fill(Path(CGRect(x: x - 3, y: 222, width: 16, height: 6)), with: metal)     // base
                ctx.fill(Path(CGRect(x: x, y: 18, width: 10, height: 204)), with: metal)        // shaft
                for f in [CGFloat(2.5), 5, 7.5] {                                                 // flutes
                    ctx.fill(Path(CGRect(x: x + f - 0.4, y: 20, width: 0.8, height: 200)), with: .color(p.goldInk.color(0.3)))
                }
            }
        }
        .aspectRatio(160 / 240, contentMode: .fit)
    }

    /// The two bulbs and the neck, in a 160 by 240 box.
    static let glass: Path = {
        var g = Path()
        g.move(to: CGPoint(x: 42, y: 14))
        g.addCurve(to: CGPoint(x: 30, y: 46), control1: CGPoint(x: 33, y: 16), control2: CGPoint(x: 29, y: 30))
        g.addCurve(to: CGPoint(x: 77, y: 120), control1: CGPoint(x: 31, y: 76), control2: CGPoint(x: 70, y: 104))
        g.addCurve(to: CGPoint(x: 30, y: 194), control1: CGPoint(x: 70, y: 136), control2: CGPoint(x: 31, y: 164))
        g.addCurve(to: CGPoint(x: 42, y: 226), control1: CGPoint(x: 29, y: 210), control2: CGPoint(x: 33, y: 224))
        g.addLine(to: CGPoint(x: 118, y: 226))
        g.addCurve(to: CGPoint(x: 130, y: 194), control1: CGPoint(x: 127, y: 224), control2: CGPoint(x: 131, y: 210))
        g.addCurve(to: CGPoint(x: 83, y: 120), control1: CGPoint(x: 129, y: 164), control2: CGPoint(x: 90, y: 136))
        g.addCurve(to: CGPoint(x: 130, y: 46), control1: CGPoint(x: 90, y: 104), control2: CGPoint(x: 129, y: 76))
        g.addCurve(to: CGPoint(x: 118, y: 14), control1: CGPoint(x: 131, y: 30), control2: CGPoint(x: 127, y: 16))
        g.closeSubpath()
        return g
    }()
}

/// The slow breath behind the hourglass: 4 seconds in, 6 seconds out. 0...1.
func breathPhase(_ t: Double) -> Double {
    let c = t.truncatingRemainder(dividingBy: 10)
    let x = c < 4 ? c / 4 : 1 - (c - 4) / 6
    return 0.5 - 0.5 * cos(x * .pi)
}
