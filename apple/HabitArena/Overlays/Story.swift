// The story recap (Season Recap and Year Wrapped), rebuilt to be worth watching. The cards are
// the engine's (same data as the web app); only the way they play changes:
// - It plays by itself like a story: each card runs about 7 seconds while its bar fills.
//   Click the right of the screen or press → for the next card, the left or ← to go back,
//   Space to pause. Cards that ask for something (the roster plan, the year goal) wait.
//   With VoiceOver on, nothing moves on by itself.
// - Each card reveals in order: the scene, the title, the number counting up, then the details.
// - Each card has its own scene drawn from its data and its own color (StoryScene).

import AppKit
import ArenaCore
import SwiftUI

let STORY_EMBLEM = ["trophy": "trophy", "champion": "shield.lefthalf.filled", "tree": "point.3.connected.trianglepath.dotted",
                    "books": "books.vertical", "calendar": "calendar", "seasons": "crown", "banked": "note.text",
                    "style": "sparkles", "goal": "target", "journey": "figure.walk", "clock": "clock", "summary": "sparkles"]

struct StoryView: View {
    var kind: String
    var title: String
    var cards: [JSON]
    var index: Int
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var seasonPalette
    @Environment(\.snapshotting) private var snap
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// A story plays on a dark screen: a light season tells it in the tower's dark colors (its
    /// own were dark text on the dark: found on November 25, 2026, drawing a light season).
    private var p: Palette { seasonPalette.isLight ? .base : seasonPalette }
    @State var goal = ""
    @State private var cardStart = Date()
    @State private var pausedAt: Date?

