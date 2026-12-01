// The Still Pool's stage (docs/STILL_POOL.md, sections 1 and 3.4): where everything sits, and how
// the painting fits a window. Places are plate pixels: the 16:9 painting is 3840 x 2160, and the
// wider background reaches past it on both sides. They come from StillPool/scene.json, measured on
// the real painting; without that file, from the same numbers kept here.

import ArenaCore
import SwiftUI

struct PoolLayout: Decodable {
    struct Back: Decodable { var file: String; var rect: [CGFloat] }
    struct Moon: Decodable { var center: [CGFloat]; var radius: [CGFloat] }
    struct Pool: Decodable { var center: [CGFloat]; var squash: CGFloat; var outline: [[CGFloat]] }
    struct Stream: Decodable { var path: [[CGFloat]]; var width: [CGFloat] }
    /// The Keeper: her foot, her height, and where her head and her face are on her (each axis 0 ... 1).
    struct Keeper: Decodable { var foot: [CGFloat]; var height: CGFloat; var head: [CGFloat]; var face: [CGFloat] }
    /// The Iron Saint: her foot (the bottom of her base), her height with the base, the share of
    /// it under the water, and where her eyes, her bead, her halo's middle and her palms are on her (each axis 0 ... 1).
    struct Saint: Decodable { var foot: [CGFloat]; var height: CGFloat; var sink: CGFloat; var eyes: [CGFloat]; var bead: [CGFloat]; var halo: [CGFloat]; var hands: [[CGFloat]] }
    struct Ring: Decodable { var center: [CGFloat]; var radius: [CGFloat] }
    struct Koi: Decodable { var center: [CGFloat]; var radius: [CGFloat]; var count: Int; var length: CGFloat; var keepOut: Ring }
    struct Edge: Decodable { var x: CGFloat; var height: CGFloat }
    struct Mist: Decodable { var y: [CGFloat]; var x: [CGFloat]; var density: Double; var speed: Double; var depth: CGFloat }

    var plate: [CGFloat]
    var back: Back
    var focus: [CGFloat]
    var cardEdgeX: CGFloat
    var minLeft: CGFloat
    /// The plate x that stays in view on the left, however narrow the window (the pool's left rim).
    var keepLeft: CGFloat
    var crack: [CGFloat]
    var beam: [[CGFloat]]
    /// The beam as the background was painted (it fell to the pool's middle): the scene dims it, since
    /// the light now falls on the Keeper.
    var paintedBeam: [[CGFloat]]?
    var moon: Moon
    var pool: Pool
    var stream: Stream
    var saint: Saint
    var keeper: Keeper
    /// Where the lit lanterns hang, and where they rest unlit on the pool's rim.
    var lanterns: [[CGFloat]]
    var lanternRest: [[CGFloat]]
    var lanternHeights: [String: CGFloat]
    var lotus: [[CGFloat]]
    var lotusWidth: CGFloat
    var koi: Koi
    var column: Edge
    var stump: Edge
    var mist: [Mist]

