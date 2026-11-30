// Champions (static/js/views/champions.js): the medallion roster, Vitality, the Bench, and a
// Champion's profile with the skill tree, quests, charts, history and the mastery path.

import ArenaCore
import Charts
import SwiftUI

struct ChampionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let s = model.state
        let active = model.activeChampions
        let bench = s["champions"].list.filter { !$0["is_vitality"].on && $0["is_benched"].on }
        let retired = s["retired_champions"].list
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("champions.title"), sub: model.t("champions.subtitle", ["active": s["active_champions_count"].i, "max": s["max_active_champions"].i])) {
                Button { model.sheet = .champion(id: nil) } label: { HStack { Image(systemName: "plus"); Text(model.t("champions.create")) } }.arenaButton(.gold).writes(model)
            }
            if active.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.t("home.empty_title")).font(.display(20)).foregroundStyle(p.ivory.color)
                    Text(model.t("home.empty_body")).foregroundStyle(p.slate.color)
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 300), spacing: 18)], alignment: .leading, spacing: 18) {
                    ForEach(active, id: \.self["id"].str) { c in Medallion(c: c) }
                }
            }
            if let v = s["champions"].list.first(where: { $0["is_vitality"].on }) {
                Button { model.showProfile("vitality") } label: {
                    HStack(spacing: 16) {
                        Crest(tier: v.at("rank.crest_tier").str, size: 54)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 10) { Text(model.t("vitality.title")).font(.display(18)).foregroundStyle(p.ivory.color); Chip(v.at("rank.display_name").str, tone: .good) }
                            Text(model.t("glossary.vitality.tooltip")).font(.body(13)).foregroundStyle(p.slate.color).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.t("vitality.subtitle")).font(.body(12.5, .medium)).foregroundStyle(p.slate.color)
                            Text(model.t("vitality.today", ["cp": s.at("balance.today_cp").i, "cap": s.at("balance.daily_cp_cap").i])).font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.t("board.daily_streak")).font(.body(12.5, .medium)).foregroundStyle(p.slate.color)
                            Text("\(v.at("daily_streak.current").i) \(model.t("common.days"))").font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
                        }
                        Image(systemName: "chevron.right").foregroundStyle(p.faint.color)
                    }
                    .padding(16)
                    .background(p.lacquer.color, in: RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.sage.color(0.35), lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(depth: 0.985))
                .padding(.top, 36)
            }
            SectionHead(model.t("champions.bench_title")).padding(.top, 36)
            if bench.isEmpty { Text(model.t("champions.bench_empty")).font(.body(14)).foregroundStyle(p.slate.color) }
            else {
                VStack(spacing: 0) {
                    ForEach(bench, id: \.self["id"].str) { c in
                        HStack(spacing: 14) {
                            Crest(tier: c.at("rank.crest_tier").str, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Button(c["name"].str) { model.showProfile(c["id"].str) }.buttonStyle(.plain).font(.body(14, .medium)).foregroundStyle(p.ivory.color)
                                HStack(spacing: 12) {
                                    Text(c.at("rank.display_name").str); Text(model.t("champions.roles.\(c["role"].str)")); Text(model.t("profile.lifetime", ["h": c["total_hours"]]))
                                }.font(.body(12.5)).foregroundStyle(p.slate.color)
                            }
                            Spacer()
                            Button(model.t("champions.activate")) {
                                Task {
                                    if await model.post("/api/champions/update", ["id": c["id"], "is_benched": false, "is_retired": false]) != nil {
                                        model.toast(model.t("champions.activated", ["name": c["name"].str]))
                                    }
                                }
                            }.arenaButton(.plain, .sm).writes(model)
                        }
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                    }
                }
            }
            // Retired (November 30, 2026): read only, each with the rank it had on the day it retired.
            if !retired.isEmpty {
                SectionHead(model.t("champions.retired_title")).padding(.top, 36)
                VStack(spacing: 0) {
                    ForEach(retired, id: \.self["id"].str) { c in
                        HStack(spacing: 14) {
                            Crest(tier: c.at("rank.crest_tier").str, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Button(c["name"].str) { model.showProfile(c["id"].str) }.buttonStyle(.plain).font(.body(14, .medium)).foregroundStyle(p.ivory.color)
                                HStack(spacing: 12) {
                                    Text(c.at("rank.display_name").str); Text(model.t("champions.roles.\(c["role"].str)")); Text(model.t("profile.lifetime", ["h": c["total_hours"]]))
                                }.font(.body(12.5)).foregroundStyle(p.slate.color)
                            }
                            Spacer()
                            Text(model.t("champions.retired_on", ["date": Fmt.longDate(c["retired_on"].str)])).font(.body(12.5)).foregroundStyle(p.faint.color)
                            Button(model.t("champions.activate")) {
                                let name = c["name"].str
                                model.confirm(title: model.t("champions.activate"), body: model.t("champions.activate_confirm", ["name": name]),
                                              confirm: model.t("champions.activate")) {
                                    if await model.post("/api/champions/update", ["id": c["id"], "is_benched": false, "is_retired": false]) != nil {
                                        model.toast(model.t("champions.activated", ["name": name]))
                                    }
                                }
                            }.arenaButton(.plain, .sm).writes(model)
                        }
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                    }
                }
            }
        }
    }
}

