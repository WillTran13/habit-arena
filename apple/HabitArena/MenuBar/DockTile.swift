// The Dock tile while a match or a break runs. It replaces the icon until the match or the
// break ends, and it draws inside the icon's own square (the 824 of 1024 that every Mac icon
// uses), so it is never bigger than the icons next to it. In the middle: the minutes left
// (the seconds in the last minute). Around them: a ring that fills clockwise in the
// Champion's color with a small star riding its tip, and four beads that light at each
// quarter. Paused, it all turns grey; a break is petal pink. When the time is up, the ring
// closes in gold and the logo's star comes back to the middle.

import AppKit
import ArenaCore
import CoreText
import SwiftUI

/// What the tile shows.
struct DockTileState: Equatable {
    enum Kind: String { case match, paused, rest }
    var kind: Kind
    /// The share of the time gone, 0 to 1.
    var fraction: Double
    /// Seconds left; 0 or less when the time is up.
    var left: Double
    /// The Champion's color (a match).
    var hex: String?
}

@MainActor
enum DockTile {
    private static var timer: Timer?
    /// What the tile shows now. It draws again only when this changes (about every two seconds
    /// in a 25-minute match, every second in the last minute).
    private static var drawn: String?
    private static let view = NSImageView()

    static func start(_ model: AppModel) {
        let t = Timer(timeInterval: 1, repeats: true) { _ in
            Task { @MainActor in update(model) }
        }
        t.tolerance = 0.25
        RunLoop.main.add(t, forMode: .common)
        timer = t
        update(model)
    }

    static func state(_ model: AppModel, at now: Date = Date()) -> DockTileState? {
        if let n = model.matchNumbers(at: now) {
            return DockTileState(kind: model.matchPaused ? .paused : .match, fraction: n.progress, left: n.left,
                                 hex: n.m["champion_color"].string)
        }
        if let r = model.recall, let started = r.started {
            let total = Double(max(1, r.minutes) * 60)
            let left = total - now.timeIntervalSince(started)
            return DockTileState(kind: .rest, fraction: 1 - left / total, left: left, hex: nil)
        }
        return nil
    }

    static func update(_ model: AppModel) {
        let tile = NSApp.dockTile
        guard let s = state(model) else {
            if drawn != nil {
                drawn = nil
                tile.contentView = nil
                tile.display()
            }
            return
        }
        let demo = DemoLook.isOn
        let key = DockTileArt.key(s) + (demo ? "|demo" : "")
        guard key != drawn else { return }
        drawn = key
        view.image = demo ? DemoLook.marked(DockTileArt.image(s)) : DockTileArt.image(s)
        view.imageScaling = .scaleProportionallyUpOrDown
        view.frame = NSRect(origin: .zero, size: tile.size)
        tile.contentView = view
        tile.display()
    }
}

/// Draws the tile with Core Graphics (it draws the same way in the Dock and in the shots).
/// Shapes are in the icon's 1024 grid with y up; angles run clockwise from 12 o'clock.
enum DockTileArt {
    /// The ring's middle radius and width, and the beads with the gap cut around each.
    static let ring: CGFloat = 312, width: CGFloat = 46, bead: CGFloat = 30, clear: CGFloat = 16

    /// The words in the middle: the minutes left, rounded up; the seconds in the last minute;
    /// nothing when the time is up (the star takes the middle).
    static func label(_ s: DockTileState) -> String {
        guard s.left > 0 else { return "" }
        if s.left < 60 { return String(format: "0:%02d", min(59, Int(s.left.rounded(.up)))) }
        return "\(Int((s.left / 60).rounded(.up)))"
    }

    /// Everything the picture depends on (the ring to half a degree).
    static func key(_ s: DockTileState) -> String {
        "\(s.kind.rawValue)|\(Int((min(1, max(0, s.fraction)) * 720).rounded()))|\(label(s))|\(s.left <= 0)|\(s.hex ?? "")"
    }

