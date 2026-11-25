// Campaign marks (static/js/campaign.js): the season emblems drawn from the season's kind (a
// stepped tower for a Rite, a horizon for a Voyage, a blossom for a Bloom), a Legend's
// monogram, Roman numerals, and what this Mac has already seen (chapters read, reveals played).

import ArenaCore
import SwiftUI

private let ROMAN = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
func roman(_ n: Int) -> String { n > 0 && n < ROMAN.count ? ROMAN[n] : String(n) }

/// Light per-viewer marks, like the web's localStorage ("ha.chapters" and friends).
enum Seen {
    private static let d = UserDefaults.standard
    /// "ha." in your app; "ha.dev." in the demo copy, sandboxes and tests (AppModel.boot sets it,
    /// as for the sounds). They share your app's settings, and a test that showed a season's
    /// opening marked it seen for your app too: found November 25, 2026, before any season began.
    static var prefix = "ha."
    static var reveal: String? { d.string(forKey: prefix + "seen.reveal") }
    static func setReveal(_ k: String) { d.set(k, forKey: prefix + "seen.reveal") }
    static var epilogue: String? { d.string(forKey: prefix + "seen.epilogue") }
    static func setEpilogue(_ k: String) { d.set(k, forKey: prefix + "seen.epilogue") }
    static func isRead(_ key: String, _ n: Int) -> Bool { (d.dictionary(forKey: prefix + "seen.chapters")?["\(key):\(n)"] as? Bool) ?? false }
    static func markRead(_ key: String, _ n: Int) {
        var all = d.dictionary(forKey: prefix + "seen.chapters") ?? [:]
        all["\(key):\(n)"] = true
        d.set(all, forKey: prefix + "seen.chapters")
    }
}

/// revealPages() in campaign.js: without replay, only what this Mac has not seen yet — the
/// ending of the season that just closed, then the opening of the new one.
func revealPages(_ c: JSON, replay: Bool = false) -> [JSON] {
    guard c["available"].on else { return [] }
    var pages: [JSON] = []
    let ended = c["past"].list.last ?? .null
    let cur = c["current"]
    if !replay, ended["epilogue"].on, Seen.epilogue != ended["key"].str, !cur.on || Seen.reveal != cur["key"].str {
        pages.append(["kind": "epilogue", "season": ended])
    }
    if cur.on, replay || Seen.reveal != cur["key"].str { pages.append(["kind": "open", "season": cur, "saga": c["saga"]]) }
    return pages
}

/// revealDue(): should the opening play on its own?
func revealDue(_ brief: JSON) -> Bool {
    guard brief.on else { return false }
    if brief["current"].on && Seen.reveal != brief.at("current.key").str { return true }
    return brief["ended"].on && !brief["current"].on && Seen.epilogue != brief.at("ended.key").str
}

/// The season emblem. Colors come from the theme unless a teaser passes its own.
struct Emblem: View {
    var kind: String
    var size: CGFloat = 120
    var tier: Int = 0
    var colors: JSON = .null
    var draw = false
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State var drawn: CGFloat = 1