    var body: some View {
        let card = index < cards.count ? cards[index] : .null
        let last = index >= cards.count - 1
        let accent = storyAccent(card, p)
        let length = storyLength(card)
        let auto = !last && !storyWaits(card) && !NSWorkspace.shared.isVoiceOverEnabled
        TimelineView(.animation(minimumInterval: 1 / 30, paused: snap)) { ctx in
            let e = snap ? 30 : (pausedAt ?? ctx.date).timeIntervalSince(cardStart)
            let shown = reduce ? 30 : e
            let fill = snap ? (auto ? 0.6 : 1) : auto ? min(1, e / length) : 1
            ZStack {
                StoryBackdrop(accent: accent, t: snap ? 0 : ctx.date.timeIntervalSinceReferenceDate, still: snap || reduce)
                // Tap zones under the content: the left third goes back, the rest goes on.
                GeometryReader { g in
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { at in step(at.x < g.size.width / 3 ? -1 : 1) }
                }
                VStack(spacing: 0) {
                    HStack(spacing: 4) {
                        ForEach(cards.indices, id: \.self) { i in
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(p.ivory.color(0.15))
                                    Capsule().fill(p.gold.color)
                                        .frame(width: g.size.width * (i < index ? 1 : i == index ? fill : 0))
                                }
                            }
                            .frame(height: 3)
                        }
                    }
                    .padding(.horizontal, 40).padding(.top, 24)
                    HStack(spacing: 4) {
                        Spacer()
                        if auto {
                            IconButton(symbol: pausedAt == nil ? "pause.fill" : "play.fill",
                                       label: model.t(pausedAt == nil ? "mac.story_pause" : "mac.story_play")) { togglePause() }
                        }
                        IconButton(symbol: "xmark", label: model.t("season.story_close")) { close() }.keyboardShortcut(.cancelAction)
                    }
                    .padding(.horizontal, 30).padding(.top, 10)
                    Spacer(minLength: 0)
                    cardBody(card, e: shown, accent: accent, last: last)
                        .padding(.horizontal, 90)
                        .id(index)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 40)), removal: .opacity))
                    Spacer(minLength: 0)
                    Text(model.t("mac.story_hint")).font(.body(12)).foregroundStyle(p.faint.color)
                        .padding(.bottom, 26)
                }
                // Side arrows for the mouse.
                HStack {
                    sideButton("chevron.left", model.t("season.story_prev"), on: index > 0) { step(-1) }
                    Spacer()
                    sideButton("chevron.right", model.t("season.story_next"), on: !last) { step(1) }
                }
                .padding(.horizontal, 24)
                // Space pauses (not on a card with a text field: there Space types a space).
                if auto {
                    Button("") { togglePause() }.keyboardShortcut(.space, modifiers: []).opacity(0).frame(width: 0, height: 0)
                }
            }
            .onChange(of: auto && !snap && pausedAt == nil && e >= length) { _, done in
                if done { step(1) }
            }
            .onChange(of: shown >= 2.1) { _, landed in
                if landed && !snap && !reduce && storyNumber(card["stat"].str) != nil { Sound.play(.storyStat) }
            }
        }
        .environment(\.palette, p)
        .environment(\.colorScheme, .dark)
        .onAppear { goal = model.state.at("settings.year_goal").str; cardStart = Date() }
        .onChange(of: index) { _, _ in cardStart = Date(); pausedAt = nil; Sound.play(.storyCard) }
    }

    // MARK: The card, revealed in order

    private func cardBody(_ card: JSON, e: Double, accent: Color, last: Bool) -> some View {
        VStack(spacing: 14) {
            Text("\(title) · \(index + 1) / \(cards.count)").font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                .opacity(ramp(e, 0, 0.3))
            StoryScene(card: card, accent: accent, e: e)
                .frame(height: 240)
                .opacity(ramp(e, 0.1, 0.6))
                .scaleEffect(0.86 + 0.14 * easeOut(ramp(e, 0.1, 0.9)))
            Text(card["title"].str).font(.display(28)).foregroundStyle(p.ivory.color).multilineTextAlignment(.center)
                .opacity(ramp(e, 0.5, 0.9)).offset(y: 10 * (1 - easeOut(ramp(e, 0.5, 0.9))))
            StoryStat(stat: card["stat"].str, progress: easeOut(ramp(e, 0.8, 2.1)), accent: accent)
                .opacity(ramp(e, 0.8, 1.0))
            Text(card["subtitle"].str).font(.body(16)).foregroundStyle(p.slate.color).multilineTextAlignment(.center)
                .frame(maxWidth: 560)
                .opacity(ramp(e, 1.6, 2.1))
            extra(card, e: e).frame(maxWidth: 480)
            if last {
                Button(model.t("season.story_close")) { close() }.arenaButton(.gold).keyboardShortcut(.defaultAction)
                    .padding(.top, 10).opacity(ramp(e, 2.0, 2.4))
            }
        }
    }

    private func sideButton(_ symbol: String, _ label: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(p.gold.color).frame(width: 44, height: 44)
                .background(p.lacquer.color(0.7), in: Circle())
                .overlay(Circle().strokeBorder(p.line, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(depth: 0.9))
        .opacity(on ? 1 : 0).disabled(!on)
        .help(label).accessibilityLabel(label)
    }

    private func step(_ d: Int) {
        let i = max(0, min(cards.count - 1, index + d))
        guard i != index else { return }
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.35)) { model.layer = .story(kind: kind, title: title, cards: cards, index: i) }
    }

    private func togglePause() {
        if let at = pausedAt {
            cardStart = cardStart.addingTimeInterval(Date().timeIntervalSince(at))
            pausedAt = nil
        } else {
            pausedAt = Date()
        }
    }

    private func close() { withAnimation(.easeOut(duration: 0.2)) { model.layer = nil } }

    // MARK: Lists and inputs under the number

    @ViewBuilder private func extra(_ card: JSON, e: Double) -> some View {
        if !card["ranks"].list.isEmpty {
            StoryList(rows: card["ranks"].list.map { ($0["color"].str, $0["name"].str, $0["rank"].str) }, e: e)
        } else if !card["journey"].list.isEmpty {
            StoryList(rows: card["journey"].list.map { j in (j["color"].str, j["name"].str, j["steps"].list.map { $0["rank"].on ? $0["rank"].str : "—" }.joined(separator: " · ")) }, e: e)
        } else if card["visual"].str == "summary" && kind == "season" {
            VStack(spacing: 8) {
                ForEach(Array(model.state["champions"].list.filter { !$0["is_vitality"].on }.enumerated()), id: \.offset) { i, c in
                    HStack {
                        HStack(spacing: 8) { Dot(color: Color(hex: c["color"].str)); Text(c["name"].str) }.font(.body(14)).foregroundStyle(p.ivory.color)
                        Spacer()
                        HStack(spacing: 4) {
                            rosterButton(c, "keep", model.t("season.keep"), on: !c["is_benched"].on)
                            rosterButton(c, "bench", model.t("season.bench"), on: c["is_benched"].on)
                            rosterButton(c, "retire", model.t("season.retire"), on: false)
                        }
                    }
                    .opacity(ramp(e, 2.0 + 0.12 * Double(i), 2.3 + 0.12 * Double(i)))
                }
            }
        } else if card["input"].str == "year_goal" {
            HStack(spacing: 8) {
                ArenaField(placeholder: model.t("season.goal_placeholder"), text: $goal) { Task { await saveGoal() } }
                Button(model.t("season.goal_save")) { Task { await saveGoal() } }.arenaButton(.gold).writes(model)
            }
            .opacity(ramp(e, 2.0, 2.3))
        }
    }

    private func rosterButton(_ c: JSON, _ choice: String, _ label: String, on: Bool) -> some View {
        Button(label) {
            Task {
                let id = c["id"]
                let body: JSON = choice == "retire" ? ["id": id, "is_retired": true] : ["id": id, "is_benched": .bool(choice == "bench")]
                await model.post("/api/champions/update", body)
            }
        }
        .arenaButton(on ? .gold : .plain, .sm).writes(model)
    }

    private func saveGoal() async {
        if let r = await model.post("/api/settings", ["year_goal": .string(goal.trimmingCharacters(in: .whitespacesAndNewlines))]) {
            model.toast(model.t("season.goal_saved"), undo: r["action"]["id"].string)
        }
    }
}