    /// The numbers of apple/Art/StillPool/scene.json, for when the file is not in the app.
    static let fallback = #"""
    {"version":3,"plate":[3840,2160],"back":{"file":"sp_back.jpg","rect":[-653,0,5142,2160]},"focus":[1500,1300],"card_edge_x":2420,"min_left":430,"keep_left":480,"crack":[1810,50],"beam":[[1715,63],[1937,160],[860,1560],[520,1420]],"painted_beam":[[1720,140],[1910,140],[1700,1300],[1150,1300]],"moon":{"center":[1418,1336],"radius":[250,74]},"pool":{"center":[1440,1415],"squash":0.3,"outline":[[600,1340],[650,1290],[720,1262],[870,1288],[885,1222],[1060,1214],[1300,1196],[1560,1188],[1800,1198],[1960,1216],[2110,1222],[2240,1275],[2282,1340],[2265,1402],[2180,1452],[2100,1497],[2098,1562],[2000,1598],[1800,1606],[1620,1632],[1320,1642],[1100,1620],[940,1542],[760,1460],[612,1394]]},"stream":{"path":[[1985,1590],[2080,1700],[2230,1810],[2310,1930],[2370,2050],[2430,2180]],"width":[190,330]},"saint":{"foot":[1472,1854],"height":1680,"sink":0.27,"eyes":[0.49,0.165],"bead":[0.565,0.018],"halo":[0.6,0.1],"hands":[[0.08,0.485],[0.63,0.53]]},"keeper":{"foot":[700,1552],"height":370,"head":[0.55,0.1],"face":[0.66,0.085]},"lanterns":[[1010,660],[2050,560],[2260,930]],"lantern_rest":[[1000,1238],[2190,1296],[2300,1490]],"lantern_heights":{"round":150,"tall":185,"small":105},"lotus":[[1150,1606],[1800,1612],[2110,1378]],"lotus_width":120,"koi":{"center":[1472,1420],"radius":[570,140],"count":3,"length":190,"keep_out":{"center":[1472,1410],"radius":[290,80]}},"column":{"x":60,"height":2330},"stump":{"x":3500,"height":1190},"mist":[{"y":[1150,1460],"x":[500,2400],"density":0.08,"speed":12,"depth":0.2},{"y":[1820,2160],"x":[-653,4489],"density":0.1,"speed":-18,"depth":0.8}]}
    """#

    static let shared: PoolLayout = {
        if let url = PoolArt.url("scene", "json"), let data = try? Data(contentsOf: url),
           let read = try? JSONDecoder.snake.decode(PoolLayout.self, from: data), read.usable {
            return read
        }
        // The shots check that the fallback decodes (Snapshots, step 8).
        return try! JSONDecoder.snake.decode(PoolLayout.self, from: Data(fallback.utf8))
    }()

    /// Enough points everywhere the scene reads two numbers or a path.
    var usable: Bool {
        func pair(_ v: [CGFloat]) -> Bool { v.count >= 2 }
        return pair(plate) && plate[1] > 0 && back.rect.count == 4 && pair(focus) && pair(crack) && beam.count == 4 && beam.allSatisfy(pair)
            && pair(moon.center) && pair(moon.radius) && pair(pool.center) && pool.outline.count >= 3 && pool.outline.allSatisfy(pair)
            && stream.path.count >= 2 && stream.path.allSatisfy(pair) && pair(stream.width) && pair(keeper.foot)
            && pair(saint.foot) && pair(saint.eyes) && pair(saint.bead) && pair(saint.halo) && pair(keeper.head) && pair(keeper.face) && saint.hands.count == 2 && saint.hands.allSatisfy(pair)
            && !lanterns.isEmpty && lanterns.allSatisfy(pair) && lanternRest.count == lanterns.count && lanternRest.allSatisfy(pair)
            && !lotus.isEmpty && lotus.allSatisfy(pair) && pair(koi.center) && pair(koi.radius) && pair(koi.keepOut.center) && pair(koi.keepOut.radius)
            && mist.allSatisfy { pair($0.x) && pair($0.y) }
    }

    static func point(_ v: [CGFloat]) -> CGPoint { CGPoint(x: v[0], y: v[1]) }
    var plateSize: CGSize { CGSize(width: plate[0], height: plate[1]) }
    var backRect: CGRect { CGRect(x: back.rect[0], y: back.rect[1], width: back.rect[2], height: back.rect[3]) }
    var moonCenter: CGPoint { Self.point(moon.center) }
    var poolCenter: CGPoint { Self.point(pool.center) }
    /// Where the Saint meets the water (plate pixels): the middle of her water line.
    var waterLine: CGPoint { CGPoint(x: saint.foot[0], y: saint.foot[1] - saint.height * saint.sink) }
    var places: StillPool.Places { StillPool.Places(lanterns: lanterns.count, koi: koi.count, lotus: lotus.count) }

    /// The pool's water, as a closed path through its outline (plate pixels).
    var poolOutline: [CGPoint] { pool.outline.map(Self.point) }

    /// A point on the stream at `u` (0 the pool's mouth ... 1 past the bottom edge), along its smooth path.
    func onStream(_ u: Double) -> CGPoint {
        let pts = stream.path.map(Self.point), n = pts.count - 1
        let x = max(0, min(1, u)) * Double(n)
        let i = min(n - 1, Int(x)), f = CGFloat(x - Double(i))
        let p0 = pts[max(0, i - 1)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[min(n, i + 2)]
        func cr(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
            let f2 = f * f, f3 = f2 * f
            return 0.5 * ((2 * b) + (-a + c) * f + (2 * a - 5 * b + 4 * c - d) * f2 + (-a + 3 * b - 3 * c + d) * f3)
        }
        return CGPoint(x: cr(p0.x, p1.x, p2.x, p3.x), y: cr(p0.y, p1.y, p2.y, p3.y))
    }

    /// The stream's width at `u`.
    func streamWidth(_ u: Double) -> CGFloat { stream.width[0] + (stream.width[1] - stream.width[0]) * CGFloat(max(0, min(1, u))) }

    /// Where a thing rests (plate pixels): a lit lantern's middle, a lotus's water line, a figure's foot.
    func home(_ thing: PoolThing) -> CGPoint {
        func at(_ list: [[CGFloat]], _ i: Int) -> CGPoint { Self.point(list[min(max(0, i), list.count - 1)]) }
        switch thing.kind {
        case .lantern: return at(lanterns, thing.order)
        case .lotus: return at(lotus, thing.order)
        case .koi: return Self.point(koi.center)
        case .keeper: return Self.point(keeper.foot)
        case .saint: return Self.point(saint.foot)
        }
    }
}

/// The painting fitted to a window: it always fills the height, and the view slides sideways.
struct PoolStage {
    let layout: PoolLayout
    let size: CGSize
    /// The plate x at the window's left edge.
    var left: CGFloat
    /// How far the scene is moved up, in points (a card from the bottom on a narrow window).
    var lift: CGFloat = 0
    /// The pointer from the window's middle, each axis -1 ... 1, eased.
    var parallax: CGPoint = .zero

    /// A little more than the window's height, so parallax never shows the painting's top or bottom edge.
    var s: CGFloat { size.height / layout.plateSize.height * 1.02 }
    var oy: CGFloat { (size.height - layout.plateSize.height * s) / 2 - lift }

    /// A plate point on the screen, for a layer at `depth` (0: fixed to the painting ... 1: the nearest).
    func pt(_ q: CGPoint, _ depth: CGFloat) -> CGPoint {
        CGPoint(x: (q.x - left) * s + parallax.x * size.width * 0.018 * depth,
                y: oy + q.y * s + parallax.y * size.height * 0.008 * depth)
    }
    func rect(_ r: CGRect, _ depth: CGFloat) -> CGRect {
        let o = pt(r.origin, depth)
        return CGRect(x: o.x, y: o.y, width: r.width * s, height: r.height * s)
    }
    func len(_ v: CGFloat) -> CGFloat { v * s }

    /// Where the view rests: the focus point a little left of the middle, never past the background's edges.
    static func restLeft(_ layout: PoolLayout, _ size: CGSize) -> CGFloat {
        let s = size.height / layout.plateSize.height * 1.02
        // On a narrow window the Keeper stays in view: she is how a reading starts.
        return clamp(min(layout.focus[0] - 0.46 * size.width / s, layout.keepLeft), layout, size)
    }

    /// Where the view slides to while a card of `cardWidth` points is open on the right: the pool
    /// and the stream stay clear of the card when the window allows it.
    static func cardLeft(_ layout: PoolLayout, _ size: CGSize, cardWidth: CGFloat) -> CGFloat {
        let s = size.height / layout.plateSize.height * 1.02
        let rest = restLeft(layout, size)
        let wanted = layout.cardEdgeX - (size.width - cardWidth - 40) / s
        return clamp(min(max(rest, wanted), max(rest, layout.minLeft)), layout, size)
    }

    private static func clamp(_ left: CGFloat, _ layout: PoolLayout, _ size: CGSize) -> CGFloat {
        let s = size.height / layout.plateSize.height * 1.02
        let back = layout.backRect, visible = size.width / s
        // A window wider than the background: the painting sits in the middle, the sides are dark.
        if visible >= back.width { return back.minX - (visible - back.width) / 2 }
        return min(max(left, back.minX), back.maxX - visible)
    }
}

extension JSONDecoder {
    /// Reads snake_case keys into camelCase names.
    static var snake: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }
}
