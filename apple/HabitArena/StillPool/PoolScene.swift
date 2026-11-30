// The Still Pool drawn (docs/STILL_POOL.md, section 3): the painted background, the cut pieces at
// their places (PoolStage, scene.json), and every motion made in code: ripples
// (PoolShaders.metal), koi under the water, storms with lightning, rising lanterns, the stream and
// what floats on it, the stone's fall and splash, the moonbeam and its dust, mist, parallax.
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
    /// When the stone left the Keeper's hands, and when it is back in them (scene seconds).
    var dropAt: Double? = nil
    var stoneBackAt: Double? = nil
    /// Rings on the water: where (plate pixels), when, how strong (plate pixels).
    var ripples: [(p: CGPoint, at: Double, strength: Double)] = []
    /// When the Keeper began to read, and when a reading came (its lanterns rise, its storms gather).
    var listenFrom: Double? = nil
    var arrivedAt: Double? = nil
    /// River lanterns released as quests: id -> when they left their mooring.
    var gone: [String: Double] = [:]
    /// Paper boats released from the altar: from where, when, how many.
    var floats: [(from: CGPoint, at: Double, count: Int)] = []

    func ease(_ t: Double, still: Bool) {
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
        ripples.removeAll { t - $0.at > 6 }
        floats.removeAll { t - $0.at > 16 }
    }
}

struct PoolScene {
    var stage: PoolStage
    var t: Double
    let motion: PoolMotion
    let things: [PoolThing]
    var hovered: String? = nil
    var selected: String? = nil
    var labels: [String: String] = [:]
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

    /// How much each kind moves with the pointer. Things that touch the painted stone or water
    /// move with the painting; what floats in the air or stands near you moves more.
    static let ground: CGFloat = 0.1
    static func depth(_ kind: PoolThing.Kind) -> CGFloat { kind == .lantern ? 0.3 : ground }
    static let ringSpeed = 230.0     // plate pixels a second
    static let fall = 0.55           // seconds from her hands to the water

    // MARK: Where things are now (for drawing and for the pointer)

    /// 0 ... 1: how far a new reading's thing has come in (lanterns rise, storms gather, river lanterns drift out).
    func arrival(_ th: PoolThing) -> Double {
        guard !still, th.kind == .lantern || th.kind == .storm || th.kind == .river else { return 1 }
        // A new reading is on its way: the last one's lanterns sink back and its storms fade.
        if let from = motion.listenFrom, (motion.arrivedAt ?? -1) < from { return 1 - Ink.smooth(0, 1.4, t - from) }
        guard let at = motion.arrivedAt else { return 1 }
        let delay: Double
        switch th.kind {
        case .lantern: delay = 0.3 + Double(th.order) * 0.5
        case .storm: delay = 1.6 + Double(th.order) * 0.6
        case .river: delay = 3.2 + Double(th.order) * 0.6
        default: return 1
        }
        let u = max(0, min(1, (t - at - delay) / 2.6))
        return 1 - pow(1 - u, 3)
    }

    static func file(_ th: PoolThing) -> String {
        switch th.kind {
        case .keeper: "sp_keeper.png"
        case .lantern: "sp_lantern_\(["round", "tall", "small"].contains(th.variant) ? th.variant : "small").png"
        case .storm: "sp_storm_\(["forming", "full", "breaking"].contains(th.variant) ? th.variant : "full").png"
        case .river: "sp_river_lotus.png"
        case .idea: "sp_idea_lantern.png"
        case .altar: "sp_altar.png"
        case .tablet: "sp_tablet.png"
        }
    }

