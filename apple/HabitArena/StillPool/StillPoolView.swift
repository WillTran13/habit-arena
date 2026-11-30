// The Still Pool (docs/STILL_POOL.md, November 30, 2026): the home of the Well Keeper, which
// replaces the Insider's list page. A painted cave drawn full window; the reading lives in it.
// Click the Keeper (or press Space) and she lets her stone fall: the water rings, and Apple's
// on-device model reads the app's own count (InsiderModel.swift). Golden lanterns rise for what
// works, storms turn under the water for what gets in the way, and river lanterns wait on the
// stream as steps for the next 7 days. Big Ideas float as lanterns by the altar. A click opens a
// card of stone and gold on the right.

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

struct StillPoolView: View {
    /// For snapshots: the kind of thing whose card is open ("keeper", "lantern", "storm", "river",
    /// "idea", "altar", "tablet").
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
    @State private var selected: String? = nil
    @State private var consulting = false
    @State private var problem: String? = nil
    @State private var shown: String? = nil
    /// River lanterns that are floating away (their quests exist already).
    @State private var leaving: [PoolThing] = []
    /// Set when the art is decoded, so a still page draws it then.
    @State private var artReady = false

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
        var canDrop: Bool
        var things: [PoolThing]
        var labels: [String: String]
    }

    private func current() -> Now {
        let sheet = model.pageData["insider_facts"] ?? .null
        let readings = (model.pageData["insider_readings"] ?? .null).list
        let reading = readings.first { $0["id"].str == shown } ?? readings.first
        let status = InsiderOracle.status
        let quests = Set(model.state["open_tasks"].list.map { StillPool.key($0["title"].str) })
        var things = StillPool.things(reading: reading, ideas: (model.pageData["big_ideas"] ?? .null).list, openQuests: quests, places: layout.places)
        for l in leaving where !things.contains(where: { $0.id == l.id }) { things.append(l) }
        var labels: [String: String] = [:]
        for th in things {
            switch th.kind {
            case .keeper: labels[th.id] = model.t(status == .ready ? "insider.pool.labels.keeper" : "insider.pool.labels.keeper_asleep")
            case .altar: labels[th.id] = model.t("insider.pool.labels.altar")
            case .tablet: labels[th.id] = model.t("insider.pool.labels.tablet")
            case .lantern: labels[th.id] = th.data["title"].on ? th.data["title"].str : model.t("insider.pool.labels.lantern")
            case .storm: labels[th.id] = th.data["name"].str
            case .river: labels[th.id] = th.data["action"].str
            case .idea: labels[th.id] = th.data["title"].str
            }
        }
        return Now(sheet: sheet, readings: readings, reading: reading, status: status,
                   canDrop: status == .ready && sheet["enough"].on && !consulting && model.canWrite, things: things, labels: labels)
    }

    var body: some View {
        let c = current()
        // In a snapshot, the card of the first thing of the asked kind is open.
        let sel = selected ?? (snap ? c.things.first { $0.kind.rawValue == open }?.id : nil)
        GeometryReader { geo in
            // A narrow window (split screen): the card comes up from the bottom instead.
            let narrow = geo.size.width < 820
            let cardWidth = narrow ? geo.size.width - 24 : min(440, max(380, geo.size.width * 0.34))
            let _ = aim(geo.size, open: sel != nil, narrow: narrow, cardWidth: cardWidth)
            let _ = { model.poolKeys = { press in keys(press, c) } }()
            let origin = geo.frame(in: .global).origin
            let _ = { model.poolSpot = { name in
                guard let th = c.things.first(where: { $0.id == name }) ?? c.things.first(where: { $0.kind.rawValue == name }) else { return nil }
                let b = scene(c, geo.size, at: still ? 0 : now, selected: sel).bounds(th)
                return CGPoint(x: origin.x + b.midX, y: origin.y + b.midY)
            } }()
            ZStack(alignment: .topLeading) {
                // 30 frames a second; 15 in Low Power Mode. It stops while the window is not the active one.
                TimelineView(.animation(minimumInterval: ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 15 : 1.0 / 30,
                                        paused: still || !active || check != nil)) { ctx in
                    Canvas { g, size in
                        scene(c, size, at: check?.t ?? (still ? 0 : ctx.date.timeIntervalSince(start)), selected: sel).draw(&g)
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
                        let covered = sel != nil && (narrow ? at.y > geo.size.height * 0.45 : at.x > geo.size.width - cardWidth - 28)
                        let hit = covered ? nil : scene(c, geo.size, at: still ? 0 : now, selected: sel).hit(at)?.id
                        if hit != hovered { hovered = hit }
                    case .ended:
                        motion.target = .zero
                        hovered = nil
                    }
                }
                .onTapGesture(coordinateSpace: .local) { at in
                    if let th = scene(c, geo.size, at: still ? 0 : now, selected: sel).hit(at) { activate(th, c) } else { close() }
                }
                .pointerStyle(hovered == nil ? .default : .link)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.t("insider.title"))
                .accessibilityChildren {
                    ForEach(StillPool.walk(c.things)) { th in
                        Button(c.labels[th.id] ?? th.id) { activate(th, c) }
                    }
                }

                // The place's name, quietly.
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.t("insider.title")).font(.display(26)).foregroundStyle(p.ivory.color(0.92))
                    if !narrow {
                        Text(model.t("insider.subtitle", ["weeks": model.rules.at("insider.weeks").i])).font(.body(13)).foregroundStyle(p.ivory.color(0.62))
                            .frame(maxWidth: 400, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .shadow(color: .black.opacity(0.8), radius: 8)
                .padding(.leading, 28).padding(.top, 22)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                // How to use the place, until the first reading.
                if c.reading == nil && sel == nil {
                    Text(model.t("insider.pool.hint")).font(.body(13)).foregroundStyle(p.ivory.color(0.8))
                        .frame(maxWidth: 520, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color(hex: "#05080F").opacity(0.72), in: RoundedRectangle(cornerRadius: 4))
                        .padding(.leading, 28).padding(.bottom, 26)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .allowsHitTesting(false)
                }

                if let id = sel, let th = c.things.first(where: { $0.id == id }) {
                    PoolCard(thing: th, reading: c.reading, sheet: c.sheet, readings: c.readings, status: c.status, consulting: consulting,
                             problem: problem, canDrop: c.canDrop,
                             drop: { drop(c) },
                             showReading: { id in shown = id; motion.arrivedAt = now },
                             released: { r in release(r) },
                             acted: { Sound.play(.steps) },
                             ideaReleased: { n in sail(n, from: th) },
                             close: close)
                        .id(th.id)
                        .frame(width: cardWidth)
                        .frame(maxHeight: narrow ? geo.size.height * 0.56 : geo.size.height - 48, alignment: narrow ? .bottom : .top)
                        .padding(narrow ? EdgeInsets(top: 0, leading: 12, bottom: 12, trailing: 12) : EdgeInsets(top: 24, leading: 0, bottom: 24, trailing: 24))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: narrow ? .bottom : .topTrailing)
                        .transition(.opacity.combined(with: narrow ? .offset(y: 24) : .offset(x: 24)))
                }
            }
            .animation(still ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3), value: sel)
            .clipped()
        }
        .background(Color(hex: "#05070B"))
        .onAppear {
            PoolArt.preload { artReady = true }
        }
        .onChange(of: selected) { _, id in model.poolOpen = id }
        .onDisappear {
            model.poolKeys = nil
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

    private func scene(_ c: Now, _ size: CGSize, at t: Double, selected: String?) -> PoolScene {
        let m = live
        let stage = PoolStage(layout: layout, size: size, left: still ? m.leftTarget : m.left ?? m.leftTarget,
                              lift: still ? m.liftTarget : m.lift, parallax: still ? .zero : m.parallax)
        return PoolScene(stage: stage, t: t, motion: m, things: c.things, hovered: check?.hovered ?? hovered, selected: selected, labels: c.labels,
                         consulting: check?.consulting ?? consulting, asleep: check?.asleep ?? (c.status != .ready), still: still, wait: snap, p: p)
    }

    // MARK: What a click does

    private func activate(_ th: PoolThing, _ c: Now) {
        if th.kind == .keeper && c.canDrop && selected != "keeper" { drop(c); return }
        Sound.play(.select)
        selected = th.id
    }

    private func close() {
        guard selected != nil else { return }
        Sound.play(.sheetClose)
        selected = nil
    }

    /// The stone leaves her hands, rings spread from where it falls, and the Keeper reads.
    private func drop(_ c: Now) {
        selected = "keeper"
        guard c.canDrop else { return }
        let t = now
        motion.dropAt = t
        motion.stoneBackAt = nil
        motion.arrivedAt = nil
        motion.listenFrom = t + PoolScene.fall
        motion.ripples.append((layout.dropPoint, t + PoolScene.fall, 10))
        Sound.play(.storyCard)
        consulting = true
        Task { await consult(c.sheet) }
    }

    private func consult(_ sheet: JSON) async {
        problem = nil
        defer { consulting = false }
        do {
            let out = try await InsiderOracle.read(sheet, t: { k, v in model.t(k, v) }, rules: model.rules)
            let body: JSON = ["facts": sheet["facts"], "heat": sheet["heat"], "from": sheet["from"], "to": sheet["to"],
                              "reading": out.reading, "dropped": .int(out.dropped)]
            if await model.post("/api/insider/save", body) != nil {
                shown = nil
                await model.reloadPageData()
                arrive()
                Sound.play(.streak)
            } else {
                motion.stoneBackAt = now + 0.5
                motion.listenFrom = nil
            }
        } catch {
            NSLog("Still Pool reading failed: \(error)")
            problem = model.t("insider.errors.read")
            motion.stoneBackAt = now + 0.5
            motion.listenFrom = nil
            Sound.play(.error)
        }
    }

    /// A reading came: its lanterns leave the water (each with a ring), and the stone returns to her hands.
    private func arrive() {
        let t = now
        motion.arrivedAt = t
        motion.stoneBackAt = t + 5
        for th in current().things where th.kind == .lantern {
            let home = layout.home(th)
            motion.ripples.append((CGPoint(x: home.x, y: layout.poolCenter.y + 40), t + 0.3 + Double(th.order) * 0.5, 5))
        }
    }

    /// A river lantern made a quest: it leaves its mooring and floats down the stream.
    private func release(_ th: PoolThing) {
        if !leaving.contains(where: { $0.id == th.id }) { leaving.append(th) }
        motion.gone[th.id] = now
        Sound.play(.steps)
        selected = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.8) {
            leaving.removeAll { $0.id == th.id }
            motion.gone[th.id] = nil
        }
    }

    /// Steps of a Big Idea made quests: that many paper boats leave the altar and float down the stream.
    private func sail(_ n: Int, from th: PoolThing) {
        guard n > 0 else { return }
        let from = th.kind == .idea ? layout.home(th) : PoolLayout.point(layout.ideas[0])
        motion.floats.append((from, now, n))
        Sound.play(.steps)
    }

    // MARK: Keys

    /// Space drops the stone; the arrows walk the things in the cave; Return opens; Esc closes;
    /// K is the Keeper, B the altar, T the tablet. Returns false for a key the pool does not use.
    private func keys(_ press: KeyPress, _ c: Now) -> Bool {
        let live = StillPool.walk(c.things).filter { motion.gone[$0.id] == nil }
        switch press.key {
        case .escape:
            if selected != nil { close(); return true }
            if hovered != nil { hovered = nil; return true }
            return false
        case .leftArrow, .rightArrow:
            guard !live.isEmpty else { return false }
            let cur = live.firstIndex { $0.id == (hovered ?? selected) } ?? -1
            let next = press.key == .rightArrow ? (cur + 1) % live.count : (cur <= 0 ? live.count - 1 : cur - 1)
            hovered = live[next].id
            if selected != nil { selected = live[next].id }
            Sound.play(.tap)
            return true
        case .return:
            guard let id = hovered, let th = live.first(where: { $0.id == id }) else { return false }
            activate(th, c)
            return true
        default:
            break
        }
        switch press.characters {
        case " ": drop(c); return true
        case "k", "K": Sound.play(.select); selected = "keeper"; return true
        case "b", "B": Sound.play(.select); selected = "altar"; return true
        case "t", "T": Sound.play(.select); selected = "tablet"; return true
        default: return false
        }
    }
}
