// Colors as the web app writes them ("#C8AA6E"), and the color math from static/js/theme.js
// (mix, contrast, readable) and static/js/art.js (the OKLab magic palette).

import SwiftUI

struct RGB: Equatable {
    var r: Double, g: Double, b: Double   // 0...255

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    init(hex: String) {
        let h = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        let v = UInt32(h.prefix(6), radix: 16) ?? 0xC8AA6E
        r = Double((v >> 16) & 0xFF); g = Double((v >> 8) & 0xFF); b = Double(v & 0xFF)
    }

    var hex: String {
        String(format: "#%02X%02X%02X", Int(max(0, min(255, r.rounded()))), Int(max(0, min(255, g.rounded()))),
               Int(max(0, min(255, b.rounded()))))
    }
    var color: Color { Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: 1) }
    func color(_ opacity: Double) -> Color { Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: opacity) }

    /// mix(a, b, t) in theme.js: a straight line in sRGB, rounded to whole channels.
    func mix(_ o: RGB, _ t: Double) -> RGB {
        RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t).rounded
    }
    var rounded: RGB { RGB(max(0, min(255, r.rounded())), max(0, min(255, g.rounded())), max(0, min(255, b.rounded()))) }

    var luminance: Double {
        func lin(_ v: Double) -> Double { let x = v / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
    func contrast(_ o: RGB) -> Double {
        let a = luminance, b = o.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
    /// Move a color toward the text color until it reads on the background.
    func readable(on bg: RGB, toward: RGB, need: Double = 3) -> RGB {
        var c = self
        var i = 0
        while i < 12 && c.contrast(bg) < need { c = c.mix(toward, 0.15); i += 1 }
        return c
    }
}

extension Color {
    init(hex: String, _ opacity: Double = 1) { self = RGB(hex: hex).color(opacity) }
}

/// A Champion's magic: four steps of its own color at fixed perceptual lightness, so every
/// Champion's light is equally bright (magicPalette in art.js). The old default gold and a
/// missing color get Hextech blue.
struct Magic: Equatable {
    var deep: RGB, mid: RGB, bright: RGB, pale: RGB

    static let hextech = Magic(deep: RGB(hex: "#005A82"), mid: RGB(hex: "#0397AB"), bright: RGB(hex: "#0AC8B9"), pale: RGB(hex: "#CDFAFA"))

    static func of(_ hex: String?) -> Magic {
        guard let hex, hex.count == 7, hex.hasPrefix("#"), UInt32(hex.dropFirst(), radix: 16) != nil,
              hex.uppercased() != "#C8AA6E" else { return .hextech }
        let (_, C, h) = Magic.oklch(RGB(hex: hex))
        let c = max(C, 0.1)
        return Magic(deep: fit(0.36, min(c, 0.11), h), mid: fit(0.58, c, h), bright: fit(0.74, max(c, 0.13), h), pale: fit(0.94, 0.05, h))
    }

    private static func toLin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    private static func toSrgb(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }

    static func oklch(_ c: RGB) -> (Double, Double, Double) {
        let r = toLin(c.r / 255), g = toLin(c.g / 255), b = toLin(c.b / 255)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s
        let A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
        let B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
        return (L, hypot(A, B), atan2(B, A))
    }

    private static func toRGB(_ L: Double, _ C: Double, _ h: Double) -> [Double] {
        let A = C * cos(h), B = C * sin(h)
        let l = pow(L + 0.3963377774 * A + 0.2158037573 * B, 3)
        let m = pow(L - 0.1055613458 * A - 0.0638541728 * B, 3)
        let s = pow(L - 0.0894841775 * A - 1.291485548 * B, 3)
        return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s]
    }

    /// Lower the chroma until the color fits on screen; keeps lightness and hue.
    private static func fit(_ L: Double, _ C: Double, _ h: Double) -> RGB {
        func inGamut(_ v: [Double]) -> Bool { v.allSatisfy { $0 >= -0.0005 && $0 <= 1.0005 } }
        var lo = 0.0, hi = C
        if inGamut(toRGB(L, C, h)) { lo = C } else {
            for _ in 0..<24 { let mid = (lo + hi) / 2; if inGamut(toRGB(L, mid, h)) { lo = mid } else { hi = mid } }
        }
        let v = toRGB(L, lo, h).map { (max(0, min(1, toSrgb(max(0, $0)))) * 255).rounded() }
        return RGB(v[0], v[1], v[2])
    }
}
