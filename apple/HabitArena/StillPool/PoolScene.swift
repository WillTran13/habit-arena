// The Still Pool drawn (docs/STILL_POOL.md): the painted cave, the Iron Saint standing in the
// pool, the Keeper kneeling before her, and every motion made in code: the water on the Saint and
// her reflection, ripples (PoolShaders.metal), koi that steer around her, lanterns that go dark
// and come down for a prayer and rise lit with the answer, lotus that turn to dust, the stream,
// the moonbeam and its dust, mist, parallax. Nothing is drawn over the world to mark a thing:
// what is pointed at or open only grows brighter.
// A piece whose art is missing draws a plain shape in the same place.

import ArenaCore
import SwiftUI

/// What changes over time, kept across frames (a reference, so a frame never re-renders the view).
final class PoolMotion {
    var parallax = CGPoint.zero
    var target = CGPoint.zero
    /// The view's left edge (plate x) and how far the scene is lifted, eased toward their targets.
    var left: CGFloat? = nil
    var leftTarget: CGFloat = 0
    var lift: CGFloat = 0
    var liftTarget: CGFloat = 0
    /// How dark the reading side is (0 ... 1), eased: 1 while a card is open on the right.
    var shade: CGFloat = 0
    var shadeTarget: CGFloat = 0
    var lastT: Double? = nil
    /// Rings on the water: where (plate pixels), when, how strong (plate pixels).
    var ripples: [(p: CGPoint, at: Double, strength: Double)] = []
    /// When the Keeper began to pray, and when the answer came (or the prayer ended without one).
    var prayFrom: Double? = nil
    var arrivedAt: Double? = nil
    /// Lotus released as quests: id -> when the Saint took the wish.
    var gone: [String: Double] = [:]
    /// When the Saint last granted a wish (a lotus released), and when she last acknowledged a
    /// Big Idea sent to quests.
    var wishAt: Double? = nil
    var blessAt: Double? = nil
    /// How bright each thing is from being pointed at or open (0 ... 1), eased.
    var lit: [String: Double] = [:]
    var lastDrip = 0.0

    func ease(_ t: Double, still: Bool, hot: Set<String>) {
        let dt = min(0.1, max(0, t - (lastT ?? t)))
        lastT = t
        if still || left == nil {
            left = leftTarget; lift = liftTarget; shade = shadeTarget; parallax = still ? .zero : target
        } else {
            let k = CGFloat(1 - exp(-dt / 0.6)), fast = CGFloat(1 - exp(-dt / 0.16))
            parallax.x += (target.x - parallax.x) * k
            parallax.y += (target.y - parallax.y) * k
            left! += (leftTarget - left!) * fast
            lift += (liftTarget - lift) * fast
            shade += (shadeTarget - shade) * fast
        }
        if still {
            lit = Dictionary(uniqueKeysWithValues: hot.map { ($0, 1.0) })
        } else {
            // A pointed thing wakes slowly: nothing in the cave answers at once.
            let k = 1 - exp(-dt / 0.4)
            for id in hot { lit[id] = (lit[id] ?? 0) + (1 - (lit[id] ?? 0)) * k }
            for (id, v) in lit where !hot.contains(id) {
                let n = v * (1 - k)
                lit[id] = n < 0.01 ? nil : n
            }
        }
        ripples.removeAll { t - $0.at > 6 }
    }
}

struct PoolScene {
    var stage: PoolStage
    var t: Double
    let motion: PoolMotion
    let things: [PoolThing]
    /// The thing under the pointer (or walked to with the arrow keys), the thing whose part of the
    /// card is open, and the thing whose line in the card is under the pointer.
    var hovered: String? = nil
    var selected: String? = nil
    var linked: String? = nil
    var labels: [String: String] = [:]
    /// The Keeper prays and the Saint thinks (a reading is being made).
    var consulting = false
    var asleep = false
    /// One still frame: Reduce Motion, or a snapshot.
    var still = false
    /// Decode missing art now (snapshots); a live frame only draws what is ready.
    var wait = false
    let p: Palette

    var layout: PoolLayout { stage.layout }
    /// The clock the loops read: stopped for a still frame.
    var lt: Double { still ? 30 : t }
    func len(_ v: CGFloat) -> CGFloat { stage.len(v) }
    func art(_ f: String) -> PoolArt.Art? { wait ? PoolArt.load(f) : PoolArt.ready(f) }

    /// How much each layer moves with the pointer. Things that touch the painted stone or water
    /// move with the painting; what floats in the air or stands near you moves more.
    static let ground: CGFloat = 0.1
    static let air: CGFloat = 0.3
    static let ringSpeed = 230.0     // plate pixels a second
    /// The water's tilt for what lies flat in it (a koi): a little less flat than the pool's
    /// outline, so a fish that swims away from you still reads as a fish.
    var tilt: CGFloat { min(0.6, layout.pool.squash * 1.75) }
    static let lanternShapes = ["round", "tall", "small"]

    // MARK: The prayer's clock

    /// Seconds since the prayer began, while it is not answered yet.
    var sincePray: Double? {
        if still { return consulting ? 100 : nil }
        guard let from = motion.prayFrom, (motion.arrivedAt ?? -.infinity) < from else { return nil }
        return max(0, t - from)
    }
    /// Seconds since the answer came (a long time when there was no prayer on this visit).
    var sinceAnswer: Double? {
        if still { return consulting ? nil : 100 }
        guard sincePray == nil else { return nil }
        return motion.arrivedAt.map { max(0, t - $0) } ?? 100
    }
    /// 0 ... 1: how much the Saint thinks. It grows through the prayer and settles after the answer.
    var thinking: Double {
        if asleep { return 0 }
        if let u = sincePray { return Ink.smooth(0.5, 3.5, u) }
        guard motion.prayFrom != nil || still, let v = sinceAnswer else { return granting }
        return max(granting, 1 - Ink.smooth(1.2, 6.5, v))
    }
    /// 0 ... 1: a wish granted (a lotus released). The Saint glows as she does when she thinks, for a short time.
    var granting: Double { pulse(motion.wishAt.map { $0 + 1.5 }, rise: 0.6, fade: 2.2) }
    /// 0 ... 1: the moonbeam's short, strong flash when a wish is granted: something is sent down.
    var cast: Double { pulse(motion.wishAt.map { $0 + 1.5 }, rise: 0.3, fade: 1.5) }
    /// A short swell and a long fade after a moment (a wish granted, an idea acknowledged).
    func pulse(_ at: Double?, rise: Double = 0.35, fade: Double = 2.6) -> Double {
        guard !still, let at else { return 0 }
        let u = t - at
        guard u > 0, u < rise + fade else { return 0 }
        return u < rise ? Ink.smooth(0, rise, u) : 1 - Ink.smooth(0, fade, u - rise)
    }
    /// How bright a thing is from being pointed at or open.
    func glow(_ id: String) -> Double { motion.lit[id] ?? 0 }
    /// A flame is never quite still.
    func flicker(_ ph: Double) -> Double {
        0.5 + 0.5 * (0.5 * sin(lt * 11 + ph * 40) + 0.3 * sin(lt * 17.3 + ph * 90) + 0.2 * sin(lt * 5.1 + ph * 13))
    }

    // MARK: Where things are now (for drawing and for the pointer)

    static func file(_ th: PoolThing) -> String {
        switch th.kind {
        case .keeper: "sp_keeper_rest.png"
        case .saint: "sp_saint.png"
        case .lantern: "sp_lamp_\(lanternShapes[max(0, th.order) % 3]).png"
        case .lotus: "sp_river_lotus.png"
        case .koi: "sp_koi_pale.png"
        }
    }

    /// The box a missing piece's plain shape takes: width over height.
    static func shape(_ th: PoolThing) -> CGFloat {
        switch th.kind {
        case .keeper: 0.64
        case .saint: 0.43
        case .lantern: th.variant == "tall" ? 0.35 : th.variant == "round" ? 0.8 : 1.2
        case .lotus: 1.5
        case .koi: 0.46
        }
    }

    /// The piece's canvas in plate pixels, so that its box has this height (or width) and its
    /// foot (bottom middle), middle or top middle sits at `at`.
    func canvas(_ a: PoolArt.Art?, aspect: CGFloat, at: CGPoint, anchor: UnitPoint, height: CGFloat? = nil, width: CGFloat? = nil) -> CGRect {
        guard let a, a.box.height > 0, a.box.width > 0 else {
            let h = height ?? (width ?? 100) / aspect, w = width ?? h * aspect
            return CGRect(x: at.x - w * anchor.x, y: at.y - h * anchor.y, width: w, height: h)
        }
        let k = height.map { $0 / a.box.height } ?? (width ?? a.box.width) / a.box.width
        let ax = a.box.minX + a.box.width * anchor.x, ay = a.box.minY + a.box.height * anchor.y
        return CGRect(x: at.x - ax * k, y: at.y - ay * k, width: a.size.width * k, height: a.size.height * k)
    }

