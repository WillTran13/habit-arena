// Match found (replaces the start sheet): League's "match found" moment. A ring drains around
// the Champion; one click on Accept! starts the match. The ring is for the feeling only: when it
// runs out nothing happens; it refills slowly and says there is no rush.
// The energy check stays (SPEC 4e): Medium (the Champion's own length) is picked when it opens,
// so Accept! alone starts a normal match; Low offers the warm-up; High the long match.
// Keys: Enter accepts, Esc declines, 1 2 3 pick the energy, Left and Right change the Champion.

import ArenaCore
import SwiftUI

struct MatchFound: Equatable {
    var champion: String?
    var task: String?
    var deadline: String?
}

struct MatchFoundView: View {
    var found: MatchFound
    @State var champion: String?
    @State var energy: String
    @State var opened = Date()
    @State var shown = false
    @State var busy = false
    /// Rank revamp: a stretch goal set before the match counts it 1.25x, hit or missed.
    @State var stretchOn = false
    @State var stretchGoal = ""
    /// While the goal field has the cursor, the one-key shortcuts are off (a typed 2 is text).
    @State var typing = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var seasonPalette
    @Environment(\.snapshotting) private var snap
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Match Found dims the window: a dark moment. A light season draws it in the tower's dark
    /// colors, as the break screen and the moments do (its own were dark text on the dim, hard
    /// to read: found on November 25, 2026, drawing a light theme).
    private var p: Palette { seasonPalette.isLight ? .base : seasonPalette }

    init(found: MatchFound, energy: String = "medium", stretch: String? = nil) {
        self.found = found
        _champion = State(initialValue: found.champion)
        _energy = State(initialValue: energy)
        _stretchOn = State(initialValue: stretch != nil)
        _stretchGoal = State(initialValue: stretch ?? "")
    }

    var body: some View {
        let champs = model.activeChampions
        let c = model.champion(champion) ?? champs.first
        let magic = Magic.of(c?["color"].string)
        let quest = found.task.flatMap { id in model.state["open_tasks"].list.first { $0["id"].str == id } }
        let deadline = found.deadline.flatMap { id in model.state["deadlines"].list.first { $0["id"].str == id } }
        let len = c?["default_duration"].i ?? 25
        let warm = model.rules.at("match.warmup_minutes").int ?? 10
        ZStack {
            // The window dims, and the Champion's color glows behind the ring.
            Color.black.opacity(seasonPalette.isLight ? 0.82 : 0.66).ignoresSafeArea()
            RadialGradient(colors: [magic.mid.color(0.35), magic.deep.color(0.12), .clear], center: .center, startRadius: 0, endRadius: 520)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Text(model.t("match.found")).textCase(.uppercase)
                    .font(.display(30, bold: true)).tracking(shown ? 6 : 14)
                    .foregroundStyle(LinearGradient(colors: [p.goldHi.color, p.gold.color], startPoint: .top, endPoint: .bottom))
                    .shadow(color: p.gold.color(0.45), radius: 14)
                    .padding(.bottom, 26)

                HStack(spacing: 26) {
                    switchButton("chevron.left", model.t("match.prev_champion"), .leftArrow, champs.count > 1) { step(-1, champs, c) }
                    FoundRing(opened: opened, magic: magic, still: snap || reduce) {
                        VStack(spacing: 8) {
                            Image(systemName: championSymbol(c?["icon"].str ?? ""))
                                .font(.system(size: 34, weight: .medium))
                                .foregroundStyle(magic.bright.color)
                                .shadow(color: magic.bright.color(0.7), radius: 12)
                            Text(c?["name"].str ?? "").font(.body(19, .semibold)).foregroundStyle(p.ivory.color)
                                .lineLimit(1).minimumScaleFactor(0.75)
                            Text(quest?["title"].str ?? deadline?["title"].str ?? model.t("match.no_quest"))
                                .font(.body(12.5)).foregroundStyle(p.slate.color)
                                .multilineTextAlignment(.center).lineLimit(2)
                        }
                        .frame(width: 176)
                    }
                    .accessibilityElement(children: .combine)
                    switchButton("chevron.right", model.t("match.next_champion"), .rightArrow, champs.count > 1) { step(1, champs, c) }
                }

                HStack(spacing: 10) {
                    ForEach([("low", "1"), ("medium", "2"), ("high", "3")], id: \.0) { lvl, key in
                        let min = lvl == "low" ? warm : model.energyMinutes(len, lvl)
                        EnergyPick(title: model.t("match.energy_\(lvl)"), minutes: model.t("match.energy_minutes", ["min": min]),
                                   key: key, on: energy == lvl) { energy = lvl }
                            .keyboardShortcut(typing ? nil : KeyboardShortcut(KeyEquivalent(Character(key)), modifiers: []))
                    }
                }
                .padding(.top, 30)
                .accessibilityLabel(model.t("match.energy"))

                Text(energy == "low" ? model.t("match.warmup_offer") : model.t("match.energy"))
                    .font(.body(12.5)).foregroundStyle(energy == "low" ? p.sageInk : p.faint.color)
                    .frame(height: 18).padding(.top, 10)

                // Today's planned rest day counted: a match ends it and its CP (refresh_auto_rest_days).
                if model.state.at("schedule.today_rest").on, model.state.at("schedule.today_rest_cp").i > 0 {
                    Text(model.t("match.rest_day_note", ["cp": model.state.at("schedule.today_rest_cp").i]))
                        .font(.body(12.5)).foregroundStyle(p.sageInk).padding(.top, 4)
                }

                if energy != "low" { stretchRow(c) }

                AcceptButton(title: model.t("match.accept"), sub: energy == "low"
                             ? "\(model.t("match.start_warmup")) · \(model.t("match.energy_minutes", ["min": warm]))"
                             : model.t("match.start_full", ["min": model.energyMinutes(len, energy)])) {
                    if let c { go(c, warmup: energy == "low") }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(busy || c == nil || !goalReady)
                .writes(model)
                .padding(.top, 18)

                HStack(spacing: 18) {
                    if energy == "low", let c {
                        Button(model.t("match.start_full", ["min": len])) { go(c, warmup: false) }
                            .buttonStyle(.plain).font(.body(13, .medium)).foregroundStyle(p.slate.color)
                            .writes(model)
                    }
                    Button(model.t("match.decline")) { decline() }
                        .buttonStyle(.plain).font(.body(13, .medium)).foregroundStyle(p.faint.color)
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.top, 14)
            }
            .scaleEffect(shown ? 1 : 0.92)
            .opacity(shown ? 1 : 0)
        }
        .onAppear {
            opened = Date()
            if snap { shown = true; return }
            withAnimation(.spring(duration: 0.55, bounce: 0.25)) { shown = true }
            Sound.play(.matchFound)
        }
        .environment(\.palette, p)
        .environment(\.colorScheme, .dark)
    }

