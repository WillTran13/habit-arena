// Parts the Still Pool's cards use (docs/STILL_POOL.md): a fact in the app's own words, the focus
// heat grid, the whole count, past readings, and the Big Idea Log. Moved here from the Insider's
// list page (November 30, 2026), which the Still Pool replaces.

import ArenaCore
import SwiftUI

/// One fact: its id and the app's own words and numbers.
struct FactLine: View {
    var fact: JSON
    var strong = false
    @Environment(\.palette) private var p
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(fact["id"].str).font(.body(11.5, .semibold)).monospacedDigit().foregroundStyle(p.gold.color)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(p.line, lineWidth: 1))
            Text(fact["text"].str).font(.body(strong ? 14 : 12.5)).foregroundStyle(strong ? p.ivory.color : p.slate.color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Focused minutes by weekday (rows, Monday first) and hour of the day (columns).
struct HeatGrid: View {
    var heat: JSON
    /// One hour's square, in points (smaller in the pool's card).
    var cell: CGFloat = 14
    @Environment(\.palette) private var p
    var body: some View {
        let rows = heat.list.map { $0.list.map(\.i) }
        let top = max(1, rows.flatMap { $0 }.max() ?? 1)
        VStack(alignment: .leading, spacing: 4) {
            ForEach(0..<min(7, rows.count), id: \.self) { d in
                HStack(spacing: 2) {
                    Text(String(Fmt.weekdays[d].prefix(3))).font(.body(11)).foregroundStyle(p.faint.color).frame(width: 30, alignment: .leading)
                    ForEach(0..<min(24, rows[d].count), id: \.self) { h in
                        let v = Double(rows[d][h]) / Double(top)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(v > 0 ? p.gold.color(0.18 + 0.82 * v.squareRoot()) : p.ivory.color(0.05))
                            .frame(width: cell, height: cell)
                    }
                }
            }
            HStack(spacing: 0) {
                Spacer().frame(width: 32)
                ForEach([0, 6, 12, 18], id: \.self) { h in
                    Text(String(format: "%02d:00", h)).font(.body(10.5)).monospacedDigit().foregroundStyle(p.faint.color).frame(width: (cell + 2) * 6, alignment: .leading)
                }
            }
        }
    }
}

/// The whole count: what the Insider read, in the app's words.
struct FactSheet: View {
    var facts: JSON
    var heat: JSON
    var from: String
    var to: String
    /// In the pool's card: the title and its note stacked, since the card is narrow.
    var compact = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let sub = Text(model.t("insider.facts_sub", ["from": Fmt.shortDate(from), "to": Fmt.shortDate(to)])).font(.body(13)).foregroundStyle(p.slate.color)
            if compact {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.t("insider.facts_title")).font(.body(15, .semibold)).foregroundStyle(p.ivory.color)
                    sub.fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 12)
            } else {
                SectionHead(title: model.t("insider.facts_title")) { sub }
            }
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(facts.list.enumerated()), id: \.offset) { _, f in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Dot(color: tone(f["tone"].str))
                        FactLine(fact: f)
                    }
                }
            }
        }
    }
    private func tone(_ t: String) -> Color {
        switch t { case "good": p.sage.color; case "watch": p.amber.color(0.5); case "threat": p.amber.color; default: p.slate.color }
    }
}

/// Earlier readings, newest first; one click shows it.
struct PastReadings: View {
    var readings: [JSON]
    var current: String
    /// In the card: the date above the oracle line, which may take two lines.
    var compact = false
    var pick: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if compact {
                Text(model.t("insider.past")).font(.body(15, .semibold)).foregroundStyle(p.ivory.color).padding(.bottom, 6)
            } else {
                SectionHead(model.t("insider.past"))
            }
            ForEach(readings, id: \.self["id"].str) { r in
                Button { pick(r["id"].str) } label: {
                    let date = Text(Fmt.longDate(StillPool.localDay(r["created_at"].str))).font(.body(13, .medium))
                        .foregroundStyle(r["id"].str == current ? p.goldHi.color : p.ivory.color)
                    let line = Text(r.at("reading.oracle").str).font(.body(13)).foregroundStyle(p.slate.color)
                    Group {
                        if compact {
                            VStack(alignment: .leading, spacing: 3) { date; line.lineLimit(2) }.frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 16) {
                                date.frame(width: 130, alignment: .leading)
                                line.lineLimit(1)
                                Spacer()
                            }
                        }
                    }
                    .padding(.vertical, 9).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
            }
        }
    }
}

