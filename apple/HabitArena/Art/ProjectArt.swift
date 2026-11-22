// World project art (static/js/projectart.js): one line drawing per project, in a frame whose
// shape tells the size (round = small, arched = medium, pointed arch = large). While you fund a
// project, warm light rises through the drawing from the bottom. When it is built, the frame
// turns gold and the Ember sits at its crown.

import ArenaCore
import SwiftUI

private struct ProjectFrame { let outer: String, inner: String, top: CGFloat, ticks: String }

/// Frames by size, in a 160 x 120 box centered on (80, 62).
private let PROJECT_FRAMES: [String: ProjectFrame] = [
    "small": ProjectFrame(outer: "M80 14a48 48 0 1 0 0.01 0Z", inner: "M80 20a42 42 0 1 0 0.01 0Z", top: 14,
                          ticks: "M80 8l3 4l-3 4l-3 -4zM80 108l3 4l-3 4l-3 -4zM26 62l4 -3l4 3l-4 3zM126 62l4 -3l4 3l-4 3z"),
    "medium": ProjectFrame(outer: "M42 112V50A38 38 0 0 1 118 50V112Z", inner: "M48 106V50A32 32 0 0 1 112 50V106Z", top: 12,
                           ticks: "M36 112H124M80 6l3 4l-3 4l-3 -4z"),
    "large": ProjectFrame(outer: "M38 114V54Q38 22 80 6Q122 22 122 54V114Z", inner: "M44 108V54Q44 28 80 13Q116 28 116 54V108Z", top: 6,
                          ticks: "M30 114H130M32 114V58M128 114V58M30 58H34M126 58H130"),
]

/// A region's colors (--rc-bg, --rc-primary, --rc-text), defaulting to the app's own.
struct RegionColors {
    var bg: RGB, primary: RGB, text: RGB, light: Bool

    static func of(_ c: JSON, _ p: Palette) -> RegionColors {
        guard c["bg"].on else { return RegionColors(bg: p.raised, primary: p.gold, text: p.ivory, light: p.isLight) }
        return RegionColors(bg: RGB(hex: c["bg"].str), primary: RGB(hex: c["primary"].on ? c["primary"].str : p.gold.hex),
                            text: RGB(hex: c["text"].on ? c["text"].str : p.ivory.hex), light: c["mode"].str == "light")
    }
    var lit: RGB { light ? primary.mix(RGB(hex: "#c2560c"), 0.6) : primary.mix(RGB(hex: "#ffcf6e"), 0.55) }
    var litDone: RGB { RGB(hex: light ? "#b4500a" : "#ffd98a") }
    var glow: Color { light ? Color(.sRGB, red: 1, green: 150 / 255, blue: 40 / 255, opacity: 0.55) : Color(.sRGB, red: 1, green: 170 / 255, blue: 50 / 255, opacity: 0.85) }
}

struct ProjectArt: View {
    var p: JSON
    var colors: RegionColors
    /// The fill level shown last time, so new light rises from there.
    var from: Double? = nil
    @State var level: Double = -1
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let pct = max(0, min(100, p["pct"].n))
        ProjectArtCanvas(art: p["art"].str, size: p["size"].str, done: p["done"].on, level: level < 0 ? pct : level, colors: colors)
            .aspectRatio(160 / 120, contentMode: .fit)
            .onAppear {
                guard let f = from, f != pct, !reduce else { level = pct; return }
                level = f
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 1.4).delay(0.55)) { level = pct }
            }
            .onChange(of: pct) { _, v in
                if reduce { level = v } else { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 1.4).delay(0.3)) { level = v } }
            }
            .accessibilityHidden(true)
    }
}

/// The drawing itself; Animatable, so the light rises smoothly.
private struct ProjectArtCanvas: View, Animatable {
    var art: String
    var size: String
    var done: Bool
    var level: Double
    var colors: RegionColors
    var animatableData: Double { get { level } set { level = newValue } }