    /// A lantern of a slot: how far up it is (0: on the pool's rim ... 1: hanging) and how lit.
    /// For a prayer the lanterns come down and go dark, one after another; with the answer they
    /// light, then rise. A slot with no insight stays dark on the rim.
    func lanternState(_ slot: Int, used: Bool) -> (up: Double, lit: Double) {
        guard used else { return (0, 0) }
        if let u = sincePray {
            let v = u - 0.35 * Double(slot)
            return (1 - Ink.smooth(0.2, 3.4, v), 1 - Ink.smooth(1.2, 2.8, v))
        }
        let v = (sinceAnswer ?? 100) - 0.4 - 0.6 * Double(slot)
        return (Ink.smooth(0.8, 4.6, v), Ink.smooth(0, 1.1, v))
    }

    /// A lantern's canvas (plate pixels) for a slot, a shape and how far up it is. At rest it
    /// stands on the stone by the pool; lit, it lifts off and floats in the air.
    func lanternFrame(_ slot: Int, shape: String, up: Double, id: String) -> CGRect {
        let a = art("sp_lamp_\(shape).png")
        let h = layout.lanternHeights[shape] ?? 180
        let n = min(max(0, slot), layout.lanterns.count - 1)
        let hang = PoolLayout.point(layout.lanterns[n]), rest = PoolLayout.point(layout.lanternRest[n])
        let k = CGFloat(up)
        // Its foot: on the stone, or under its place in the air; it bobs only once it floats.
        let foot = CGPoint(x: rest.x + (hang.x - rest.x) * k,
                           y: rest.y + (hang.y + h / 2 - rest.y) * k + CGFloat(Calm.wave(lt, 6.5, Self.phase(id))) * 9 * k)
        let aspect: CGFloat = shape == "tall" ? 0.6 : shape == "round" ? 0.75 : 1.05
        return canvas(a, aspect: aspect, at: foot, anchor: .bottom, height: h)
    }

    /// How far a lotus has come (0 ... 1) and how lit it is. Lotus rise and light after the answer.
    func lotusState(_ th: PoolThing) -> (here: Double, lit: Double) {
        if sincePray != nil { return still ? (0, 0) : (1, 1) }      // an unused one turns to dust (drawn by `dust`)
        let v = (sinceAnswer ?? 100) - 0.5 * Double(th.order)
        return (Ink.smooth(2.6, 4.4, v), Ink.smooth(3.8, 5.2, v))
    }
    /// When a lotus began to turn to dust: released as a quest, or left unused when a prayer begins.
    func lotusEnd(_ th: PoolThing) -> (at: Double, wish: Bool)? {
        if still { return nil }
        if let at = motion.gone[th.id] { return (at, true) }
        if sincePray != nil, let from = motion.prayFrom { return (from + 0.3 + 0.25 * Double(th.order), false) }
        return nil
    }

    /// Where a koi is now: its place on screen, the way it heads (in the water's plane, drawn
    /// tilted), its length on screen, how near the front of the pool it is (0 back ... 1 front).
    func koiPose(_ th: PoolThing) -> (q: CGPoint, angle: Double, length: CGFloat, near: Double) {
        let k = layout.koi, n = max(0, th.order)
        let c0 = PoolLayout.point(k.center)
        // All koi circle the Saint the same way (clockwise from above), spaced evenly around her, so
        // they never meet. Each keeps a slightly different lane and its own small changes of pace.
        let count = max(1, min(k.count, things.filter { $0.kind == .koi }.count))
        let own = Self.phase(th.id)
        let ring = [0.84, 0.93, 0.76, 0.88][n % 4] + 0.04 * (own - 0.5)
        let period = 64.0 * (th.variant == "calm" ? 1.0 : 1.0)
        let ph = Double(n) / Double(count) + 0.03 * (own - 0.5)
        let out = PoolLayout.point(k.keepOut.center), orx = k.keepOut.radius[0], ory = k.keepOut.radius[1]
        func at(_ u: Double) -> CGPoint {
            // Its pace swells and eases (glide, then stroke), and never stops.
            let a = Calm.tau * (u / period + ph + 0.012 * sin(Calm.tau * u / (15 + 6 * own) + own * 9) + 0.006 * sin(Calm.tau * u / 7.3 + own * 31))
            // Not a perfect circle: its lane swells and narrows a little as it goes around.
            let wob = 1 + 0.06 * sin(2 * a + own * 20) + 0.03 * sin(5 * a + own * 7)
            var x = c0.x + k.radius[0] * CGFloat(ring * wob * cos(a)), y = c0.y + k.radius[1] * CGFloat(ring * wob * sin(a))
            // The Saint stands in the water: a path that comes near her bends around her.
            let dx = (x - out.x) / orx, dy = (y - out.y) / ory, d = (dx * dx + dy * dy).squareRoot()
            if d < 1.4, d > 0.001 {
                let nd = 1.4 - (1.4 - d) * 0.3
                x = out.x + dx * orx * nd / d
                y = out.y + dy * ory * nd / d
            }
            return CGPoint(x: x, y: y)
        }
        let a = at(lt), b = at(lt + 0.2)
        let angle = atan2(Double((b.y - a.y) / tilt), Double(b.x - a.x)) + Double.pi / 2
        let near = Double(min(1, max(0, (a.y - (c0.y - k.radius[1])) / (2 * k.radius[1]))))
        let size = th.variant == "big" ? 1.15 : th.variant == "small" ? 0.78 : 0.95
        let L = len(k.length * CGFloat(size * (0.74 + 0.38 * near)))
        return (stage.pt(a, Self.ground), angle, L, near)
    }
    /// 0 ... 1: how much of a koi is there. They dive when a prayer begins and rise with the answer.
    func koiHere(_ th: PoolThing) -> Double {
        if let u = sincePray { return 1 - Ink.smooth(0.2, 2.4, u) }
        return Ink.smooth(1.6, 4.8, (sinceAnswer ?? 100) - 0.5 * Double(th.order))
    }

    /// Where a thing is now: its canvas in plate pixels (its art's whole picture, margins included).
    func frame(_ th: PoolThing) -> CGRect {
        let a = art(Self.file(th)), home = layout.home(th), aspect = Self.shape(th)
        switch th.kind {
        case .keeper:
            return canvas(a, aspect: aspect, at: home, anchor: .bottom, height: layout.keeper.height)
        case .saint:
            return canvas(a, aspect: aspect, at: home, anchor: .bottom, height: layout.saint.height)
        case .lantern:
            return lanternFrame(th.order, shape: Self.lanternShapes[max(0, th.order) % 3], up: lanternState(th.order, used: true).up, id: th.id)
        case .lotus:
            // It drifts in a small circle and bobs.
            let ph = phase(th)
            let at = CGPoint(x: home.x + 16 * CGFloat(cos(Calm.tau * (lt / 23 + ph))),
                             y: home.y + 16 * layout.pool.squash * CGFloat(sin(Calm.tau * (lt / 23 + ph))) + CGFloat(Calm.wave(lt, 3.8, ph)) * 3)
            return canvas(a, aspect: aspect, at: at, anchor: .bottom, width: layout.lotusWidth)
        case .koi:
            let pose = koiPose(th)
            let L = pose.length / max(stage.s, 0.001)
            let c = CGPoint(x: (pose.q.x - stage.pt(.zero, Self.ground).x) / stage.s, y: (pose.q.y - stage.pt(.zero, Self.ground).y) / stage.s)
            return CGRect(x: c.x - L / 2, y: c.y - L * tilt / 2, width: L, height: L * tilt)
        }
    }

    /// The box of a piece on the plate, without its canvas's margins.
    func box(_ a: PoolArt.Art?, _ f: CGRect) -> CGRect {
        guard let a, a.size.width > 0 else { return f }
        let k = f.width / a.size.width
        return CGRect(x: f.minX + a.box.minX * k, y: f.minY + a.box.minY * k, width: a.box.width * k, height: a.box.height * k)
    }
    /// A point on the Saint (each axis 0 ... 1 of her box), in plate pixels.
    func onSaint(_ u: [CGFloat]) -> CGPoint {
        let b = box(art("sp_saint.png"), canvas(art("sp_saint.png"), aspect: 0.43, at: PoolLayout.point(layout.saint.foot), anchor: .bottom, height: layout.saint.height))
        return CGPoint(x: b.minX + b.width * u[0], y: b.minY + b.height * u[1])
    }

    /// Soft light (or shade) in an ellipse: brightest in the middle, gone at its edge.
    func soft(_ g: inout GraphicsContext, _ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ colors: [Color]) {
        guard rx > 0.5, ry > 0.5 else { return }
        var k = g
        k.translateBy(x: c.x, y: c.y)
        k.scaleBy(x: 1, y: ry / rx)
        k.fill(Path(ellipseIn: CGRect(x: -rx, y: -rx, width: rx * 2, height: rx * 2)),
               with: .radialGradient(Gradient(colors: colors), center: .zero, startRadius: 0, endRadius: rx))
    }