/// The Champion medallion: crest, rank, marks, name, weekly goal, streak, play.
struct Medallion: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var hover = false
    var body: some View {
        let r = c["rank"]
        let frozen = c["is_frozen"].on && !c["is_clash"].on
        let dim = c["is_inactive_10d"].on && !c["is_clash"].on
        let color = Color(hex: c["color"].str)
        DecoFrame(tone: .quiet, padding: EdgeInsets(top: 20, leading: 18, bottom: 16, trailing: 18)) {
            VStack(spacing: 10) {
                HStack {
                    if c["is_clash"].on { Chip(tone: .gold) { Image(systemName: "bolt.shield"); Text(model.t("champion_card.clash")) } }
                    if frozen { FrozenChip() }
                    if c["rested_lp"].i > 0 {
                        Chip(model.t("champion_card.rested_chip"), tone: .good).help(model.t("champion_card.rested", ["lp": c["rested_lp"].i]))
                    }
                    Spacer()
                    Image(systemName: championSymbol(c["icon"].str)).foregroundStyle(color.opacity(0.9))
                }
                .frame(height: 24)
                Button { model.showProfile(c["id"].str) } label: { Crest(tier: r["crest_tier"].str, size: 78) }.buttonStyle(PressStyle(depth: 0.95))
                    .shadow(color: hover ? color.opacity(0.35) : .clear, radius: 14)
                Text(r["is_master_ready"].on ? "Diamond I" : r["display_name"].str).font(.display(15)).foregroundStyle(p.goldHi.color)
                if r["marks_total"].i > 0 { Marks(on: r["marks"].i, total: r["marks_total"].i, partial: r["mark_progress"].n) }
                Text(dim ? model.t("champion_card.ready_when") : rankHint(model, r)).font(.body(12)).foregroundStyle(p.faint.color)
                    .multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
                Rectangle().fill(p.lineSoft).frame(height: 1).padding(.vertical, 2)
                HStack(alignment: .firstTextBaseline) {
                    Button(c["name"].str) { model.showProfile(c["id"].str) }.buttonStyle(.plain).font(.body(15, .semibold)).foregroundStyle(p.ivory.color)
                    Spacer()
                    Text(model.t("champions.roles.\(c["role"].str)")).font(.body(12)).foregroundStyle(p.faint.color)
                }
                HStack {
                    Text(goalLine(model, c)).font(.body(12.5)).foregroundStyle(p.slate.color)
                    Spacer()
                    if c["placements_left"].i > 0 { Chip("2x", tone: .gold).help(model.t("home.placements", ["n": c["placements_left"].i])) }
                }
                if c["mode"].str != "normal" && !frozen { GoalBar(c: c) }
                HStack {
                    HStack(spacing: 6) { Flame(weeks: c.at("weekly_streak.current").i, base: 16); Text("\(c.at("weekly_streak.current").i)").monospacedDigit() }
                        .help(streakTip(model, c["weekly_streak"]))
                    Text("M\(c["mastery_level"].i)").foregroundStyle(p.slate.color).help(model.t("profile.lifetime", ["h": c["total_hours"]]))
                    Spacer()
                    Button { model.startMatch(champion: c["id"].str) } label: { HStack(spacing: 6) { Image(systemName: "play.fill"); Text(model.t("champion_card.play")) } }
                        .arenaButton(.plain, .sm).writes(model)
                }
                .font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(color).frame(height: 2).padding(.horizontal, 30) }
        .opacity(dim ? 0.65 : 1)
        .scaleEffect(hover ? 1.01 : 1)
        .onHover { h in withAnimation(.spring(duration: 0.3, bounce: 0.3)) { hover = h } }
    }
}

// MARK: - Profile

let SOURCE_COLORS = ["match": "#C8AA6E", "weekly_goal": "#E9D5A4", "balanced_week": "#8FB89A", "node": "#3987E5",
                     "clash_victory": "#D95926", "season_carry": "#7C8296", "care": "#8FB89A"]