// MARK: - Timing helpers

/// 0 before `a`, 1 after `b`, a straight line between.
func ramp(_ e: Double, _ a: Double, _ b: Double) -> Double { max(0, min(1, (e - a) / max(0.001, b - a))) }
func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }

/// How long a card plays: 7 seconds, plus a little for each row in its list.
func storyLength(_ card: JSON) -> Double {
    7 + 0.35 * Double(card["ranks"].list.count + card["journey"].list.count)
}

/// A card that asks for something waits for you.
func storyWaits(_ card: JSON) -> Bool {
    card["input"].on || card["visual"].str == "summary"
}

func storyAccent(_ card: JSON, _ p: Palette) -> Color {
    switch card["visual"].str {
    case "champion": card["color"].on ? Color(hex: card["color"].str) : p.gold.color
    case "crest", "apex": (TIER_METAL[card["tier"].str] ?? TIER_METAL["Iron"]!).mid.color
    case "flame": Color(hex: "#FF8A3D")
    case "tree", "clock", "style": p.hex.color
    case "vitality": p.sage.color
    case "books": p.amber.color
    default: p.gold.color
    }
}

/// The number at the start of a stat, to count up: "51.5h" -> (51.5, 1 decimal, "", "h").
/// Not for clock times ("09:00–11:00") or numbers with a leading zero.
func storyNumber(_ stat: String) -> (value: Double, decimals: Int, grouped: Bool, prefix: String, suffix: String)? {
    var s = Substring(stat)
    var prefix = ""
    if let f = s.first, "+-−".contains(f) { prefix = String(f); s = s.dropFirst() }
    let digits = s.prefix { $0.isNumber || $0 == "," || $0 == "." }
    guard let first = digits.first, first.isNumber else { return nil }
    let rest = s.dropFirst(digits.count)
    if rest.first == ":" { return nil }
    if digits.count > 1, first == "0", !digits.hasPrefix("0.") { return nil }
    let clean = digits.replacingOccurrences(of: ",", with: "")
    guard let v = Double(clean) else { return nil }
    let decimals = clean.split(separator: ".").dropFirst().first?.count ?? 0
    return (v, decimals, digits.contains(","), prefix, String(rest))
}