// MARK: - The Big Idea Log

struct BigIdeaLog: View {
    var onRelease: ((Int) -> Void)? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var title = ""
    @State private var why = ""
    @State private var someday: Date? = nil

    var body: some View {
        let ideas = (model.pageData["big_ideas"] ?? .null).list
        VStack(alignment: .leading, spacing: 0) {
            DecoFrame(tone: .quiet, padding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.t("insider.ideas.capture_title")).font(.body(15, .semibold)).foregroundStyle(p.ivory.color)
                    Text(model.t("insider.ideas.capture_hint")).font(.body(13.5)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
                    ArenaField(placeholder: model.t("insider.ideas.title_placeholder"), text: $title, leaveOnEscape: true)
                    ArenaField(placeholder: model.t("insider.ideas.why_placeholder"), text: $why, leaveOnEscape: true)
                    HStack(spacing: 12) {
                        Text(model.t("insider.ideas.someday")).font(.body(13)).foregroundStyle(p.slate.color)
                        DateField(date: $someday, minimum: Date())
                    }
                    HStack {
                        Spacer()
                        Button { Task { await add() } } label: { HStack { Image(systemName: "plus"); Text(model.t("insider.ideas.add")) } }
                            .arenaButton(.gold).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty).writes(model)
                    }
                }
            }
            if ideas.isEmpty {
                Text(model.t("insider.ideas.empty")).font(.body(14)).foregroundStyle(p.slate.color).padding(.top, 18)
            } else {
                VStack(spacing: 14) {
                    ForEach(ideas, id: \.self["id"].str) { idea in IdeaCard(idea: idea, onRelease: onRelease) }
                }
                .padding(.top, 18)
            }
        }
    }

    private func add() async {
        var body: JSON = ["title": .string(title), "why": .string(why)]
        if let someday { body["someday"] = .string(isoDay(someday)) }
        if let r = await model.post("/api/ideas/add", body) {
            model.toast(model.t("insider.ideas.added", ["title": r.at("idea.title").str]), undo: r["action"]["id"].string)
            title = ""; why = ""; someday = nil
            await model.reloadPageData()
        }
    }
}

/// One Big Idea: why it matters, its quests, and the steps the Insider proposed.
struct IdeaCard: View {
    var idea: JSON
    /// Called with how many steps were released as quests (the pool floats that many lanterns away).
    var onRelease: ((Int) -> Void)? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var thinking = false
    @State private var problem: String? = nil
    @State private var unpicked: Set<Int> = []
    @State private var champion = ""

