// The running match (UI passes U3 and U3b, November 22, 2026): a full-window focus room,
// always dark whatever the season. Gold frames the information; the Champion's own magic
// IS the information. Quiet while you work; big moments only at the win, at each quarter,
// and at the full match. Progress is read from the clock every frame, so everything is
// right again the moment the Mac wakes. Moments fire only on a live change: reopening the
// arena later just shows the new state without replaying it.

import ArenaCore
import SwiftUI

struct ArenaView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var systemReduce

    // Moments (each with the time it started)
    @State var lastStage: Int? = nil
    @State var lastCounts: Bool? = nil
    @State var lastTick: Int? = nil
    @State var freshTick: (i: Int, at: Date)? = nil
    @State var burstAt: Date? = nil
    @State var fullAt: Date? = nil
    @State var rippleAt: Date? = nil
    @State var flare: (i: Int, at: Date)? = nil
    @State var banner: Banner? = nil
    @State var stageToast: (stage: Int, at: Date)? = nil
    @State var timeUpHandled = false
    @State var matchID = ""

    struct Banner: Equatable { var big: String; var sm: String; var ult: Bool; var at: Date }

    private var reduce: Bool { systemReduce || model.state["reduce_motion"].on }

    var body: some View {
        let n = model.matchNumbers()
        let m = n?.m ?? .null
        let champ = model.champion(m["champion_id"].str)
        let magic = Magic.of(m["champion_color"].string ?? champ?["color"].string)
        ZStack {
            ArenaBackdrop(magic: magic, reduce: reduce)

            VStack(spacing: 18) {
                Spacer(minLength: 10)
                top(m, champ)
                dial(magic)
                    .opacity(model.matchPaused ? 0.45 : 1)
                    .animation(.easeInOut(duration: 0.4), value: model.matchPaused)
                stages(magic)
                quest(m)
                    .opacity(banner != nil || stageToast != nil ? 0 : 1)
                    .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.35), value: stageToast?.stage)
                actions(magic)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(model.matchPaused ? model.t("match.paused_for", ["time": Fmt.clock(model.pauseSeconds(at: ctx.date))]) : model.t("match.pause_note"))
                        .font(.body(12)).foregroundStyle(model.matchPaused ? A_CREAM.color : Color(hex: "#5B5A56"))
                }
                Spacer(minLength: 10)
            }
            .padding(24)

            if let b = banner { BannerView(banner: b, magic: magic).allowsHitTesting(false) }
            if let tst = stageToast { StageToast(stage: tst.stage, text: model.t("match.stage_\(tst.stage)"), magic: magic).allowsHitTesting(false).offset(y: 230) }

            VStack {
                HStack {
                    Spacer()
                    Button { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { model.arenaOpen = false } } label: {
                        HStack(spacing: 8) { Text(model.t("common.hide").uppercased()).tracking(1.2); Kbd(key: "Esc") }
                            .font(.body(12, .medium)).foregroundStyle(A_GREY.color)
                            .padding(.horizontal, 12).frame(height: 32)
                            .overlay(Rectangle().strokeBorder(Color(hex: "#3C3C41"), lineWidth: 1))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle(depth: 0.965))
                    .keyboardShortcut(.cancelAction)
                }
                Spacer()
            }
            .padding(.top, 20).padding(.trailing, 22)
        }
        .environment(\.colorScheme, .dark)
        .task(id: m["id"].str) { await watch() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.t("match.running"))
    }

    // MARK: Parts

    private func top(_ m: JSON, _ champ: JSON?) -> some View {
        HStack(spacing: 12) {
            if let champ { Crest(tier: champ.at("rank.crest_tier").str, size: 34) }
            VStack(alignment: .leading, spacing: 2) {
                Text(m["champion_name"].str).font(.display(19, bold: true)).tracking(1.9).foregroundStyle(A_CREAM.color)
                if let champ {
                    Text("\(champ.at("rank.display_name").str) · \(champ.at("rank.lp").i) \(model.t("common.lp"))".uppercased())
                        .font(.body(11.5, .semibold)).tracking(1.8).foregroundStyle(A_GREY.color)
                }
            }
            if m["is_warmup"].on {
                Text(model.t("match.warmup")).font(.body(12, .medium)).foregroundStyle(A_CREAM.color)
                    .padding(.horizontal, 9).frame(height: 24).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(A_GOLD_LO.color, lineWidth: 1))
            }
        }
    }

    private func dial(_ magic: Magic) -> some View {
        TimelineView(.animation(minimumInterval: reduce ? 1 : 1.0 / 60, paused: false)) { ctx in
            let n = model.matchNumbers(at: ctx.date)
            let progress = n?.progress ?? 0
            let counts = (n?.elapsed ?? 0) >= model.minWinSeconds
            let warm = n?.m["is_warmup"].on ?? false
            let final = (n?.left ?? 99) <= 60
            let frame = DialFrame(
                progress: progress,
                winAt: warm ? nil : model.minWinSeconds / max(1, n?.total ?? 1),
                counts: counts,
                magic: magic,
                final: final,
                t: reduce ? 0 : ctx.date.timeIntervalSinceReferenceDate,
                burst: burstAt.map { ctx.date.timeIntervalSince($0) },
                full: fullAt.map { ctx.date.timeIntervalSince($0) },
                freshTick: freshTick.flatMap { ctx.date.timeIntervalSince($0.at) < 0.9 ? $0.i : nil })
            ZStack {
                Canvas { g, sz in ArenaDialArt.draw(&g, sz, frame) }
                if let r = rippleAt {
                    let k = min(1, ctx.date.timeIntervalSince(r) / 1.4)
                    if k < 1 {
                        Circle().strokeBorder(magic.pale.color(0.7 * (1 - k)), lineWidth: 2)
                            .scaleEffect(0.94 * 0.86 + 0.22 * k)
                    }
                }
                DialCenter(n: n, counts: counts, warm: warm, final: final, magic: magic, model: model)
            }
        }
        .frame(width: 500, height: 500)
        .frame(maxWidth: 500, maxHeight: 500)
        .aspectRatio(1, contentMode: .fit)
        .layoutPriority(1)
    }

    private func stages(_ magic: Magic) -> some View {
        TimelineView(.animation(minimumInterval: reduce ? 1 : 1.0 / 30, paused: false)) { ctx in
            let progress = model.matchNumbers(at: ctx.date)?.progress ?? 0
            let st = stageStates(progress)
            let final = (model.matchNumbers(at: ctx.date)?.left ?? 99) <= 60
            HStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { i in
                    if i > 0 {
                        let on = st[i - 1] == .done
                        Rectangle()
                            .fill(on ? AnyShapeStyle(LinearGradient(colors: [magic.mid.color, magic.bright.color], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(A_GOLD_DK.color))
                            .frame(width: 22, height: 2)
                            .shadow(color: on ? magic.bright.color(0.7) : .clear, radius: 4)
                            .padding(.leading, i == 3 ? 6 : 0)
                    }
                    StageSlot(index: i, state: st[i], magic: magic, t: reduce ? 0 : ctx.date.timeIntervalSinceReferenceDate,
                              flare: flare.flatMap { $0.i == i ? ctx.date.timeIntervalSince($0.at) : nil }, final: final, reduce: reduce)
                }
            }
        }
        .accessibilityLabel(model.t("match.stages_label", ["done": stageStates(model.matchNumbers()?.progress ?? 0).filter { $0 == .done }.count]))
    }

    private func quest(_ m: JSON) -> some View {
        VStack(spacing: 6) {
            Text(m["task_title"].on ? m["task_title"].str : m["deadline_title"].on ? m["deadline_title"].str : model.t("match.no_quest"))
                .font(.display(19, bold: true)).tracking(1.1).foregroundStyle(A_CREAM.color).multilineTextAlignment(.center)
            if m["next_action"].on {
                Text.join(Text("\(model.t("match.next_step")): ").foregroundStyle(A_GOLD.color).fontWeight(.semibold), Text(m["next_action"].str).foregroundStyle(A_GREY.color))
                    .font(.body(14)).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: 560)
    }

    private func actions(_ magic: Magic) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let counts = (model.matchNumbers(at: ctx.date)?.elapsed ?? 0) >= model.minWinSeconds
            let paused = model.matchPaused
            HStack(spacing: 12) {
                Button { Task { await model.togglePause() } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: paused ? "play.fill" : "pause.fill")
                        Text(paused ? model.t("match.resume_play") : model.t("match.pause"))
                    }
                    .frame(minWidth: 120)
                }
                .buttonStyle(ArenaActionStyle(gold: paused, magic: magic))
                .help("\(paused ? model.t("match.resume_menu") : model.t("match.pause_menu")) (Space, \u{2325}\u{2318}P)")
                .writes(model)
                if counts {
                    Button { model.sheet = .outcome(fromTimer: false) } label: {
                        HStack(spacing: 8) { Image(systemName: "checkmark"); Text(model.t("match.finish")) }.frame(minWidth: 148)
                    }
                    .buttonStyle(ArenaActionStyle(gold: !paused, magic: magic))   // while paused, Resume leads
                    .keyboardShortcut(.return, modifiers: .command)
                    .writes(model)
                } else {
                    Button { model.endMatch() } label: { Text(model.t("match.end")).frame(minWidth: 148) }
                        .buttonStyle(ArenaActionStyle(gold: false, magic: magic))
                        .writes(model)
                }
            }
        }
    }

    // MARK: Moments

    /// Watches the clock four times a second and fires each moment once, on a live change.
    private func watch() async {
        lastStage = nil; lastCounts = nil; lastTick = nil; timeUpHandled = false
        while !Task.isCancelled {
            if let n = model.matchNumbers() {
                let stage = stageStates(n.progress).filter { $0 == .done }.count
                let counts = n.elapsed >= model.minWinSeconds
                let tick = Int(floor(n.progress * 60))
                let now = Date()
                if let prevTick = lastTick, tick > prevTick { freshTick = (tick - 1, now) }
                if let prev = lastStage, stage > prev, stage < 4 {
                    flare = (stage - 1, now)
                    rippleAt = now
                    stageToast = (stage, now)
                    clearLater(after: 2.6) { stageToast = nil }
                }
                if let prev = lastCounts, counts, !prev, !n.m["is_warmup"].on {
                    burstAt = now
                    banner = Banner(big: model.t("match.win_banner"), sm: model.t("match.win_banner_sub", ["min": Int((model.minWinSeconds / 60).rounded())]), ult: false, at: now)
                    clearLater(after: 2.7) { banner = nil }
                }
                if n.left <= 0 && !timeUpHandled {
                    timeUpHandled = true
                    let live = lastStage != nil
                    if live {
                        fullAt = now
                        flare = (3, now)
                        banner = Banner(big: model.t("match.ult_banner"), sm: model.t("match.ult_banner_sub", ["min": n.m["planned_minutes"].i]), ult: true, at: now)
                        clearLater(after: 2.7) { banner = nil }
                    }
                    let wait = live ? (reduce ? 0.9 : 2.4) : 0
                    try? await Task.sleep(for: .seconds(wait))
                    if model.state["active_match"].on && model.sheet == nil { model.sheet = .outcome(fromTimer: true) }
                }
                lastStage = stage; lastCounts = counts; lastTick = tick
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    private func clearLater(after s: Double, _ f: @escaping () -> Void) {
        Task { try? await Task.sleep(for: .seconds(s)); withAnimation(.easeOut(duration: 0.3)) { f() } }
    }
}

// MARK: - The room

struct ArenaBackdrop: View {
    var magic: Magic
    var reduce: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: reduce ? 60 : 1.0 / 20, paused: reduce)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                ZStack {
                    Color(hex: "#06111F")
                    RadialGradient(stops: [.init(color: magic.deep.color(0.42), location: 0), .init(color: Color(hex: "#06111F"), location: 0.48),
                                           .init(color: A_VOID.color, location: 0.82)],
                                   center: UnitPoint(x: 0.5, y: 0.44), startRadius: 0, endRadius: max(g.size.width, g.size.height) * 0.62)
                    Rays(count: 48, alpha: 0.07)
                        .frame(width: max(g.size.width, g.size.height) * 1.6, height: max(g.size.width, g.size.height) * 1.6)
                        .rotationEffect(.degrees(reduce ? 0 : (t / 360).truncatingRemainder(dividingBy: 1) * 360))
                        .opacity(0.5)
                        .position(x: g.size.width / 2, y: g.size.height / 2)
                    let breathe = reduce ? 0.5 : 0.5 + 0.5 * sin(t * 2 * .pi / 8)
                    Circle()
                        .fill(RadialGradient(stops: [.init(color: magic.bright.color(0.1), location: 0), .init(color: magic.bright.color(0.03), location: 0.55),
                                                     .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: 380))
                        .frame(width: 760, height: 760)
                        .scaleEffect(0.96 + 0.08 * breathe)
                        .opacity(0.6 + 0.4 * breathe)
                        .position(x: g.size.width / 2, y: g.size.height * 0.46)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(true)
        .contentShape(Rectangle())
    }
}

/// The time in the middle of the dial: gold-on-cream digits that roll as they change.
struct DialCenter: View {
    var n: (m: JSON, total: Double, elapsed: Double, left: Double, progress: Double)?
    var counts: Bool
    var warm: Bool
    var final: Bool
    var magic: Magic
    var model: AppModel

    var body: some View {
        let left = n?.left ?? 0
        let text = Fmt.clock(left)
        let gradient = final
            ? LinearGradient(stops: [.init(color: Color(hex: "#FFF8E1"), location: 0), .init(color: Color(hex: "#F3D58A"), location: 0.5), .init(color: Color(hex: "#C89B3C"), location: 1)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(stops: [.init(color: Color(hex: "#FBF6EA"), location: 0), .init(color: Color(hex: "#F0E6D2"), location: 0.45), .init(color: Color(hex: "#C8AA6E"), location: 1)], startPoint: .top, endPoint: .bottom)
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(Array(text.enumerated()), id: \.offset) { i, ch in
                    Text(String(ch))
                        .font(.display(84, bold: true))
                        .foregroundStyle(gradient)
                        .frame(width: ch == ":" ? 28 : 58)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.spring(duration: 0.42, bounce: 0.35), value: text)
                        .opacity(ch == ":" ? 0.8 : 1)
                }
            }
            .shadow(color: final ? Color(hex: "#F0C86E", 0.6) : Color(hex: "#C8AA6E", 0.25), radius: final ? 26 : 14, y: 2)
            // On the graphics card: each second the digits roll for 0.42 s, and every frame of it
            // drew the gold digits and their glow again on the processor (about half of the
            // arena's cost, self-test November 25, 2026).
            .drawingGroup()
            Text(model.t("match.left_of", ["min": n?.m["planned_minutes"].i ?? 0]).uppercased())
                .font(.body(11.5, .semibold)).tracking(1.8).foregroundStyle(A_GREY.color).padding(.top, 8)
            HStack(spacing: 8) {
                Rectangle().fill(counts || warm ? magic.bright.color : .clear).frame(width: 7, height: 7)
                    .overlay(Rectangle().strokeBorder(counts || warm ? magic.pale.color : A_GOLD.color, lineWidth: 1))
                    .rotationEffect(.degrees(45))
                    .shadow(color: counts || warm ? magic.bright.color : .clear, radius: 4)
                Text(sub.uppercased()).font(.body(11.5, .semibold)).tracking(1.4).monospacedDigit()
            }
            .foregroundStyle(counts || warm ? magic.pale.color : A_GREY.color)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(counts || warm ? magic.bright.color(0.08) : .clear)
            .overlay(Rectangle().strokeBorder(counts || warm ? magic.bright.color(0.55) : A_GOLD_DK.color, lineWidth: 1))
            .padding(.top, 14)
            .animation(.easeInOut(duration: 0.6), value: counts)
        }
        .accessibilityElement(children: .combine)
    }

    private var sub: String {
        guard let n else { return "" }
        if warm { return model.t("match.focused", ["min": Int(n.elapsed / 60)]) }
        let toWin = model.minWinSeconds - n.elapsed
        return toWin <= 0 ? model.t("match.secured", ["min": Int(n.elapsed / 60)]) : model.t("match.counts_in", ["time": Fmt.clock(toWin)])
    }
}

// MARK: - The 4 stages

/// One stage slot (November 23, 2026): a painted spell on a navy tile, and ONE glow. The spells
/// grow from a spark to a meteor, and the glow grows with them: each stage is brighter and
/// wider than the one before. Locked: no glow. Charging: the glow breathes. Done: it holds.
/// The moment a stage finishes, the glow flashes and a ring goes out once.
struct StageSlot: View {
    var index: Int
    var state: StageState
    var magic: Magic
    var t: Double
    var flare: Double?          // seconds since this stage finished, for the flash
    var final: Bool
    var reduce: Bool

    private var ult: Bool { index == 3 }
    private var size: CGFloat { ult ? 72 : 56 }
    private var beat: Double { final && ult ? 1 : [3.6, 3.2, 2.8, 2.4][index] }
    /// How strong this stage's glow is, from the spark (Q) to the meteor (R).
    private var power: Double { [0.4, 0.55, 0.7, 1.0][index] }

    var body: some View {
        let lock = state == .lock, charge = state == .charge
        let wave = reduce ? 0.5 : 0.5 + 0.5 * sin(t * 2 * .pi / beat)
        let flareK = ArenaDialArt.pulse(flare, ult ? 2.4 : 1.5)
        let level: Double = lock ? 0 : min(1, power * (charge ? 0.45 + 0.4 * wave : 0.8) + 0.6 * flareK)
        ZStack {
            Rectangle().fill(Color(hex: "#0A1428"))
            SpellIcon(index: index, locked: lock, magic: magic, glow: level)
        }
        .frame(width: size, height: size)
        .clipped()
        .overlay(Rectangle().strokeBorder(border(lock, charge, wave), lineWidth: ult ? 2 : 1.5))
        .overlay {
            if ult {
                Rectangle().strokeBorder(lock ? A_GOLD_LO.color : magic.bright.color(0.7), lineWidth: 1).padding(-4)
            }
        }
        .overlay {
            // A stage just finished: one ring goes out.
            if flareK > 0, let f = flare {
                let k = min(1, f / (ult ? 1.8 : 1.3))
                Rectangle().strokeBorder(magic.pale.color(0.8 * (1 - k)), lineWidth: 1.5)
                    .scaleEffect(1 + (ult ? 1.1 : 0.6) * k)
            }
        }
        // The one glow outside the tile: wider and stronger with each stage.
        .shadow(color: magic.bright.color(0.6 * level), radius: CGFloat(4 + 14 * power) * CGFloat(0.6 + 0.4 * level))
        .scaleEffect(1 + (ult ? 0.3 : 0.15) * flareK)
        .opacity(lock ? 0.5 : 1)
        .zIndex(flareK > 0 ? 2 : 0)
    }

    private func border(_ lock: Bool, _ charge: Bool, _ wave: Double) -> Color {
        if lock { return A_GOLD_LO.color }
        if charge { return magic.bright.color(0.55 + 0.4 * wave) }
        return ult ? magic.pale.color : magic.bright.color
    }
}

// MARK: - Announcements

struct BannerView: View {
    var banner: ArenaView.Banner
    var magic: Magic
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { ctx in
            let x = min(1, ctx.date.timeIntervalSince(banner.at) / 2.7)
            let open = min(1, x / 0.14)
            let fade = x < 0.78 ? 1 : max(0, 1 - (x - 0.78) / 0.22)
            let letter = x < 0.2 ? 0.6 - 0.32 * (x / 0.2) : 0.28 + 0.02 * ((x - 0.2) / 0.8)
            VStack(spacing: 10) {
                Text(banner.big.uppercased())
                    .font(.display(banner.ult ? 54 : 46, bold: true))
                    .tracking((banner.ult ? 54 : 46) * letter)
                    .foregroundStyle(banner.ult ? Color.white : magic.pale.color)
                    .shadow(color: magic.bright.color(0.9), radius: 22)
                    .shadow(color: magic.bright.color(0.5), radius: 50)
                    .opacity(min(1, x / 0.2))
                Text(banner.sm.uppercased()).font(.body(13, .semibold)).tracking(2.6).foregroundStyle(A_CREAM.color)
            }
            .frame(maxWidth: .infinity).frame(height: 120)
            .background(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Color(hex: "#010A13", 0.9), location: 0.25),
                                               .init(color: Color(hex: "#010A13", 0.9), location: 0.75), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            .overlay(alignment: .top) { LinearGradient(colors: [.clear, magic.bright.color, .clear], startPoint: .leading, endPoint: .trailing).frame(height: 1) }
            .overlay(alignment: .bottom) { LinearGradient(colors: [.clear, magic.bright.color, .clear], startPoint: .leading, endPoint: .trailing).frame(height: 1) }
            .mask(Rectangle().scaleEffect(x: open, y: 1))
            .opacity(fade)
        }
        .offset(y: -40)
    }
}