// MARK: - The number

struct StoryStat: View {
    var stat: String
    var progress: Double
    var accent: Color
    @Environment(\.palette) private var p
    var body: some View {
        let n = storyNumber(stat)
        let text: String = {
            guard let n else { return stat }
            let v = n.value * progress
            let body: String
            if n.decimals > 0 {
                body = String(format: "%.\(n.decimals)f", v)
            } else if n.grouped {
                body = grouped(Int(v.rounded()))
            } else {
                body = "\(Int(v.rounded()))"
            }
            return n.prefix + body + n.suffix
        }()
        Text(text)
            .font(n != nil ? .display(64, bold: true) : .display(34))
            .monospacedDigit()
            .foregroundStyle(LinearGradient(colors: [p.goldHi.color, p.gold.color], startPoint: .top, endPoint: .bottom))
            .shadow(color: accent.opacity(0.45), radius: 18)
            .multilineTextAlignment(.center)
            .lineLimit(2).minimumScaleFactor(0.6)
            .accessibilityLabel(stat)
    }
}

// MARK: - Lists

struct StoryList: View {
    var rows: [(String, String, String)]
    var e: Double = 30
    @Environment(\.palette) private var p
    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                HStack {
                    HStack(spacing: 8) { Dot(color: Color(hex: r.0)); Text(r.1) }.foregroundStyle(p.ivory.color)
                    Spacer()
                    Text(r.2).fontWeight(.semibold).foregroundStyle(p.goldHi.color)
                }
                .font(.body(14))
                .padding(.vertical, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(p.ivory.color(0.08)).frame(height: 1) }
                .opacity(ramp(e, 2.0 + 0.15 * Double(i), 2.3 + 0.15 * Double(i)))
                .offset(x: 12 * (1 - easeOut(ramp(e, 2.0 + 0.15 * Double(i), 2.4 + 0.15 * Double(i)))))
            }
        }
    }
}

// MARK: - The backdrop: deep night, the card's color glowing, slow motes rising