    /// The tile as a 128-point image, 512 pixels across (sharp when the Dock magnifies).
    static func image(_ s: DockTileState, pixels: Int = 512) -> NSImage {
        let size = NSSize(width: 128, height: 128)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return NSImage(size: size) }
        let k = CGFloat(pixels) / 1024
        c.scaleBy(x: k, y: k)
        draw(s, in: c, k: k)
        guard let img = c.makeImage() else { return NSImage(size: size) }
        return NSImage(cgImage: img, size: size)
    }

    // MARK: Colors

    private struct Ink { var head: RGB; var tail: RGB; var bead: RGB; var text: RGB }

    private static let gold = RGB(hex: "#C8AA6E"), goldPale = RGB(hex: "#F4DFA8"), ivory = RGB(hex: "#F0E6D2")

    private static func ink(_ s: DockTileState) -> Ink {
        switch s.kind {
        case .match where s.left <= 0:
            return Ink(head: goldPale, tail: gold, bead: goldPale, text: ivory)
        case .match:
            let m = Magic.of(s.hex)
            return Ink(head: m.bright, tail: m.mid, bead: goldPale, text: ivory)
        case .paused:
            return Ink(head: RGB(hex: "#9AA3B5"), tail: RGB(hex: "#5B6377"), bead: RGB(hex: "#B8C0CF"), text: RGB(hex: "#8C95A8"))
        case .rest:
            return Ink(head: RGB(255, 194, 217), tail: RGB(190, 112, 146), bead: RGB(255, 226, 236), text: RGB(hex: "#FFE9F1"))
        }
    }

    private static func cg(_ c: RGB, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(c.r / 255), green: CGFloat(c.g / 255), blue: CGFloat(c.b / 255), alpha: a)
    }

    private static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
        RGB(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t)
    }

    private static func gradient(_ stops: [(RGB, CGFloat, CGFloat)]) -> CGGradient? {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { cg($0.0, $0.1) } as CFArray,
                   locations: stops.map { $0.2 })
    }

    // MARK: Geometry

    private static let mid = CGPoint(x: 512, y: 512)

    /// A point `r` from the middle, `deg` clockwise from 12 o'clock.
    private static func pt(_ r: CGFloat, _ deg: Double) -> CGPoint {
        let a = deg * .pi / 180
        return CGPoint(x: 512 + r * CGFloat(sin(a)), y: 512 + r * CGFloat(cos(a)))
    }

    private static func circle(_ p: CGPoint, _ r: CGFloat) -> CGRect { CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2) }

    /// The ring from `a0` to `a1` degrees, clockwise.
    private static func arc(_ a0: Double, _ a1: Double) -> CGPath {
        let p = CGMutablePath()
        p.addArc(center: mid, radius: ring, startAngle: CGFloat((90 - a0) * .pi / 180), endAngle: CGFloat((90 - a1) * .pi / 180), clockwise: true)
        return p
    }

    /// A four-point star at `p` with one tip toward `deg` (the logo's star, small).
    private static func star(at p: CGPoint, deg: Double, tip: CGFloat, waist: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for j in 0..<8 {
            let a = (deg + Double(j) * 45) * .pi / 180
            let r = j % 2 == 0 ? tip : waist
            let q = CGPoint(x: p.x + r * CGFloat(sin(a)), y: p.y + r * CGFloat(cos(a)))
            if j == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        path.closeSubpath()
        return path
    }

    // MARK: Drawing

    static func draw(_ s: DockTileState, in c: CGContext, k: CGFloat) {
        let f = min(1, max(0, s.fraction))
        let over = s.left <= 0
        let ink = ink(s)
        let square = CGRect(x: 100, y: 100, width: 824, height: 824)
        let body = CGPath(roundedRect: square, cornerWidth: 185, cornerHeight: 185, transform: nil)

        // 1. The icon's square, as in the icon: navy with a soft shadow under it, faint rays, a gold rim.
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -14 * k), blur: 36 * k, color: CGColor(gray: 0, alpha: 0.45))
        c.addPath(body)
        c.setFillColor(cg(RGB(hex: "#0F1628")))
        c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addPath(body)
        c.clip()
        if let g = gradient([(RGB(hex: "#1D2A47"), 1, 0), (RGB(hex: "#0F1628"), 1, 0.6), (RGB(hex: "#070B15"), 1, 1)]) {
            let o = CGPoint(x: 512, y: 578)
            c.drawRadialGradient(g, startCenter: o, startRadius: 0, endCenter: o, endRadius: 593, options: [.drawsAfterEndLocation])
        }
        let rays = CGMutablePath()
        for i in 0..<16 {
            let a = Double(i) * 22.5
            rays.move(to: mid)
            rays.addLine(to: pt(600, a - 2.2))
            rays.addLine(to: pt(600, a + 2.2))
            rays.closeSubpath()
        }
        c.addPath(rays)
        c.clip()
        if let g = gradient([(gold, 0.08, 0.15), (gold, 0, 1)]) {
            c.drawRadialGradient(g, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: 600, options: [.drawsBeforeStartLocation])
        }
        c.restoreGState()
        c.saveGState()
        let rim = CGPath(roundedRect: square.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 183.5, cornerHeight: 183.5, transform: nil)
            .copy(strokingWithWidth: 3, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
        c.addPath(rim)
        c.clip()
        if let g = gradient([(RGB(hex: "#E9D5A4"), 0.55, 0), (gold, 0.10, 0.5), (gold, 0.32, 1)]) {
            c.drawLinearGradient(g, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
        }
        c.restoreGState()

        // 2. An engraved line inside the ring (as in the logo).
        let inner = ring - width / 2 - 16
        c.setLineWidth(4)
        c.setStrokeColor(cg(gold, 0.24))
        c.strokeEllipse(in: circle(mid, inner))

        // 3. The ring, with a gap cut around each bead: the groove, then the time gone, from
        //    12 o'clock, darker at its start and bright at its tip, with a glow.
        let beads = [0.0, 90, 180, 270].map { pt(ring, $0) }
        c.saveGState()
        c.addRect(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        for p in beads { c.addEllipse(in: circle(p, bead + clear)) }
        c.clip(using: .evenOdd)
        c.setLineCap(.butt)
        c.setLineWidth(width)
        c.setStrokeColor(cg(gold, 0.19))
        c.strokeEllipse(in: circle(mid, ring))
        let end = over ? 360 : f * 360
        if end > 0.5 {
            c.saveGState()
            c.setShadow(offset: .zero, blur: 44 * k, color: cg(ink.head, s.kind == .paused ? 0.25 : 0.75))
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            c.setStrokeColor(cg(ink.head, 0.9))
            c.addPath(arc(0, end))
            c.strokePath()
            c.endTransparencyLayer()
            c.restoreGState()
            let steps = max(1, Int((end / 2).rounded(.up)))
            for i in 0..<steps {
                let a0 = end * Double(i) / Double(steps), a1 = end * Double(i + 1) / Double(steps)
                let t = over ? 1 : pow(a1 / end, 1.6)
                c.setStrokeColor(cg(mix(ink.tail, ink.head, t), over ? 1 : CGFloat(0.45 + 0.55 * t)))
                c.addPath(arc(a0, min(end, a1 + 0.6)))
                c.strokePath()
            }
            if !over {
                c.setFillColor(cg(ink.head))
                c.fillEllipse(in: circle(pt(ring, end), width / 2))
            }
        }
        c.restoreGState()

        // 4. The beads at 3, 6 and 9 light as the time passes them; the one at 12 lights when
        //    the time is up.
        for (i, p) in beads.enumerated() {
            let lit = over || (i > 0 && f >= Double(i) / 4)
            if lit {
                c.saveGState()
                c.setShadow(offset: .zero, blur: 26 * k, color: cg(ink.bead, 0.8))
                c.setFillColor(cg(ink.bead))
                c.fillEllipse(in: circle(p, bead))
                c.restoreGState()
                c.setFillColor(CGColor(gray: 1, alpha: 0.55))
                c.fillEllipse(in: circle(CGPoint(x: p.x - bead * 0.3, y: p.y + bead * 0.32), bead * 0.28))
            } else {
                c.setFillColor(cg(RGB(hex: "#1A2440")))
                c.fillEllipse(in: circle(p, bead))
                c.setStrokeColor(cg(gold, 0.42))
                c.setLineWidth(4)
                c.strokeEllipse(in: circle(p, bead - 2))
            }
        }

        // 5. A small star rides the tip of the arc, pointing outward.
        if !over && end > 0.5 {
            c.saveGState()
            c.setShadow(offset: .zero, blur: 30 * k, color: cg(ink.head, s.kind == .paused ? 0.2 : 0.9))
            c.setFillColor(cg(s.kind == .paused ? ink.head : RGB(hex: "#FFF8E8")))
            c.addPath(star(at: pt(ring, end), deg: end, tip: 62, waist: 15))
            c.fillPath()
            c.restoreGState()
        }

        // 6. The middle: the time left, or the logo's star when the time is up.
        if over {
            logoStar(in: c, k: k, scale: 0.62)
        } else {
            text(label(s), ink.text, in: c, k: k, maxWidth: 2 * (inner - 2) - 120)
        }
    }

    /// The time in the display face (Cinzel), centered on its capitals, with a soft shadow.
    private static func text(_ s: String, _ color: RGB, in c: CGContext, k: CGFloat, maxWidth: CGFloat) {
        guard !s.isEmpty else { return }
        func font(_ size: CGFloat) -> CTFont {
            let f = CTFontCreateWithName("Cinzel-Bold" as CFString, size, nil)
            if (CTFontCopyPostScriptName(f) as String) == "Cinzel-Bold" { return f }
            return NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold) as CTFont
        }
        func line(_ f: CTFont) -> CTLine {
            let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): f,
                                                        NSAttributedString.Key(kCTForegroundColorAttributeName as String): cg(color)]
            return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
        }
        var f = font(s.count <= 2 ? 330 : 300)
        var l = line(f)
        var w = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil))
        if w > maxWidth {
            f = font(CTFontGetSize(f) * maxWidth / w)
            l = line(f)
            w = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil))
        }
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -6 * k), blur: 18 * k, color: CGColor(gray: 0, alpha: 0.6))
        c.textPosition = CGPoint(x: 512 - w / 2, y: 512 - CTFontGetCapHeight(f) / 2)
        CTLineDraw(l, c)
        c.restoreGState()
    }

    /// The logo's star (GEO "full" in Art/logo.py: tip 302, waist 78, pin 34), lit facets and
    /// shaded facets, with its teal pin, scaled around the middle.
    private static func logoStar(in c: CGContext, k: CGFloat, scale: CGFloat) {
        let tip = 302 * scale, waist = 78 * scale, pin = 34 * scale
        c.saveGState()
        c.setShadow(offset: .zero, blur: 40 * k, color: cg(gold, 0.7))
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        for a in [0.0, 90, 180, 270] {
            let lit = CGMutablePath()
            lit.move(to: mid); lit.addLine(to: pt(waist, a - 45)); lit.addLine(to: pt(tip, a)); lit.closeSubpath()
            c.addPath(lit)
            c.setFillColor(cg(RGB(hex: "#F6E7BE")))
            c.fillPath()
            let dark = CGMutablePath()
            dark.move(to: mid); dark.addLine(to: pt(tip, a)); dark.addLine(to: pt(waist, a + 45)); dark.closeSubpath()
            c.addPath(dark)
            c.setFillColor(cg(RGB(hex: "#9C7A47")))
            c.fillPath()
        }
        c.setFillColor(cg(RGB(hex: "#E2C78C")))
        c.fillEllipse(in: circle(mid, pin + 9 * scale))
        c.endTransparencyLayer()
        c.restoreGState()
        if let g = gradient([(RGB(hex: "#CDFAFA"), 1, 0), (RGB(hex: "#0AC8B9"), 1, 0.35), (RGB(hex: "#0397AB"), 1, 0.8), (RGB(hex: "#005A82"), 1, 1)]) {
            c.saveGState()
            c.addEllipse(in: circle(mid, pin))
            c.clip()
            let o = CGPoint(x: 512 - pin * 0.24, y: 512 + pin * 0.32)
            c.drawRadialGradient(g, startCenter: o, startRadius: 0, endCenter: o, endRadius: pin * 1.5, options: [.drawsAfterEndLocation])
            c.restoreGState()
        }
        c.setFillColor(CGColor(gray: 1, alpha: 0.75))
        c.fillEllipse(in: circle(CGPoint(x: 512 - pin * 0.35, y: 512 + pin * 0.38), pin * 0.22))
    }
}

/// For the shots: the tile in each state at the Dock's sizes, each row starting with the app's
/// own icon, so a glance shows the tile is the icon's size.
struct DockTileStrip: View {
    static let samples: [DockTileState] = [
        DockTileState(kind: .match, fraction: 0.08, left: 23 * 60, hex: "#E0533D"),
        DockTileState(kind: .match, fraction: 0.62, left: 9.5 * 60, hex: "#4F8EF7"),
        DockTileState(kind: .paused, fraction: 0.4, left: 15 * 60, hex: "#4F8EF7"),
        DockTileState(kind: .match, fraction: 0.97, left: 42, hex: "#3DB87A"),
        DockTileState(kind: .match, fraction: 1, left: -5, hex: "#3DB87A"),
        DockTileState(kind: .rest, fraction: 0.3, left: 3.5 * 60, hex: nil),
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach([128.0, 64.0, 40.0], id: \.self) { s in
                HStack(spacing: s * 0.22) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: s, height: s)
                    ForEach(Self.samples.indices, id: \.self) { i in
                        Image(nsImage: DockTileArt.image(Self.samples[i])).resizable().interpolation(.high).frame(width: s, height: s)
                    }
                }
            }
        }
        .padding(28)
        .background(Color(white: 0.24))
    }
}
