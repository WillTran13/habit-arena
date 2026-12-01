// The Still Pool's card (docs/STILL_POOL.md): dark stone with gold corners, on the right, over
// the dark side of the painting. It shows the Saint's whole reading: her words, what works (the
// lanterns), the setbacks (the koi) and the next steps (the lotus), each with the facts it cites.
// The row at its top shows one part alone; a click on a thing in the cave opens its part with that
// thing's item in front. A pointer on an item lights its thing in the cave. Big Ideas, the count
// and past readings are parts of the card too.

import ArenaCore
import SwiftUI

struct PoolCard: View {
    @Binding var filter: PoolFilter
    /// The thing whose item is in front.
    var focus: String?
    /// The thing whose item is under the pointer (the cave lights it).
    @Binding var linked: String?
    var reading: JSON?
    var sheet: JSON
    var readings: [JSON]
    var things: [PoolThing]
    var status: InsiderOracle.Status
    var consulting: Bool
    var problem: String?
    var canPray: Bool
    /// A reading just came: the next prayer waits a short time.
    var resting: Bool = false
    /// The Saint has spoken today: a new prayer needs the held button.
    var spoken: Bool = false
    /// The held button may ask (all is ready).
    var canAsk: Bool = false
    var pray: () -> Void
    /// Asks again past the once-a-day rule (the held button).
    var prayAgain: () -> Void = {}
    var showReading: (String) -> Void
    /// A lotus (by its thing's id) was made a quest: the Saint grants the wish.
    var released: (String) -> Void
    /// A setback's fix or a Big Idea's steps were made quests: the Saint's bead flares.
    var blessed: () -> Void
    var close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.t("insider.pool.card_title")).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).frame(width: 24, height: 24).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(p.slate.color).help(model.t("insider.pool.close"))
                    .accessibilityLabel(model.t("insider.pool.close"))
            }
            .padding(.bottom, 8)
            FlowRow(spacing: 6) {
                ForEach(PoolFilter.allCases, id: \.self) { f in
                    Button { filter = f } label: {
                        Text(tab(f)).font(.body(12, .medium))
                            .foregroundStyle(filter == f ? p.goldHi.color : p.slate.color)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(filter == f ? p.gold.color(0.16) : p.ivory.color(0.05), in: RoundedRectangle(cornerRadius: 3))
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(filter == f ? p.gold.color(0.6) : .clear, lineWidth: 1))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 14)
            // The card takes the height it is given (never more) and scrolls inside it.
            Color.clear.overlay(alignment: .topLeading) {
                MaybeScroll { content.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 6) }
                    .id(filter.rawValue + (focus ?? ""))
            }
            .clipped()
        }
        .padding(EdgeInsets(top: 30, leading: 36, bottom: 32, trailing: 32))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { PoolCardFrame() }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .shadow(color: .black.opacity(0.6), radius: 28, x: 0, y: 12)
        .contentShape(Rectangle())          // a click on the card is not a click on the cave behind it
    }

    private var parts: (lanterns: [JSON], storms: [JSON], river: [JSON]) { StillPool.parts((reading ?? .null)["reading"]) }

    /// A part's name in the row, with its count where it has one.
    private func tab(_ f: PoolFilter) -> String {
        let name = model.t("insider.pool.filters.\(f.rawValue)")
        guard reading != nil else { return name }
        switch f {
        case .works: return "\(name) \(parts.lanterns.count)"
        case .setbacks: return "\(name) \(parts.storms.count)"
        case .steps: return "\(name) \(parts.river.count)"
        default: return name
        }
    }

    private var facts: [String: JSON] {
        Dictionary((reading?["facts"] ?? .null).list.map { ($0["id"].str, $0) }, uniquingKeysWith: { a, _ in a })
    }

    @ViewBuilder private var content: some View {
        switch filter {
        case .all:
            VStack(alignment: .leading, spacing: 22) {
                words
                if reading != nil, !consulting { works; setbacks; steps }
            }
        case .works: if reading != nil { works } else { words }
        case .setbacks: if reading != nil { setbacks } else { words }
        case .steps: if reading != nil { steps } else { words }
        case .ideas: BigIdeaLog(onRelease: { n in if n > 0 { blessed() } })
        case .count:
            let src = reading ?? sheet
            VStack(alignment: .leading, spacing: 24) {
                HeatGrid(heat: src["heat"], cell: 11)
                FactSheet(facts: src["facts"], heat: src["heat"], from: src["from"].str, to: src["to"].str, compact: true)
            }
        case .past:
            if readings.isEmpty {
                Text(model.t("insider.pool.no_past")).font(.body(14)).foregroundStyle(p.slate.color)
            } else {
                PastReadings(readings: readings, current: reading?["id"].str ?? "", compact: true) { showReading($0) }
            }
        }
    }

    // MARK: The Saint's words, and the prayer

    private var words: some View {
        let weeks = model.rules.at("insider.weeks").i
        let line: String = {
            if consulting { return model.t("insider.consulting") }
            if status != .ready { return model.t("insider.status.\(status.rawValue)") }
            if !sheet["enough"].on, let note = sheet["facts"].list.first(where: { $0["code"].str == "not_enough" }) {
                return model.t("insider.pool.not_enough") + " " + note["text"].str
            }
            if let reading { return reading.at("reading.oracle").str.isEmpty ? model.t("insider.oracle_default") : reading.at("reading.oracle").str }
            return model.t("insider.first_time", ["weeks": weeks])
        }()
        return VStack(alignment: .leading, spacing: 12) {
            Text(line).font(.body(18, .medium)).foregroundStyle(status == .ready ? p.ivory.color : p.slate.color)
                .fixedSize(horizontal: false, vertical: true)
            if let reading, !consulting {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.t("insider.read_of", ["from": Fmt.shortDate(reading["from"].str), "to": Fmt.shortDate(reading["to"].str)]))
                    Text(model.t("insider.consulted", ["date": Fmt.longDate(StillPool.localDay(reading["created_at"].str))]))
                    if reading["dropped"].i > 0 { Text(model.t("insider.dropped", ["n": reading["dropped"].i])) }
                }
                .font(.body(12.5)).foregroundStyle(p.faint.color)
            }
            if let problem { Text(problem).font(.body(13)).foregroundStyle(p.amberInk).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 12) {
                if spoken {
                    // The Saint has spoken today. Holding the button asks again (a way out, not a habit).
                    HoldToPray(label: model.t("insider.pool.pray_hold"), seconds: model.rules.at("insider.pray_hold_seconds").double ?? 1.5,
                               enabled: canAsk && model.canWrite, action: prayAgain)
                } else {
                    Button(action: pray) {
                        HStack(spacing: 7) {
                            Image(systemName: "hands.sparkles")
                            Text(reading == nil ? model.t("insider.pool.pray") : model.t("insider.pool.pray_again"))
                        }
                    }
                    .arenaButton(reading == nil ? .gold : .ghost).disabled(!canPray).writes(model)
                }
                if consulting && !snap { ProgressView().controlSize(.small) }
                if resting && !consulting { Text(model.t("insider.pool.resting")).font(.body(11.5)).foregroundStyle(p.slate.color) }
            }
            if spoken && !consulting {
                Text(model.t("insider.pool.once_a_day", ["time": String(format: "%02d:00", model.rules.at("day_start_hour").int ?? 4)]))
                    .font(.body(11.5)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: The three parts

    /// The items of a part, the one in front first.
    private func ordered(_ items: [JSON], _ kind: PoolThing.Kind) -> [(id: String, data: JSON)] {
        guard let reading else { return [] }
        let all = items.enumerated().map { (id: StillPool.id(reading, kind, $0.offset), data: $0.element) }
        return all.filter { $0.id == focus } + all.filter { $0.id != focus }
    }

    private var works: some View {
        section("works", empty: parts.lanterns.isEmpty) {
            ForEach(ordered(parts.lanterns, .lantern), id: \.id) { it in
                let shape = things.first { $0.id == it.id }?.variant ?? "small"
                item(it.id) {
                    Chip(model.t("insider.pool.lantern_kinds.\(["round", "tall", "small"].contains(shape) ? shape : "small")"), tone: .gold)
                    if it.data["title"].on {
                        Text(it.data["title"].str).font(.display(19)).foregroundStyle(p.goldHi.color).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(it.data["insight"].str).font(.body(15)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
                    citations(it.data["facts"].list.map(\.str), strong: false)
                }
            }
        }
    }

    private var setbacks: some View {
        section("setbacks", empty: parts.storms.isEmpty) {
            ForEach(ordered(parts.storms, .koi), id: \.id) { it in
                let look = things.first { $0.id == it.id }?.variant ?? "big"
                item(it.id) {
                    Chip(model.t("insider.pool.koi_states.\(["big", "small", "calm"].contains(look) ? look : "big")"))
                    Text(it.data["name"].str).font(.display(19)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
                    if it.data["cause"].on { labelled(model.t("insider.pool.cause"), it.data["cause"].str, tone: p.slate.color) }
                    if it.data["action"].on { labelled(model.t("insider.pool.fix"), it.data["action"].str, tone: p.ivory.color) }
                    citations(it.data["facts"].list.map(\.str), strong: false)
                    if look == "calm" {
                        Text(model.t("insider.pool.acted")).font(.body(13)).foregroundStyle(p.sageInk).fixedSize(horizontal: false, vertical: true)
                    } else if it.data["action"].on {
                        questButton(model.t("insider.pool.act"), title: it.data["action"].str, named: nil) { blessed() }
                    }
                }
            }
        }
    }

    private var steps: some View {
        section("steps", empty: parts.river.isEmpty) {
            ForEach(ordered(parts.river, .lotus), id: \.id) { it in
                let named = model.activeChampions.first { $0["name"].str == it.data["champion"].str }
                let here = things.contains { $0.id == it.id }
                item(it.id) {
                    Text(it.data["action"].str).font(.body(16, .semibold)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
                    FlowRow(spacing: 8) {
                        if it.data["when"].on { Chip(it.data["when"].str, tone: .gold) }
                        Chip(named?["name"].str ?? model.t("insider.any_champion"))
                    }
                    citations([it.data["fact"].str], strong: false)
                    if here {
                        questButton(model.t("insider.pool.release"), title: it.data["action"].str, named: named) { released(it.id) }
                    } else {
                        Text(model.t("insider.pool.released_note")).font(.body(13)).foregroundStyle(p.sageInk).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// A part: its name, and its items (or a line when it has none).
    private func section<V: View>(_ key: String, empty: Bool, @ViewBuilder _ items: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.t("insider.pool.sections.\(key)")).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
            if empty {
                Text(model.t("insider.pool.none.\(key)")).font(.body(14)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
            } else {
                items()
            }
        }
    }

    /// One item: the thing it belongs to lights in the cave while the pointer is on it; the item
    /// in front has a gold edge.
    private func item<V: View>(_ id: String, @ViewBuilder _ body: () -> V) -> some View {
        let front = id == focus
        return VStack(alignment: .leading, spacing: 10) { body() }
            .padding(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 12))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((front ? p.gold.color(0.1) : linked == id ? p.ivory.color(0.07) : p.ivory.color(0.035)), in: RoundedRectangle(cornerRadius: 3))
            .overlay(alignment: .leading) { Rectangle().fill(p.gold.color(front ? 0.9 : 0)).frame(width: 2) }
            .onHover { on in
                if on { linked = id } else if linked == id { linked = nil }
            }
    }

    /// Makes a quest with these words on a Champion: the named one, or one picked from a menu.
    @ViewBuilder private func questButton(_ label: String, title: String, named: JSON?, then: @escaping () -> Void) -> some View {
        let champs = model.activeChampions
        HStack {
            if let named {
                Button(label) { Task { await quest(title, named, then) } }.arenaButton(.gold).writes(model)
            } else if snap || champs.isEmpty {
                Button(label) {}.arenaButton(.gold).disabled(champs.isEmpty)
            } else {
                Menu(label) {
                    ForEach(champs, id: \.self["id"].str) { c in Button(c["name"].str) { Task { await quest(title, c, then) } } }
                }
                .menuStyle(.borderlessButton).fixedSize().writes(model)
            }
            Spacer()
        }
        .padding(.top, 2)
    }

    private func quest(_ title: String, _ c: JSON, _ then: () -> Void) async {
        if let r = await model.post("/api/tasks", ["title": .string(title), "champion_id": c["id"]]) {
            model.toast(model.t("insider.quest_made", ["title": title, "name": c["name"].str]), undo: r["action"]["id"].string)
            then()
        }
    }

    // MARK: Parts

    private func labelled(_ label: String, _ text: String, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.body(12, .semibold)).foregroundStyle(p.gold.color)
            Text(text).font(.body(15)).foregroundStyle(tone).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func citations(_ ids: [String], strong: Bool) -> some View {
        let all = facts
        let found = ids.compactMap { all[$0] }
        if !found.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.t("insider.pool.from_count")).font(.body(12, .semibold)).foregroundStyle(p.gold.color)
                ForEach(Array(found.enumerated()), id: \.offset) { _, f in FactLine(fact: f, strong: strong) }
            }
            .padding(.top, 4)
        }
    }
}

/// The card's face: the painted stone under a thin gold line, with the painted gold corner at
/// each corner. Until the art is in the app: dark blue, the gold line and small gold diamonds.
struct PoolCardFrame: View {
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        let stone = snap ? PoolArt.load("sp_card_stone.jpg") : PoolArt.ready("sp_card_stone.jpg")
        let corner = snap ? PoolArt.load("sp_card_corner.png") : PoolArt.ready("sp_card_corner.png")
        ZStack {
            if let stone {
                GeometryReader { g in
                    Image(decorative: stone.cg, scale: 1).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: g.size.width, height: g.size.height).clipped()
                }
                // The stone's gold veins stay faint, so the words are easy to read.
                Color(hex: "#060A12").opacity(0.42)
            } else {
                LinearGradient(colors: [Color(hex: "#18202F"), Color(hex: "#0C111B")], startPoint: .top, endPoint: .bottom)
            }
            Rectangle().strokeBorder(p.gold.color(0.55), lineWidth: 1).padding(9)
            GeometryReader { g in
                let s: CGFloat = 74
                ForEach(0..<4, id: \.self) { i in
                    let right = i % 2 == 1, low = i >= 2
                    Group {
                        if let corner {
                            Image(decorative: corner.cg, scale: 1).resizable().frame(width: s, height: s)
                        } else {
                            Rectangle().fill(p.gold.color(0.8)).frame(width: 9, height: 9).rotationEffect(.degrees(45)).frame(width: s, height: s, alignment: .topLeading).offset(x: 5, y: 5)
                        }
                    }
                    .scaleEffect(x: right ? -1 : 1, y: low ? -1 : 1)
                    .position(x: right ? g.size.width - s / 2 - 3 : s / 2 + 3, y: low ? g.size.height - s / 2 - 3 : s / 2 + 3)
                }
            }
        }
    }
}

/// "Hold to pray again": the Saint speaks once a day, so asking again takes a held press, never a
/// stray click or key. The button fills with gold while it is held; letting go early empties it.
struct HoldToPray: View {
    @Environment(\.palette) private var p
    var label: String
    var seconds: Double
    var enabled: Bool
    var action: () -> Void
    @State private var held = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "hands.sparkles")
            Text(label)
        }
        .font(.body(12.5, .medium))
        .foregroundStyle(p.ivory.color(enabled ? 0.85 : 0.4))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(p.ivory.color(0.06))
                    // The fill: it grows while the button is held.
                    Rectangle().fill(p.gold.color(0.45)).frame(width: held ? g.size.width : 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(p.gold.color(enabled ? 0.45 : 0.2), lineWidth: 1))
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: seconds, maximumDistance: 40) {
            guard enabled else { return }
            held = false
            action()
        } onPressingChanged: { down in
            guard enabled else { return }
            withAnimation(down ? .linear(duration: seconds) : .easeOut(duration: 0.2)) { held = down }
        }
        .help(label)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if enabled { action() } }
    }
}