struct StageToast: View {
    var stage: Int
    var text: String
    var magic: Magic
    var body: some View {
        HStack(spacing: 10) {
            SpellIcon(index: stage - 1, locked: false, magic: magic).frame(width: 24, height: 24)
                .overlay(Rectangle().strokeBorder(magic.bright.color(0.7), lineWidth: 1))
            Text(text.uppercased()).font(.display(13, bold: true)).tracking(2.1)
        }
        .foregroundStyle(magic.pale.color)
        .padding(.horizontal, 20).padding(.vertical, 9)
        .background(Color(hex: "#010A13", 0.94))
        .overlay(Rectangle().strokeBorder(magic.bright.color(0.6), lineWidth: 1))
        .shadow(color: magic.bright.color(0.4), radius: 11)
        .transition(.opacity.combined(with: .offset(y: 8)))
    }
}

// MARK: - The arena's buttons (U3b: the app's own design, with a shine)

/// Hover (November 23, 2026): quiet, like a real button. The fill lifts a little, the edge takes
/// the Champion's color, and a thin line of light sits on the top edge. No halo, no moving band,
/// nothing that breathes. A press sinks.
struct ArenaActionStyle: ButtonStyle {
    var gold: Bool
    var magic: Magic
    @State var hover = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 3)
        return configuration.label
            .font(.body(15, gold ? .semibold : .medium))
            .padding(.horizontal, 22)
            .frame(height: 46)
            .foregroundStyle(gold ? Color(hex: "#1B1409") : (hover ? magic.pale.color : A_CREAM.color))
            .background {
                if gold {
                    LinearGradient(stops: [.init(color: A_GOLD.mix(RGB(255, 255, 255), hover ? 0.42 : 0.32).color, location: 0),
                                           .init(color: A_GOLD.mix(RGB(255, 255, 255), hover ? 0.1 : 0).color, location: 0.55),
                                           .init(color: A_GOLD.mix(RGB(0, 0, 0), 0.18).color, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                } else {
                    LinearGradient(colors: [magic.bright.color(hover ? 0.16 : 0), magic.bright.color(hover ? 0.06 : 0)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
            .overlay(alignment: .top) {
                // The line of light on the top edge.
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, (gold ? Color.white : magic.pale.color).opacity(hover ? 0.8 : 0), .clear],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: 1).padding(.horizontal, 6)
            }
            // One small, tight shadow under the button: depth, not glow.
            .shadow(color: .black.opacity(hover && !pressed ? 0.35 : 0), radius: 3, y: 2)
            .offset(y: hover && !pressed ? -1 : 0)
            .scaleEffect(pressed ? 0.97 : 1)
            .brightness(pressed ? -0.06 : 0)
            .animation(.easeOut(duration: 0.15), value: hover)
            .animation(pressed ? .easeOut(duration: 0.07) : .spring(duration: 0.3, bounce: 0.2), value: pressed)
            .opacity(enabled ? 1 : 0.45)
            .onHover { hover = $0 }
    }

    private var borderColor: Color {
        if gold { return A_GOLD.mix(RGB(255, 255, 255), hover ? 0.6 : 0.45).color }
        return hover ? magic.bright.color(0.9) : A_GOLD.color(0.38)
    }
}
