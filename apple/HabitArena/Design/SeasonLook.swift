// The look of a campaign season in the Mac app: the web app's season themes (static/js/theme.js,
// static/app.css section 18) carried over and revised for the Mac. Palette.campaign takes a
// season's colors; this takes the rest of its theme:
//
//   type.display     the face of page titles and section titles; ranks and numbers keep Cinzel
//   border           the corners of every frame (FrameGeometry), and a small mark on large ones
//   texture          a faint material behind the pages: a tile in Art/SeasonTiles (made with
//                    ComfyUI and tools/season_art.py), turned into light and shade here
//   light            where the window's light comes from (gradients only)
//   tower_elements   the parts of the tower look a season keeps: light slits, a gold rule under
//                    section titles, a carved band under page titles, an iron edge on frames,
//                    a stepped line inside frames
//   break_out        a season that leaves the tower: round corners in place of cut ones
//
// The Season page also opens on a band of the painted break scene nearest the season's light
// (Art/SeasonScenes, cut from ./build.sh breakshots by tools/season_art.py).
//
// Nothing applies when no campaign season is current (before January 1, 2027) or the season
// has no theme: every view keeps today's look. An unknown word in a theme falls back to the
// plain look, so a content file can never break a screen. All of it is still (no animation:
// the window is open all day), takes no clicks, and is hidden from VoiceOver.
// ./build.sh lookshots draws every season's look into build-output/.season-check/ (demo data).

import AppKit
import ArenaCore
import SwiftUI

struct SeasonLook: Equatable {
    var key: String
    var display: String
    var border: String
    var texture: String
    var light: String
    var tower: Set<String>
    var breakOut: Bool
    var isLight: Bool

    /// The current campaign season's look, or nil. The same test as AppModel.palette(for:), so
    /// the look and the season's colors always come and go together.
    init?(state: JSON) {
        let cur = state.at("campaign.current")
        let t = cur["theme"]
        guard cur.on, t["colors"].object != nil else { return nil }
        key = cur["key"].stringValue
        display = t.at("type.display").string ?? "classical-serif"
        border = t["border"].string ?? ""
        texture = t["texture"].string ?? ""
        light = t["light"].string ?? ""
        tower = Set(t["tower_elements"].arrayValue.compactMap(\.string))
        breakOut = t["break_out"].truthy
        isLight = t["mode"].string == "light"
    }

    func has(_ element: String) -> Bool { tower.contains(element) }

    // MARK: Type (the web app's sizes per face)

    /// A page title (PageHead) in the season's face.
    var pageTitle: (font: Font, tracking: CGFloat) {
        switch display {
        case "wide-sans": return (.custom("Syncopate-Bold", size: 25), 1)
        case "brush-serif": return (.custom("CormorantGaramondLight-SemiBold", size: 36), 0)
        case "rounded-serif": return (.custom("Fraunces-SemiBold", size: 30), 0)
        case "rounded-sans": return (.custom("NunitoExtraLight-ExtraBold", size: 30), 0)
        default: return (.display(30), 0)
        }
    }

    /// A section title (SectionHead) in the season's face.
    var sectionTitle: (font: Font, tracking: CGFloat) {
        switch display {
        case "wide-sans": return (.custom("Syncopate-Bold", size: 15), 0.9)
        case "brush-serif": return (.custom("CormorantGaramondLight-SemiBold", size: 21), 0)
        case "rounded-serif": return (.custom("Fraunces-SemiBold", size: 18), 0)
        case "rounded-sans": return (.custom("NunitoExtraLight-ExtraBold", size: 18), 0)
        default: return (.display(18), 0)
        }
    }

    // MARK: Frames

    /// The corners of every frame in this season (the web app's --cut per border).
    var frame: FrameGeometry {
        var g: FrameGeometry
        switch border {
        case "scarpa-step": g = FrameGeometry(cut: 14, radius: 0)
        case "lacquer-inlay", "filigree": g = FrameGeometry(cut: 5, radius: 0)
        case "wind-line", "water-line", "rope": g = FrameGeometry(cut: 8, radius: 0)
        case "meander", "star-tile": g = FrameGeometry(cut: 10, radius: 0)
        case "neon-line": g = FrameGeometry(cut: 6, radius: 0)
        case "coral-wave": g = FrameGeometry(cut: 0, radius: 16)
        case "frost-edge": g = FrameGeometry(cut: 0, radius: 10)
        case "paper-fold", "none": g = FrameGeometry(cut: 0, radius: 4)
        default: g = .tower
        }
        // A season that leaves the tower keeps no cut corner: the cut becomes a round one.
        if breakOut, g.cut > 0 { g = FrameGeometry(cut: 0, radius: g.cut + 2) }
        return g
    }

