// The Still Pool's card (docs/STILL_POOL.md, appendix B): dark stone with gold corners, on the
// right, over the dark side of the painting. It shows what was clicked: the Keeper and her
// reading, a golden lantern, a storm (its root cause and one fix), a river lantern (and releasing
// it as a quest), a Big Idea, the altar's Big Idea Log, or the tablet's count. Every claim shows
// the facts it cites.

import ArenaCore
import SwiftUI

struct PoolCard: View {
    var thing: PoolThing
    var reading: JSON?
    var sheet: JSON
    var readings: [JSON]
    var status: InsiderOracle.Status
    var consulting: Bool
    var problem: String?
    var canDrop: Bool
    var drop: () -> Void
    var showReading: (String) -> Void
    /// A river lantern was made a quest: it floats away.
    var released: (PoolThing) -> Void
    /// A storm's fix was made a quest: the storm breaks.
    var acted: () -> Void
    /// Steps of a Big Idea were made quests: that many paper boats float away.
    var ideaReleased: (Int) -> Void
    var close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap

    /// Long cards fill the height and scroll; short ones are as tall as their words.
    private var tall: Bool { thing.kind == .altar || thing.kind == .tablet || thing.kind == .idea }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.t("insider.pool.kinds.\(thing.kind.rawValue)")).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).frame(width: 24, height: 24).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(p.slate.color).help(model.t("insider.pool.close"))
                    .accessibilityLabel(model.t("insider.pool.close"))
            }
            .padding(.bottom, 10)
            if tall {
                // The long cards take the height they are given (never more) and scroll inside it.
                Color.clear.overlay(alignment: .topLeading) {
                    MaybeScroll { content.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 6) }
                }
                .clipped()
            } else {
                content.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(EdgeInsets(top: 30, leading: 36, bottom: 32, trailing: 32))
        .frame(maxWidth: .infinity, maxHeight: tall ? .infinity : nil, alignment: .topLeading)
        .background { PoolCardFrame() }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .shadow(color: .black.opacity(0.6), radius: 28, x: 0, y: 12)
        .contentShape(Rectangle())          // a click on the card is not a click on the cave behind it
    }

    private var facts: [String: JSON] {
        Dictionary((reading?["facts"] ?? .null).list.map { ($0["id"].str, $0) }, uniquingKeysWith: { a, _ in a })
    }

    @ViewBuilder private var content: some View {
        switch thing.kind {
        case .keeper: keeper
        case .lantern: lantern
        case .storm: storm
        case .river: river
        case .idea: IdeaCard(idea: thing.data, onRelease: ideaReleased)
        case .altar: BigIdeaLog(onRelease: ideaReleased)
        case .tablet: tablet
        }
    }

    // MARK: The Keeper

    private var keeper: some View {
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
        return VStack(alignment: .leading, spacing: 14) {
            Text(line).font(.body(19, .medium)).foregroundStyle(status == .ready ? p.ivory.color : p.slate.color)
                .fixedSize(horizontal: false, vertical: true)
            if let reading, !consulting {
                let parts = StillPool.parts(reading["reading"])
                Text(model.t("insider.pool.summary", ["lanterns": parts.lanterns.count, "storms": parts.storms.count, "river": parts.river.count]))
                    .font(.body(14)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.t("insider.read_of", ["from": Fmt.shortDate(reading["from"].str), "to": Fmt.shortDate(reading["to"].str)]))
                    Text(model.t("insider.consulted", ["date": Fmt.longDate(reading["created_at"].str)]))
                    if reading["dropped"].i > 0 { Text(model.t("insider.dropped", ["n": reading["dropped"].i])) }
                }
                .font(.body(12.5)).foregroundStyle(p.faint.color)
            }
            HStack(spacing: 12) {
                Button(action: drop) {
                    HStack(spacing: 7) {
                        Image(systemName: "drop")
                        Text(reading == nil ? model.t("insider.pool.drop") : model.t("insider.pool.drop_again"))
                    }
                }
                .arenaButton(.gold).disabled(!canDrop).writes(model)
                if consulting && !snap { ProgressView().controlSize(.small) }
            }
            if let problem { Text(problem).font(.body(13)).foregroundStyle(p.amberInk).fixedSize(horizontal: false, vertical: true) }
            Text(model.t("insider.pool.hint_short")).font(.body(12)).foregroundStyle(p.faint.color).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
    }

    // MARK: A golden lantern

    private var lantern: some View {
        VStack(alignment: .leading, spacing: 14) {
            Chip(model.t("insider.pool.lantern_kinds.\(["round", "tall", "small"].contains(thing.variant) ? thing.variant : "small")"), tone: .gold)
            if thing.data["title"].on {
                Text(thing.data["title"].str).font(.display(22)).foregroundStyle(p.goldHi.color).fixedSize(horizontal: false, vertical: true)
            }
            Text(thing.data["insight"].str).font(.body(16)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
            citations(thing.data["facts"].list.map(\.str), strong: true)
        }
    }

    // MARK: A storm

    private var storm: some View {
        let state = ["forming", "full", "breaking"].contains(thing.variant) ? thing.variant : "full"
        return VStack(alignment: .leading, spacing: 14) {
            Chip(model.t("insider.pool.storm_states.\(state)"))
            Text(thing.data["name"].str).font(.display(22)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
            if thing.data["cause"].on { labelled(model.t("insider.pool.cause"), thing.data["cause"].str, tone: p.slate.color) }
            if thing.data["action"].on { labelled(model.t("insider.pool.fix"), thing.data["action"].str, tone: p.ivory.color) }
            citations(thing.data["facts"].list.map(\.str), strong: false)
            if state == "breaking" {
                Text(model.t("insider.pool.acted")).font(.body(13)).foregroundStyle(p.sageInk).fixedSize(horizontal: false, vertical: true)
            } else if thing.data["action"].on {
                questButton(model.t("insider.pool.act"), title: thing.data["action"].str, named: nil) { acted() }
            }
        }
    }

    // MARK: A river lantern

    private var river: some View {
        let named = model.activeChampions.first { $0["name"].str == thing.data["champion"].str }
        return VStack(alignment: .leading, spacing: 14) {
            Text(thing.data["action"].str).font(.body(18, .semibold)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
            FlowRow(spacing: 8) {
                if thing.data["when"].on { Chip(thing.data["when"].str, tone: .gold) }
                Chip(named?["name"].str ?? model.t("insider.any_champion"))
            }
            citations([thing.data["fact"].str], strong: false)
            questButton(model.t("insider.pool.release"), title: thing.data["action"].str, named: named) { released(thing) }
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

    // MARK: The tablet

    private var tablet: some View {
        let src = reading ?? sheet
        return VStack(alignment: .leading, spacing: 24) {
            HeatGrid(heat: src["heat"], cell: 11)
            FactSheet(facts: src["facts"], heat: src["heat"], from: src["from"].str, to: src["to"].str, compact: true)
            if readings.count > 1 {
                PastReadings(readings: readings, current: reading?["id"].str ?? "", compact: true) { showReading($0) }
            }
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