    var body: some View {
        let open = idea["status"].str == "open"
        let steps = idea["plan"].list
        let quests = idea["quests"].list
        let status = InsiderOracle.status
        DecoFrame(tone: open ? .quiet : .custom(p.lineSoft), padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)) {
            VStack(alignment: .leading, spacing: 12) {
                Text(idea["title"].str).font(.body(17, .semibold)).foregroundStyle(open ? p.ivory.color : p.slate.color)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if idea["someday"].on { Chip(model.t("insider.ideas.by", ["date": Fmt.longDate(idea["someday"].str)]), tone: .gold) }
                    if !open { Chip(model.t("insider.ideas.status_\(idea["status"].str)")) }
                    Spacer(minLength: 0)
                    if open {
                        Button(model.t("insider.ideas.done")) { Task { await setStatus("done") } }.arenaButton(.ghost, .sm).writes(model)
                        Button(model.t("insider.ideas.archive")) { Task { await setStatus("archived") } }.arenaButton(.ghost, .sm).writes(model)
                    } else {
                        Button(model.t("insider.ideas.reopen")) { Task { await setStatus("open") } }.arenaButton(.ghost, .sm).writes(model)
                    }
                }
                if idea["why"].on { Text(idea["why"].str).font(.body(14)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true) }
                if !quests.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.t("insider.ideas.quests", ["done": idea["quests_done"].i, "n": quests.count])).font(.body(13, .semibold)).foregroundStyle(p.slate.color)
                        ForEach(quests, id: \.self["id"].str) { q in
                            HStack(spacing: 8) {
                                Image(systemName: q["is_done"].on ? "checkmark.circle.fill" : "circle").foregroundStyle(q["is_done"].on ? p.gold.color : p.faint.color)
                                Text(q["title"].str).font(.body(13.5)).foregroundStyle(q["is_done"].on ? p.slate.color : p.ivory.color)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(q["champion"].str).font(.body(12.5)).foregroundStyle(p.faint.color).lineLimit(1)
                            }
                        }
                    }
                }
                if open && !steps.isEmpty { proposal(steps) }
                if open {
                    HStack(spacing: 10) {
                        Button { Task { await ask() } } label: {
                            HStack(spacing: 7) { Image(systemName: "eye"); Text(model.t(steps.isEmpty ? "insider.ideas.ask" : "insider.ideas.ask_again")) }
                        }
                        .arenaButton(.plain, .sm).disabled(status != .ready || thinking || !model.canWrite).writes(model)
                        if thinking {
                            ProgressView().controlSize(.small)
                            Text(model.t("insider.ideas.thinking")).font(.body(13)).foregroundStyle(p.slate.color)
                        } else if status != .ready {
                            Text(model.t("insider.status.\(status.rawValue)")).font(.body(12.5)).foregroundStyle(p.faint.color).lineLimit(2)
                        }
                        if let problem { Text(problem).font(.body(13)).foregroundStyle(p.amberInk) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func proposal(_ steps: [JSON]) -> some View {
        let champs = model.activeChampions
        let chosen = champs.first { $0["id"].str == champion } ?? champs.first
        let picked = steps.indices.filter { !unpicked.contains($0) }
        VStack(alignment: .leading, spacing: 10) {
            Text(model.t("insider.ideas.steps_title")).font(.body(13, .semibold)).foregroundStyle(p.gold.color)
            Text(model.t("insider.ideas.steps_hint")).font(.body(12.5)).foregroundStyle(p.faint.color).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                Button {
                    if unpicked.contains(i) { unpicked.remove(i) } else { unpicked.insert(i) }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: unpicked.contains(i) ? "square" : "checkmark.square.fill").foregroundStyle(unpicked.contains(i) ? p.faint.color : p.gold.color)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(s["title"].str).font(.body(14, .medium)).foregroundStyle(p.ivory.color)
                                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                Chip(model.t("insider.ideas.sizes.\(s["size"].str)")).fixedSize()
                            }
                            if s["first_action"].on {
                                Text(model.t("insider.ideas.first_action", ["text": s["first_action"].str])).font(.body(12.5)).foregroundStyle(p.slate.color)
                                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if champs.isEmpty {
                Text(model.t("insider.ideas.no_champion")).font(.body(13)).foregroundStyle(p.amberInk)
            } else {
                Text(model.t("insider.ideas.champion")).font(.body(13)).foregroundStyle(p.slate.color)
                FlowRow(spacing: 8) {
                    ForEach(champs, id: \.self["id"].str) { c in
                        let on = c["id"].str == chosen?["id"].str
                        Button { champion = c["id"].str } label: {
                            Text(c["name"].str).font(.body(12.5, .medium))
                                .padding(.horizontal, 10).frame(height: 26)
                                .foregroundStyle(on ? p.goldHi.color : p.slate.color)
                                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? p.gold.color : p.line, lineWidth: 1))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    Spacer()
                    Button(model.t("insider.ideas.make_quests", ["n": picked.count])) {
                        Task { await accept(picked.map { steps[$0] }, chosen) }
                    }
                    .arenaButton(.gold, .sm).disabled(picked.isEmpty || chosen == nil).writes(model)
                }
            }
        }
        .padding(14)
        .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
    }

    private func setStatus(_ s: String) async {
        _ = await model.post("/api/ideas/update", ["id": idea["id"], "status": .string(s)])
        await model.reloadPageData()
    }

    private func ask() async {
        problem = nil
        thinking = true
        defer { thinking = false }
        do {
            let steps = try await InsiderOracle.plan(idea, t: { k, v in model.t(k, v) }, rules: model.rules)
            if steps.isEmpty { problem = model.t("insider.errors.plan"); return }
            if await model.post("/api/ideas/plan", ["id": idea["id"], "steps": .array(steps)]) != nil {
                unpicked = []
                await model.reloadPageData()
            }
        } catch {
            NSLog("Insider plan failed: \(error)")
            problem = model.t("insider.errors.plan")
        }
    }

    private func accept(_ steps: [JSON], _ c: JSON?) async {
        guard let c else { return }
        if let r = await model.post("/api/ideas/accept", ["id": idea["id"], "champion_id": c["id"], "steps": .array(steps)]) {
            model.toast(model.t("insider.ideas.made", ["n": r["tasks"].list.count, "name": c["name"].str]), undo: r["action"]["id"].string)
            onRelease?(r["tasks"].list.count)
            unpicked = []
            await model.reloadPageData()
        }
    }
}