    // MARK: The season's scene

    /// The band of a painted break scene nearest this season's light (Art/SeasonScenes): the
    /// Season page opens on it. The desert gives two: its night sky for the tower's slits, its
    /// dunes for a low sun; the shore two: its sunset, and open sea for sea fog.
    var scene: String {
        switch light {
        case "slits": return "dunes"
        case "low-sun": return "dunes-low"
        case "starlight": return "fireflies"
        case "lantern-glow", "warm-shade": return "koi"
        case "sea-dusk", "noon-sun", "big-sky": return "shore"
        case "sea-fog": return "shore-sea"
        case "forge-glow", "candle", "firelight": return "hearth"
        case "neon", "underwater": return "deep"
        case "aurora": return "aurora"
        case "storm", "lightning": return "rain"
        case "moonlight": return "snow"
        case "soft-morning", "dawn": return "petals"
        default: return "dunes"
        }
    }
}

private struct SeasonLookKey: EnvironmentKey { static let defaultValue: SeasonLook? = nil }
extension EnvironmentValues {
    /// The campaign season's look; nil keeps today's look (HabitArenaApp and the sheets set it).
    var seasonLook: SeasonLook? {
        get { self[SeasonLookKey.self] }
        set { self[SeasonLookKey.self] = newValue }
    }
}

/// The corners of the art deco frame (DecoShape): cut at 45 degrees, or round.
struct FrameGeometry: Equatable {
    var cut: CGFloat
    var radius: CGFloat
    /// The tower's own frame: today's look, and the look of every season with no campaign theme.
    static let tower = FrameGeometry(cut: 12, radius: 0)
    /// What DecoShape() takes when it is made. AppModel sets it before the palette when the
    /// season changes; every view that draws a frame draws again then, as its palette changed.
    static var current = FrameGeometry.tower
}

// MARK: - The art

@MainActor
enum SeasonArt {
    private static var tiles: [String: NSImage] = [:]
    private static var scenes: [String: NSImage] = [:]
    private static var missing: Set<String> = []

    /// A texture tile as light and shade, `points` wide on screen: white where the material is
    /// lighter than its middle grey, black where darker, clear at the middle. Nil when the app
    /// has no tile of that name (then the season shows no texture).
    static func tile(_ name: String, points: CGFloat) -> NSImage? {
        let key = "\(name)@\(Int(points))"
        if let i = tiles[key] { return i }
        guard !name.isEmpty, !missing.contains("tile/" + name) else { return nil }
        guard let url = resource("SeasonTiles", name),
              let src = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let cg = emboss(src) else {
            missing.insert("tile/" + name)
            return nil
        }
        let img = NSImage(cgImage: cg, size: NSSize(width: points, height: points))
        tiles[key] = img
        return img
    }

    /// A band of a painted scene (2400 x 533 pixels, drawn at half: sharp on a Retina screen).
    static func scene(_ name: String) -> NSImage? {
        if let i = scenes[name] { return i }
        guard !missing.contains("scene/" + name), let url = resource("SeasonScenes", name),
              let img = NSImage(contentsOf: url), let rep = img.representations.first, rep.pixelsWide > 0 else {
            missing.insert("scene/" + name)
            return nil
        }
        img.size = NSSize(width: CGFloat(rep.pixelsWide) / 2, height: CGFloat(rep.pixelsHigh) / 2)
        scenes[name] = img
        return img
    }