    /// The box a missing piece's plain shape takes: width over height.
    static func shape(_ th: PoolThing) -> CGFloat {
        switch th.kind {
        case .keeper: 0.73
        case .lantern: th.variant == "tall" ? 0.35 : th.variant == "round" ? 0.8 : 1.2
        case .storm: 1
        case .river: 1.5
        case .idea: 0.82
        case .altar: 1.36
        case .tablet: 0.52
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

    /// Where a thing is now: its canvas in plate pixels (its art's whole picture, margins included).
    func frame(_ th: PoolThing) -> CGRect {
        let a = art(Self.file(th)), home = layout.home(th), aspect = Self.shape(th)
        let arr = CGFloat(arrival(th))
        switch th.kind {
        case .keeper:
            return canvas(a, aspect: aspect, at: home, anchor: .bottom, height: layout.keeper.height)
        case .altar:
            return canvas(a, aspect: aspect, at: home, anchor: .bottom, height: layout.altar.height)
        case .tablet:
            return canvas(a, aspect: aspect, at: home, anchor: .bottom, height: layout.tablet.height)
        case .lantern:
            let h = layout.lanternHeights[th.variant] ?? 200
            // It leaves the water under its place and rises to it, then bobs.
            let from = min(layout.poolCenter.y + 40, home.y + 760)
            let bob = CGFloat(Calm.wave(lt, 6.5, phase(th))) * 10
            let y = from + (home.y - from) * arr + bob
            return canvas(a, aspect: aspect, at: CGPoint(x: home.x, y: y - h / 2), anchor: .top, height: h)
        case .storm:
            let w = layout.stormWidth * (0.25 + 0.75 * arr)
            return CGRect(x: home.x - w / 2, y: home.y - w / 2, width: w, height: w)
        case .river:
            var at = home
            if let leftAt = motion.gone[th.id], !still {
                let start = layout.river[min(max(0, th.order), layout.river.count - 1)]
                at = layout.onStream(start + (1 - start) * min(1, (t - leftAt) / 5.5))
            } else {
                // It drifts out of the pool's mouth to its mooring, then bobs.
                let from = layout.onStream(0)
                at = CGPoint(x: from.x + (home.x - from.x) * arr, y: from.y + (home.y - from.y) * arr + CGFloat(Calm.wave(lt, 3.8, phase(th))) * 4)
            }
            return canvas(a, aspect: aspect, at: at, anchor: .bottom, width: layout.riverWidth)
        case .idea:
            let at = CGPoint(x: home.x, y: home.y + CGFloat(Calm.wave(lt, 4.4, phase(th))) * 3)
            return canvas(a, aspect: aspect, at: at, anchor: .bottom, height: layout.ideaHeight)
        }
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

    /// The water under a rising lantern: where its light falls (plate pixels).
    func waterUnder(_ th: PoolThing) -> CGPoint {
        let home = layout.home(th)
        return CGPoint(x: home.x, y: min(max(layout.poolCenter.y + 30, home.y + 560), layout.poolCenter.y + 150))
    }

    /// A stable 0 ... 1 from a thing's id, so it keeps its own rhythm.
    func phase(_ th: PoolThing) -> Double { Self.phase(th.id) }
    static func phase(_ s: String) -> Double {
        var h: UInt64 = 1469598103934665603
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Double(h % 10_000) / 10_000
    }

    /// The thing's own box on screen (without its canvas's margins): labels and marks go by it.
    func bounds(_ th: PoolThing) -> CGRect {
        let f = frame(th), d = Self.depth(th.kind)
        if th.kind == .storm {
            let c = CGPoint(x: f.midX, y: f.midY), h = f.width * layout.pool.squash * 1.15
            return stage.rect(CGRect(x: c.x - f.width / 2, y: c.y - h / 2, width: f.width, height: h), d)
        }
        guard let a = art(Self.file(th)), a.size.width > 0 else { return stage.rect(f, d) }
        let k = f.width / a.size.width
        return stage.rect(CGRect(x: f.minX + a.box.minX * k, y: f.minY + a.box.minY * k, width: a.box.width * k, height: a.box.height * k), d)
    }

    /// True when a point on screen is on the thing (where its art is solid).
    func touches(_ th: PoolThing, _ q: CGPoint) -> Bool {
        if motion.gone[th.id] != nil || arrival(th) < 0.5 { return false }
        let b = bounds(th).insetBy(dx: -5, dy: -5)
        guard b.contains(q) else { return false }
        if th.kind == .storm {
            let x = (q.x - b.midX) / (b.width / 2), y = (q.y - b.midY) / (b.height / 2)
            return x * x + y * y <= 1
        }
        guard let a = art(Self.file(th)), a.maskSize > 0 else { return true }
        let r = stage.rect(frame(th), Self.depth(th.kind))
        // A small thing is easy to miss: near its middle counts too.
        if b.width < 70, abs(q.x - b.midX) < b.width * 0.4, abs(q.y - b.midY) < b.height * 0.4 { return true }
        return a.solid(CGPoint(x: (q.x - r.minX) / r.width, y: (q.y - r.minY) / r.height))
    }

    /// The thing at a point on screen, the nearest first.
    func hit(_ q: CGPoint) -> PoolThing? {
        let front: [PoolThing.Kind: Int] = [.lantern: 0, .keeper: 1, .altar: 2, .river: 3, .idea: 4, .tablet: 5, .storm: 6]
        return things.sorted { (front[$0.kind] ?? 9, $0.order) < (front[$1.kind] ?? 9, $1.order) }.first { touches($0, q) }
    }

    // MARK: Drawing

    func draw(_ g: inout GraphicsContext) {
        motion.ease(t, still: still)
        if !still, consulting, let last = motion.ripples.last?.at, t - last > 2.4 {
            motion.ripples.append((layout.dropPoint, t, 4))
        }
        let painted = back(&g)
        water(&g, painted: painted)
        rings(&g)
        stream(&g, painted: painted)
        mist(&g, layout.mist.first)
        for th in things where th.kind == .tablet { standing(&g, th) }
        for th in things where th.kind == .idea { floating(&g, th) }
        for th in things where th.kind == .river { floating(&g, th) }
        boats(&g)
        for th in things where th.kind == .altar { standing(&g, th) }
        keeper(&g)
        for th in things where th.kind == .lantern { lantern(&g, th) }
        beam(&g)
        edges(&g)
        mist(&g, layout.mist.count > 1 ? layout.mist[1] : nil)
        shade(&g)
        marks(&g)
    }

    /// The background painting. False when it is not there: every layer then draws plain shapes.
    private func back(_ g: inout GraphicsContext) -> Bool {
        g.fill(Path(CGRect(origin: .zero, size: stage.size)), with: .color(Color(hex: "#05070B")))
        if let a = art(layout.back.file) {
            var c = g
            if asleep { c.addFilter(.saturation(0.5)); c.addFilter(.brightness(-0.05)) }
            c.draw(a.image, in: stage.rect(layout.backRect, Self.ground))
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

    /// The pool: the painting's own water again, bent by the ripples, with the koi and the storms
    /// under it, the lanterns' light on it and the moon's glints.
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
                koi(&l)
                for th in things where th.kind == .storm { storm(&l, th) }
                for th in things where th.kind == .lantern { reflection(&l, th) }
                moon(&l)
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

    /// Thin bright rings on the surface where the stone fell or a lantern left the water.
    private func rings(_ g: inout GraphicsContext) {
        guard !still else { return }
        var c = g
        c.clip(to: poolPath(Self.ground))
        c.blendMode = .plusLighter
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

    /// The moon on the water: it breathes, glints twinkle, and it flares when the stone's ring reaches it.
    private func moon(_ g: inout GraphicsContext) {
        guard !asleep else { return }
        let m = stage.pt(layout.moonCenter, Self.ground)
        let rx = len(layout.moon.radius[0]), ry = len(layout.moon.radius[1])
        var flare = 0.0
        if !still, let d = motion.dropAt {
            // The ring's ellipse reaches the moonlight's middle after this long.
            let dx = Double(layout.moonCenter.x - layout.dropPoint.x), dy = Double(layout.moonCenter.y - layout.dropPoint.y) / Double(layout.pool.squash)
            let u = t - (d + Self.fall + (dx * dx + dy * dy).squareRoot() / Self.ringSpeed)
            if u > 0, u < 1.2 { flare = sin(Double.pi * u / 1.2) }
        }
        var c = g
        c.blendMode = .screen
        let breath = 0.4 + 0.6 * Calm.breath(lt, 9)
        soft(&c, m, rx * 1.2, ry * 1.2, [Color(hex: "#DCE8FF").opacity(0.10 * breath + 0.45 * flare), .clear])
        for i in 0..<14 {
            let a = Double(i) * 2.399
            let q = CGPoint(x: m.x + CGFloat(cos(a)) * rx * CGFloat(0.15 + Double((i * 37) % 80) / 100),
                            y: m.y + CGFloat(sin(a)) * ry * CGFloat(0.15 + Double((i * 13) % 70) / 100))
            let tw = Calm.breath(lt, 2.5 + Double(i % 5) * 0.7, Double(i) * 0.13)
            c.fill(Path(ellipseIn: CGRect(x: q.x - len(5), y: q.y - len(2), width: len(10), height: len(4))),
                   with: .color(Color(hex: "#F4F8FF").opacity(0.55 * tw)))
        }
    }

    /// Koi under the water: each on its own slow loop. While the Keeper reads they gather under
    /// the moonlight; when the reading comes they scatter.
    private func koi(_ g: inout GraphicsContext) {
        let k = layout.koi
        let c0 = PoolLayout.point(k.center), moon = layout.moonCenter
        var gather = 0.0
        if !still, let from = motion.listenFrom {
            gather = Ink.smooth(0, 1.6, t - from)
            if let came = motion.arrivedAt, came >= from { gather *= 1 - Ink.smooth(0, 1.4, t - came) }
            else if !consulting { gather = 0 }
        }
        let straight = art("sp_koi_straight.png"), bent = art("sp_koi_left.png")
        for i in 0..<max(0, min(k.count, 6)) {
            let period = [52.0, 67, 83, 59, 74, 91][i], ph = [0.1, 0.55, 0.8, 0.3, 0.65, 0.95][i]
            let ax = k.radius[0] * CGFloat([0.85, 0.7, 1.0, 0.6, 0.9, 0.75][i]), ay = k.radius[1] * CGFloat([0.9, 0.7, 0.55, 1.0, 0.8, 0.6][i])
            func at(_ u: Double) -> CGPoint {
                let a = Calm.tau * (u / period + ph)
                let free = CGPoint(x: c0.x + ax * CGFloat(sin(a)), y: c0.y + ay * CGFloat(sin(2 * a)))
                let near = CGPoint(x: moon.x + ax * 0.22 * CGFloat(sin(a * 3)), y: moon.y + ay * 0.3 * CGFloat(sin(a * 6)))
                return CGPoint(x: free.x + (near.x - free.x) * CGFloat(gather), y: free.y + (near.y - free.y) * CGFloat(gather))
            }
            let a = at(lt), b = at(lt + 0.4), c = at(lt + 0.8)
            let h1 = atan2(b.y - a.y, b.x - a.x), h2 = atan2(c.y - b.y, c.x - b.x)
            var turn = Double(h2 - h1)
            if turn > Double.pi { turn -= Calm.tau } else if turn < -Double.pi { turn += Calm.tau }
            let curl = Ink.smooth(0.012, 0.06, abs(turn))
            let q = stage.pt(a, Self.ground)
            var f = g
            f.addFilter(.blur(radius: len(3.5)))
            f.translateBy(x: q.x, y: q.y)
            f.rotate(by: .radians(Double(h1)))
            let L = len(k.length)
            if let straight, curl < 0.98 {
                var s = f
                s.opacity = 0.62 * (1 - curl)
                let w = L * straight.size.width / max(1, straight.box.width), h = w * straight.size.height / straight.size.width
                s.draw(straight.image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
                s.blendMode = .plusLighter
                s.opacity = 0.3 * (1 - curl)
                s.draw(straight.image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
            }
            if let bent, curl > 0.02 {
                var s = f
                s.opacity = 0.62 * curl
                // The bent fish is painted turning clockwise; the other turn is its mirror.
                if turn < 0 { s.scaleBy(x: 1, y: -1) }
                let w = L * 1.2, h = w * bent.size.height / bent.size.width
                s.draw(bent.image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
                s.blendMode = .plusLighter
                s.opacity = 0.3 * curl
                s.draw(bent.image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
            }
            if straight == nil {
                f.fill(Path(ellipseIn: CGRect(x: -L / 2, y: -L * 0.14, width: L, height: L * 0.28)), with: .color(.black.opacity(0.45)))
            }
        }
    }

    private func storm(_ g: inout GraphicsContext, _ th: PoolThing) {
        let arr = arrival(th)
        guard arr > 0.01 else { return }
        let f = frame(th)
        let q = stage.pt(CGPoint(x: f.midX, y: f.midY), Self.ground)
        let w = len(f.width), tilt = layout.pool.squash * 1.15, h = w * tilt
        let ph = phase(th)
        let lit = th.id == hovered || th.id == selected
        let spin = (ph > 0.5 ? 1.0 : -1.0) * (th.variant == "full" ? 0.11 : 0.07)
        var c = g
        c.opacity = min(1, arr * 1.3)
        var k = c
        k.translateBy(x: q.x, y: q.y)
        k.scaleBy(x: 1, y: tilt)
        k.rotate(by: .radians(lt * spin + ph * 6 + (1 - arr) * 3))
        let breathe = 1 + 0.03 * CGFloat(Calm.wave(lt, 6, ph))
        k.scaleBy(x: breathe, y: breathe)
        if let a = art(Self.file(th)) {
            k.opacity = (th.variant == "breaking" ? 0.6 : 0.85) * min(1, arr * 1.3)
            // Under the water it is darker than it was painted; its glow and its lightning are drawn over it.
            k.addFilter(.colorMultiply(Color(red: 0.62, green: 0.68, blue: 0.82)))
            k.addFilter(.blur(radius: len(1.5)))
            k.draw(a.image, in: CGRect(x: -w / 2, y: -w / 2, width: w, height: w))
        } else {
            k.addFilter(.blur(radius: len(14)))
            for i in 0..<3 {
                let ang = Double(i) * 2.1
                k.fill(Path(ellipseIn: CGRect(x: CGFloat(cos(ang)) * w * 0.14 - w * 0.3, y: CGFloat(sin(ang)) * w * 0.14 - w * 0.3, width: w * 0.6, height: w * 0.6)),
                       with: .color(Color(hex: "#0A0F1C").opacity(0.85)))
            }
        }
        // A cold glow that pulses, brighter under the pointer.
        var glow = c
        glow.blendMode = .plusLighter
        let pulse = 0.55 + 0.45 * Calm.breath(lt, 3.6, ph)
        let strength = th.variant == "breaking" ? 0.5 : 1.0
        soft(&glow, q, w * 0.5, h * 0.5, [Color(hex: "#5E8BD6").opacity((lit ? 0.36 : 0.12) * pulse * strength), .clear])
        // Lightning, drawn here: a full storm every few seconds, a forming one seldom and faint, a
        // breaking one never. The same storm flashes at the same moments.
        guard !still, th.variant != "breaking", arr > 0.9 else { return }
        let faint = th.variant == "forming"
        let period = (faint ? 9.0 : 4.0) + ph * (faint ? 5 : 3)
        let clock = t + ph * 17
        let slot = floor(clock / period)
        let at = 0.4 + fract(sin(slot * 12.9898 + ph * 78.233) * 43758.5453) * (period - 1.2)
        var dt = clock - slot * period - at
        // A storm also flashes once when the pointer reaches it (the label says what it is).
        if lit, dt < 0 || dt > 0.32 { dt = fract(t * 0.8) * 1.25 }
        guard dt >= 0, dt < 0.32 else { return }
        let flash = (dt < 0.08 ? 1 : (dt > 0.16 && dt < 0.24 ? 0.7 : 0.15)) * (faint ? 0.45 : 1)
        var bolt = Path()
        var x = q.x - w * 0.16, y = q.y - h * 0.22
        bolt.move(to: CGPoint(x: x, y: y))
        for n in 0..<6 {
            let r = fract(sin((slot + Double(n)) * 7.13 + ph * 3.1) * 9137.7)
            x += w * CGFloat(0.05 + 0.04 * r)
            y += h * CGFloat((n % 2 == 0 ? 0.2 : -0.07) + 0.08 * r)
            bolt.addLine(to: CGPoint(x: x, y: y))
        }
        glow.stroke(bolt, with: .color(Color(hex: "#D8E8FF").opacity(0.6 * flash)), lineWidth: max(1, len(3)))
        soft(&glow, q, w * 0.4, h * 0.4, [Color(hex: "#BFD8FF").opacity(0.34 * flash), .clear])
    }

    private func fract(_ x: Double) -> Double { x - floor(x) }

    /// A rising lantern's warm light on the water under it.
    private func reflection(_ g: inout GraphicsContext, _ th: PoolThing) {
        let arr = arrival(th)
        guard arr > 0.05 else { return }
        let q = stage.pt(waterUnder(th), Self.ground)
        let breath = 0.8 + 0.2 * Calm.breath(lt, 5.5, phase(th))
        let lit = th.id == hovered || th.id == selected
        var c = g
        c.blendMode = .screen
        soft(&c, q, len(170), len(170) * layout.pool.squash, [Color(hex: "#FFC86B").opacity((lit ? 0.3 : 0.17) * breath * arr), .clear])
    }

    private func lantern(_ g: inout GraphicsContext, _ th: PoolThing) {
        let arr = arrival(th)
        guard arr > 0.01 else { return }
        let d = Self.depth(.lantern)
        let r = stage.rect(frame(th), d), b = bounds(th)
        let ph = phase(th)
        let lit = th.id == hovered || th.id == selected
        var c = g
        c.opacity = min(1, arr * 1.5)
        // The halo: warm light that breathes, larger under the pointer.
        var halo = c
        halo.blendMode = .screen
        let breath = 0.82 + 0.18 * Calm.breath(lt, 5.5, ph)
        let hr = max(b.width, b.height) * (lit ? 1.25 : 0.95)
        let mid = CGPoint(x: b.midX, y: b.midY)
        halo.fill(Path(ellipseIn: CGRect(x: mid.x - hr, y: mid.y - hr, width: hr * 2, height: hr * 2)),
                  with: .radialGradient(Gradient(colors: [Color(hex: "#FFC86B").opacity((lit ? 0.42 : 0.26) * breath), Color(hex: "#FFB24A").opacity(0.06), .clear]),
                                        center: mid, startRadius: 0, endRadius: hr))
        // The lantern, swaying from the top of its cord.
        var k = c
        let sway = th.variant == "tall" ? 5.0 : th.variant == "round" ? 4.0 : 3.0
        k.translateBy(x: b.midX, y: b.minY)
        k.rotate(by: .degrees((selected == th.id ? 0.4 : 1) * sway * Calm.wave(lt, 7 + ph * 2, ph)))
        k.translateBy(x: -b.midX, y: -b.minY)
        if let a = art(Self.file(th)) {
            k.draw(a.image, in: r)
            // The candle: its light is never quite still.
            var f = k
            f.blendMode = .plusLighter
            f.opacity = (0.05 + 0.05 * Calm.breath(lt, 1.3, ph) + (lit ? 0.12 : 0)) * min(1, arr * 1.5)
            f.draw(a.image, in: r)
        } else {
            k.fill(Path(roundedRect: b, cornerRadius: b.width * 0.35),
                   with: .linearGradient(Gradient(colors: [Color(hex: "#FFE3A3"), Color(hex: "#E0A043"), Color(hex: "#9A5A1C")]),
                                         startPoint: CGPoint(x: b.midX, y: b.minY), endPoint: CGPoint(x: b.midX, y: b.maxY)))
        }
    }

    /// A soft shadow where something stands on the stone.
    private func shadow(_ g: inout GraphicsContext, _ b: CGRect, strength: Double = 0.5) {
        let w = b.width * 1.15, h = max(6, b.width * 0.16)
        let c = CGPoint(x: b.midX, y: b.maxY - h * 0.25)
        soft(&g, c, w / 2, h / 2, [.black.opacity(strength), .black.opacity(strength * 0.6), .clear])
    }

    /// A piece of stone that stands in the cave: the altar, the tablet.
    private func standing(_ g: inout GraphicsContext, _ th: PoolThing) {
        let r = stage.rect(frame(th), Self.ground), b = bounds(th)
        let lit = th.id == hovered || th.id == selected
        shadow(&g, b)
        if let a = art(Self.file(th)) {
            var c = g
            if asleep { c.addFilter(.saturation(0.6)) }
            c.draw(a.image, in: r)
            if lit {
                c.blendMode = .plusLighter
                c.opacity = 0.22
                c.draw(a.image, in: r)
            }
        } else {
            g.fill(Path(roundedRect: b, cornerRadius: len(12)), with: .color(Color(hex: "#1A2234")))
            g.stroke(Path(roundedRect: b.insetBy(dx: len(10), dy: len(10)), cornerRadius: len(6)), with: .color(p.gold.color(lit ? 0.7 : 0.4)), lineWidth: max(1, len(3)))
        }
    }

    /// What floats: a river lantern on the stream, a Big Idea's lantern in the pool.
    private func floating(_ g: inout GraphicsContext, _ th: PoolThing) {
        let arr = arrival(th)
        guard arr > 0.01 else { return }
        var alpha = min(1, arr * 1.4)
        if let leftAt = motion.gone[th.id] { alpha *= still ? 0 : max(0, min(1, 1 - (t - leftAt - 3.5) / 2)) }
        guard alpha > 0.01 else { return }
        let r = stage.rect(frame(th), Self.ground), b = bounds(th)
        let lit = th.id == hovered || th.id == selected
        afloat(&g, file: Self.file(th), r: r, b: b, alpha: alpha, glow: th.kind == .idea ? th.glow : 1, lit: lit, phase: phase(th))
    }

    private func afloat(_ g: inout GraphicsContext, file: String, r: CGRect, b: CGRect, alpha: Double, glow: Double, lit: Bool, phase ph: Double) {
        var c = g
        c.opacity = alpha
        // Its light on the water around it.
        var halo = c
        halo.blendMode = .screen
        let hr = b.width * (lit ? 1.25 : 0.9)
        let foot = CGPoint(x: b.midX, y: b.maxY - b.height * 0.2)
        soft(&halo, foot, hr, hr * 0.42, [Color(hex: "#FFC86B").opacity((lit ? 0.42 : 0.24) * (0.3 + 0.7 * glow)), .clear])
        var k = c
        k.translateBy(x: b.midX, y: b.maxY)
        k.rotate(by: .degrees(2.5 * Calm.wave(lt, 3.8, ph)))
        k.translateBy(x: -b.midX, y: -b.maxY)
        if let a = art(file) {
            // A Big Idea's lantern is dim until its quests get done.
            if glow < 1 { k.addFilter(.colorMultiply(Color(white: 0.5 + 0.5 * glow))) }
            k.draw(a.image, in: r)
            if glow > 0.02 || lit {
                var f = k
                f.blendMode = .plusLighter
                f.opacity = alpha * ((glow < 1 ? 0.25 * glow : 0.05 + 0.05 * Calm.breath(lt, 1.1, ph)) + (lit ? 0.15 : 0))
                f.draw(a.image, in: r)
            }
        } else {
            k.fill(Path(ellipseIn: CGRect(x: b.minX, y: b.midY, width: b.width, height: b.height * 0.5)), with: .color(Color(hex: "#5A3A16")))
            k.fill(Path(ellipseIn: CGRect(x: b.midX - b.width * 0.2, y: b.minY, width: b.width * 0.4, height: b.height * 0.7)),
                   with: .color(Color(hex: "#E8B45A").opacity(0.5 + 0.5 * glow)))
        }
    }

    /// Paper boats released from the altar: from the Big Idea's mooring to the pool's mouth, then
    /// down the stream and out of sight.
    private func boats(_ g: inout GraphicsContext) {
        guard !still else { return }
        let a = art("sp_river_boat.png")
        for f in motion.floats {
            for i in 0..<min(f.count, 8) {
                let u = (t - f.at - Double(i) * 0.8) / 7.5
                guard u > 0, u < 1 else { continue }
                let mouth = layout.onStream(0)
                let at: CGPoint
                if u < 0.25 {
                    let k = CGFloat(Ink.smooth(0, 0.25, u))
                    at = CGPoint(x: f.from.x + (mouth.x - f.from.x) * k, y: f.from.y + (mouth.y - f.from.y) * k)
                } else {
                    at = layout.onStream((u - 0.25) / 0.75)
                }
                let fr = canvas(a, aspect: 1.5, at: at, anchor: .bottom, width: layout.riverWidth * 0.95)
                let r = stage.rect(fr, Self.ground)
                var b = r
                if let a, a.size.width > 0 {
                    let k = fr.width / a.size.width
                    b = stage.rect(CGRect(x: fr.minX + a.box.minX * k, y: fr.minY + a.box.minY * k, width: a.box.width * k, height: a.box.height * k), Self.ground)
                }
                let alpha = u < 0.08 ? u / 0.08 : u > 0.82 ? (1 - u) / 0.18 : 1
                afloat(&g, file: "sp_river_boat.png", r: r, b: b, alpha: alpha, glow: 1, lit: false, phase: Double(i) * 0.17)
            }
        }
    }

    /// The stream: faint streaks of light moving down it.
    private func stream(_ g: inout GraphicsContext, painted: Bool) {
        var path = Path()
        for i in 0...30 {
            let q = stage.pt(layout.onStream(Double(i) / 30), Self.ground)
            if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        if !painted {
            g.stroke(path, with: .color(Color(hex: "#1A2234")), style: StrokeStyle(lineWidth: len(layout.stream.width[1]), lineCap: .round))
            g.stroke(path, with: .color(Color(hex: "#070C16")), style: StrokeStyle(lineWidth: len(layout.stream.width[0]), lineCap: .round))
        }
        guard !still else { return }
        var c = g
        c.blendMode = .screen
        for (k, off) in [(0, -34.0), (1, 6.0), (2, 44.0)] {
            c.stroke(path.offsetBy(dx: len(CGFloat(off)), dy: 0),
                     with: .color(Color(hex: "#9CC0F0").opacity(0.13 - Double(k) * 0.025)),
                     style: StrokeStyle(lineWidth: max(1, len(5)), lineCap: .round, dash: [len(46), len(120)],
                                        dashPhase: -len(CGFloat(Calm.wrap(t, turns: 400) * (60 + Double(k) * 15)))))
        }
    }

    /// The Keeper: she breathes; her hands hold the stone, or are empty while it is in the water.
    private func keeper(_ g: inout GraphicsContext) {
        guard let th = things.first(where: { $0.kind == .keeper }) else { return }
        let f = frame(th)
        let r = stage.rect(f, Self.ground), b = bounds(th)
        let lit = th.id == hovered || th.id == selected
        shadow(&g, CGRect(x: b.minX + b.width * 0.08, y: b.minY, width: b.width * 0.7, height: b.height), strength: 0.55)
        // 0: the stone is in her hands. 1: her hands are empty.
        var empty = 0.0
        if !still, let d = motion.dropAt {
            empty = Ink.smooth(0, 0.12, t - d)
            if let back = motion.stoneBackAt { empty *= 1 - Ink.smooth(0, 0.6, t - back) }
        }
        var c = g
        if asleep { c.addFilter(.saturation(0.55)); c.addFilter(.brightness(-0.06)) }
        let breathe = 1 + 0.005 * CGFloat(Calm.wave(lt, 5))
        c.translateBy(x: b.midX, y: b.maxY)
        c.scaleBy(x: 1, y: breathe)
        c.translateBy(x: -b.midX, y: -b.maxY)
        let holding = art("sp_keeper.png"), open = art("sp_keeper_open.png")
        if let holding {
            if let open, empty > 0.99 {
                c.draw(open.image, in: r)
            } else {
                c.draw(holding.image, in: r)
                if let open, empty > 0.01 { var o = c; o.opacity = empty; o.draw(open.image, in: r) }
            }
            if lit && !asleep {
                // The moonlight on her hood and shoulders grows.
                var h = c
                h.blendMode = .plusLighter
                h.opacity = 0.22
                h.draw((empty > 0.5 ? open ?? holding : holding).image, in: r)
            }
        } else {
            var cloak = Path()
            cloak.move(to: CGPoint(x: b.minX + b.width * 0.1, y: b.maxY))
            cloak.addQuadCurve(to: CGPoint(x: b.minX + b.width * 0.5, y: b.minY + b.height * 0.08), control: CGPoint(x: b.minX + b.width * 0.15, y: b.minY + b.height * 0.3))
            cloak.addQuadCurve(to: CGPoint(x: b.minX + b.width * 0.85, y: b.maxY), control: CGPoint(x: b.minX + b.width * 0.8, y: b.minY + b.height * 0.5))
            cloak.closeSubpath()
            c.fill(cloak, with: .color(Color(hex: "#1C2A44")))
            c.stroke(cloak, with: .color(p.gold.color(0.45)), lineWidth: max(1, len(3)))
        }
        stone(&g, keeper: f, holding: holding)
    }

    /// Where the stone is in her hands (plate pixels).
    func hands(keeper f: CGRect, holding: PoolArt.Art?) -> CGPoint {
        guard let a = holding, let st = a.stone, a.size.width > 0 else { return CGPoint(x: f.maxX - f.width * 0.1, y: f.minY + f.height * 0.36) }
        let k = f.width / a.size.width
        return CGPoint(x: f.minX + st.midX * k, y: f.minY + st.midY * k)
    }

    /// The stone falling from her hands to the water, and the splash.
    private func stone(_ g: inout GraphicsContext, keeper f: CGRect, holding: PoolArt.Art?) {
        guard !still, let d = motion.dropAt else { return }
        let u = t - d
        let from = hands(keeper: f, holding: holding), to = layout.dropPoint
        if u >= 0, u < Self.fall {
            let k = CGFloat(u / Self.fall)
            let pos = CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k * k)
            let q = stage.pt(pos, Self.ground)
            let w = len(layout.keeper.height * 0.17)
            var c = g
            c.translateBy(x: q.x, y: q.y)
            c.rotate(by: .degrees(Double(k) * 50))
            if let a = art("sp_stone.png") {
                let h = w * a.size.height / a.size.width
                c.draw(a.image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
            } else {
                c.fill(Path(ellipseIn: CGRect(x: -w / 2, y: -w * 0.3, width: w, height: w * 0.6)), with: .color(Color(hex: "#E6ECF5")))
            }
        } else if u >= Self.fall, u < Self.fall + 0.9 {
            // The splash: a crown of drops that rise and fall back.
            let k = (u - Self.fall) / 0.9
            let q = stage.pt(to, Self.ground)
            var c = g
            c.blendMode = .plusLighter
            for i in 0..<14 {
                let ang = Double(i) / 14 * Calm.tau + 0.3
                let dist = len(CGFloat(18 + 80 * k))
                let x = q.x + CGFloat(cos(ang)) * dist
                let y = q.y + CGFloat(sin(ang)) * dist * layout.pool.squash - len(CGFloat((70 + Double(i % 3) * 25) * sin(Double.pi * k)))
                let sz = len(CGFloat(4 + i % 3))
                c.fill(Path(ellipseIn: CGRect(x: x - sz, y: y - sz, width: sz * 2, height: sz * 2)), with: .color(Color(hex: "#DCE8FF").opacity(0.75 * (1 - k))))
            }
            let cr = len(CGFloat(30 + 60 * k))
            soft(&c, q, cr, cr * 0.4, [Color(hex: "#DCE8FF").opacity(0.5 * (1 - k)), .clear])
        }
    }

    /// The moonbeam breathing over the painted one, and dust rising in it.
    private func beam(_ g: inout GraphicsContext) {
        let quad = layout.beam.map(PoolLayout.point)
        let d: CGFloat = 0.3
        var level = (asleep ? 0.25 : 1) * (0.55 + 0.45 * Calm.breath(lt, 11))
        if consulting, !still { level += 0.5 * Calm.breath(t, 1.6) }
        var c = g
        c.blendMode = .screen
        // Soft light along the beam's middle line (no hard edges over the painting's own beam).
        for i in 0..<5 {
            let f = CGFloat(i) / 4
            let l = CGPoint(x: quad[0].x + (quad[3].x - quad[0].x) * f, y: quad[0].y + (quad[3].y - quad[0].y) * f)
            let r = CGPoint(x: quad[1].x + (quad[2].x - quad[1].x) * f, y: quad[1].y + (quad[2].y - quad[1].y) * f)
            let m = stage.pt(CGPoint(x: (l.x + r.x) / 2, y: (l.y + r.y) / 2), d)
            let w = len((r.x - l.x) * 0.75), h = len((quad[3].y - quad[0].y) * 0.2)
            soft(&c, m, w, h, [Color(hex: "#CFE0FF").opacity(0.06 * level), .clear])
        }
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
            let r = stage.rect(f, 1)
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
        let thick = m.density * (consulting && m.depth < 0.5 ? 1.5 : 1)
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

    /// A gold ring under the open thing, and the pointed thing's name beside it.
    private func marks(_ g: inout GraphicsContext) {
        if let id = selected, let th = things.first(where: { $0.id == id }), motion.gone[id] == nil {
            let b = bounds(th)
            var w = max(b.width * 1.1, 40), h = max(10, w * 0.2)
            var c = CGPoint(x: b.midX, y: b.maxY - h * 0.15)
            if th.kind == .storm {
                c = CGPoint(x: b.midX, y: b.midY); h = b.height * 1.12; w = b.width * 1.12
            } else if th.kind == .lantern {
                c = stage.pt(waterUnder(th), Self.ground); w = len(210); h = w * layout.pool.squash
            }
            g.stroke(Path(ellipseIn: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)), with: .color(p.gold.color(0.75)), lineWidth: 1.4)
        }
        guard let id = hovered, let th = things.first(where: { $0.id == id }), let label = labels[id], !label.isEmpty else { return }
        let b = bounds(th)
        if id != selected {
            g.stroke(Path(roundedRect: b.insetBy(dx: -7, dy: -7), cornerRadius: 5), with: .color(p.gold.color(0.45)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
        let resolved = g.resolve(Text(label).font(.body(13, .semibold)).foregroundStyle(p.ivory.color))
        let sz = resolved.measure(in: CGSize(width: 360, height: 80))
        var x = b.midX, y = b.minY - 16
        if y - sz.height - 10 < 6 { y = b.maxY + sz.height + 22 }
        x = min(max(x, sz.width / 2 + 16), stage.size.width - sz.width / 2 - 16)
        let bg = CGRect(x: x - sz.width / 2 - 10, y: y - sz.height - 6, width: sz.width + 20, height: sz.height + 10)
        g.fill(Path(roundedRect: bg, cornerRadius: 4), with: .color(Color(hex: "#05080F").opacity(0.86)))
        g.stroke(Path(roundedRect: bg, cornerRadius: 4), with: .color(p.gold.color(0.45)), lineWidth: 1)
        g.draw(resolved, in: bg.insetBy(dx: 10, dy: 5))
    }
}
