// The Still Pool (docs/STILL_POOL.md): the cave of the Iron Saint. A painted cave drawn full
// window; the reading lives in it. The Saint stands in the pool, and the Keeper kneels before
// her. Click the Keeper (or press Space) and she prays: the lanterns come down and go dark, the
// Saint thinks (Apple's on-device model reads the app's own count, InsiderModel.swift), and the
// answer lights the cave again. Lanterns in the air are what works, koi in the water are
// setbacks, lotus on the water are next steps. One card of stone and gold on the right shows
// the whole reading; a click on a thing in the cave shows its part.

import ArenaCore
import SwiftUI

/// One moment of the moving scene for the motion check (./build.sh poolframes), drawn offscreen.
struct PoolCheck {
    var t: Double
    var motion: PoolMotion
    var consulting = false
    var asleep: Bool? = nil
    var hovered: String? = nil
}

/// The part of the reading the card shows.
enum PoolFilter: String, CaseIterable {
    case all, works, setbacks, steps, ideas, count, past
    /// The part a kind of thing in the cave belongs to.
    static func of(_ kind: PoolThing.Kind) -> PoolFilter {
        switch kind { case .lantern: .works; case .koi: .setbacks; case .lotus: .steps; default: .all }
    }
}

struct StillPoolView: View {
    /// For snapshots: what is open: "saint" (the whole reading), "lantern", "koi", "lotus" (that
    /// part, its first thing in front), "ideas", "count", "past", or "pray" (the prayer, no card).
    var open: String? = nil
    /// For the motion check: draw the moving scene at this moment, with this staged motion.
    var check: PoolCheck? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var active
    @State private var motion = PoolMotion()
    @State private var start = Date()
    @State private var hovered: String? = nil
    @State private var cardOpen = false
    @State private var filter = PoolFilter.all
    /// The thing whose item is in front in the card, and the thing whose item is under the pointer there.
    @State private var focus: String? = nil
    @State private var linked: String? = nil
    @State private var consulting = false
    @State private var problem: String? = nil
    @State private var shown: String? = nil
    /// Lotus that are turning to dust (their quests exist already).
    @State private var leaving: [PoolThing] = []
    /// Set when the art is decoded, so a still page draws it then.
    @State private var artReady = false
    /// The place's name shows when the page opens, then fades so the cave is left alone.
    @State private var named = false
    @State private var restUntil: Date? = nil

    private var still: Bool { (snap && check == nil) || reduceMotion }
    private var now: Double { check?.t ?? Date().timeIntervalSince(start) }
    /// The motion the scene reads: the page's own, or the motion check's.
    private var live: PoolMotion { check?.motion ?? motion }
    private var layout: PoolLayout { PoolLayout.shared }

    /// What the page shows now, from the app's state.
    private struct Now {
        var sheet: JSON
        var readings: [JSON]
        var reading: JSON?
        var status: InsiderOracle.Status
        /// A prayer may begin with Space or a click on the Keeper: all is ready, and the Saint has not spoken today.
        var canPray: Bool
        /// A prayer may begin from the card's held "Pray again": all is ready, even if she has spoken today.
        var canAsk: Bool
        /// The Saint has spoken today (rules insider.prayers_per_day; the day begins at 04:00).
        var spoken: Bool
        var resting: Bool
        var things: [PoolThing]
        var labels: [String: String]
    }

    /// After a reading, a new prayer waits a short time, so a stray Space does not ask the Saint twice.
    private var resting: Bool { restUntil.map { $0 > Date() } ?? false }

    private func rest(from at: Date) {
        let until = at.addingTimeInterval(Double(model.rules.at("insider.pray_cooldown_seconds").i))
        guard until > Date() else { restUntil = nil; return }
        restUntil = until
        Task {
            try? await Task.sleep(for: .seconds(until.timeIntervalSinceNow + 0.05))
            if restUntil == until { restUntil = nil }
        }
    }