    private static func resource(_ folder: String, _ name: String) -> URL? {
        guard let base = Bundle.main.resourceURL else { return nil }
        for sub in ["\(folder)/", ""] {
            let url = base.appendingPathComponent("\(sub)\(name).jpg")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    /// Grey to light and shade: a grey of 128 + v becomes white (v > 0) or black (v < 0) at an
    /// alpha of 2|v|, premultiplied. Over a dark page the light half shows; over a light page,
    /// the dark half: the material reads the same on both.
    static func emboss(_ src: CGImage) -> CGImage? {
        let w = src.width, h = src.height
        guard w > 0, h > 0,
              let gray = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let out = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        gray.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let gp = gray.data?.assumingMemoryBound(to: UInt8.self),
              let op = out.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let gRow = gray.bytesPerRow, oRow = out.bytesPerRow
        for y in 0..<h {
            for x in 0..<w {
                let v = Int(gp[y * gRow + x]) - 128
                let a = UInt8(min(255, abs(v) * 2))
                let c: UInt8 = v > 0 ? a : 0
                let o = y * oRow + x * 4
                op[o] = c; op[o + 1] = c; op[o + 2] = c; op[o + 3] = a
            }
        }
        return out.makeImage()
    }
}

// MARK: - The atmosphere behind every page

/// The season's texture and light behind the window (Backdrop).
struct SeasonAtmosphere: View {
    var look: SeasonLook
    @Environment(\.palette) private var p

    var body: some View {
        GeometryReader { geo in
            let s = geo.size
            let m = max(s.width, s.height, 1)
            ZStack {
                texture
                light(s, m)
                if look.light == "slits" || look.has("light_slits") {
                    LightSlits(size: s, color: p.goldHi, strength: look.light == "slits" ? 1 : 0.6, isLight: look.isLight)
                }
                if look.light == "starlight" || look.light == "moonlight" {
                    Stars(count: look.light == "starlight" ? 90 : 28, color: p.ivory)
                }
            }
            .frame(width: s.width, height: s.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The tile's size on screen (points) and strength: fine weaves small, big forms (folds,
    /// swirls, veins) larger and a little quieter.
    private var tileSpec: (size: CGFloat, strength: Double) {
        switch look.texture {
        case "felt", "linen", "paper", "wool", "velvet": return (224, 1.0)
        case "silk", "water", "fog", "cloud", "marble": return (384, 0.8)
        case "slate", "tile": return (320, 0.75)
        default: return (288, 0.9)
        }
    }

    @ViewBuilder private var texture: some View {
        let spec = tileSpec
        if let tile = SeasonArt.tile(look.texture, points: spec.size) {
            Image(nsImage: tile)
                .resizable(resizingMode: .tile)
                .opacity((look.isLight ? 0.06 : 0.065) * spec.strength)
        }
    }

    private func spot(_ c: RGB, _ a: Double, _ at: UnitPoint, _ r: CGFloat) -> some View {
        RadialGradient(colors: [c.color(a), c.color(0)], center: at, startRadius: 0, endRadius: r)
    }

    /// The light, by kind (the web app's --light, still). Low strengths: it sits behind text.
    @ViewBuilder private func light(_ s: CGSize, _ m: CGFloat) -> some View {
        let gold = p.gold, glow = p.pageGlow, ink = p.ivory, white = RGB(255, 255, 255)
        let ga = p.pageGlowAlpha
        switch look.light {
        case "slits":
            spot(gold, 0.10, UnitPoint(x: 0.5, y: -0.1), m * 0.55)
        case "candle":
            spot(gold, 0.09, UnitPoint(x: 0.5, y: -0.1), m * 0.5)
            spot(gold, 0.09, UnitPoint(x: 0.1, y: 1.04), m * 0.32)
            spot(gold, 0.07, UnitPoint(x: 0.86, y: 1.06), m * 0.28)
        case "low-sun", "dawn":
            spot(gold, 0.16, UnitPoint(x: 0.08, y: 1.1), m * 0.7)
            spot(glow, ga, UnitPoint(x: 0.9, y: -0.1), m * 0.5)
        case "lantern-glow", "firelight":
            spot(gold, 0.16, UnitPoint(x: 0.1, y: 0.28), m * 0.22)
            spot(gold, 0.12, UnitPoint(x: 0.9, y: 0.62), m * 0.26)
            spot(glow, ga, UnitPoint(x: 0.52, y: 1.0), m * 0.3)
        case "sea-dusk", "sea-fog", "underwater", "storm":
            LinearGradient(colors: [glow.color(ga), glow.color(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45))
            spot(ink, 0.04, UnitPoint(x: 0.8, y: 1.1), m * 0.5)
        case "noon-sun", "big-sky", "soft-morning":
            spot(white, look.isLight ? 0.7 : 0.06, UnitPoint(x: 0.7, y: -0.2), m * 0.65)
            spot(glow, ga, UnitPoint(x: 0, y: 1), m * 0.5)
        case "forge-glow":
            spot(gold, 0.18, UnitPoint(x: 0.5, y: 1.15), m * 0.6)
        case "neon":
            spot(gold, 0.12, UnitPoint(x: 0, y: 0), m * 0.45)
            spot(glow, ga, UnitPoint(x: 1, y: 1), m * 0.45)
        case "aurora":
            LinearGradient(stops: [.init(color: gold.color(0.10), location: 0), .init(color: glow.color(ga), location: 0.3),
                                   .init(color: glow.color(0), location: 0.55)],
                           startPoint: UnitPoint(x: 0.56, y: 0), endPoint: UnitPoint(x: 0.44, y: 1))
        case "moonlight", "starlight":
            spot(ink, 0.07, UnitPoint(x: 0.85, y: -0.1), m * 0.5)
        case "lightning":
            spot(ink, 0.07, UnitPoint(x: 0.6, y: -0.2), m * 0.6)
        case "warm-shade":
            spot(glow, ga, UnitPoint(x: 0.5, y: 0.4), m * 0.5)
        default:
            EmptyView()
        }
    }
}

/// Blades of light through narrow windows (the tower's light slits): soft, slanted, fading
/// down the page.
struct LightSlits: View {
    var size: CGSize
    var color: RGB
    var strength: Double
    var isLight: Bool
    var body: some View {
        let a = (isLight ? 0.10 : 0.075) * strength
        let n = max(2, Int(size.width / 420) + 1)
        ZStack(alignment: .topLeading) {
            ForEach(0..<n, id: \.self) { i in
                Rectangle()
                    .fill(LinearGradient(colors: [color.color(a), color.color(a * 0.35), color.color(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 16, height: size.height * 0.8)
                    .rotationEffect(.degrees(18), anchor: .top)
                    .offset(x: 160 + CGFloat(i) * 420, y: -10)
                    .blur(radius: 6)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}

/// A field of faint stars in the top of the window, always the same (it never flickers).
struct Stars: View {
    var count: Int
    var color: RGB
    var body: some View {
        Canvas { g, s in
            var seed: UInt64 = 0x5EA5_0A57
            func next() -> Double {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double(seed >> 11) / 9_007_199_254_740_992.0
            }
            for _ in 0..<count {
                let x = next() * s.width, y = next() * s.height * 0.6, r = 0.5 + next() * 1.0, o = 0.12 + next() * 0.33
                g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color.color(o)))
            }
        }
    }
}

// MARK: - Marks on frames, titles and sections

/// What a season adds to a frame (DecoFrame): the stepped inner line or the inlay, and on a
/// large frame its border's own small mark. Along the edges only, never over the content.
struct SeasonFrameMarks: View {
    var look: SeasonLook
    @Environment(\.palette) private var p
    var body: some View {
        GeometryReader { geo in
            let s = geo.size
            ZStack {
                if s.width > 120, s.height > 48 {
                    if look.has("stepped_border") || look.border == "scarpa-step" {
                        DecoShape().inset(by: 4).strokeBorder(p.gold.color(look.isLight ? 0.32 : 0.2), lineWidth: 1)
                    } else if look.border == "lacquer-inlay" || look.border == "filigree" {
                        DecoShape().inset(by: 3).strokeBorder(p.gold.color(0.35), lineWidth: 1)
                    }
                }
                if s.width > 360, s.height > 110 {
                    BorderMark(border: look.border, color: p.gold.color(look.isLight ? 0.6 : 0.5), inlay: p.accent2.color(0.7))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A border's own small mark, at the corners or along one edge of a large frame.
struct BorderMark: View {
    var border: String
    var color: Color
    var inlay: Color

    var body: some View {
        Canvas { g, size in
            let w = size.width, h = size.height
            let ink = GraphicsContext.Shading.color(color)
            switch border {
            case "meander":
                // a Greek key in each corner
                for (cx, cy, sx, sy) in corners(w, h) {
                    let o = CGPoint(x: cx + sx * 7, y: cy + sy * 7)
                    var path = Path()
                    path.move(to: CGPoint(x: o.x, y: o.y + sy * 11))
                    path.addLine(to: o)
                    path.addLine(to: CGPoint(x: o.x + sx * 12, y: o.y))
                    path.addLine(to: CGPoint(x: o.x + sx * 12, y: o.y + sy * 11))
                    path.addLine(to: CGPoint(x: o.x + sx * 4, y: o.y + sy * 11))
                    path.addLine(to: CGPoint(x: o.x + sx * 4, y: o.y + sy * 4))
                    path.addLine(to: CGPoint(x: o.x + sx * 8, y: o.y + sy * 4))
                    path.addLine(to: CGPoint(x: o.x + sx * 8, y: o.y + sy * 7))
                    g.stroke(path, with: ink, lineWidth: 1)
                }
            case "wind-line":
                // one long breath of wind along the top
                var path = Path()
                path.move(to: CGPoint(x: w * 0.06, y: 7))
                path.addCurve(to: CGPoint(x: w * 0.46, y: 5), control1: CGPoint(x: w * 0.18, y: 13), control2: CGPoint(x: w * 0.32, y: -1))
                path.addQuadCurve(to: CGPoint(x: w * 0.52, y: 9), control: CGPoint(x: w * 0.51, y: 4))
                g.stroke(path, with: .linearGradient(Gradient(colors: [color.opacity(0), color, color.opacity(0.2)]),
                                                     startPoint: CGPoint(x: w * 0.06, y: 0), endPoint: CGPoint(x: w * 0.52, y: 0)),
                         style: StrokeStyle(lineWidth: 1, lineCap: .round))
            case "lacquer-inlay":
                // two inlaid diamonds, middle of the top and bottom edges
                for y in [CGFloat(3), h - 3] {
                    var d = Path()
                    d.move(to: CGPoint(x: w / 2, y: y - 3)); d.addLine(to: CGPoint(x: w / 2 + 5, y: y))
                    d.addLine(to: CGPoint(x: w / 2, y: y + 3)); d.addLine(to: CGPoint(x: w / 2 - 5, y: y)); d.closeSubpath()
                    g.fill(d, with: .color(inlay))
                }
            case "coral-wave", "water-line":
                // a row of small waves: coral along the top, water along the foot
                let top = border == "coral-wave"
                let y: CGFloat = top ? 4 : h - 5
                var path = Path()
                var x: CGFloat = 26
                path.move(to: CGPoint(x: x, y: y))
                while x < w - 36 {
                    path.addQuadCurve(to: CGPoint(x: x + 10, y: y), control: CGPoint(x: x + 5, y: y + (top ? 4 : -4)))
                    x += 10
                }
                g.stroke(path, with: .linearGradient(Gradient(colors: [color.opacity(0), color, color, color.opacity(0)]),
                                                     startPoint: CGPoint(x: 26, y: 0), endPoint: CGPoint(x: w - 26, y: 0)), lineWidth: 1)
            case "frost-edge":
                // a small six-point crystal in each corner
                for (cx, cy, sx, sy) in corners(w, h) {
                    let o = CGPoint(x: cx + sx * 11, y: cy + sy * 11)
                    var path = Path()
                    for k in 0..<3 {
                        let a = Double(k) * .pi / 3 + .pi / 6
                        path.move(to: CGPoint(x: o.x - 4.5 * cos(a), y: o.y - 4.5 * sin(a)))
                        path.addLine(to: CGPoint(x: o.x + 4.5 * cos(a), y: o.y + 4.5 * sin(a)))
                    }
                    g.stroke(path, with: ink, style: StrokeStyle(lineWidth: 1, lineCap: .round))
                }
            case "rope":
                // a rope laid inside the edge
                let r = CGRect(x: 5, y: 5, width: w - 10, height: h - 10)
                g.stroke(Path(roundedRect: r, cornerRadius: 6, style: .continuous), with: ink,
                         style: StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [2.4, 3.2]))
            case "filigree":
                // a fine curl in each corner
                for (cx, cy, sx, sy) in corners(w, h) {
                    let o = CGPoint(x: cx + sx * 7, y: cy + sy * 7)
                    var path = Path()
                    path.move(to: CGPoint(x: o.x + sx * 26, y: o.y))
                    path.addCurve(to: CGPoint(x: o.x, y: o.y + sy * 26), control1: CGPoint(x: o.x + sx * 6, y: o.y),
                                  control2: CGPoint(x: o.x, y: o.y + sy * 6))
                    path.addEllipse(in: CGRect(x: o.x + sx * 8 - 1.8, y: o.y + sy * 8 - 1.8, width: 3.6, height: 3.6))
                    g.stroke(path, with: ink, lineWidth: 1)
                }
            case "paper-fold":
                // one corner folded over
                var fold = Path()
                fold.move(to: CGPoint(x: w - 18, y: 0)); fold.addLine(to: CGPoint(x: w, y: 18))
                fold.addLine(to: CGPoint(x: w - 18, y: 18)); fold.closeSubpath()
                g.fill(fold, with: .color(color.opacity(0.35)))
                g.stroke(fold, with: ink, lineWidth: 1)
            case "star-tile":
                // an eight-point star in each corner
                for (cx, cy, sx, sy) in corners(w, h) {
                    let o = CGPoint(x: cx + sx * 12, y: cy + sy * 12)
                    var path = Path()
                    for k in 0..<16 {
                        let a = Double(k) * .pi / 8, r = k % 2 == 0 ? 5.5 : 2.4
                        let pt = CGPoint(x: o.x + r * cos(a), y: o.y + r * sin(a))
                        if k == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                    path.closeSubpath()
                    g.stroke(path, with: ink, lineWidth: 1)
                }
            default:
                break   // scarpa-step (its stepped line is the mark), neon-line (its glow), none
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The four corners as (x, y, then the x and y directions into the frame).
    private func corners(_ w: CGFloat, _ h: CGFloat) -> [(CGFloat, CGFloat, CGFloat, CGFloat)] {
        [(0, 0, 1, 1), (w, 0, -1, 1), (0, h, 1, -1), (w, h, -1, -1)]
    }
}

/// The carved relief (a tower element): a quiet band of stepped marks under a page title.
struct ReliefBand: View {
    @Environment(\.palette) private var p
    var body: some View {
        Canvas { g, size in
            let h = size.height, step: CGFloat = 14
            var path = Path()
            var x: CGFloat = 0
            while x + step <= size.width {
                // one stepped peak, then a flat run
                path.move(to: CGPoint(x: x, y: h))
                path.addLine(to: CGPoint(x: x + step * 0.2, y: h))
                path.addLine(to: CGPoint(x: x + step * 0.2, y: h * 0.5))
                path.addLine(to: CGPoint(x: x + step * 0.4, y: h * 0.5))
                path.addLine(to: CGPoint(x: x + step * 0.4, y: 0))
                path.addLine(to: CGPoint(x: x + step * 0.6, y: 0))
                path.addLine(to: CGPoint(x: x + step * 0.6, y: h * 0.5))
                path.addLine(to: CGPoint(x: x + step * 0.8, y: h * 0.5))
                path.addLine(to: CGPoint(x: x + step * 0.8, y: h))
                path.addLine(to: CGPoint(x: x + step * 1.3, y: h))
                x += step * 1.3
            }
            g.stroke(path, with: .linearGradient(Gradient(colors: [p.gold.color(0.3), p.gold.color(0.18), p.gold.color(0)]),
                                                 startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), lineWidth: 1)
        }
        .frame(height: 7)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The gold rule (a tower element): a short glowing line under a section title.
struct GoldRule: View {
    @Environment(\.palette) private var p
    var body: some View {
        Rectangle()
            .fill(p.gold.color)
            .frame(width: 34, height: 1)
            .shadow(color: p.gold.color(0.6), radius: 3)
            .accessibilityHidden(true)
    }
}

// MARK: - The Season page's opening band

/// A still band of the painted scene nearest the season's light, above the season card.
struct SeasonSceneBand: View {
    var look: SeasonLook
    @Environment(\.palette) private var p
    var body: some View {
        if let img = SeasonArt.scene(look.scene) {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity)
                .frame(height: 168)
                .overlay {
                    // Its foot settles into the page.
                    LinearGradient(stops: [.init(color: p.abyss.color(0), location: 0.45), .init(color: p.abyss.color(0.5), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .clipShape(DecoShape())
                .overlay(DecoShape().strokeBorder(p.lineStrong, lineWidth: 1))
                .accessibilityHidden(true)
        }
    }
}