    /// The stretch goal: a checkbox (S), and the goal line once it is on.
    @ViewBuilder private func stretchRow(_ c: JSON?) -> some View {
        let x = jsNumber(Double(model.rules.at("rank.stretch_pct").int ?? 125) / 100)
        VStack(spacing: 8) {
            Toggle(isOn: $stretchOn) {
                Text.join(Text(model.t("match.stretch")), Text("  \(model.t("match.stretch_hint", ["x": x]))").foregroundStyle(p.faint.color))
                    .font(.body(13.5)).foregroundStyle(p.ivory.color)
            }
            .toggleStyle(.checkbox)
            .keyboardShortcut(typing ? nil : KeyboardShortcut("s", modifiers: []))
            if stretchOn {
                ArenaField(placeholder: model.t("match.stretch_placeholder"), text: $stretchGoal,
                           onSubmit: { if let c, goalReady { go(c, warmup: false) } }, onFocus: { typing = $0 })
                    .frame(width: 420)
                Text(goalReady ? " " : model.t("match.stretch_needed")).font(.body(12)).foregroundStyle(p.faint.color)
            }
        }
        .padding(.top, 12)
    }

    /// False while a stretch goal is on but still empty (the start would be refused).
    private var goalReady: Bool {
        energy == "low" || !stretchOn || !stretchGoal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func switchButton(_ symbol: String, _ label: String, _ key: KeyEquivalent, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(p.gold.color).frame(width: 40, height: 40)
                .background(p.lacquer.color(0.8), in: Circle())
                .overlay(Circle().strokeBorder(p.line, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(depth: 0.9))
        .keyboardShortcut(typing ? nil : KeyboardShortcut(key, modifiers: []))
        .opacity(on ? 1 : 0)
        .disabled(!on)
        .help(label)
        .accessibilityLabel(label)
    }

    private func step(_ by: Int, _ champs: [JSON], _ c: JSON?) {
        guard !champs.isEmpty else { return }
        let i = champs.firstIndex { $0["id"].str == c?["id"].str } ?? 0
        champion = champs[(i + by + champs.count) % champs.count]["id"].str
    }

    private func go(_ c: JSON, warmup: Bool) {
        guard !busy else { return }
        busy = true
        let goal = stretchOn && !warmup && energy != "low" ? stretchGoal : nil
        Task {
            await model.beginMatch(champion: c["id"].str, task: found.task, deadline: found.deadline,
                                   warmup: warmup, energy: energy, stretchGoal: goal)
            busy = false
        }
    }

    private func decline() {
        withAnimation(.easeOut(duration: 0.2)) { model.matchFound = nil }
    }
}

/// The ring: ticks, a gold arc that drains in 12 seconds, then refills and breathes.
struct FoundRing<Center: View>: View {
    var opened: Date
    var magic: Magic
    var still: Bool
    @ViewBuilder var center: Center
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    private let drain: Double = 12
    /// After a minute of breathing the ring holds still: Match Found left open (you walked away)
    /// no longer draws thirty times a second all day (ERROR_PATTERNS P18).
    @State private var asleep = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still || asleep)) { ctx in
            let t = still ? drain * 0.3 : ctx.date.timeIntervalSince(opened)
            let left = t < drain ? 1 - t / drain : min(1, (t - drain) / 1.6)
            let resting = t >= drain
            let breath = resting ? 0.75 + 0.25 * sin((t - drain) * 1.6) : 1
            ZStack {
                // The inner disc in the Champion's color.
                Circle()
                    .fill(RadialGradient(colors: [magic.deep.color(0.95), p.abyss.color], center: .center, startRadius: 0, endRadius: 110))
                    .frame(width: 214, height: 214)
                    .overlay(Circle().strokeBorder(magic.mid.color(0.55), lineWidth: 1))
                // Ticks: lit where the arc still is.
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    for i in 0..<72 {
                        let a = Double(i) / 72 * 2 * .pi - .pi / 2
                        let lit = Double(i) / 72 <= left
                        let r1: CGFloat = i % 6 == 0 ? 112 : 115, r2: CGFloat = 120
                        var path = Path()
                        path.move(to: CGPoint(x: c.x + r1 * cos(a), y: c.y + r1 * sin(a)))
                        path.addLine(to: CGPoint(x: c.x + r2 * cos(a), y: c.y + r2 * sin(a)))
                        ctx.stroke(path, with: .color(lit ? p.gold.color(0.75) : p.gold.color(0.16)), lineWidth: i % 6 == 0 ? 1.6 : 1)
                    }
                }
                .frame(width: 260, height: 260)
                // The track and the timer arc.
                Circle().stroke(p.track.color, lineWidth: 6).frame(width: 254, height: 254)
                Circle()
                    .trim(from: 0, to: max(0.001, left))
                    .stroke(AngularGradient(colors: [p.goldLo.color, p.gold.color, p.goldHi.color], center: .center),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 254, height: 254)
                    .shadow(color: p.gold.color(0.6 * breath), radius: 10)
                    .opacity(breath)
                // The outer hairline.
                Circle().stroke(p.gold.color(0.45), lineWidth: 1).frame(width: 276, height: 276)
                center
                if resting {
                    Text(model.t("match.no_rush")).font(.body(12, .medium)).foregroundStyle(p.gold.color(0.85))
                        .offset(y: 158)
                        .transition(.opacity)
                }
            }
            .frame(width: 280, height: 280)
        }
        .task(id: opened) {
            asleep = false
            guard !still else { return }
            try? await Task.sleep(for: .seconds(drain + 60))
            if !Task.isCancelled { asleep = true }
        }
    }
}