    private func current() -> Now {
        let sheet = model.pageData["insider_facts"] ?? .null
        let readings = (model.pageData["insider_readings"] ?? .null).list
        let reading = readings.first { $0["id"].str == shown } ?? readings.first
        let status = InsiderOracle.status
        let quests = Set(model.state["open_tasks"].list.map { StillPool.key($0["title"].str) })
        var things = StillPool.things(reading: reading, openQuests: quests, places: layout.places)
        for l in leaving where !things.contains(where: { $0.id == l.id }) { things.append(l) }
        // The Saint speaks once a day; the day begins at 04:00, as every day of the game does.
        let spoken = StillPool.readingsToday(readings.map { $0["created_at"].str }, now: Date(), dayStartHour: model.rules.at("day_start_hour").int ?? 4)
            >= max(1, model.rules.at("insider.prayers_per_day").int ?? 1)
        let canAsk = status == .ready && sheet["enough"].on && !consulting && !resting && model.canWrite
        var labels: [String: String] = [:]
        for th in things {
            switch th.kind {
            // Two lines: what it is, then what it says or does (PoolScene.name draws them, centered).
            case .keeper: labels[th.id] = model.t(status != .ready ? "insider.pool.labels.keeper_asleep" : spoken ? "insider.pool.labels.keeper_tomorrow"
                                                  : resting ? "insider.pool.labels.keeper_resting" : "insider.pool.labels.keeper")
            case .saint: labels[th.id] = model.t("insider.pool.labels.saint")
            case .lantern: labels[th.id] = model.t("insider.pool.labels.lantern_kind") + "\n" + (th.data["title"].on ? th.data["title"].str : model.t("insider.pool.labels.lantern"))
            case .koi: labels[th.id] = model.t("insider.pool.labels.koi_kind") + "\n" + th.data["name"].str
            case .lotus: labels[th.id] = model.t("insider.pool.labels.lotus_kind") + "\n" + th.data["action"].str
            }
        }
        return Now(sheet: sheet, readings: readings, reading: reading, status: status,
                   canPray: canAsk && !spoken, canAsk: canAsk, spoken: spoken, resting: resting, things: things, labels: labels)
    }

    /// In a snapshot: the card's part and the thing in front, from `open`.
    private func staged(_ c: Now) -> (open: Bool, filter: PoolFilter, focus: String?) {
        guard snap, let open, open != "pray" else { return (cardOpen, filter, focus) }
        if let kind = PoolThing.Kind(rawValue: open), kind != .saint, kind != .keeper {
            return (true, PoolFilter.of(kind), c.things.first { $0.kind == kind }?.id)
        }
        return (true, PoolFilter(rawValue: open) ?? .all, nil)
    }

    var body: some View {
        let c = current()
        let card = staged(c)
        let praying = consulting || (snap && open == "pray")
        GeometryReader { geo in
            // A narrow window (split screen): the card comes up from the bottom instead.
            let narrow = geo.size.width < 820
            let cardWidth = narrow ? geo.size.width - 24 : min(440, max(380, geo.size.width * 0.34))
            let _ = aim(geo.size, open: card.open, narrow: narrow, cardWidth: cardWidth)
            let _ = { model.poolKeys = { press in keys(press, c) } }()
            let _ = { model.poolPrayAgain = { pray(current(), again: true) } }()
            let origin = geo.frame(in: .global).origin
            let _ = { model.poolSpot = { name in
                guard let th = c.things.first(where: { $0.id == name }) ?? c.things.first(where: { $0.kind.rawValue == name }) else { return nil }
                let b = scene(c, geo.size, at: still ? 0 : now, focus: card.focus, praying: praying).bounds(th)
                return CGPoint(x: origin.x + b.midX, y: origin.y + b.midY)
            } }()
            ZStack(alignment: .topLeading) {
                // 30 frames a second; 15 in Low Power Mode. It stops while the window is not the active one.
                TimelineView(.animation(minimumInterval: ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 15 : 1.0 / 30,
                                        paused: still || !active || check != nil)) { ctx in
                    Canvas { g, size in
                        scene(c, size, at: check?.t ?? (still ? 0 : ctx.date.timeIntervalSince(start)), focus: card.focus, praying: praying).draw(&g)
                    }
                }
                // The cave fades in when its art is decoded (a moment after the page opens).
                .opacity(artReady || snap ? 1 : 0)
                .animation(.easeOut(duration: 0.45), value: artReady)
                .contentShape(Rectangle())
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case let .active(at):
                        motion.target = CGPoint(x: -(at.x / max(1, geo.size.width) * 2 - 1), y: -(at.y / max(1, geo.size.height) * 2 - 1))
                        // The card is over the cave: nothing under it is pointed at.
                        let covered = card.open && (narrow ? at.y > geo.size.height * 0.45 : at.x > geo.size.width - cardWidth - 28)
                        let hit = covered ? nil : scene(c, geo.size, at: still ? 0 : now, focus: card.focus, praying: praying).hit(at)?.id
                        if hit != hovered { hovered = hit }
                    case .ended:
                        motion.target = .zero
                        hovered = nil
                    }
                }
                .onTapGesture(coordinateSpace: .local) { at in
                    if let th = scene(c, geo.size, at: still ? 0 : now, focus: card.focus, praying: praying).hit(at) { activate(th, c) } else { close() }
                }
                .pointerStyle(hovered == nil ? .default : .link)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.t("insider.title"))
                .accessibilityChildren {
                    ForEach(StillPool.walk(c.things)) { th in
                        Button((c.labels[th.id] ?? th.id).replacingOccurrences(of: "\n", with: ": ")) { activate(th, c) }
                    }
                }