struct ChampionProfileView: View {
    var id: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var historyAll = false

    var body: some View {
        let prof = model.pageData["profile"] ?? .null
        let live = model.champion(id)
        let c = live ?? prof["champion"]
        let isVit = c["is_vitality"].on
        let retired = c["is_retired"].on
        VStack(alignment: .leading, spacing: 0) {
            Button { model.show(.champions) } label: { HStack(spacing: 6) { Image(systemName: "chevron.left"); Text(model.t("champions.title")) } }
                .buttonStyle(.plain).font(.body(13)).foregroundStyle(p.goldHi.color).padding(.bottom, 18)
            if c.on { top(c, prof) }
            if prof.on {
                if isVit { vitality(c, prof) } else {
                    tree(c, readOnly: retired)
                    quests(c, prof, readOnly: retired)
                    if !prof["deadlines"].list.isEmpty { deadlines(prof) }
                    charts(prof)
                    history(prof)
                    HStack(alignment: .top, spacing: 36) { blockers(prof); seasons(prof) }.padding(.top, 36)
                    mastery(prof)
                }
            } else {
                ProgressView().padding(.top, 30)
            }
        }
        .task(id: id) { await model.reloadPageData() }
    }

    private func top(_ c: JSON, _ prof: JSON) -> some View {
        let r = c["rank"], ws = c["weekly_streak"]
        let isVit = c["is_vitality"].on
        let retired = c["is_retired"].on
        let best = c["best_rank"].on ? c["best_rank"] : prof.at("champion.best_rank")
        let s = model.state
        return HStack(alignment: .top, spacing: 30) {
            DecoFrame(padding: EdgeInsets(top: 22, leading: 20, bottom: 18, trailing: 20)) {
                VStack(spacing: 10) {
                    Crest(tier: r["crest_tier"].str, size: 150)
                    Text(r["display_name"].str).font(.display(19)).foregroundStyle(p.goldHi.color)
                    if r["marks_total"].i > 0 { Marks(on: r["marks"].i, total: r["marks_total"].i, large: true, partial: r["mark_progress"].n) }
                    Text(retired ? model.t("profile.final_rank") : isVit && r["marks_total"].i > 0 ? model.t("champion_card.cp_to_mark", ["cp": r["lp_to_next_mark"].i]) : rankHint(model, r))
                        .font(.body(13)).foregroundStyle(p.slate.color)
                    Rectangle().fill(p.line).frame(height: 1).padding(.vertical, 4)
                    VStack(spacing: 2) {
                        Text(retired ? model.t("profile.final_lp", ["lp": c["final_lp"].i]) : isVit ? model.t("profile.season_cp", ["cp": c["season_lp"].i]) : model.t("profile.season_lp", ["lp": c["season_lp"].i]))
                        if c["carry_lp"].i > 0 { Text(model.t("profile.carry", ["lp": c["carry_lp"].i])) }
                        if c["rested_lp"].i > 0 { Text(model.t("champion_card.rested", ["lp": c["rested_lp"].i])).foregroundStyle(p.sageInk) }
                        if best["display_name"].on { Text(model.t("profile.best", ["rank": best["display_name"].str])) }
                    }.font(.body(12.5)).foregroundStyle(p.faint.color)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(width: 250)
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: championSymbol(c["icon"].str)).font(.system(size: 20)).foregroundStyle(Color(hex: c["color"].str))
                    Text(isVit ? model.t("vitality.title") : c["name"].str).font(.display(30)).foregroundStyle(p.ivory.color)
                    Chip(model.t("champions.roles.\(c["role"].str)"))
                    if c["mode"].str == "normal" { Chip(model.t("champion_form.normal")) }
                    if c["is_benched"].on { Chip(model.t("champion_card.benched")) }
                    if retired { Chip(model.t("champions.retired_title")) }
                    if c["is_clash"].on { Chip(tone: .gold) { Image(systemName: "bolt.shield"); Text(model.t("champion_card.clash")) } }
                }
                if !retired { HStack(spacing: 10) {
                    if !isVit {
                        Button { model.startMatch(champion: c["id"].str) } label: { HStack { Image(systemName: "play.fill"); Text(model.t("profile.start")) } }
                            .arenaButton(.gold).disabled(c["is_benched"].on).writes(model)
                    }
                    Button { model.sheet = .champion(id: c["id"].str) } label: { HStack { Image(systemName: "square.and.pencil"); Text(model.t("profile.edit")) } }.arenaButton().writes(model)
                    if !isVit {
                        Button { model.sheet = .quest(id: nil, champion: c["id"].str) } label: { HStack { Image(systemName: "plus"); Text(model.t("home.add_quest")) } }.arenaButton(.ghost).writes(model)
                    }
                } }
                HStack(alignment: .top, spacing: 36) {
                    if isVit {
                        StatBlock(label: model.t("board.balance"), value: "\(Int(s.at("balance.cp_percent").n.rounded()))%",
                                  sub: s.at("balance.is_balanced_week").on ? model.t("board.balanced") : model.t("board.balance_value", ["cp": Int(s.at("balance.cp_percent").n.rounded())]))
                    } else if retired {
                        StatBlock(label: model.t("champions.retired_title"), value: Fmt.longDate(c["retired_on"].str),
                                  sub: c["end_date"].on ? model.t("profile.target_end", ["date": Fmt.longDate(c["end_date"].str)]) : nil)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            StatBlock(label: model.t("profile.weekly"), value: c["mode"].str == "normal" ? "—" : "\(c.at("weekly.wins").i) / \(c.at("weekly.goal").i)")
                            if c["mode"].str != "normal" { GoalBar(c: c).frame(width: 140) }
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.t("board.weekly_streak")).font(.body(12.5, .medium)).foregroundStyle(p.slate.color)
                        HStack(spacing: 8) { Flame(weeks: ws["current"].i, base: 22); Text("\(ws["current"].i)").font(.body(26, .semibold)).monospacedDigit() }
                        Text(model.t("profile.streak_best", ["n": ws["best"].i])).font(.body(12.5)).foregroundStyle(p.faint.color)
                    }
                    if isVit {
                        StatBlock(label: model.t("board.daily_streak"), value: "\(c.at("daily_streak.current").i)",
                                  sub: model.t("vitality.today", ["cp": s.at("balance.today_cp").i, "cap": s.at("balance.daily_cp_cap").i]))
                    } else {
                        let nextH = c["mastery_next_hours"]
                        StatBlock(label: model.t("profile.mastery"), value: "M\(c["mastery_level"].i)",
                                  sub: nextH.on ? model.t("profile.next_mastery", ["h": jsNumber(max(0, ((nextH.n - c["total_hours"].n) * 10).rounded() / 10)), "n": c["mastery_level"].i + 1]) : nil)
                    }
                    StatBlock(label: isVit ? model.t("common.cp") : model.t("stats.focus_hours"), value: isVit ? c["season_lp"].str : c["total_hours"].str,
                              sub: isVit ? model.t("profile.season_cp", ["cp": c["season_lp"].i]) : c["today_wins"].i > 0 ? lpTimeLine(model) : nil)
                }
                .foregroundStyle(p.ivory.color)
                if !isVit { lpSources(prof) }
            }
        }
    }

    @ViewBuilder private func lpSources(_ prof: JSON) -> some View {
        let parts = prof["lp_by_source"].objectValue.pairs.filter { $0.1.n > 0 }
        if !parts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("profile.lp_sources")).font(.body(13, .semibold)).foregroundStyle(p.slate.color)
                let total = parts.reduce(0) { $0 + $1.1.n }
                GeometryReader { g in
                    HStack(spacing: 2) {
                        ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                            Rectangle().fill(Color(hex: SOURCE_COLORS[part.0] ?? "#7C8296")).frame(width: max(2, g.size.width * part.1.n / total - 2))
                        }
                    }
                }
                .frame(height: 10).clipShape(RoundedRectangle(cornerRadius: 3))
                FlowRow(spacing: 14) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                        HStack(spacing: 6) { Dot(color: Color(hex: SOURCE_COLORS[part.0] ?? "#7C8296")); Text("\(model.t("sources.\(part.0)")) \(part.1.i)") }
                            .font(.body(12.5)).foregroundStyle(p.slate.color)
                    }
                }
            }
            .padding(.top, 10)
        }
    }

    private func tree(_ c: JSON, readOnly: Bool = false) -> some View {
        let branches = c["branches"].objectValue
        let maxB = model.rules.at("tree.max_branches").int ?? 5
        return VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: "\(model.t("tree.title"))  \(c["nodes_done"].i) / \(c["nodes_total"].i)") {
                if branches.count < maxB && !readOnly {
                    Button { model.sheet = .node(champion: c["id"].str, branch: "") } label: { HStack { Image(systemName: "point.3.connected.trianglepath.dotted"); Text(model.t("tree.add_branch")) } }
                        .arenaButton(.plain, .sm).writes(model)
                }
            }
            if branches.isEmpty {
                HStack {
                    Text(model.t("tree.empty")).foregroundStyle(p.slate.color)
                    if !readOnly {
                        Button { model.sheet = .node(champion: c["id"].str, branch: "") } label: { HStack { Image(systemName: "plus"); Text(model.t("tree.add_node")) } }.arenaButton(.plain, .sm).writes(model)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(branches.keys, id: \.self) { name in
                        let nodes = (branches[name]?.list ?? []).sorted { $0["order_index"].i < $1["order_index"].i }
                        HStack(spacing: 0) {
                            Text(name).font(.body(13, .semibold)).foregroundStyle(p.slate.color).frame(width: 120, alignment: .leading)
                            MaybeScroll(axes: .horizontal) {
                                HStack(spacing: 0) {
                                    ForEach(Array(nodes.enumerated()), id: \.offset) { i, n in
                                        if i > 0 { Rectangle().fill(nodes[i - 1]["state"].str == "done" ? p.gold.color : p.line).frame(width: 18, height: 2) }
                                        NodeChip(n: n).allowsHitTesting(!readOnly)
                                    }
                                    if !readOnly {
                                        Rectangle().fill(p.line).frame(width: 18, height: 2).opacity(0.5)
                                        Button { model.sheet = .node(champion: c["id"].str, branch: name) } label: {
                                            Image(systemName: "plus").frame(width: 30, height: 30).overlay(Circle().strokeBorder(p.line, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                                        }.buttonStyle(PressStyle(depth: 0.9)).foregroundStyle(p.slate.color).help(model.t("tree.add_node")).writes(model)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 36)
    }

    private func quests(_ c: JSON, _ prof: JSON, readOnly: Bool = false) -> some View {
        let open = model.state["open_tasks"].list.filter { $0["champion_id"].str == c["id"].str }
        return VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("profile.quests")) {
                Text("\(model.t("profile.open_quests")): \(open.count) · \(model.t("profile.done_quests")): \(prof["quests_done"].i)").font(.body(13)).foregroundStyle(p.slate.color)
                if !readOnly {
                    Button { model.sheet = .quest(id: nil, champion: c["id"].str) } label: { HStack { Image(systemName: "plus"); Text(model.t("home.add_quest")) } }.arenaButton(.plain, .sm).writes(model)
                }
            }
            if open.isEmpty { Text(model.t("home.no_quests")).font(.body(14)).foregroundStyle(p.slate.color) }
            else {
                Rectangle().fill(p.line).frame(height: 1)
                ForEach(open, id: \.self["id"].str) { q in
                    if readOnly {
                        // A retired Champion's open quests: titles only, no actions.
                        Text(q["title"].str).font(.body(14, .medium)).foregroundStyle(p.slate.color).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                            .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                    } else {
                        QuestRow(q: q, showChampion: false)
                    }
                }
            }
        }
        .padding(.top, 36)
    }

    private func charts(_ prof: JSON) -> some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("profile.bars")).font(.body(13, .semibold)).foregroundStyle(p.slate.color)
                let bars = prof["weekly_bars"].list
                Chart(Array(bars.enumerated()), id: \.offset) { i, b in
                    BarMark(x: .value("Week", b["label"].str), y: .value("Hours", b["hours"].n), width: .ratio(0.45))
                        .foregroundStyle(i == bars.count - 1 ? p.gold.color : p.gold.color(0.4))
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                }
                .chartYAxis { AxisMarks { _ in AxisGridLine().foregroundStyle(p.lineSoft); AxisValueLabel().foregroundStyle(p.faint.color) } }
                .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(p.faint.color) } }
                .frame(height: 170)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("profile.heatmap")).font(.body(13, .semibold)).foregroundStyle(p.slate.color)
                Heatmap(cells: prof["heatmap"])
            }
        }
        .padding(.top, 36)
    }

    private func history(_ prof: JSON) -> some View {
        let all = prof["matches"].list
        let rows = Array(all.prefix(historyAll ? 200 : 8))
        return VStack(alignment: .leading, spacing: 0) {
            SectionHead(model.t("profile.history"))
            if rows.isEmpty { Text(model.t("profile.no_history")).font(.body(14)).foregroundStyle(p.slate.color) }
            if !rows.isEmpty { Rectangle().fill(p.line).frame(height: 1) }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, m in
                let title = m["task_title"].on ? m["task_title"].str : m["note"].on ? m["note"].str : ""
                let length = "\(m["duration_minutes"].i) \(model.t("common.min"))"
                HStack(spacing: 14) {
                    Text("\(Fmt.shortDate(m["date"].str)) · \(String(m["start"].str.dropFirst(11).prefix(5)))").font(.body(12.5)).monospacedDigit().foregroundStyle(p.faint.color).frame(width: 110, alignment: .leading)
                    Group {
                        if title.isEmpty { Text(length).foregroundStyle(p.faint.color) }
                        else { Text.join(Text(title).foregroundStyle(p.ivory.color), Text(" · \(length)").foregroundStyle(p.faint.color)) }
                    }
                    .font(.body(13.5)).lineLimit(1)
                    Spacer()
                    outcomeChip(m)
                    if m["guard"].on { Text(model.t("guards.\(m["guard"].str)")).font(.body(12)).foregroundStyle(p.faint.color) }
                    Text(m["lp"].i > 0 ? "+\(m["lp"].i) LP" : "0 LP").font(.body(13.5, .semibold)).monospacedDigit().foregroundStyle(m["lp"].i > 0 ? p.ivory.color : p.faint.color).frame(minWidth: 56, alignment: .trailing)
                }
                .ledgerRow()
            }
            if all.count > 8 {
                Button(historyAll ? model.t("common.hide") : model.t("common.show_all")) { withAnimation { historyAll.toggle() } }.arenaButton(.ghost, .sm).padding(.top, 8)
            }
        }
        .padding(.top, 36)
    }

    @ViewBuilder private func outcomeChip(_ m: JSON) -> some View {
        if !m["is_win"].on { Chip(model.t("outcomes.abandoned")) }
        else {
            switch m["outcome"].str {
            case "shipped": Chip(model.t("outcomes.shipped"), tone: .gold)
            case "stuck": Chip(model.t("outcomes.stuck"), tone: .warn)
            default: Chip(model.t("outcomes.\(m["outcome"].str)"))
            }
        }
    }

    private func blockers(_ prof: JSON) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.t("profile.blockers")).font(.display(18)).foregroundStyle(p.ivory.color).padding(.bottom, 4)
            let list = Array(prof["blockers"].list.prefix(6))
            if list.isEmpty { Text(model.t("profile.blockers_empty")).font(.body(14)).foregroundStyle(p.slate.color) }
            if !list.isEmpty { Rectangle().fill(p.line).frame(height: 1) }
            ForEach(Array(list.enumerated()), id: \.offset) { _, b in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(Fmt.shortDate(b["date"].str)).font(.body(12.5)).monospacedDigit().foregroundStyle(p.faint.color).frame(width: 58, alignment: .leading)
                    Text(b["note"].str).font(.body(13.5)).foregroundStyle(p.ivory.color)
                    Spacer(minLength: 0)
                }
                .ledgerRow()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func seasons(_ prof: JSON) -> some View {
        let list = prof["seasons"].list
        return VStack(alignment: .leading, spacing: 0) {
            Text(model.t("profile.seasons")).font(.display(18)).foregroundStyle(p.ivory.color).padding(.bottom, 12)
            if !list.isEmpty { Rectangle().fill(p.line).frame(height: 1) }
            ForEach(Array(list.enumerated()), id: \.offset) { _, sn in
                // "2026-S3" is Season 3, 2026 (champions.js seasonSection).
                let key = sn["season_key"].str
                let n = key.components(separatedBy: "-S").dropFirst().first ?? key
                HStack(spacing: 14) {
                    Crest(tier: sn["tier"].str, size: 26)
                    Text(model.t("profile.season_label", ["n": n, "year": String(key.prefix(4))])).font(.body(13.5)).foregroundStyle(p.ivory.color)
                    if sn["is_current"].on { Chip(model.t("profile.current_season"), tone: .gold) }
                    Spacer()
                    Text(sn["rank"].str).font(.body(13.5, .semibold)).foregroundStyle(p.ivory.color)
                }
                .ledgerRow()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Deadlines of this Champion that are not done (champions.js deadlineSection).
    private func deadlines(_ prof: JSON) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("nav.deadlines")) {
                Button(model.t("common.show_all")) { model.show(.deadlines) }.arenaButton(.ghost, .sm)
            }
            ForEach(Array(prof["deadlines"].list.filter { !$0["is_done"].on }.enumerated()), id: \.offset) { _, d in
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(d["title"].str).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                        Spacer()
                        PaceChip(pace: d["pace"])
                    }
                    PaceBar(d: d).padding(.top, 10).padding(.bottom, 6)
                    HStack {
                        Text(model.t("deadlines.progress", ["done": d["matches_done"].i, "total": d["estimate_matches"].i]))
                        Spacer()
                        Text(daysLeftText(model, d.at("pace.days_remaining").i))
                    }
                    .font(.body(12.5)).foregroundStyle(p.slate.color)
                }
                .padding(.vertical, 14)
                .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
            }
        }
        .padding(.top, 36)
    }

    /// The seven Mastery steps on one line, gems lit up to the hours reached (champions.js masterySection).
    private func mastery(_ prof: JSON) -> some View {
        let path = prof["mastery_path"].list
        return VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("profile.mastery_path")) {
                Text(model.t("profile.lifetime", ["h": prof["lifetime_hours"]])).font(.body(13)).foregroundStyle(p.slate.color)
            }
            ZStack(alignment: .top) {
                GeometryReader { g in
                    Rectangle().fill(p.line).frame(width: g.size.width * 0.86, height: 1).offset(x: g.size.width * 0.07, y: 9)
                }
                .frame(height: 20)
                HStack(spacing: 0) {
                    ForEach(Array(path.enumerated()), id: \.offset) { _, m in
                        let on = m["reached"].on
                        VStack(spacing: 6) {
                            Rectangle()
                                .fill(on ? AnyShapeStyle(LinearGradient(colors: [p.goldHi.color, p.gold.color, p.goldLo.color], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(p.abyss.color))
                                .overlay(Rectangle().strokeBorder(on ? p.goldHi.color : p.lineStrong, lineWidth: 1))
                                .frame(width: 18, height: 18)
                                .rotationEffect(.degrees(45))
                                .frame(width: 26, height: 20)
                            Text("M\(m["level"].i)").font(.body(13, .semibold)).foregroundStyle(on ? p.ivory.color : p.faint.color)
                            Text("\(m["hours"].str) h").font(.body(12)).monospacedDigit().foregroundStyle(p.faint.color)
                        }
                        .frame(maxWidth: .infinity)
                        .help("M\(m["level"].i): \(m["hours"].str) h")
                    }
                }
            }
        }
        .padding(.top, 36)
    }

    /// CP per week and the care log (champions.js vitalityBody).
    private func vitality(_ c: JSON, _ prof: JSON) -> some View {
        var byWeek: [String: Int] = [:]
        for row in prof["ledger"].list {
            guard let d = Fmt.day(row["local_day"].str) else { continue }
            byWeek[d.weekStart.iso, default: 0] += row["points"].i
        }
        let weeks = Array(byWeek.sorted { $0.key < $1.key }.suffix(12))
        let recent = Array(prof["ledger"].list.prefix(12))
        let bal = model.state["balance"]
        return HStack(alignment: .top, spacing: 36) {
            VStack(alignment: .leading, spacing: 12) {
                ChartHead(title: model.t("stats.cp"), sub: model.t("board.balance_target", ["target": bal["target_cp_percent"], "min": bal["balanced_min_percent"]]), tables: .constant([]))
                BarsChart(data: weeks.enumerated().map { i, w in
                    BarDatum(id: i, label: Fmt.shortDate(w.key), value: Double(w.value), highlight: i == weeks.count - 1,
                             tip: "\(model.t("stats.week_of", ["date": Fmt.shortDate(w.key)])): \(w.value) CP")
                }, height: 180, color: p.sage.color)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.t("vitality.log")).font(.display(18)).foregroundStyle(p.ivory.color).padding(.bottom, 12)
                if !recent.isEmpty { Rectangle().fill(p.line).frame(height: 1) }
                ForEach(Array(recent.enumerated()), id: \.offset) { _, r in
                    HStack(spacing: 14) {
                        Text(Fmt.shortDate(r["local_day"].str)).font(.body(12.5)).monospacedDigit().foregroundStyle(p.faint.color).frame(width: 58, alignment: .leading)
                        Text(model.t("care_actions.\(r["note"].str)")).font(.body(13.5)).foregroundStyle(p.ivory.color).lineLimit(1)
                        Spacer()
                        Text(r["points"].i > 0 ? "+\(r["points"].i) CP" : "0 CP").font(.body(13.5, .semibold)).monospacedDigit().foregroundStyle(p.ivory.color)
                    }
                    .ledgerRow()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 36)
    }
}