/// One energy choice: the word, its minutes, its key.
struct EnergyPick: View {
    var title: String
    var minutes: String
    var key: String
    var on: Bool
    var action: () -> Void
    @Environment(\.palette) private var p
    @State var hover = false
    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).font(.body(13.5, .semibold)).foregroundStyle(on ? p.goldHi.color : p.ivory.color)
                    Text(key).font(.body(10.5, .semibold)).foregroundStyle(p.faint.color)
                }
                Text(minutes).font(.body(12)).monospacedDigit().foregroundStyle(on ? p.ivory.color : p.slate.color)
            }
            .frame(width: 118, height: 52)
            .background(on ? p.gold.color(0.12) : hover ? p.ivory.color(0.04) : p.lacquer.color(0.85), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? p.gold.color : hover ? p.lineStrong : p.line, lineWidth: on ? 1.5 : 1))
            .shadow(color: on ? p.gold.color(0.3) : .clear, radius: 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.96))
        .onHover { hover = $0 }
    }
}

/// The wide hextech Accept! button: dark with a glowing hex-blue edge, like the client's.
struct AcceptButton: View {
    var title: String
    var sub: String
    var action: () -> Void
    @Environment(\.palette) private var p
    @Environment(\.isEnabled) private var enabled
    @State var hover = false
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title).textCase(.uppercase).font(.display(19, bold: true)).tracking(2.5).foregroundStyle(p.ivory.color)
                Text(sub).font(.body(11.5, .medium)).monospacedDigit().foregroundStyle(p.hex.color(0.95))
            }
            .frame(width: 300, height: 60)
            .background(
                LinearGradient(colors: [p.hex.color(hover ? 0.32 : 0.2), p.abyss.color(0.95)], startPoint: .top, endPoint: .bottom),
                in: DecoShape(cut: 8))
            .overlay(DecoShape(cut: 8).strokeBorder(
                LinearGradient(colors: [p.hex.color, p.hex.color(0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
            .shadow(color: p.hex.color(hover ? 0.75 : 0.5), radius: hover ? 18 : 12)
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(PressStyle(depth: 0.97))
        .onHover { hover = $0 }
    }
}