                // The place's name, quietly.
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.t("insider.title")).font(.display(narrow ? 30 : 42)).foregroundStyle(p.ivory.color(0.95))
                    if !narrow { Rectangle().fill(p.gold.color(0.7)).frame(width: 64, height: 1.5) }
                    if !narrow {
                        Text(model.t("insider.subtitle")).font(.body(15)).foregroundStyle(p.ivory.color(0.72))
                            .frame(maxWidth: 400, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .shadow(color: .black.opacity(0.8), radius: 8)
                .padding(.leading, 28).padding(.top, 22)
                .opacity(named || snap ? 1 : 0)
                .offset(y: named || snap || reduceMotion ? 0 : 8)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                // How to use the place, until the first reading; and what is happening during a prayer.
                if !card.open, praying || c.reading == nil {
                    Text(model.t(praying ? "insider.consulting" : "insider.pool.hint")).font(.body(13)).foregroundStyle(p.ivory.color(0.8))
                        .frame(maxWidth: 520, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        .shadow(color: .black.opacity(0.9), radius: 6)
                        .padding(.leading, 28).padding(.bottom, 54)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .allowsHitTesting(false)
                }

                // The sound's two switches, small, in the corner.
                if !snap {
                    SanctumSoundSwitches()
                        .padding(.leading, 58).padding(.bottom, 16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }

                if card.open {
                    PoolCard(filter: snap ? .constant(card.filter) : $filter, focus: card.focus, linked: $linked,
                             reading: c.reading, sheet: c.sheet, readings: c.readings, things: c.things, status: c.status,
                             consulting: consulting, problem: problem, canPray: c.canPray, resting: c.resting, spoken: c.spoken, canAsk: c.canAsk,
                             pray: { pray(c) }, prayAgain: { pray(c, again: true) },
                             showReading: { id in shown = id; motion.prayFrom = motion.prayFrom ?? now; motion.arrivedAt = now; SanctumSound.play(.sanctumRecall) },
                             released: { id in if let th = c.things.first(where: { $0.id == id }) { release(th) } },
                             blessed: bless,
                             close: close)
                        .frame(width: cardWidth)
                        .frame(maxHeight: narrow ? geo.size.height * 0.56 : geo.size.height - 48, alignment: narrow ? .bottom : .top)
                        .padding(narrow ? EdgeInsets(top: 0, leading: 12, bottom: 12, trailing: 12) : EdgeInsets(top: 24, leading: 0, bottom: 24, trailing: 24))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: narrow ? .bottom : .topTrailing)
                        .transition(.opacity.combined(with: narrow ? .offset(y: 24) : .offset(x: 24)))
                }
            }
            .animation(still ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3), value: card.open)
            .clipped()
        }
        .background(Color(hex: "#05070B"))
        .onAppear {
            PoolArt.preload { artReady = true }
            if !snap, check == nil { SanctumSound.enter(model) }
        }
        // A break's music takes the Sanctum's music's place, and gives it back.
        .onChange(of: BreakAmbience.state.playing) { _, _ in SanctumSound.refresh(model) }
        // A thing pointed at (or walked to with the arrows) answers with one small note.
        .onChange(of: hovered) { _, id in if id != nil, !cardOpen || linked == nil { SanctumSound.play(.sanctumHover) } }
        .task {
            if let at = model.poolAnsweredAt { rest(from: at) }
            // Like the name of a new place in a game: it rises in, stays, and leaves.
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { named = true }
            try? await Task.sleep(for: .seconds(max(1, model.rules.at("insider.pool_title_seconds").i)))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.2)) { named = false }
        }
        .onChange(of: cardOpen) { _, on in model.poolOpen = on ? (focus ?? filter.rawValue) : nil }
        .onChange(of: focus) { _, id in model.poolOpen = cardOpen ? (id ?? filter.rawValue) : nil }
        .onChange(of: filter) { _, f in
            model.poolOpen = cardOpen ? (focus ?? f.rawValue) : nil
            if cardOpen { SanctumSound.play(.sanctumTurn) }
            // Another part of the reading: the thing that was in front no longer is.
            if let id = focus, let th = current().things.first(where: { $0.id == id }), PoolFilter.of(th.kind) != f { focus = nil }
        }
        .onDisappear {
            SanctumSound.leave()
            model.poolKeys = nil
            model.poolPrayAgain = nil
            model.poolSpot = nil
            model.poolOpen = nil
            PoolArt.purge()
        }
    }

    /// Where the view should rest: slid left while a card is open on the right, lifted while one
    /// is open at the bottom.
    private func aim(_ size: CGSize, open: Bool, narrow: Bool, cardWidth: CGFloat) {
        live.leftTarget = open && !narrow ? PoolStage.cardLeft(layout, size, cardWidth: cardWidth + 24) : PoolStage.restLeft(layout, size)
        live.liftTarget = open && narrow ? size.height * 0.24 : 0
        live.shadeTarget = open && !narrow ? 1 : 0
    }

    private func scene(_ c: Now, _ size: CGSize, at t: Double, focus: String?, praying: Bool) -> PoolScene {
        let m = live
        let stage = PoolStage(layout: layout, size: size, left: still ? m.leftTarget : m.left ?? m.leftTarget,
                              lift: still ? m.liftTarget : m.lift, parallax: still ? .zero : m.parallax)
        return PoolScene(stage: stage, t: t, motion: m, things: c.things, hovered: check?.hovered ?? hovered, selected: focus, linked: linked, labels: c.labels,
                         consulting: check?.consulting ?? praying, asleep: check?.asleep ?? (c.status != .ready), still: still, wait: snap, p: p)
    }

    // MARK: What a click does

    private func activate(_ th: PoolThing, _ c: Now) {
        switch th.kind {
        case .keeper:
            if c.canPray { pray(c); return }
            // Not now (the Saint is silent, rests, or has too little to read): a bowl held still.
            SanctumSound.play(.sanctumRest)
            show(.all, nil)
        case .saint:
            show(.all, nil)
        default:
            show(PoolFilter.of(th.kind), th.id)
        }
    }

    /// Opens the card on a part of the reading, with a thing's item in front.
    private func show(_ part: PoolFilter, _ id: String?) {
        // The card slides in; or, already open, it turns to another part. A koi answers with a drop.
        if let id, current().things.first(where: { $0.id == id })?.kind == .koi { SanctumSound.play(.sanctumKoi) }
        SanctumSound.play(cardOpen ? .sanctumTurn : .sanctumOpen)
        filter = part
        focus = id
        cardOpen = true
    }

    private func close() {
        guard cardOpen else { return }
        SanctumSound.play(.sanctumClose)
        cardOpen = false
        focus = nil
        linked = nil
    }

    /// The Keeper prays: the lanterns come down and go dark, and the Saint reads.
    /// `again`: asked for from the card's held "Pray again", past the once-a-day rule.
    private func pray(_ c: Now, again: Bool = false) {
        guard again ? c.canAsk : c.canPray else {
            model.poolStep = "not now: model \(c.status.rawValue), enough \(c.sheet["enough"].on), praying \(consulting), resting \(c.resting), spoken today \(c.spoken), can write \(model.canWrite)"
            show(.all, nil)
            return
        }
        model.poolStep = "praying"
        cardOpen = false
        focus = nil
        linked = nil
        motion.prayFrom = now
        // The bell is invited, the lanterns come down, and the Keeper's low prayer begins.
        SanctumSound.play(.sanctumPray)
        SanctumSound.prayer(true, model)
        consulting = true
        Task { await consult(c.sheet) }
    }

    private func consult(_ sheet: JSON) async {
        problem = nil
        // The prayer's sound lasts until the answer (or none) comes.
        defer { consulting = false; SanctumSound.prayer(false, model) }
        var saved = false
        do {
            let out = try await InsiderOracle.read(sheet, t: { k, v in model.t(k, v) }, rules: model.rules)
            let body: JSON = ["facts": sheet["facts"], "heat": sheet["heat"], "from": sheet["from"], "to": sheet["to"],
                              "reading": out.reading, "dropped": .int(out.dropped)]
            if await model.post("/api/insider/save", body) != nil {
                shown = nil
                await model.reloadPageData()
                saved = true
                model.poolStep = "answered"
                model.poolAnsweredAt = Date()
                rest(from: Date())
                SanctumSound.moment(.sanctumAnswer, seconds: 6.5, model)
            }
        } catch {
            NSLog("Still Pool reading failed: \(error)")
            model.poolStep = "the reading failed: \(error)"
            problem = model.t("insider.errors.read")
            Sound.play(.error)
        }
        // The answer (or none): the lanterns light again. The card opens when they have risen.
        let t = now
        motion.arrivedAt = t
        if saved { motion.ripples.append((layout.waterLine, t + 0.2, 9)) }
        let wait = still || !saved ? 0.2 : 4.6
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            guard !consulting, !cardOpen else { return }
            filter = .all
            focus = nil
            cardOpen = true
        }
    }

    /// A lotus made a quest: the Saint grants the wish. The lotus turns to dust that drifts to
    /// her palms; her bead flares; light falls on the Keeper's face.
    private func release(_ th: PoolThing) {
        if !leaving.contains(where: { $0.id == th.id }) { leaving.append(th) }
        let t = now
        motion.gone[th.id] = t
        motion.wishAt = t
        motion.ripples.append((layout.home(th), t, 5))
        SanctumSound.moment(.sanctumRelease, seconds: 8, model)
        if focus == th.id { focus = nil }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) {
            leaving.removeAll { $0.id == th.id }
            motion.gone[th.id] = nil
        }
    }

    /// Something was sent on its way (a setback's fix, a Big Idea's steps): the Saint's bead flares once.
    private func bless() {
        motion.blessAt = now
        SanctumSound.play(.sanctumBless)
    }

    // MARK: Keys

    /// Space: the Keeper prays. The arrows walk the things in the cave; Return opens; Esc closes;
    /// S opens the Saint's whole reading. Returns false for a key the pool does not use.
    private func keys(_ press: KeyPress, _ c: Now) -> Bool {
        let live = StillPool.walk(c.things).filter { motion.gone[$0.id] == nil }
        switch press.key {
        case .escape:
            if cardOpen { close(); return true }
            if hovered != nil { hovered = nil; return true }
            return false
        case .leftArrow, .rightArrow:
            guard !live.isEmpty else { return false }
            let cur = live.firstIndex { $0.id == (hovered ?? focus) } ?? -1
            let next = press.key == .rightArrow ? (cur + 1) % live.count : (cur <= 0 ? live.count - 1 : cur - 1)
            hovered = live[next].id
            if cardOpen, live[next].kind != .keeper {
                filter = PoolFilter.of(live[next].kind)
                focus = live[next].kind == .saint ? nil : live[next].id
            }
            return true
        case .return:
            guard let id = hovered, let th = live.first(where: { $0.id == id }) else { return false }
            activate(th, c)
            return true
        default:
            break
        }
        switch press.characters {
        case " ": pray(c); return true
        case "s", "S": show(.all, nil); return true
        default: return false
        }
    }
}