struct StoryBackdrop: View {
    var accent: Color
    var t: Double
    var still: Bool
    var body: some View {
        ZStack {
            Color(hex: "#020610", 0.96)
            RadialGradient(colors: [accent.opacity(0.24), accent.opacity(0.06), .clear], center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: 640)
            Rays(count: 32, alpha: 0.05)
            Canvas { ctx, size in
                for i in 0..<38 {
                    let seed = Double(i) * 12.9898
                    let fx = (sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1)
                    let fy = (sin(seed * 1.7) * 24634.6345).truncatingRemainder(dividingBy: 1)
                    let speed = 8 + 14 * abs((sin(seed * 2.3) * 9631.12).truncatingRemainder(dividingBy: 1))
                    let x = abs(fx) * size.width
                    let rise = still ? 0 : t * speed
                    let y = size.height - (abs(fy) * size.height + rise).truncatingRemainder(dividingBy: size.height)
                    let r = 0.8 + 1.6 * abs(fx * fy)
                    let fade = min(1, y / (size.height * 0.25))
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(accent.opacity(0.35 * fade)))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - One scene per kind of card

struct StoryScene: View {
    var card: JSON
    var accent: Color
    var e: Double
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let v = card["visual"].str
        switch v {
        case "trophy":
            Laurel(progress: easeOut(ramp(e, 0.2, 1.7))) {
                Image(systemName: "trophy.fill").font(.system(size: 56)).foregroundStyle(
                    LinearGradient(colors: [p.goldHi.color, p.gold.color, p.goldLo.color], startPoint: .top, endPoint: .bottom))
                    .shadow(color: p.gold.color(0.6), radius: 16)
            }
            .frame(width: 240, height: 240)
        case "champion":
            ChampionSigil(card: card, accent: accent, e: e)
        case "crest", "apex":
            ZStack {
                Rays(count: 20, alpha: 0.32).frame(width: 340, height: 340).rotationEffect(.degrees(e * 5))
                    .mask(RadialGradient(colors: [.white, .clear], center: .center, startRadius: 30, endRadius: 170))
                Crest(tier: card["tier"].on ? card["tier"].str : "Iron", size: 160)
                    .shadow(color: accent.opacity(0.55), radius: 22)
            }
        case "flame":
            ZStack {
                StoryEmbers(e: e, color: accent).frame(width: 260, height: 240)
                Flame(weeks: 8, base: 84)
            }
        case "tree":
            Constellation(count: max(3, min(28, Int(storyNumber(card["stat"].str)?.value ?? 8))), progress: ramp(e, 0.2, 2.0), color: accent)
                .frame(width: 300, height: 230)
        case "vitality":
            ZStack {
                Circle().fill(RadialGradient(colors: [accent.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 120))
                    .frame(width: 240, height: 240).scaleEffect(0.9 + 0.08 * sin(e * 1.4))
                Crest(tier: "Emerald", size: 120, simple: true)
            }
        case "clock" where !card["time_of_day"].list.isEmpty:
            TimeDial(values: card["time_of_day"].list.map { $0.n }, best: bestHour(card["stat"].str),
                     progress: easeOut(ramp(e, 0.3, 1.8)), color: accent)
                .frame(width: 240, height: 240)
        case "calendar":
            WeekGrid(lit: Int(storyNumber(card["stat"].str)?.value ?? 0), progress: ramp(e, 0.3, 2.0), color: accent)
        default:
            let symbol = STORY_EMBLEM[v] ?? "sparkles"
            ZStack {
                DecoShape(cut: 18).fill(accent.opacity(0.12))
                DecoShape(cut: 18).strokeBorder(accent.opacity(0.6), lineWidth: 1)
                Image(systemName: symbol).font(.system(size: 60, weight: .light)).foregroundStyle(accent)
                    .shadow(color: accent.opacity(0.6), radius: 14)
            }
            .frame(width: 150, height: 150)
        }
    }

    private func bestHour(_ stat: String) -> Int? {
        guard stat.count >= 2, let h = Int(stat.prefix(2)) else { return nil }
        return h
    }
}

/// A Greek laurel wreath that grows up both sides, around what is inside it.
struct Laurel<Inside: View>: View {
    var progress: Double
    @ViewBuilder var inside: Inside
    @Environment(\.palette) private var p
    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) * 0.4
                let leaves = 12
                for side in [1.0, -1.0] {
                    // The stem: from the bottom, around the side, nearly to the top.
                    var stem = Path()
                    let span = 165.0 * progress
                    stem.addArc(center: c, radius: r, startAngle: .degrees(90 + side * 8), endAngle: .degrees(90 + side * (8 + span)), clockwise: side < 0)
                    ctx.stroke(stem, with: .color(p.goldLo.color), lineWidth: 2)
                    for k in 0..<leaves {
                        let f = Double(k) / Double(leaves)
                        guard f < progress else { break }
                        let deg = 90 + side * (14 + f * 155)
                        let a = deg * .pi / 180
                        let point = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
                        let tangent = atan2(side * cos(a), side * -sin(a))
                        let grow = min(1, (progress - f) * Double(leaves))
                        for tilt in [0.55, -0.55] {
                            var leaf = ctx
                            leaf.translateBy(x: point.x, y: point.y)
                            leaf.rotate(by: .radians(tangent + tilt * side))
                            let w = 20 * grow, h = 7.5 * grow
                            let shape = Path(ellipseIn: CGRect(x: 2, y: -h / 2, width: w, height: h))
                            leaf.fill(shape, with: .linearGradient(Gradient(colors: [p.goldHi.color, p.gold.color, p.goldLo.color]),
                                                                    startPoint: CGPoint(x: 0, y: -h / 2), endPoint: CGPoint(x: w, y: h / 2)))
                        }
                    }
                }
            }
            inside
        }
    }
}