    /// A stable 0 ... 1 from a thing's id, so it keeps its own rhythm.
    func phase(_ th: PoolThing) -> Double { Self.phase(th.id) }
    static func phase(_ s: String) -> Double {
        var h: UInt64 = 1469598103934665603
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Double(h % 10_000) / 10_000
    }

    static func depth(_ th: PoolThing, up: Double = 1) -> CGFloat {
        th.kind == .lantern ? ground + (air - ground) * CGFloat(up) : ground
    }

    /// The thing's own box on screen (without its canvas's margins): its name goes by it.
    func bounds(_ th: PoolThing) -> CGRect {
        let f = frame(th)
        if th.kind == .koi { return stage.rect(f, Self.ground) }
        let d = Self.depth(th, up: th.kind == .lantern ? lanternState(th.order, used: true).up : 1)
        var b = stage.rect(box(art(Self.file(th)), f), d)
        if th.kind == .saint {
            // Only what stands above the water.
            let line = stage.pt(layout.waterLine, Self.ground).y
            b = CGRect(x: b.minX, y: b.minY, width: b.width, height: max(1, line - b.minY))
        }
        return b
    }

    /// True when a point on screen is on the thing (where its art is solid).
    func touches(_ th: PoolThing, _ q: CGPoint) -> Bool {
        switch th.kind {
        case .koi:
            guard koiHere(th) > 0.6 else { return false }
            let pose = koiPose(th)
            let x = (q.x - pose.q.x) / (pose.length * 0.5 + 6), y = (q.y - pose.q.y) / (pose.length * 0.5 * max(tilt, 0.45) + 6)
            return x * x + y * y <= 1
        case .lotus:
            if lotusEnd(th) != nil || lotusState(th).here < 0.6 { return false }
        case .lantern:
            if sincePray != nil { return false }
        default: break
        }
        let b = bounds(th).insetBy(dx: -5, dy: -5)
        guard b.contains(q) else { return false }
        guard let a = art(Self.file(th)), a.maskSize > 0 else { return true }
        let d = Self.depth(th, up: th.kind == .lantern ? lanternState(th.order, used: true).up : 1)
        let r = stage.rect(frame(th), d)
        // A small thing is easy to miss: near its middle counts too.
        if b.width < 70, abs(q.x - b.midX) < b.width * 0.4, abs(q.y - b.midY) < b.height * 0.4 { return true }
        return a.solid(CGPoint(x: (q.x - r.minX) / r.width, y: (q.y - r.minY) / r.height))
    }

    /// The thing at a point on screen, the nearest first.
    func hit(_ q: CGPoint) -> PoolThing? {
        let front: [PoolThing.Kind: Int] = [.lantern: 0, .keeper: 1, .lotus: 2, .saint: 3, .koi: 4]
        return things.sorted { (front[$0.kind] ?? 9, $0.order) < (front[$1.kind] ?? 9, $1.order) }.first { touches($0, q) }
    }

    // MARK: Drawing

    func draw(_ g: inout GraphicsContext) {
        // What is pointed at (in the cave or in the card) grows brighter; so does the open thing, except
        // a koi: it is gold only while the pointer is on it or on its item.
        let open = selected.flatMap { id in things.first { $0.id == id }?.kind == .koi ? nil : id }
        motion.ease(t, still: still, hot: Set([hovered, open, linked].compactMap { $0 }))
        if !still, !asleep, t - motion.lastDrip > 2.6 {
            // The water that runs down the Saint reaches the pool: small rings at her feet.
            motion.lastDrip = t
            let hand = layout.saint.hands[Int(t / 2.6) % max(1, layout.saint.hands.count)]
            motion.ripples.append((CGPoint(x: onSaint(hand).x, y: layout.waterLine.y + 26), t, 3 + 3 * thinking))
        }
        let painted = back(&g)
        water(&g, painted: painted)
        rings(&g)
        stream(&g, painted: painted)
        mist(&g, layout.mist.first)
        let line = layout.waterLine.y
        for th in things where th.kind == .lotus && layout.home(th).y < line { lotus(&g, th) }
        saint(&g)
        falls(&g)
        for th in things where th.kind == .lotus && layout.home(th).y >= line { lotus(&g, th) }
        keeper(&g)
        lanterns(&g)
        beam(&g)
        shaft(&g)
        edges(&g)
        mist(&g, layout.mist.count > 1 ? layout.mist[1] : nil)
        shade(&g)
        name(&g)
    }

    /// The background painting. False when it is not there: every layer then draws plain shapes.
    private func back(_ g: inout GraphicsContext) -> Bool {
        g.fill(Path(CGRect(origin: .zero, size: stage.size)), with: .color(Color(hex: "#05070B")))
        if let a = art(layout.back.file) {
            var c = g
            if asleep { c.addFilter(.saturation(0.5)); c.addFilter(.brightness(-0.05)) }
            c.draw(a.image, in: stage.rect(layout.backRect, Self.ground))
            // The gold bands around the pool and the lines on the pillars: lit while the Saint thinks, as her own gold is.
            gold(&c, "sp_back_gold.png", stage.rect(layout.backRect, Self.ground))
            if let old = layout.paintedBeam, old.count == 4 {
                // The painted beam is dimmed: the moonlight's way is drawn by `beam`, down to the Keeper.
                var path = Path()
                for (i, q) in old.enumerated() {
                    let s = stage.pt(PoolLayout.point(q), Self.ground)
                    if i == 0 { path.move(to: s) } else { path.addLine(to: s) }
                }
                path.closeSubpath()
                var dim = g
                dim.addFilter(.blur(radius: len(70)))
                dim.blendMode = .multiply
                dim.fill(path, with: .color(Color(red: 0.3, green: 0.33, blue: 0.43)))
                // Its bright patch on the water goes too.
                let m = stage.pt(layout.moonCenter, Self.ground)
                let rx = len(layout.moon.radius[0]) * 1.25, ry = len(layout.moon.radius[1]) * 1.5
                dim.fill(Path(ellipseIn: CGRect(x: m.x - rx, y: m.y - ry, width: rx * 2, height: ry * 2)), with: .color(Color(red: 0.22, green: 0.25, blue: 0.36)))
            }
            return true
        }
        // Plain shapes: a dark cave, lighter where the moonlight comes in, a rim and black water.
        let full = stage.rect(layout.backRect, Self.ground)
        g.fill(Path(full), with: .linearGradient(Gradient(colors: [Color(hex: "#0C1526"), Color(hex: "#04070D")]),
                                                 startPoint: CGPoint(x: full.midX, y: full.minY), endPoint: CGPoint(x: full.midX, y: full.maxY)))
        g.fill(Path(full), with: .radialGradient(Gradient(colors: [Color(hex: "#1B2B48").opacity(0.9), .clear]),
                                                 center: stage.pt(layout.moonCenter, Self.ground), startRadius: 0, endRadius: len(1500)))
        let pool = poolPath(Self.ground)
        g.stroke(pool, with: .color(Color(hex: "#1A2234")), lineWidth: len(70))
        g.stroke(pool, with: .color(p.gold.color(0.35)), lineWidth: max(1, len(4)))
        g.fill(pool, with: .color(Color(hex: "#04070D")))
        return false
    }

    func poolPath(_ depth: CGFloat) -> Path {
        var path = Path()
        for (i, q) in layout.poolOutline.enumerated() {
            let s = stage.pt(q, depth)
            if i == 0 { path.move(to: s) } else { path.addLine(to: s) }
        }
        path.closeSubpath()
        return path
    }

    /// The pool: the painting's own water again, bent by the ripples, with the Saint's base and
    /// her reflection in it, the koi under it, the lanterns' light on it and the moon's glints.
    private func water(_ g: inout GraphicsContext, painted: Bool) {
        let pool = poolPath(Self.ground)
        let box = pool.boundingRect.insetBy(dx: -len(20), dy: -len(20))
        g.drawLayer { outer in
            if !still { outer.addFilter(.distortionShader(ripples(), maxSampleOffset: CGSize(width: len(16) + 2, height: len(10) + 2))) }
            outer.drawLayer { l in
                l.clip(to: pool)
                if painted, let a = art(layout.back.file) {
                    var c = l
                    if asleep { c.addFilter(.saturation(0.5)); c.addFilter(.brightness(-0.05)) }
                    c.clip(to: Path(box))
                    c.draw(a.image, in: stage.rect(layout.backRect, Self.ground))
                }
                mirror(&l)
                for th in things where th.kind == .koi { koi(&l, th) }
                lanternLight(&l)
                for th in things where th.kind == .lotus { lotusLight(&l, th) }
            }
        }
    }