    var body: some View {
        let gold = colors["primary"].on ? Color(hex: colors["primary"].str) : p.gold.color
        let hi = colors["text"].on ? Color(hex: colors["text"].str) : p.goldHi.color
        let accent = colors["accent2"].on ? Color(hex: colors["accent2"].str) : p.accent3.color
        VStack(spacing: size * 0.02) {
            ZStack {
                line("M60 4 L116 60 L60 116 L4 60 Z", gold, 1).opacity(0.45)
                switch kind {
                case "rite":
                    line("M60 18 L66 24 L60 30 L54 24 Z", gold, 1.5)
                    line("M38 96 V80 H44 V66 H50 V52 H70 V66 H76 V80 H82 V96", gold, 1.6)
                    line("M28 96 H92", gold, 1.6)
                    fill("M58.5 58 H61.5 V74 H58.5 Z", hi)
                    line("M60 30 V44", gold, 1.2, dash: [2, 3])
                case "voyage":
                    line("M40 62 A20 20 0 1 0 80 62 A20 20 0 1 0 40 62", gold, 1.6)
                    line("M24 74 H96", gold, 1.6)
                    line("M30 84 Q45 78 60 84 T90 84", accent, 1.4)
                    line("M36 93 Q48 88 60 93 T84 93", accent, 1.2)
                    fill("M60 46 L63 50 L60 54 L57 50 Z", hi)
                default:
                    ForEach([0.0, 72, 144, 216, 288], id: \.self) { a in
                        line("M60 60 C52 48 54 36 60 30 C66 36 68 48 60 60 Z", gold, 1.5).rotationEffect(.degrees(a))
                    }
                    fill("M56 60 A4 4 0 1 0 64 60 A4 4 0 1 0 56 60 Z", hi)
                    line("M20 60 A40 40 0 1 0 100 60 A40 40 0 1 0 20 60", accent, 1, dash: [1, 5])
                }
            }
            .frame(width: size, height: size)
            if tier > 0 {
                Text(roman(tier)).font(.display(max(10, size * 0.13), bold: true)).foregroundStyle(gold).opacity(drawn)
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            guard draw, !reduce else { return }
            drawn = 0
            withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 1.8)) { drawn = 1 }
        }
    }

    private func line(_ d: String, _ c: Color, _ w: CGFloat, dash: [CGFloat] = []) -> some View {
        let k = size / 120
        return SVGShape(d: d, viewBox: CGSize(width: 120, height: 120))
            .trim(from: 0, to: drawn)
            .stroke(c, style: StrokeStyle(lineWidth: max(0.8, w * k * (size < 40 ? 1.4 : 1)), lineCap: .round, lineJoin: .round, dash: dash.map { $0 * k }))
    }
    private func fill(_ d: String, _ c: Color) -> some View {
        SVGShape(d: d, viewBox: CGSize(width: 120, height: 120)).fill(c).opacity(Double(drawn))
    }
}

/// A Legend's monogram: the initial inside a diamond.
struct Monogram: View {
    var name: String
    var size: CGFloat = 46
    @Environment(\.palette) private var p
    var body: some View {
        let stripped = name.replacingOccurrences(of: #"^(The|Archivist|Regent|Duchess|Storm-Bishop|Mother|Grandmother|Captain)\s+"#, with: "", options: .regularExpression)
        let letter = stripped.trimmingCharacters(in: .whitespaces).first.map(String.init) ?? "?"
        ZStack {
            SVGShape(d: "M24 2 L46 24 L24 46 L2 24 Z", viewBox: CGSize(width: 48, height: 48)).fill(p.raised.color)
            SVGShape(d: "M24 2 L46 24 L24 46 L2 24 Z", viewBox: CGSize(width: 48, height: 48)).stroke(p.gold.color, lineWidth: 1.2)
            SVGShape(d: "M24 7 L41 24 L24 41 L7 24 Z", viewBox: CGSize(width: 48, height: 48)).stroke(p.gold.color(0.35), lineWidth: 1)
            Text(letter).font(.display(size * 0.36, bold: true)).foregroundStyle(p.goldHi.color).offset(y: size * 0.02)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A verse: a title and lines, an empty line kept as space.
struct Verse: View {
    var verse: JSON
    var center = false
    var limit: Int? = nil
    @Environment(\.palette) private var p
    var body: some View {
        let lines = verse["lines"].list.map(\.str)
        VStack(alignment: center ? .center : .leading, spacing: 4) {
            if verse["title"].on {
                Text(verse["title"].str).font(.display(15)).foregroundStyle(p.goldHi.color).padding(.bottom, 4)
            }
            ForEach(Array(lines.prefix(limit ?? lines.count).enumerated()), id: \.offset) { _, l in
                Text(l.isEmpty ? " " : l).font(.system(size: 15, design: .serif)).italic().foregroundStyle(p.ivory.color(0.92))
                    .multilineTextAlignment(center ? .center : .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: center ? .center : .leading)
    }
}