    var body: some View {
        let f = PROJECT_FRAMES[size] ?? PROJECT_FRAMES["small"]!
        let k: CGFloat = ["small": 1.6, "medium": 1.56, "large": 1.62][size] ?? 1.6
        let top: CGFloat = size == "small" ? 26 : 104 - 48 * k
        let motifLines = PROJECT_MOTIFS[art] ?? PROJECT_MOTIFS["lamp"] ?? []
        let c = colors
        Canvas { ctx, sz in
            let s = min(sz.width / 160, sz.height / 120)
            ctx.translateBy(x: (sz.width - 160 * s) / 2, y: (sz.height - 120 * s) / 2)
            ctx.scaleBy(x: s, y: s)
            let inner = SVGPath.path(f.inner), outer = SVGPath.path(f.outer), ticks = SVGPath.path(f.ticks)
            var motif = Path()
            for d in motifLines { motif.addPath(SVGPath.path(d)) }
            let m = motif.applying(CGAffineTransform(translationX: 80 - 24 * k, y: top).scaledBy(x: k, y: k))
            let bottom = top + 48 * k, span = 48 * k
            let lv = done ? 100 : max(0, min(100, level))
            let levelY = bottom - span * CGFloat(lv) / 100

            // Back, ticks, frame.
            let back = done ? c.bg.mix(RGB(hex: "#ffb02e"), 0.22) : c.bg.mix(c.text, 0.12).mix(c.primary, 0.1)
            ctx.fill(inner, with: .color(back.color))
            ctx.fill(ticks, with: .color(done ? Color(hex: "#f3c560") : c.text.color(0.22)))
            ctx.stroke(ticks, with: .color(done ? Color(hex: "#7d5216") : c.text.color(0.3)), lineWidth: 1)
            if done {
                ctx.stroke(outer, with: .linearGradient(Gradient(colors: [Color(hex: "#FFE9A8"), Color(hex: "#E0A93C"), Color(hex: "#8A5A1A")]),
                                                        startPoint: CGPoint(x: 80, y: 0), endPoint: CGPoint(x: 80, y: 120)), lineWidth: 2.6)
                ctx.stroke(inner, with: .color(Color(.sRGB, red: 1, green: 220 / 255, blue: 150 / 255, opacity: 0.45)), lineWidth: 1)
            } else {
                ctx.stroke(outer, with: .color(c.text.color(0.34)), lineWidth: 1.4)
                ctx.stroke(inner, with: .color(c.text.color(0.14)), lineWidth: 1)
                // The plan: the drawing in dashes, before any light reaches it.
                ctx.stroke(m, with: .color(c.text.color(0.42)), style: StrokeStyle(lineWidth: 1 * k, lineCap: .round, lineJoin: .round, dash: [2 * k, 1.6 * k]))
            }
            let litRect = Path(CGRect(x: 0, y: levelY, width: 160, height: max(0, 120 - levelY)))
            // The warm wash and the rising edge, inside the frame.
            if lv > 0 && !done {
                ctx.drawLayer { l in
                    l.clip(to: inner)
                    l.clip(to: litRect)
                    l.fill(Path(CGRect(x: 0, y: 0, width: 160, height: 120)),
                           with: .linearGradient(Gradient(stops: [.init(color: Color(hex: "#ffb02e", 0.34), location: 0), .init(color: Color(hex: "#ffb02e", 0), location: 1)]),
                                                 startPoint: CGPoint(x: 80, y: 120), endPoint: CGPoint(x: 80, y: 0)))
                    var edge = Path()
                    edge.move(to: CGPoint(x: 36, y: levelY)); edge.addLine(to: CGPoint(x: 124, y: levelY))
                    l.addFilter(.shadow(color: Color(hex: "#ffb02e"), radius: 3))
                    l.stroke(edge, with: .color(Color(hex: "#ffe3a1", 0.85)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                }
            }
            // The lit drawing.
            if lv > 0 {
                ctx.drawLayer { l in
                    l.clip(to: litRect)
                    l.addFilter(.shadow(color: c.glow, radius: done ? 3 : 2.5))
                    if done { l.addFilter(.shadow(color: Color(.sRGB, red: 1, green: 120 / 255, blue: 30 / 255, opacity: 0.4), radius: 10)) }
                    l.stroke(m, with: .color(done ? c.litDone.color : c.lit.color), style: StrokeStyle(lineWidth: (done ? 1.6 : 1.45) * k, lineCap: .round, lineJoin: .round))
                }
            }
            if done {
                ctx.fill(SVGPath.path("M120 30l1.2 3.8 3.8 1.2-3.8 1.2-1.2 3.8-1.2-3.8-3.8-1.2 3.8-1.2z"), with: .color(Color(hex: "#fff6d6")))
                ctx.fill(SVGPath.path("M42 84l.9 2.6 2.6.9-2.6.9-.9 2.6-.9-2.6-2.6-.9 2.6-.9z"), with: .color(Color(hex: "#fff6d6")))
                if let gem = ctx.resolveSymbol(id: 0) { ctx.draw(gem, in: CGRect(x: 68, y: f.top - 16, width: 24, height: 24)) }
            }
        } symbols: {
            EmberGem(size: 24, large: true).tag(0)
        }
    }
}