    /// The ripple shader: up to four rings, the newest first, and the calm drift.
    private func ripples() -> Shader {
        var rs: [SIMD4<Float>] = []
        for r in motion.ripples.reversed() where rs.count < 4 {
            let age = t - r.at
            guard age >= 0, age < 5 else { continue }
            let c = stage.pt(r.p, Self.ground)
            rs.append(SIMD4(Float(c.x), Float(c.y), Float(len(CGFloat(age * Self.ringSpeed))), Float(len(CGFloat(r.strength * (1 - age / 5))))))
        }
        while rs.count < 4 { rs.append(SIMD4(0, 0, 0, 0)) }
        let a = rs.map { Shader.Argument.float4($0.x, $0.y, $0.z, $0.w) }
        return ShaderLibrary.poolRipples(a[0], a[1], a[2], a[3], .float(len(26)), .float(0.22 / max(stage.s, 0.01)),
                                         .float(layout.pool.squash), .float(len(2.0)), .float(Float(Calm.tau) / Float(len(170))),
                                         .float(Calm.wrap(t * 0.9, turns: 10)))
    }

    /// Thin bright rings on the surface where something touched the water.
    private func rings(_ g: inout GraphicsContext) {
        guard !still else { return }
        var c = g
        c.clip(to: poolPath(Self.ground))
        c.blendMode = .plusLighter
        c.addFilter(.blur(radius: max(0.6, len(2.4))))
        let squash = layout.pool.squash
        for r in motion.ripples {
            let age = t - r.at
            guard age >= 0, age < 5 else { continue }
            let q = stage.pt(r.p, Self.ground), rad = len(CGFloat(age * Self.ringSpeed))
            for k in 0..<2 {
                let rr = max(1, rad - len(CGFloat(k) * 46))
                c.stroke(Path(ellipseIn: CGRect(x: q.x - rr, y: q.y - rr * squash, width: rr * 2, height: rr * 2 * squash)),
                         with: .color(Color(hex: "#CFE0FF").opacity(0.035 * r.strength * (1 - age / 5) * (k == 0 ? 1 : 0.5))), lineWidth: max(1, len(3)))
            }
        }
    }

    // MARK: The Iron Saint

    private var saintFrame: CGRect {
        canvas(art("sp_saint.png"), aspect: 0.43, at: PoolLayout.point(layout.saint.foot), anchor: .bottom, height: layout.saint.height)
    }