/// The top Champion's sigil: a shield in its color with its symbol, breathing light.
struct ChampionSigil: View {
    var card: JSON
    var accent: Color
    var e: Double
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let c = model.state["champions"].list.first { $0["name"].str == card["stat"].str }
        ZStack {
            Circle().fill(RadialGradient(colors: [accent.opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: 130))
                .frame(width: 260, height: 260).scaleEffect(0.92 + 0.06 * sin(e * 1.6))
            ShieldShape()
                .fill(LinearGradient(colors: [accent.opacity(0.95), accent.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                .overlay(ShieldShape().stroke(p.goldHi.color, lineWidth: 2.5))
                .overlay(ShieldShape().inset(by: 9).stroke(p.gold.color(0.55), lineWidth: 1))
                .frame(width: 150, height: 180)
                .shadow(color: accent.opacity(0.6), radius: 20)
            Image(systemName: championSymbol(c?["icon"].str ?? "shield"))
                .font(.system(size: 54, weight: .medium)).foregroundStyle(p.ivory.color)
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                .offset(y: -6)
        }
    }
}

/// A shield, as a shape (the outline of the first app icon; Champion sigils use it).
struct ShieldShape: InsettableShape {
    var inset: CGFloat = 0
    func path(in r0: CGRect) -> Path {
        let r = r0.insetBy(dx: inset, dy: inset)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + (x - 112) / 288 * r.width, y: r.minY + (y - 70) / 362 * r.height) }
        var s = Path()
        s.move(to: pt(256, 70))
        s.addLine(to: pt(400, 124))
        s.addLine(to: pt(400, 250))
        s.addCurve(to: pt(256, 432), control1: pt(400, 340), control2: pt(336, 400))
        s.addCurve(to: pt(112, 250), control1: pt(176, 400), control2: pt(112, 340))
        s.addLine(to: pt(112, 124))
        s.closeSubpath()
        return s
    }
    func inset(by amount: CGFloat) -> ShieldShape { var s = self; s.inset += amount; return s }
}

/// Embers rising around the flame.
struct StoryEmbers: View {
    var e: Double
    var color: Color
    var body: some View {
        Canvas { ctx, size in
            for i in 0..<30 {
                let seed = Double(i) * 7.31
                let fx = abs((sin(seed) * 15731.7).truncatingRemainder(dividingBy: 1))
                let speed = 30 + 40 * abs((sin(seed * 3.1) * 7841.3).truncatingRemainder(dividingBy: 1))
                let y = size.height - (fx * size.height + e * speed).truncatingRemainder(dividingBy: size.height)
                let x = size.width / 2 + (fx - 0.5) * size.width * 0.8 + sin(e * 2 + seed) * 6
                let r = 1 + 2 * fx
                let fade = min(1, y / (size.height * 0.4))
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color.opacity(0.8 * fade)))
            }
        }
    }
}

