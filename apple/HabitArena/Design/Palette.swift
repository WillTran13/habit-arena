// The design tokens of static/app.css as one value. The app's own look is dark art deco:
// Piltover gold on deep lacquer, hextech blue for a running match, sage for care, amber
// for attention (never red). A campaign season (2027 on) brings its own colors through a
// line-by-line port of themeVars() in static/js/theme.js; before that, the Dawn, Zenith
// and Dusk seasons only change the detail color.

import SwiftUI

struct Palette: Equatable {
    var abyss, rail, lacquer, raised, well, modalBg, toastBg, track, placeholder: RGB
    var gold, goldHi, goldLo, goldInk: RGB
    var ivory, slate, faint: RGB
    var hex, sage, amber: RGB
    var lineColor: RGB, lineAlpha: Double          // --line: gold at 16%
    var lineStrongAlpha: Double                    // --line-strong: gold at 38%
    var lineSoftAlpha: Double                      // --line-soft: ink at 7%
    var accent2, accent3: RGB
    var pageGlow: RGB, pageGlowAlpha: Double
    var isLight: Bool

    // Colors for views.
    var line: Color { lineColor.color(lineAlpha) }
    var lineStrong: Color { gold.color(lineStrongAlpha) }
    var lineSoft: Color { ivory.color(lineSoftAlpha) }
    var goldTop: Color { gold.mix(RGB(255, 255, 255), 0.32).color }
    var goldBottom: Color { gold.mix(RGB(0, 0, 0), 0.18).color }
    var amberInk: Color { amber.mix(ivory, 0.28).color }
    var sageInk: Color { sage.mix(ivory, 0.38).color }
    var hexInk: Color { hex.mix(ivory, 0.45).color }
    var scheme: ColorScheme { isLight ? .light : .dark }

    static let base = Palette(
        abyss: RGB(hex: "#0A0F1C"), rail: RGB(hex: "#070B15"), lacquer: RGB(hex: "#111929"), raised: RGB(hex: "#182238"),
        well: RGB(hex: "#0C1220"), modalBg: RGB(hex: "#121A2B"), toastBg: RGB(hex: "#1B2539"), track: RGB(hex: "#1E2840"),
        placeholder: RGB(hex: "#5E667B"),
        gold: RGB(hex: "#C8AA6E"), goldHi: RGB(hex: "#E9D5A4"), goldLo: RGB(hex: "#8A6E3F"), goldInk: RGB(hex: "#1B1409"),
        ivory: RGB(hex: "#ECE6D8"), slate: RGB(hex: "#A7AEBD"), faint: RGB(hex: "#8089A0"),
        hex: RGB(hex: "#74D7EA"), sage: RGB(hex: "#8FB89A"), amber: RGB(hex: "#D9A35B"),
        lineColor: RGB(hex: "#C8AA6E"), lineAlpha: 0.16, lineStrongAlpha: 0.38, lineSoftAlpha: 0.07,
        accent2: RGB(hex: "#C98B5A"), accent3: RGB(hex: "#74D7EA"),
        pageGlow: RGB(42, 66, 112), pageGlowAlpha: 0.30, isLight: false)

    /// The app's own season look (data-season in app.css).
    static func season(_ theme: String) -> Palette {
        var p = base
        switch theme {
        case "Dawn": p.accent2 = RGB(hex: "#EADFC2")
        case "Zenith": p.accent2 = RGB(hex: "#5FBF93"); p.goldHi = RGB(hex: "#F0DA9C")
        default: p.accent2 = RGB(hex: "#C98B5A")
        }
        return p
    }

    /// themeVars(theme) for a campaign season's theme.json.
    static func campaign(_ theme: [String: String], mode: String) -> Palette {
        func c(_ k: String, _ d: String) -> RGB { RGB(hex: theme[k] ?? d) }
        let bg = c("bg", "#0A0F1C"), text = c("text", "#ECE6D8"), surface = c("surface", "#111929"), raised = c("raised", "#182238")
        let muted = c("muted", "#A7AEBD"), primaryIn = c("primary", "#C8AA6E")
        let light = mode == "light"
        let black = RGB(0, 0, 0), white = RGB(255, 255, 255)
        let deep = light ? bg.mix(text, 0.04) : bg.mix(black, 0.35)
        let primary = primaryIn.readable(on: bg, toward: text, need: 3)
        let goldHi = light ? primary.mix(black, 0.2).readable(on: bg, toward: text, need: 4.5) : primary.mix(white, 0.4)
        let darkInk = primary.mix(black, 0.85)
        let inkOnGold = darkInk.contrast(primary) >= white.contrast(primary) ? darkInk : white
        var p = base
        p.abyss = bg; p.rail = deep; p.lacquer = surface; p.raised = raised
        p.well = light ? surface.mix(bg, 0.6) : bg.mix(surface, 0.3)
        p.modalBg = light ? surface : surface.mix(raised, 0.3)
        p.toastBg = raised
        p.track = raised.mix(text, light ? 0.1 : 0.07)
        p.placeholder = muted.mix(bg, 0.4)
        p.gold = primary; p.goldHi = goldHi; p.goldLo = primary.mix(light ? white : black, 0.35); p.goldInk = inkOnGold
        p.ivory = text; p.slate = muted; p.faint = muted.mix(bg, 0.22)
        p.hex = RGB(hex: light ? "#13798C" : "#74D7EA")
        p.sage = RGB(hex: light ? "#3D7650" : "#8FB89A")
        p.amber = RGB(hex: light ? "#9A5B12" : "#D9A35B")
        if let (rgb, a) = cssColor(theme["line"]) { p.lineColor = rgb; p.lineAlpha = a } else { p.lineColor = primary; p.lineAlpha = 0.16 }
        p.lineStrongAlpha = light ? 0.5 : 0.4
        p.lineSoftAlpha = light ? 0.1 : 0.07
        p.accent2 = c("accent", "#C98B5A").readable(on: bg, toward: text, need: 3)
        p.accent3 = c("accent2", "#74D7EA").readable(on: bg, toward: text, need: 3)
        p.pageGlow = c("accent2", "#2A4270"); p.pageGlowAlpha = light ? 0.16 : 0.2
        p.isLight = light
        return p
    }
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = Palette.base }
extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

/// A CSS color as theme files write it: "#RRGGBB", "#RRGGBBAA" or "rgba(r, g, b, a)".
func cssColor(_ text: String?) -> (RGB, Double)? {
    guard let t = text?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
    if t.hasPrefix("#") {
        let h = String(t.dropFirst())
        guard h.count == 6 || h.count == 8, let v = UInt64(h, radix: 16) else { return nil }
        if h.count == 6 { return (RGB(hex: t), 1) }
        return (RGB(Double((v >> 24) & 0xFF), Double((v >> 16) & 0xFF), Double((v >> 8) & 0xFF)), Double(v & 0xFF) / 255)
    }
    guard t.hasPrefix("rgb"), let open = t.firstIndex(of: "("), let close = t.lastIndex(of: ")") else { return nil }
    let parts = t[t.index(after: open)..<close].split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
    guard parts.count >= 3 else { return nil }
    return (RGB(parts[0], parts[1], parts[2]), parts.count > 3 ? parts[3] : 1)
}
