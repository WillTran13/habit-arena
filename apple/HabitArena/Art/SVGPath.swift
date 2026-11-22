// A small SVG path reader, so the art keeps the exact shapes of static/js/art.js and gem.js
// (plan section 7, Art). Supports M L H V C S Q Z and circular A, absolute and relative.

import SwiftUI

enum SVGPath {
    private static var cache: [String: Path] = [:]
    private static let lock = NSLock()

    static func path(_ d: String) -> Path {
        lock.lock(); defer { lock.unlock() }
        if let p = cache[d] { return p }
        let p = parse(d)
        cache[d] = p
        return p
    }

    private static func parse(_ d: String) -> Path {
        var path = Path()
        var tokens: [String] = []
        var cur = ""
        func flush() { if !cur.isEmpty { tokens.append(cur); cur = "" } }
        let chars = Array(d)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isLetter && c != "e" && c != "E" { flush(); tokens.append(String(c)) }
            else if c == "," || c == " " || c == "\n" || c == "\t" { flush() }
            else if c == "-" && !cur.isEmpty && !(cur.last == "e" || cur.last == "E") { flush(); cur = "-" }
            else if c == "." && cur.contains(".") && !(cur.contains("e") || cur.contains("E")) { flush(); cur = "." }
            else { cur.append(c) }
            i += 1
        }
        flush()

        var k = 0
        var cmd: Character = "M"
        var p = CGPoint.zero, start = CGPoint.zero, lastCtrl: CGPoint? = nil, lastQuad: CGPoint? = nil
        func num() -> CGFloat {
            guard k < tokens.count, let v = Double(tokens[k]) else { k += 1; return 0 }
            k += 1
            return CGFloat(v)
        }
        func hasNum() -> Bool { k < tokens.count && Double(tokens[k]) != nil }
        while k < tokens.count {
            if let ch = tokens[k].first, tokens[k].count == 1, ch.isLetter { cmd = ch; k += 1 }
            let rel = cmd.isLowercase
            let base = rel ? p : .zero
            let up = cmd.uppercased()
            if up != "Q" && up != "T" { lastQuad = nil }
            switch up {
            case "M":
                let pt = CGPoint(x: base.x + num(), y: base.y + num())
                path.move(to: pt); p = pt; start = pt; lastCtrl = nil
                cmd = rel ? "l" : "L"
            case "L":
                let pt = CGPoint(x: base.x + num(), y: base.y + num())
                path.addLine(to: pt); p = pt; lastCtrl = nil
            case "H":
                let x = (rel ? p.x : 0) + num()
                p = CGPoint(x: x, y: p.y); path.addLine(to: p); lastCtrl = nil
            case "V":
                let y = (rel ? p.y : 0) + num()
                p = CGPoint(x: p.x, y: y); path.addLine(to: p); lastCtrl = nil
            case "C":
                let c1 = CGPoint(x: base.x + num(), y: base.y + num())
                let c2 = CGPoint(x: base.x + num(), y: base.y + num())
                let pt = CGPoint(x: base.x + num(), y: base.y + num())
                path.addCurve(to: pt, control1: c1, control2: c2); p = pt; lastCtrl = c2
            case "S":
                let c1 = lastCtrl.map { CGPoint(x: 2 * p.x - $0.x, y: 2 * p.y - $0.y) } ?? p
                let c2 = CGPoint(x: base.x + num(), y: base.y + num())
                let pt = CGPoint(x: base.x + num(), y: base.y + num())
                path.addCurve(to: pt, control1: c1, control2: c2); p = pt; lastCtrl = c2
            case "Q":
                let c1 = CGPoint(x: base.x + num(), y: base.y + num())
                let pt = CGPoint(x: base.x + num(), y: base.y + num())
                path.addQuadCurve(to: pt, control: c1); p = pt; lastCtrl = nil; lastQuad = c1
            case "T":
                // A smooth quadratic: the control point mirrors the last one.
                let c1 = lastQuad.map { CGPoint(x: 2 * p.x - $0.x, y: 2 * p.y - $0.y) } ?? p
                let pt = CGPoint(x: base.x + num(), y: base.y + num())
                path.addQuadCurve(to: pt, control: c1); p = pt; lastCtrl = nil; lastQuad = c1
            case "A":
                let rx = num(), ry = num(), phi = num()
                let large = num() != 0, sweep = num() != 0
                let pt = CGPoint(x: base.x + num(), y: base.y + num())
                if abs(rx - ry) < 0.0001 && phi == 0 {
                    arc(&path, from: p, to: pt, r: rx, large: large, sweep: sweep)
                } else {
                    ellipseArc(&path, from: p, to: pt, rx: rx, ry: ry, phi: phi, large: large, sweep: sweep)
                }
                p = pt; lastCtrl = nil
            case "Z":
                path.closeSubpath(); p = start; lastCtrl = nil
                if !hasNum() { continue }
            default:
                k += 1
            }
            if k < tokens.count, !hasNum(), let ch = tokens[k].first, !ch.isLetter { k += 1 }
        }
        return path
    }

    /// An SVG arc with two radii (and a rotation), from the endpoint form to the center form
    /// (SVG 1.1, appendix F.6.5), drawn as cubic curves of at most a quarter turn each.
    private static func ellipseArc(_ path: inout Path, from p1: CGPoint, to p2: CGPoint, rx rxIn: CGFloat, ry ryIn: CGFloat,
                                   phi phiDeg: CGFloat, large: Bool, sweep: Bool) {
        var rx = abs(rxIn), ry = abs(ryIn)
        if rx == 0 || ry == 0 { path.addLine(to: p2); return }
        let phi = phiDeg * .pi / 180
        let cosP = cos(phi), sinP = sin(phi)
        let dx = (p1.x - p2.x) / 2, dy = (p1.y - p2.y) / 2
        let x1 = cosP * dx + sinP * dy, y1 = -sinP * dx + cosP * dy
        let lam = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lam > 1 { let k = sqrt(lam); rx *= k; ry *= k }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var coef = den == 0 ? 0 : sqrt(max(0, num / den))
        if large == sweep { coef = -coef }
        let cxp = coef * (rx * y1 / ry), cyp = -coef * (ry * x1 / rx)
        let cx = cosP * cxp - sinP * cyp + (p1.x + p2.x) / 2
        let cy = sinP * cxp + cosP * cyp + (p1.y + p2.y) / 2
        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat { atan2(ux * vy - uy * vx, ux * vx + uy * vy) }
        let ux = (x1 - cxp) / rx, uy = (y1 - cyp) / ry, vx = (-x1 - cxp) / rx, vy = (-y1 - cyp) / ry
        let theta = angle(1, 0, ux, uy)
        var delta = angle(ux, uy, vx, vy)
        if !sweep && delta > 0 { delta -= 2 * .pi } else if sweep && delta < 0 { delta += 2 * .pi }
        let n = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / CGFloat(n)
        let t = 4.0 / 3.0 * tan(step / 4)
        func map(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: cosP * x * rx - sinP * y * ry + cx, y: sinP * x * rx + cosP * y * ry + cy)
        }
        var a = theta
        for _ in 0..<n {
            let b = a + step
            let c1 = map(cos(a) - t * sin(a), sin(a) + t * cos(a))
            let c2 = map(cos(b) + t * sin(b), sin(b) - t * cos(b))
            path.addCurve(to: map(cos(b), sin(b)), control1: c1, control2: c2)
            a = b
        }
    }

    /// An SVG arc with equal radii, drawn as a circle arc (endpoint to center form).
    private static func arc(_ path: inout Path, from a: CGPoint, to b: CGPoint, r rIn: CGFloat, large: Bool, sweep: Bool) {
        let dx = (a.x - b.x) / 2, dy = (a.y - b.y) / 2
        let d2 = dx * dx + dy * dy
        guard d2 > 0 else { return }
        var r = abs(rIn)
        if r * r < d2 { r = sqrt(d2) }
        let factor = sqrt(max(0, (r * r - d2) / d2)) * (large == sweep ? -1 : 1)
        let cx = (a.x + b.x) / 2 + factor * (-dy) * -1
        let cy = (a.y + b.y) / 2 + factor * dx * -1
        // Center from the standard formula (x1' = dx, y1' = dy with phi = 0).
        let center = CGPoint(x: cx, y: cy)
        let start = atan2(a.y - center.y, a.x - center.x)
        let end = atan2(b.y - center.y, b.x - center.x)
        // In SVG's y-down space, sweep = 1 means increasing angle; SwiftUI's addArc with
        // clockwise: false draws increasing angles in a y-down context too.
        path.addArc(center: center, radius: r, startAngle: .radians(start), endAngle: .radians(end), clockwise: !sweep)
    }
}