/// The skill tree as a constellation: nodes on a spiral, each joined to its parent, drawn in order.
struct Constellation: View {
    var count: Int
    var progress: Double
    var color: Color
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) * 0.46
            let pts: [CGPoint] = (0..<count).map { i in
                let a = Double(i) * 2.39996 - .pi / 2
                let d = r * sqrt((Double(i) + 0.3) / Double(count))
                return CGPoint(x: c.x + d * cos(a) * 1.25, y: c.y + d * sin(a))
            }
            let shown = progress * Double(count)
            // Faint stars around it, so a small tree still sits in a sky.
            for i in 0..<34 {
                let seed = Double(i) * 4.913
                let x = abs((sin(seed) * 23421.631).truncatingRemainder(dividingBy: 1)) * size.width
                let y = abs((sin(seed * 1.9) * 12543.17).truncatingRemainder(dividingBy: 1)) * size.height
                let rr = 0.6 + abs((sin(seed * 2.7) * 3517.3).truncatingRemainder(dividingBy: 1)) * 1.1
                ctx.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)), with: .color(.white.opacity(0.18 * min(1, progress * 3))))
            }
            for i in 1..<count where Double(i) < shown {
                let parent = (i - 1) / 2
                var line = Path()
                line.move(to: pts[parent])
                let f = min(1, shown - Double(i))
                line.addLine(to: CGPoint(x: pts[parent].x + (pts[i].x - pts[parent].x) * f, y: pts[parent].y + (pts[i].y - pts[parent].y) * f))
                ctx.stroke(line, with: .color(color.opacity(0.45)), lineWidth: 1.2)
            }
            for i in 0..<count where Double(i) < shown {
                let rr: CGFloat = i == 0 ? 7 : 4
                var glow = ctx
                glow.addFilter(.shadow(color: color, radius: 6))
                glow.fill(Path(ellipseIn: CGRect(x: pts[i].x - rr, y: pts[i].y - rr, width: rr * 2, height: rr * 2)), with: .color(color))
                ctx.fill(Path(ellipseIn: CGRect(x: pts[i].x - rr * 0.45, y: pts[i].y - rr * 0.45, width: rr * 0.9, height: rr * 0.9)), with: .color(.white.opacity(0.85)))
            }
        }
    }
}

/// A 24-hour dial: one bar per hour, longer where you focus more; the best two hours in gold.
struct TimeDial: View {
    var values: [Double]
    var best: Int?
    var progress: Double
    var color: Color
    @Environment(\.palette) private var p
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let inner = min(size.width, size.height) * 0.2
            let outer = min(size.width, size.height) * 0.48
            let top = max(1, values.max() ?? 1)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2)), with: .color(p.ivory.color(0.15)), lineWidth: 1)
            for h in 0..<24 {
                let v = h < values.count ? values[h] : 0
                let a = (Double(h) / 24) * 2 * .pi - .pi / 2 + .pi / 24
                let isBest = best.map { h == $0 || h == ($0 + 1) % 24 } ?? false
                let len = 6 + (outer - inner - 6) * (v / top) * progress
                var bar = Path()
                bar.move(to: CGPoint(x: c.x + inner * cos(a), y: c.y + inner * sin(a)))
                bar.addLine(to: CGPoint(x: c.x + (inner + len) * cos(a), y: c.y + (inner + len) * sin(a)))
                var g = ctx
                if isBest { g.addFilter(.shadow(color: p.gold.color, radius: 8)) }
                g.stroke(bar, with: .color(isBest ? p.goldHi.color : color.opacity(0.6)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
            for (h, label) in [(0, "00"), (6, "06"), (12, "12"), (18, "18")] {
                let a = (Double(h) / 24) * 2 * .pi - .pi / 2
                let d = inner - 14
                ctx.draw(Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(p.faint.color),
                         at: CGPoint(x: c.x + d * cos(a), y: c.y + d * sin(a)))
            }
        }
    }
}

/// 52 weeks in a grid; the weeks with a win light up one by one.
struct WeekGrid: View {
    var lit: Int
    var progress: Double
    var color: Color
    @Environment(\.palette) private var p
    var body: some View {
        let on = Int((Double(lit) * progress).rounded())
        VStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(0..<13, id: \.self) { col in
                        let k = row * 13 + col
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(k < on ? color : p.ivory.color(0.08))
                            .frame(width: 16, height: 16)
                            .shadow(color: k < on ? color.opacity(0.6) : .clear, radius: 4)
                    }
                }
            }
        }
    }
}