    /// In the water: her reflection (only what stands above the water), shorter, darker and bluer,
    /// fading with distance; the ripples bend it. What is under the water is not seen.
    private func mirror(_ g: inout GraphicsContext) {
        guard let a = art("sp_saint.png") else { return }
        let r = stage.rect(saintFrame, Self.ground)
        let line = stage.pt(layout.waterLine, Self.ground).y
        // The reflection: her picture turned over at the water line.
        let shrink: CGFloat = 0.5
        let reach = (line - r.minY) * shrink * 0.62
        g.drawLayer { l in
            l.clipToLayer { m in
                m.fill(Path(CGRect(x: r.minX, y: line, width: r.width, height: reach)),
                       with: .linearGradient(Gradient(stops: [.init(color: .white, location: 0), .init(color: .white.opacity(0.7), location: 0.4), .init(color: .clear, location: 1)]),
                                             startPoint: CGPoint(x: r.midX, y: line), endPoint: CGPoint(x: r.midX, y: line + reach)))
            }
            var c = l
            c.translateBy(x: 0, y: line)
            c.scaleBy(x: 1, y: -shrink)
            c.translateBy(x: 0, y: -line)
            c.addFilter(.colorMultiply(Color(red: 0.42, green: 0.5, blue: 0.68)))
            c.addFilter(.blur(radius: len(2.6)))
            c.opacity = asleep ? 0.3 : 0.7
            c.clip(to: Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: line - r.minY)))
            c.draw(a.image, in: r)
            if let lit = art("sp_saint_lit.png"), thinking > 0.01 {
                var e = c
                e.opacity = 0.5 * thinking
                e.draw(lit.image, in: r)
            }
        }
    }

    /// The Saint above the water: the statue, the water running down her, her light while she
    /// thinks, her gold, and what a wish does to her palms and her bead.
    private func saint(_ g: inout GraphicsContext) {
        let f = saintFrame
        let r = stage.rect(f, Self.ground)
        let line = stage.pt(layout.waterLine, Self.ground).y
        let lit = things.first { $0.kind == .saint }.map { glow($0.id) } ?? 0
        guard let a = art("sp_saint.png") else {
            let b = stage.rect(box(nil, f), Self.ground)
            g.fill(Path(roundedRect: CGRect(x: b.minX + b.width * 0.2, y: b.minY, width: b.width * 0.6, height: max(1, line - b.minY)), cornerRadius: b.width * 0.2),
                   with: .color(Color(hex: "#1C2A44")))
            return
        }
        var c = g
        // The water line laps a little.
        let lap = still ? 0 : len(2) * CGFloat(Calm.wave(lt, 3.1))
        c.clip(to: Path(CGRect(x: r.minX - 4, y: r.minY - 4, width: r.width + 8, height: line + lap - r.minY + 4)))
        if asleep { c.addFilter(.saturation(0.6)); c.addFilter(.brightness(-0.05)) }
        c.draw(a.image, in: r)
        let think = thinking
        if let on = art("sp_saint_lit.png"), think > 0.01 {
            var e = c
            e.opacity = think
            e.draw(on.image, in: r)
        }
        if lit > 0.01 {
            // Pointed at or open: the moonlight on her grows.
            var h = c
            h.blendMode = .plusLighter
            h.opacity = 0.16 * lit
            h.draw(a.image, in: r)
        }
        // The water that runs down her: bright bands slide down the painted streams.
        if let tears = art("sp_saint_tears.png"), !asleep {
            var w = c
            w.blendMode = .plusLighter
            w.opacity = 0.22 + 0.2 * think
            w.draw(tears.image, in: r)
            if !still {
                // Two sets of bright bands slide down the streams at different speeds, so the water never repeats.
                for (parts, speed, strength) in [(13.0, 0.62, 0.8), (8.0, 0.41, 0.55)] {
                    c.drawLayer { l in
                        let band = r.height / CGFloat(parts)
                        l.clipToLayer { m in
                            let shift = CGFloat(fract(lt * speed)) * band
                            for i in -1..<Int(parts) + 1 {
                                let y = r.minY + CGFloat(i) * band + shift
                                m.fill(Path(CGRect(x: r.minX, y: y, width: r.width, height: band)),
                                       with: .linearGradient(Gradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.6), .init(color: .clear, location: 0.72)]),
                                                             startPoint: CGPoint(x: r.midX, y: y), endPoint: CGPoint(x: r.midX, y: y + band)))
                            }
                        }
                        var s = l
                        s.blendMode = .plusLighter
                        s.opacity = strength + 0.2 * think
                        s.draw(tears.image, in: r)
                    }
                }
                // Small drops run down inside the streams, faster as they fall: only the painted water shows them.
                c.drawLayer { l in
                    l.clipToLayer { m in m.draw(tears.image, in: r) }
                    var d = l
                    d.blendMode = .plusLighter
                    for i in 0..<Self.tearDrops {
                        let a = fract(sin(Double(i) * 12.9898) * 43758.5453), b = fract(sin(Double(i) * 78.233) * 12345.6789)
                        let u = fract(lt * (0.2 + 0.22 * b) + a * 7)
                        let x = r.minX + r.width * CGFloat(0.2 + 0.6 * a)
                        let y = r.minY + r.height * CGFloat(0.185 + 0.7 * (0.25 * u + 0.75 * u * u))
                        let w = max(1.2, len(CGFloat(5 + 4 * b))), h = w * CGFloat(2.2 + 2.5 * u)
                        d.fill(Path(ellipseIn: CGRect(x: x - w / 2, y: y, width: w, height: h)),
                               with: .color(.white.opacity((0.75 + 0.25 * think) * sin(Double.pi * u))))
                    }
                }
            }
        }
        // Her gold breathes while she thinks.
        gold(&c, "sp_saint_gold.png", r)
        gold(&c, "sp_saint_rust.png", r)
        // Where she meets the water: a soft line of light around her, and slow rings.
        let hem = stage.rect(box(a, f), Self.ground)
        var wl = g
        wl.blendMode = .screen
        let hw = hem.width * 0.36
        soft(&wl, CGPoint(x: hem.midX + hem.width * 0.02, y: line), hw * 1.25, hw * 0.2, [Color(hex: "#CFE0FF").opacity(asleep ? 0.08 : 0.22), Color(hex: "#CFE0FF").opacity(0.07), .clear])
        if !still, !asleep {
            wl.addFilter(.blur(radius: max(0.6, len(2.4))))
            for i in 0..<3 {
                let u = fract(lt / 5.5 + Double(i) / 3)
                let rr = hw * CGFloat(0.9 + 0.9 * u)
                wl.stroke(Path(ellipseIn: CGRect(x: hem.midX - rr, y: line - rr * 0.16, width: rr * 2, height: rr * 0.32)),
                          with: .color(Color(hex: "#DCE8FF").opacity(0.1 * sin(Double.pi * u))), lineWidth: max(0.8, len(3)))
            }
        }
        // An idea acknowledged: her bead flares. (A wish granted makes her glow as when she thinks: see `granting`.)
        let bless = pulse(motion.blessAt)
        var s = g
        s.blendMode = .plusLighter
        let flare = bless
        if flare > 0.01 {
            let q = stage.pt(onSaint(layout.saint.bead), Self.ground)
            soft(&s, q, len(150), len(150), [Color(hex: "#EAF2FF").opacity(0.9 * flare), Color(hex: "#9CC0FF").opacity(0.25 * flare), .clear])
            soft(&s, CGPoint(x: r.midX, y: r.minY + r.height * 0.3), len(520), len(620), [Color(hex: "#9CC0FF").opacity(0.1 * flare), .clear])
        }
    }

    /// Water falls from the Saint's open hands into the pool, as in the concept painting: thin pale
    /// threads with brighter water sliding down them, a soft light where each one lands, and rings.
    private func falls(_ g: inout GraphicsContext) {
        guard !asleep else { return }
        let b = stage.rect(box(art("sp_saint.png"), saintFrame), Self.ground)
        let line = stage.pt(layout.waterLine, Self.ground).y
        var c = g
        c.blendMode = .screen
        c.addFilter(.blur(radius: max(0.4, len(1.5))))
        let more = 1 + 0.5 * thinking
        for (hi, hand) in layout.saint.hands.enumerated() {
            let hp = stage.pt(onSaint(hand), Self.ground)
            for j in 0..<3 {
                let n = Double(hi * 3 + j)
                let x = hp.x + b.width * CGFloat([-0.04, 0.012, 0.055][j])
                let y0 = hp.y + b.height * CGFloat([0.014, 0.022, 0.01][j])
                let y1 = line + len(CGFloat(16 + 12 * j))
                guard y1 > y0 + 4 else { continue }
                let w = max(1, len(CGFloat([5, 7, 4][j])))
                let sway = still ? 0 : CGFloat(sin(lt * 1.3 + n)) * len(1.5)
                c.fill(Path(roundedRect: CGRect(x: x - w / 2 + sway, y: y0, width: w, height: y1 - y0), cornerRadius: w / 2),
                       with: .linearGradient(Gradient(stops: [.init(color: .clear, location: 0), .init(color: Color(hex: "#DCE8FF").opacity(0.36 * more), location: 0.07),
                                                              .init(color: Color(hex: "#CFE0FF").opacity(0.26 * more), location: 1)]),
                                             startPoint: CGPoint(x: x, y: y0), endPoint: CGPoint(x: x, y: y1)))
                if !still {
                    // Brighter water slides down the thread, faster as it falls.
                    for k in 0..<4 {
                        let u = fract(lt * (0.7 + 0.08 * Double(j)) + n * 0.37 + Double(k) / 4)
                        let yb = y0 + (y1 - y0) * CGFloat(u * u), hb = len(CGFloat(26 + 40 * u))
                        c.fill(Path(roundedRect: CGRect(x: x - w * 0.4 + sway, y: yb, width: w * 0.8, height: min(hb, y1 - yb)), cornerRadius: w * 0.4),
                               with: .color(Color(hex: "#F2F7FF").opacity(0.4 * sin(Double.pi * min(1, u * 1.15)))))
                    }
                }
                // Where it lands: a soft light on the water, and rings that open and fade.
                let at = CGPoint(x: x, y: y1)
                soft(&c, at, len(46), len(14), [Color(hex: "#DCE8FF").opacity(0.42 * more), Color(hex: "#CFE0FF").opacity(0.1), .clear])
                if !still {
                    for k in 0..<2 {
                        let u = fract(lt / 2.4 + n * 0.31 + Double(k) / 2)
                        let rr = len(CGFloat(12 + 70 * u))
                        c.stroke(Path(ellipseIn: CGRect(x: at.x - rr, y: at.y - rr * 0.28, width: rr * 2, height: rr * 0.56)),
                                 with: .color(Color(hex: "#DCE8FF").opacity(0.3 * (1 - u))), lineWidth: max(0.8, len(2.6)))
                    }
                }
            }
        }
    }

    /// The gold of a picture (its own mask), lit while the Saint thinks: it breathes.
    private func gold(_ g: inout GraphicsContext, _ file: String, _ r: CGRect, weight: Double = 1) {
        let think = thinking * weight
        guard think > 0.01, let m = art(file) else { return }
        var c = g
        c.blendMode = .plusLighter
        c.opacity = think * (0.35 + 0.65 * Calm.breath(lt, 4.2))
        c.draw(m.image, in: r)
        c.draw(m.image, in: r)
    }

    // MARK: Koi (setbacks)

    /// A koi under the water, flat on it: it swims its own loop around the Saint. Far away it is
    /// smaller, softer and bluer; near, it is clear. Pointed at or open, it turns gold and rises.
    private func koi(_ g: inout GraphicsContext, _ th: PoolThing) {
        let here = koiHere(th)
        guard here > 0.01 else { return }
        let pose = koiPose(th), h = glow(th.id)
        let pale = art("sp_koi_pale.png"), golden = art("sp_koi_yellow.png")
        let deep = th.variant == "small" ? 0.55 : th.variant == "calm" ? 0.8 : 1.0
        let L = pose.length * CGFloat(1 + 0.08 * h) * CGFloat(0.8 + 0.2 * here)
        var c = g
        c.translateBy(x: pose.q.x, y: pose.q.y)
        c.scaleBy(x: 1, y: tilt)
        c.rotate(by: .radians(pose.angle))
        guard let pale else {
            c.fill(Path(ellipseIn: CGRect(x: -L * 0.14, y: -L / 2, width: L * 0.28, height: L)), with: .color(Color(hex: "#C9D6EA").opacity(0.5 * here)))
            return
        }
        let w = L * pale.size.width / pale.size.height
        let rect = CGRect(x: -w / 2, y: -L / 2, width: w, height: L)
        let ph = phase(th)
        let beat = lt * Calm.tau / (th.variant == "calm" ? 3.4 : 2.4) + ph * 9 + 1.4 * sin(Calm.tau * lt / 17 + ph * 9)
        let sh = ShaderLibrary.paintSwim(.float4(rect.minX, rect.minY, rect.width, rect.height), .float(w * 0.15), .float(Calm.wrap(beat)))
        let blur = len(CGFloat((2.6 - 1.9 * pose.near) * (2 - deep) * (1 - 0.7 * h)))
        let cool = (0.55 + 0.4 * pose.near) * (0.75 + 0.25 * deep)
        c.clip(to: Path(rect.insetBy(dx: -w * 0.25 - 4 - 3 * blur, dy: -4 - 3 * blur)))
        c.drawLayer { layer in
            if !still { layer.addFilter(.distortionShader(sh, maxSampleOffset: CGSize(width: w * 0.2 + 2, height: 1))) }
            if blur > 0.3 { layer.addFilter(.blur(radius: blur)) }
            var f = layer
            // Under the water it takes the water's colour, more the farther and deeper it is.
            f.addFilter(.colorMultiply(Color(red: 0.6 + 0.4 * cool, green: 0.72 + 0.28 * cool, blue: 0.92 + 0.08 * cool)))
            // Turned gold, the pale fish is gone (the yellow one is the same picture, coloured).
            f.opacity = here * (0.62 + 0.36 * pose.near) * (0.7 + 0.3 * deep) * (1 - h)
            if h < 0.99 { f.draw(pale.image, in: rect) }
            if h > 0.01 {
                var gl = layer
                // A shiny yellow, not metal: the same fish, coloured (build.py), with a little shine.
                gl.opacity = here * h
                gl.draw((golden ?? pale).image, in: rect)
                gl.blendMode = .plusLighter
                gl.opacity = here * h * 0.14
                gl.draw((golden ?? pale).image, in: rect)
            }
        }
    }

    // MARK: Lanterns (what works)

    /// Every slot's lantern: standing dark on the stone by the pool, or lit and floating for an insight.
    private func lanterns(_ g: inout GraphicsContext) {
        for slot in 0..<layout.lanterns.count {
            let th = things.first { $0.kind == .lantern && $0.order == slot }
            // Each place has its own lantern (round, tall, small): all three designs are always in the cave.
            // What a lantern means (the summary, a peak window, a strength) is said in the card.
            let shape = Self.lanternShapes[slot % 3]
            let id = th?.id ?? "slot-\(slot)"
            let st = lanternState(slot, used: th != nil)
            let f = lanternFrame(slot, shape: shape, up: st.up, id: id)
            let d = Self.ground + (Self.air - Self.ground) * CGFloat(st.up)
            let a = art("sp_lamp_\(shape).png"), dark = art("sp_lamp_\(shape)_dark.png")
            let r = stage.rect(f, d), b = stage.rect(box(a, f), d)
            let ph = Self.phase(id), h = glow(id)
            let lit = asleep ? st.lit * 0.5 : st.lit
            // Standing lit on the stone, it warms the stone around its foot.
            let near = lit * (1 - min(1, st.up * 3))
            if near > 0.02 {
                var w = g
                w.blendMode = .screen
                soft(&w, CGPoint(x: b.midX, y: b.maxY - b.height * 0.04), b.width * 1.5, b.width * 0.42, [Color(hex: "#FFC070").opacity(0.4 * near), Color(hex: "#FFB24A").opacity(0.1 * near), .clear])
            }
            // Its warm light in the air, larger when pointed at.
            if lit > 0.01 {
                var halo = g
                halo.blendMode = .screen
                let breath = 0.8 + 0.2 * Calm.breath(lt, 5.5, ph)
                let hr = max(b.width, b.height) * CGFloat(1.5 + 0.4 * h)
                let mid = CGPoint(x: b.midX, y: b.midY + b.height * 0.1)
                halo.fill(Path(ellipseIn: CGRect(x: mid.x - hr, y: mid.y - hr, width: hr * 2, height: hr * 2)),
                          with: .radialGradient(Gradient(colors: [Color(hex: "#FFC86B").opacity((0.46 + 0.16 * h) * breath * lit), Color(hex: "#FFB24A").opacity(0.12 * lit), .clear]),
                                                center: mid, startRadius: 0, endRadius: hr))
            }
            // The lantern: it sways a little once it floats.
            var k = g
            let sway = (shape == "tall" ? 3.0 : 2.4) * st.up
            k.translateBy(x: b.midX, y: b.midY)
            k.rotate(by: .degrees(sway * Calm.wave(lt, 7 + ph * 2, ph)))
            k.translateBy(x: -b.midX, y: -b.midY)
            guard let a else {
                k.fill(Path(roundedRect: b, cornerRadius: b.width * 0.2), with: .color(Color(hex: "#E0A043").opacity(0.25 + 0.75 * lit)))
                continue
            }
            // Dark: its own painting with the candle out. Lit: the lit painting over it, brighter than
            // it was painted, with a flame that is never still.
            if lit < 0.99 {
                if let dark { k.draw(dark.image, in: r) } else {
                    var dim = k
                    dim.addFilter(.saturation(0.25)); dim.addFilter(.colorMultiply(Color(red: 0.34, green: 0.38, blue: 0.5)))
                    dim.draw(a.image, in: r)
                }
                // Dark on the pool's rim while the gold around the pool shines: its bottom catches that
                // warm light (its own traced bottom edge, sp_lamp_<shape>_foot.png). The lantern stays as it is.
                // Its canvas is the lantern's, grown left, right and below so the glow under it is never cut off.
                let foot = "sp_lamp_\(shape)_foot.png"
                if let m = art(foot), a.size.width > 0 {
                    let px = r.width / a.size.width, pad = (m.size.width - a.size.width) / 2
                    let fr = CGRect(x: r.minX - pad * px, y: r.minY, width: m.size.width * px, height: m.size.height * px)
                    gold(&k, foot, fr, weight: (1 - lit) * (1 - min(1, st.up * 3)))
                }
            }
            if lit > 0.01 {
                var on = k
                on.opacity = lit
                on.draw(a.image, in: r)
                on.blendMode = .plusLighter
                on.opacity = lit * (0.3 + 0.12 * flicker(ph) + 0.16 * h)
                on.draw(a.image, in: r)
            } else if h > 0.01 {
                var on = k
                on.blendMode = .plusLighter
                on.opacity = 0.25 * h
                on.draw((dark ?? a).image, in: r)
            }
        }
    }

    /// Each lit lantern's warm light on the water under it.
    private func lanternLight(_ g: inout GraphicsContext) {
        for th in things where th.kind == .lantern {
            let st = lanternState(th.order, used: true)
            guard st.lit > 0.05 else { continue }
            let f = frame(th)
            let under = CGPoint(x: f.midX, y: min(max(layout.poolCenter.y - 60, f.maxY + 380), layout.poolCenter.y + 150))
            let q = stage.pt(under, Self.ground)
            var c = g
            c.blendMode = .screen
            let k = (0.2 + 0.1 * glow(th.id)) * (0.8 + 0.2 * flicker(phase(th))) * st.lit
            soft(&c, q, len(190), len(190) * layout.pool.squash, [Color(hex: "#FFC86B").opacity(k), .clear])
        }
    }

    // MARK: Lotus (next steps)

    /// A lotus's light on the water around it.
    private func lotusLight(_ g: inout GraphicsContext, _ th: PoolThing) {
        guard lotusEnd(th) == nil else { return }
        let st = lotusState(th)
        guard st.lit > 0.05 else { return }
        let b = stage.rect(box(art(Self.file(th)), frame(th)), Self.ground)
        var c = g
        c.blendMode = .screen
        let k = (0.2 + 0.16 * glow(th.id)) * (0.75 + 0.25 * flicker(phase(th))) * st.lit
        soft(&c, CGPoint(x: b.midX, y: b.maxY - b.height * 0.15), b.width * 1.15, b.width * 0.5, [Color(hex: "#FFC86B").opacity(k), .clear])
    }

    /// A lotus on the water: it rises and lights after the answer, drifts in its small circle,
    /// and turns to dust when it is released (the dust goes to the Saint's palms) or left unused
    /// when the next prayer begins.
    private func lotus(_ g: inout GraphicsContext, _ th: PoolThing) {
        let f = frame(th)
        let a = art(Self.file(th))
        let r = stage.rect(f, Self.ground), b = stage.rect(box(a, f), Self.ground)
        let ph = phase(th), h = glow(th.id)
        var alpha = 1.0, lit = 1.0
        if let end = lotusEnd(th) {
            let u = t - end.at
            guard u < 3.4 else { return }
            if u > 0 {
                alpha = 1 - Ink.smooth(0, 0.7, u)
                dust(&g, from: b, start: end.at, wish: end.wish, seed: ph)
            }
        } else {
            let st = lotusState(th)
            alpha = st.here; lit = st.lit
        }
        guard alpha > 0.01 else { return }
        var k = g
        k.opacity = alpha
        // It comes up through the surface: a little lower and smaller at first.
        let rise = CGFloat(1 - alpha)
        k.translateBy(x: b.midX, y: b.maxY + b.height * 0.25 * rise)
        k.rotate(by: .degrees(2.5 * Calm.wave(lt, 3.8, ph)))
        k.scaleBy(x: 1 - 0.12 * rise, y: 1 - 0.12 * rise)
        k.translateBy(x: -b.midX, y: -b.maxY)
        guard let a else {
            k.fill(Path(ellipseIn: CGRect(x: b.minX, y: b.midY, width: b.width, height: b.height * 0.5)), with: .color(Color(hex: "#E8B45A").opacity(0.4 + 0.6 * lit)))
            return
        }
        var dark = k
        dark.addFilter(.saturation(0.3))
        dark.addFilter(.colorMultiply(Color(red: 0.4, green: 0.44, blue: 0.56)))
        dark.draw(a.image, in: r)
        if lit > 0.01 {
            var on = k
            on.opacity = alpha * lit
            on.draw(a.image, in: r)
            on.blendMode = .plusLighter
            on.opacity = alpha * lit * (0.05 + 0.12 * flicker(ph) + 0.2 * h)
            on.draw(a.image, in: r)
        }
    }

    /// A lotus turned to gold dust: it scatters every way, rises, twinkles and is gone. A wish's
    /// dust is brighter and goes farther.
    private func dust(_ g: inout GraphicsContext, from b: CGRect, start: Double, wish: Bool, seed: Double) {
        var c = g
        c.blendMode = .plusLighter
        for i in 0..<(wish ? 46 : 30) {
            let n = Double(i)
            let r1 = fract(sin(n * 12.9898 + seed * 78.233) * 43758.5453), r2 = fract(sin(n * 39.346 + seed * 11.135) * 24634.6345)
            let r3 = fract(sin(n * 7.13 + seed * 3.1) * 9137.7), r4 = fract(sin(n * 23.71 + seed * 5.7) * 3571.3)
            let life = wish ? 2.0 + 1.0 * r3 : 1.3 + 0.6 * r3
            let u = (t - start - 0.45 * r4) / life
            guard u > 0, u < 1 else { continue }
            let from = CGPoint(x: b.minX + b.width * CGFloat(r1), y: b.minY + b.height * CGFloat(0.2 + 0.7 * r2))
            // Out from the lotus in its own direction, fast at first, then slowing; always a little upward.
            let ang = Calm.tau * r4, far = (wish ? 150.0 + 190.0 * r3 : 60.0 + 80.0 * r3) * (1 - pow(1 - u, 2.2))
            let q = CGPoint(x: from.x + len(CGFloat(cos(ang) * far)) + CGFloat(sin(u * 5 + n)) * len(10),
                            y: from.y + len(CGFloat(sin(ang) * far * 0.45)) - len(CGFloat((70 + 110 * r2) * u)))
            let twinkle = 0.55 + 0.45 * sin(t * (7 + 6 * r1) + n)
            let fade = Ink.smooth(0, 0.12, u) * (1 - Ink.smooth(0.55, 1, u)) * twinkle
            let sz = max(0.7, len(CGFloat(1.8 + 2.8 * r3)))
            c.fill(Path(ellipseIn: CGRect(x: q.x - sz, y: q.y - sz, width: sz * 2, height: sz * 2)),
                   with: .color(Color(hex: wish ? "#FFD98A" : "#C9B58A").opacity((wish ? 0.9 : 0.5) * fade)))
            if wish, i % 5 == 0 {
                soft(&c, q, sz * 4, sz * 4, [Color(hex: "#FFD98A").opacity(0.35 * fade), .clear])
            }
        }
    }

    // MARK: The stream

    /// The stream: small glints of moonlight ride the water out of the pool. They spread as the
    /// channel widens, run fast in the middle and slow at the banks, and fade in and out.
    private func stream(_ g: inout GraphicsContext, painted: Bool) {
        if !painted {
            var path = Path()
            for i in 0...30 {
                let q = stage.pt(layout.onStream(Double(i) / 30), Self.ground)
                if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            g.stroke(path, with: .color(Color(hex: "#070C16")), style: StrokeStyle(lineWidth: len(layout.stream.width[0]), lineCap: .round))
        }
        guard !asleep else { return }
        // No current is drawn: the water lies in its channel and catches the moonlight. Each glint keeps
        // its place, rises and sinks a little with the water, and grows bright and dim: small, flat
        // lights, wider when near, as ripples look from the side.
        var c = g
        c.blendMode = .screen
        c.addFilter(.blur(radius: max(0.3, len(1.2))))
        for i in 0..<Self.streamGlints {
            let n = Double(i)
            let u = 0.03 + 0.9 * fract(sin(n * 12.9898) * 43758.5453)    // along the channel
            let lane = fract(sin(n * 78.233) * 12345.6789) * 2 - 1      // -1 ... 1 across it
            let mid = layout.onStream(u), wide = layout.streamWidth(u) * 0.4
            let bob = still ? 0 : CGFloat(sin(lt * (0.9 + 0.5 * fract(n * 0.29)) + n * 1.7)) * (3 + 5 * CGFloat(u))
            let q = stage.pt(CGPoint(x: mid.x + wide * CGFloat(lane), y: mid.y + bob), Self.ground)
            let twinkle = still ? 0.6 : 0.25 + 0.75 * Calm.breath(lt, 1.8 + 2.4 * fract(n * 0.47), n * 0.13)
            let edge = 1 - lane * lane * 0.6
            let swell = still ? 1 : 0.8 + 0.2 * CGFloat(sin(lt * 1.3 + n))
            let lw = len(CGFloat(22 + 80 * fract(sin(n * 39.346) * 2345.67)) * (0.6 + 0.9 * CGFloat(u))) * swell, lh = max(0.9, len(2.6 + 3 * CGFloat(u)))
            c.fill(Path(ellipseIn: CGRect(x: q.x - lw / 2, y: q.y - lh / 2, width: lw, height: lh)),
                   with: .color(Color(hex: "#C4D9F8").opacity(0.3 * twinkle * edge * Ink.smooth(0, 0.08, u) * (1 - Ink.smooth(0.85, 1, u)))))
        }
    }
    /// How many glints lie on the outflow (a look of the drawing, not a rule).
    private static let streamGlints = 70

    // MARK: The Keeper

    /// The Keeper kneels before the Saint: at rest she looks up; for a prayer she bows her head
    /// and joins her hands. When a wish is granted, light falls on her raised face.
    private func keeper(_ g: inout GraphicsContext) {
        guard let th = things.first(where: { $0.kind == .keeper }) else { return }
        let f = frame(th)
        let r = stage.rect(f, Self.ground)
        let rest = art("sp_keeper_rest.png"), pray = art("sp_keeper_pray.png")
        let b = stage.rect(box(rest, f), Self.ground)
        var praying = 0.0
        if let u = sincePray { praying = Ink.smooth(0, 0.7, u) } else if let v = sinceAnswer, motion.arrivedAt != nil || still { praying = 1 - Ink.smooth(0.9, 1.8, v) }
        if asleep { praying = 0 }
        var c = g
        if asleep { c.addFilter(.saturation(0.55)); c.addFilter(.brightness(-0.06)) }
        guard let rest else {
            c.fill(Path(roundedRect: b, cornerRadius: b.width * 0.3), with: .color(Color(hex: "#1C2A44")))
            return
        }
        let h = glow(th.id)
        // One pose gives way to the other (the two pictures share one canvas).
        let restA = 1 - Ink.smooth(0.35, 1, praying), prayA = Ink.smooth(0, 0.65, praying)
        if restA > 0.01 { var k = c; k.opacity = restA; k.draw(rest.image, in: r) }
        if prayA > 0.01, let pray { var k = c; k.opacity = prayA; k.draw(pray.image, in: r) }
        let top = (praying > 0.5 ? pray : rest) ?? rest
        // The Saint's light on her: more while the Saint thinks, and when she is pointed at.
        let shine = 0.1 * thinking + 0.2 * h
        if shine > 0.01 {
            var k = c
            k.blendMode = .plusLighter
            k.opacity = shine
            k.draw(top.image, in: r)
        }
        gold(&c, praying > 0.5 ? "sp_keeper_pray_gold.png" : "sp_keeper_rest_gold.png", r)
        // A wish granted: light wakes in her face, under the hood, and shines out of it toward the Saint.
        let wish = pulse(motion.wishAt.map { $0 + 1.9 }, rise: 0.6, fade: 2.8)
        if wish > 0.01, praying < 0.5 {
            let face = CGPoint(x: b.minX + b.width * layout.keeper.face[0], y: b.minY + b.height * layout.keeper.face[1])
            if let on = art("sp_keeper_rest_lit.png") {
                var k = c
                k.opacity = 0.8 * wish
                k.draw(on.image, in: r)
            }
            let to = stage.pt(onSaint(layout.saint.eyes), Self.ground)
            let ang = atan2(Double(to.y - face.y), Double(to.x - face.x))
            var k = g
            k.blendMode = .plusLighter
            // The light is in her face first (small and bright), then it reaches out.
            soft(&k, face, len(14), len(18), [Color(hex: "#FFF1CC").opacity(0.55 * wish), Color(hex: "#FFD98A").opacity(0.2 * wish), .clear])
            soft(&k, face, len(40), len(40), [Color(hex: "#FFD98A").opacity(0.1 * wish), .clear])
            k.translateBy(x: face.x, y: face.y)
            k.rotate(by: .radians(ang))
            let reach = len(CGFloat(70 + 70 * wish))
            var cone = Path()
            cone.move(to: CGPoint(x: 0, y: -len(5)))
            cone.addLine(to: CGPoint(x: reach, y: -reach * 0.13))
            cone.addLine(to: CGPoint(x: reach, y: reach * 0.13))
            cone.addLine(to: CGPoint(x: 0, y: len(5)))
            cone.closeSubpath()
            k.addFilter(.blur(radius: len(7)))
            k.fill(cone, with: .linearGradient(Gradient(stops: [.init(color: Color(hex: "#FFF1CC").opacity(0.22 * wish), location: 0), .init(color: Color(hex: "#FFD98A").opacity(0.08 * wish), location: 0.4), .init(color: .clear, location: 1)]),
                                               startPoint: .zero, endPoint: CGPoint(x: reach, y: 0)))
        }
    }

    private func fract(_ x: Double) -> Double { x - floor(x) }
    /// How many small drops run down the Saint's streams (a look of the drawing, not a rule).
    private static let tearDrops = 260

    /// The moonlight's way: from the hole in the ceiling through the Saint's halo and down onto
    /// the Keeper (the beam's path is scene.json's `beam`). Here: its light held in the halo, and
    /// its pool on the Keeper's hood and shoulders and on the stone around her.
    private func shaft(_ g: inout GraphicsContext) {
        guard !asleep else { return }
        let halo = stage.pt(onSaint(layout.saint.halo), Self.ground)
        let kf = canvas(art("sp_keeper_rest.png"), aspect: 0.64, at: PoolLayout.point(layout.keeper.foot), anchor: .bottom, height: layout.keeper.height)
        let kb = stage.rect(box(art("sp_keeper_rest.png"), kf), Self.ground)
        let head = CGPoint(x: kb.minX + kb.width * layout.keeper.head[0], y: kb.minY + kb.height * layout.keeper.head[1])
        let level = (0.6 + 0.4 * Calm.breath(lt, 11)) * (1 + 0.6 * thinking + 1.2 * cast)
        var c = g
        c.blendMode = .screen
        soft(&c, halo, len(250), len(250), [Color(hex: "#CFE0FF").opacity(0.2 * level), Color(hex: "#CFE0FF").opacity(0.06 * level), .clear])
        soft(&c, CGPoint(x: head.x, y: head.y + kb.height * 0.14), kb.width * 0.85, kb.height * 0.5, [Color(hex: "#DCE8FF").opacity(0.26 * level), Color(hex: "#DCE8FF").opacity(0.08 * level), .clear])
        soft(&c, CGPoint(x: kb.midX, y: kb.maxY - kb.height * 0.04), kb.width * 1.5, kb.width * 0.42, [Color(hex: "#CFE0FF").opacity(0.2 * level), .clear])
    }

    /// The moonbeam breathing over the painted one, and dust rising in it.
    private func beam(_ g: inout GraphicsContext) {
        let quad = layout.beam.map(PoolLayout.point)
        let d: CGFloat = 0.3
        var level = (asleep ? 0.25 : 1) * (0.55 + 0.45 * Calm.breath(lt, 11))
        if !still { level += 0.45 * thinking * Calm.breath(t, 4.2) + 1.6 * cast }
        var c = g
        c.blendMode = .screen
        // Soft light along the beam's middle line (no hard edges over the painting's own beam).
        for i in 0..<9 {
            let f = CGFloat(i) / 8
            let l = CGPoint(x: quad[0].x + (quad[3].x - quad[0].x) * f, y: quad[0].y + (quad[3].y - quad[0].y) * f)
            let r = CGPoint(x: quad[1].x + (quad[2].x - quad[1].x) * f, y: quad[1].y + (quad[2].y - quad[1].y) * f)
            let m = stage.pt(CGPoint(x: (l.x + r.x) / 2, y: (l.y + r.y) / 2), d)
            let w = len((r.x - l.x) * 0.6), h = len((quad[3].y - quad[0].y) * 0.13)
            soft(&c, m, w, h, [Color(hex: "#CFE0FF").opacity(0.085 * level), .clear])
        }
        // The shaft itself: a soft band of light from the hole in the ceiling down to where it lands.
        var band = Path()
        for (i, q) in quad.enumerated() {
            let s = stage.pt(q, d)
            if i == 0 { band.move(to: s) } else { band.addLine(to: s) }
        }
        band.closeSubpath()
        let top = stage.pt(CGPoint(x: (quad[0].x + quad[1].x) / 2, y: (quad[0].y + quad[1].y) / 2), d)
        let low = stage.pt(CGPoint(x: (quad[2].x + quad[3].x) / 2, y: (quad[2].y + quad[3].y) / 2), d)
        var sh = c
        sh.addFilter(.blur(radius: len(34)))
        sh.fill(band, with: .linearGradient(Gradient(stops: [.init(color: Color(hex: "#CFE0FF").opacity(0.36 * level), location: 0),
                                                             .init(color: Color(hex: "#CFE0FF").opacity(0.24 * level), location: 0.55),
                                                             .init(color: Color(hex: "#CFE0FF").opacity(0.15 * level), location: 1)]),
                                            startPoint: top, endPoint: low))
        guard !asleep else { return }
        c.blendMode = .plusLighter
        for i in 0..<30 {
            let n = Double(i)
            let side = CGFloat(fract(n * 0.618) * 2 - 1) * 0.8
            let rise = fract(lt / (38 + n.truncatingRemainder(dividingBy: 7) * 6) + n * 0.37)
            let f = CGFloat(1 - rise)
            let l = CGPoint(x: quad[0].x + (quad[3].x - quad[0].x) * f, y: quad[0].y + (quad[3].y - quad[0].y) * f)
            let r = CGPoint(x: quad[1].x + (quad[2].x - quad[1].x) * f, y: quad[1].y + (quad[2].y - quad[1].y) * f)
            let x = (l.x + r.x) / 2 + (r.x - l.x) / 2 * side + CGFloat(sin(lt * 0.3 + n)) * 12
            let q = stage.pt(CGPoint(x: x, y: l.y), d)
            let tw = Calm.breath(lt, 3 + n.truncatingRemainder(dividingBy: 4), n * 0.21)
            let sz = max(0.6, len(CGFloat(2 + i % 3)))
            let edge = Ink.smooth(0, 0.08, rise) * (1 - Ink.smooth(0.9, 1, rise))
            c.fill(Path(ellipseIn: CGRect(x: q.x - sz, y: q.y - sz, width: sz * 2, height: sz * 2)), with: .color(Color(hex: "#E8F0FF").opacity(0.4 * tw * edge)))
        }
    }

    /// The broken column and the stump nearest to you: they move the most with the pointer.
    private func edges(_ g: inout GraphicsContext) {
        let ph = layout.plateSize.height
        for (file, e, aspect) in [("sp_column_left.png", layout.column, CGFloat(0.4)), ("sp_column_right.png", layout.stump, CGFloat(0.97))] {
            let a = art(file)
            let f = canvas(a, aspect: aspect, at: CGPoint(x: e.x, y: ph + e.height * 0.035), anchor: .bottom, height: e.height)
            let r = stage.rect(f, Self.ground)   // with the cave, not ahead of it: the columns do not slide when the pointer moves
            guard r.maxX > -20, r.minX < stage.size.width + 20 else { continue }
            if let a {
                var c = g
                if asleep { c.addFilter(.saturation(0.6)) }
                c.draw(a.image, in: r)
            } else {
                g.fill(Path(r.insetBy(dx: r.width * 0.3, dy: 0)), with: .color(Color(hex: "#03060B")))
            }
        }
    }

    /// Low mist: soft patches drifting sideways in a band.
    private func mist(_ g: inout GraphicsContext, _ m: PoolLayout.Mist?) {
        guard let m else { return }
        var c = g
        c.blendMode = .screen
        let span = m.x[1] - m.x[0], mid = (m.y[0] + m.y[1]) / 2, tall = m.y[1] - m.y[0]
        let thick = m.density * (m.depth < 0.5 ? 1 + 0.5 * thinking : 1)
        for i in 0..<5 {
            let n = Double(i)
            let w = span * CGFloat(0.42 + 0.08 * fract(n * 0.37 + 0.2))
            // Each patch crosses the band and comes back in at the other side, fading at both ends.
            let travel = Double(span + w)
            let pos = fract((lt * m.speed + n * travel / 5 + n * 97) / travel)
            let x = m.x[0] - w / 2 + CGFloat(pos) * CGFloat(travel)
            let y = mid + tall * CGFloat(fract(n * 0.61) - 0.5) * 0.6
            let q = stage.pt(CGPoint(x: x, y: y), m.depth)
            let rw = len(w), rh = len(tall * 0.9)
            let fade = Ink.smooth(0, 0.15, pos) * (1 - Ink.smooth(0.85, 1, pos))
            soft(&c, q, rw / 2, rh / 2, [Color(hex: "#9FB4D8").opacity(thick * fade), Color(hex: "#9FB4D8").opacity(thick * fade * 0.45), .clear])
        }
    }

    /// The reading side goes darker while a card is open there, so its words are easy to read.
    private func shade(_ g: inout GraphicsContext) {
        let k = Double(motion.shade)
        guard k > 0.01 else { return }
        let w = stage.size.width
        g.fill(Path(CGRect(origin: .zero, size: stage.size)),
               with: .linearGradient(Gradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.5 * k), location: 0.85), .init(color: .black.opacity(0.55 * k), location: 1)]),
                                     startPoint: CGPoint(x: w * 0.42, y: 0), endPoint: CGPoint(x: w, y: 0)))
    }

    /// The pointed thing's name, in words alone, beside it.
    private func name(_ g: inout GraphicsContext) {
        guard let id = hovered, let th = things.first(where: { $0.id == id }), let label = labels[id], !label.isEmpty else { return }
        let b = bounds(th)
        // Two short lines in the place's own face: what it is, then what it says or does.
        let parts = label.split(separator: "\n", maxSplits: 1).map(String.init)
        let head = g.resolve(Text(parts[0]).font(.display(15, bold: true)).foregroundStyle(p.goldHi.color))
        let body = parts.count > 1 ? g.resolve(Text(parts[1]).font(.display(11.5)).foregroundStyle(p.ivory.color(0.9))) : nil
        let hs = head.measure(in: CGSize(width: 260, height: 60)), bs = body?.measure(in: CGSize(width: 240, height: 80)) ?? .zero
        let gap: CGFloat = body == nil ? 0 : 3
        let sz = CGSize(width: max(hs.width, bs.width), height: hs.height + gap + bs.height)
        var x = b.midX, y = b.minY - 12
        if th.kind == .saint { y = b.minY + b.height * 0.04 }
        if y - sz.height < 8 { y = b.maxY + sz.height + 14 }
        x = min(max(x, sz.width / 2 + 16), stage.size.width - sz.width / 2 - 16)
        var c = g
        // The name waits a moment, then fades in.
        c.opacity = Ink.smooth(0.45, 0.92, glow(id))
        c.addFilter(.shadow(color: .black.opacity(0.95), radius: 5))
        c.addFilter(.shadow(color: .black.opacity(0.8), radius: 12))
        c.draw(head, in: CGRect(x: x - hs.width / 2, y: y - sz.height, width: hs.width, height: hs.height))
        if let body { c.draw(body, in: CGRect(x: x - bs.width / 2, y: y - bs.height, width: bs.width, height: bs.height)) }
    }
}