extension Path {
    /// The path moved and scaled about a point (SVG translate(cx cy) scale(s) translate(-cx -cy)).
    func scaled(_ s: CGFloat, about c: CGPoint) -> Path {
        applying(CGAffineTransform(translationX: c.x, y: c.y).scaledBy(x: s, y: s).translatedBy(x: -c.x, y: -c.y))
    }
    func rotated(_ degrees: CGFloat, about c: CGPoint) -> Path {
        applying(CGAffineTransform(translationX: c.x, y: c.y).rotated(by: degrees * .pi / 180).translatedBy(x: -c.x, y: -c.y))
    }
}

/// SVG gradients use the shape's own box by default (objectBoundingBox).
func boxLinear(_ stops: [Gradient.Stop], _ path: Path, x1: CGFloat = 0, y1: CGFloat = 0, x2: CGFloat = 0, y2: CGFloat = 1) -> GraphicsContext.Shading {
    let b = path.boundingRect
    return .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: b.minX + x1 * b.width, y: b.minY + y1 * b.height),
                           endPoint: CGPoint(x: b.minX + x2 * b.width, y: b.minY + y2 * b.height))
}

func boxRadial(_ stops: [Gradient.Stop], _ path: Path, cx: CGFloat = 0.5, cy: CGFloat = 0.5, r: CGFloat = 0.5) -> GraphicsContext.Shading {
    let b = path.boundingRect
    return .radialGradient(Gradient(stops: stops), center: CGPoint(x: b.minX + cx * b.width, y: b.minY + cy * b.height),
                           startRadius: 0, endRadius: r * max(b.width, b.height))
}