/// A skill tree node with its state menu (one node in progress at a time).
struct NodeChip: View {
    var n: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        if snap { chip } else { menu }
    }
    private var chip: some View {
        let st = n["state"].str
        let symbol = st == "done" ? "checkmark" : st == "in_progress" ? "timer" : st == "locked" ? "lock" : "diamond"
        let size = n["size"].string ?? "medium"
        return HStack(spacing: 6) {
            Image(systemName: symbol); Text(n["title"].str).lineLimit(1)
            // Rank revamp: the node bonus follows its size; Medium is the default and shows nothing.
            if size != "medium" { Text(model.t("tree.size_letter.\(size)")).font(.body(10.5, .bold)).opacity(0.65) }
        }
            .font(.body(12.5, .medium))
            .padding(.horizontal, 10).frame(height: 30)
            .foregroundStyle(st == "done" ? p.goldInk.color : st == "in_progress" ? p.hex.color : st == "locked" ? p.faint.color : p.ivory.color)
            .background(st == "done" ? AnyShapeStyle(p.gold.color) : AnyShapeStyle(p.lacquer.color), in: Capsule())
            .overlay(Capsule().strokeBorder(st == "in_progress" ? p.hex.color(0.6) : st == "locked" ? p.lineSoft : p.lineStrong, lineWidth: 1))
            .fixedSize()
    }
    private var menu: some View {
        let st = n["state"].str
        let size = n["size"].string ?? "medium"
        return Menu {
            if st == "ready" { Button(model.t("tree.start")) { set("in_progress") }; Button(model.t("tree.finish")) { set("done") } }
            if st == "in_progress" { Button(model.t("tree.finish")) { set("done") }; Button(model.t("tree.reopen")) { set("ready") } }
            if st == "done" { Button(model.t("tree.reopen")) { set("ready") } }
            Menu(model.t("tree.size")) {
                ForEach(["small", "medium", "large"], id: \.self) { s in
                    Button { resize(s) } label: {
                        if s == size { Label(sizeLabel(s), systemImage: "checkmark") } else { Text(sizeLabel(s)) }
                    }
                }
            }
        } label: {
            chip
        }
        .menuStyle(.button).buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("\(n["title"].str) · \(model.t("tree.\(st)")) · \(sizeLabel(size))")
        .disabled(!model.canWrite)
    }
    /// The node that keeps this one from going In Progress (wip_blocker in core/tree.py), its
    /// Champion, and whether it is in the same branch (a Champion with several branches at once).
    private func otherInProgress() -> (JSON, JSON, Bool)? {
        let champs = model.state["champions"].list
        let busy = { (x: JSON) in x["state"].str == "in_progress" && x["id"].str != n["id"].str }
        if let mine = champs.first(where: { $0["id"].str == n["champion_id"].str }), mine["parallel_branches"].on {
            let o = mine["tree_nodes"].list.first { busy($0) && $0["branch_name"].str == n["branch_name"].str }
            return o.map { ($0, mine, true) }
        }
        for c in champs where !c["parallel_branches"].on {
            if let o = c["tree_nodes"].list.first(where: busy) { return (o, c, false) }
        }
        return nil
    }
    private func sizeLabel(_ s: String) -> String {
        model.t("tree.size_lp", ["size": model.t("tree.sizes.\(s)"), "lp": model.rules.at("rank.node_bonus_lp.\(s)").int ?? 0])
    }
    private func resize(_ s: String) {
        Task {
            if let r = await model.post("/api/nodes/edit", ["id": n["id"], "size": .string(s)]) {
                model.toast(model.t("tree.size_saved", ["size": model.t("tree.sizes.\(s)")]), undo: r["action"]["id"].string)
                await model.reloadPageData()
            }
        }
    }
    private func set(_ s: String) {
        // Section 4g: one node In Progress at a time, across all Champions. Say which one blocks.
        if s == "in_progress", let (other, champ, sameBranch) = otherInProgress() {
            model.toast(sameBranch ? model.t("tree.wip_branch_named", ["name": other["title"].str])
                                   : model.t("tree.wip_named", ["name": other["title"].str, "champion": champ["name"].str]), error: true)
            return
        }
        Task {
            if let r = await model.post("/api/nodes/update", ["id": n["id"], "state": .string(s)]) {
                if s == "done" { model.toast(model.t("tree.done_toast", ["lp": r["lp_awarded"].i]), undo: r["action"]["id"].string) }
                await model.reloadPageData()
            }
        }
    }
}

/// "Frozen for Clash": what it means on hover, the Codex chapter on click.
struct FrozenChip: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Button { model.pageData["codex_chapter"] = "deadlines-busy-clash"; model.show(.codex) } label: {
            Chip(tone: .hex) { Image(systemName: "snowflake"); Text(model.t("champion_card.frozen")) }
        }
        .buttonStyle(.plain)
        .help(model.t("champion_card.frozen_help"))
        .accessibilityHint(model.t("champion_card.frozen_help"))
    }
}
