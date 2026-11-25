// Season (static/js/views/season.js): the campaign hub plus the ranked season. Tabs: Season
// (overview, rules, unlocks, milestones, history), Story, Legends, World. Everything shown
// comes from the engine's campaign read model, which already hides what is not yet open.

import ArenaCore
import SwiftUI

private let KIND_SYMBOL = ["theme": "sun.max", "timer_ring": "timer", "event": "flag", "victory": "trophy", "border": "shield",
                           "finals": "flag.checkered", "crest_gem": "diamond", "title": "star"]
private let SEASON_TABS = ["overview", "story", "legends", "world"]

struct SeasonView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let tab = model.pageData["season_tab"]?.string ?? "overview"
        let pick = Binding<String>(get: { tab }, set: { v in withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { model.pageData["season_tab"] = .string(v) } })
        let c = model.pageData["campaign"] ?? .null
        let cur = c["current"]
        let sn = model.state["season"]
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: cur.on ? cur["name"].str : model.t("season.title"),
                     sub: cur.on ? cur["tagline"].str : model.t("season.themes.\(sn["theme"].str)"))
            Segmented(options: SEASON_TABS.map { ($0, model.t("campaign.tabs.\($0)")) }, selection: pick).padding(.bottom, 26)
            switch tab {
            case "story": StoryTab(c: c)
            case "legends": LegendsTab(c: c)
            case "world": WorldTab(c: c)
            default: OverviewTab(c: c)
            }
        }
        .task { await model.reloadPageData() }
    }
}

// MARK: - Overview

private struct OverviewTab: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let u = model.unlocks
        let h = model.pageData["season_history"] ?? .null
        VStack(alignment: .leading, spacing: 0) {
            if c["current"].on {
                CampaignHero(c: c)
                RulesSection(cur: c["current"])
            } else {
                if c["teaser"].on { TeaserCard(tz: c["teaser"]) } else { PrologueCard(c: c) }
                RankedHero().padding(.top, 18)
            }
            if u.on { UnlockTimeline(u: u); Milestones(u: u) } else { ProgressView().padding(.top, 24) }
            if h.on { SeasonHistory(h: h) }
            Text(model.t("season.reset_note")).font(.body(12.5)).foregroundStyle(p.faint.color).frame(maxWidth: 620, alignment: .leading).padding(.top, 30)
        }
    }
}

@MainActor func playRecap(_ model: AppModel, _ key: String) {
    Task {
        guard let e = model.engine else { return }
        let parts = key.split(separator: "-S")
        let year = Int(parts.first ?? "") ?? model.state.at("season.year").i
        let n = Int(parts.count > 1 ? parts[1] : "") ?? model.state.at("season.number").i
        let data = (try? await e.seasonRecap(n, year)) ?? .null
        if model.state["pending_recap"].on { await model.post("/api/season/recap-seen", quiet: true) }
        model.layer = .story(kind: "season", title: "\(model.t("season.recap")) · \(key.replacingOccurrences(of: "-S", with: " · S"))", cards: data["cards"].list, index: 0)
    }
}

@MainActor private func playWrapped(_ model: AppModel, _ year: Int) {
    Task {
        guard let e = model.engine else { return }
        let data = (try? await e.yearWrapped(year)) ?? .null
        model.layer = .story(kind: "year", title: model.t("season.play_wrapped", ["year": year]), cards: data["cards"].list, index: 0)
    }
}

private struct CampaignHero: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let cur = c["current"]
        let sn = model.state["season"]
        let acts = cur["acts"].list
        let week = cur["week"].i
        let act = acts.first { week >= $0["weeks"][0].i && week <= $0["weeks"][1].i } ?? acts.last ?? .null
        let total = max(1, sn["total_weeks"].i)
        let daysLeft = max(0, Fmt.dayDiff(cur["ends"].str, c["today"].str))
        VStack(alignment: .leading, spacing: 14) {
            if let look = model.seasonLook { SeasonSceneBand(look: look) }
            DecoFrame {
                HStack(alignment: .top, spacing: 26) {
                    Emblem(kind: cur["kind"].str, size: 150, tier: cur["saga"].i)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            if c["saga"].on { Text(model.t("campaign.tier", ["n": roman(c.at("saga.tier").i), "name": c.at("saga.name").str])).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color) }
                            Chip(model.t("campaign.kinds.\(cur["kind"].str)"))
                        }
                        Text("\(cur.at("region.name").str). \(cur.at("region.feeling").str)").font(.body(14)).foregroundStyle(p.slate.color)
                        Verse(verse: cur["invocation"], limit: 4).padding(.vertical, 4)
                        Meter(value: Double(week) / Double(total), color: p.accent2.color, height: 8)
                        HStack {
                            Text(model.t("campaign.week_act", ["week": week, "total": total, "act": roman(act["act"].i), "name": act["name"].str]))
                            Spacer()
                            Text(model.t("season.days_left", ["n": daysLeft]))
                        }
                        .font(.body(12.5)).foregroundStyle(p.slate.color)
                        HStack(spacing: 10) {
                            Button { model.pageData["season_tab"] = "story" } label: { HStack { Image(systemName: "book.closed"); Text(model.t("campaign.read_story")) } }.arenaButton(.gold)
                            Button {
                                Task {
                                    let fresh = (try? await model.engine?.campaign()) ?? c
                                    let pages = revealPages(fresh, replay: true)
                                    if !pages.isEmpty { model.layer = .reveal(pages: pages, index: 0) }
                                }
                            } label: { HStack { Image(systemName: "sparkles"); Text(model.t("campaign.replay")) } }.arenaButton()
                            Button { playRecap(model, model.state["pending_recap"].on ? model.state["pending_recap"].str : model.state.at("season.key").str) } label: {
                                HStack { Image(systemName: "play.fill"); Text(model.t("season.play_recap")) }
                            }.arenaButton(.ghost)
                        }
                        .padding(.top, 6)
                    }
                }
            }
            if cur["whisper"].on {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "quote.opening").foregroundStyle(p.gold.color)
                    Text.join(Text("\(model.t("campaign.whisper_label")). ").foregroundStyle(p.faint.color), Text(cur["whisper"].str))
                        .font(.system(size: 14, design: .serif)).italic().foregroundStyle(p.ivory.color)
                }
            }
        }
    }
}

private struct PrologueCard: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let first = c["locked"][0]
        let days = model.rules.at("campaign.teaser_days").int ?? 14
        DecoFrame(tone: .quiet) {
            HStack(alignment: .top, spacing: 22) {
                Emblem(kind: "rite", size: 96).opacity(0.55)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.t("campaign.prologue_kicker")).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                    Text(model.t("campaign.prologue_title")).font(.display(22)).foregroundStyle(p.ivory.color)
                    Text(model.t("campaign.prologue_body", ["days": days])).font(.body(14)).foregroundStyle(p.slate.color).frame(maxWidth: 560, alignment: .leading)
                    if first.on {
                        Chip(tone: .gold) { Image(systemName: "lock"); Text(model.t("campaign.prologue_teaser", ["date": Fmt.shortDate(Fmt.addDays(first["starts"].str, -days))])) }
                            .padding(.top, 6)
                    }
                }
            }
        }
    }
}

/// teaserCard() in season.js: the next season, in its own colors, a few days before it opens.
struct TeaserCard: View {
    var tz: JSON
    var compact = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let col = tz.at("theme.colors")
        let bg = col["bg"].on ? Color(hex: col["bg"].str) : p.lacquer.color
        let text = col["text"].on ? Color(hex: col["text"].str) : p.ivory.color
        let primary = col["primary"].on ? Color(hex: col["primary"].str) : p.gold.color
        HStack(spacing: 20) {
            Emblem(kind: tz["kind"].str, size: compact ? 64 : 110, colors: col, draw: true)
            VStack(alignment: .leading, spacing: 5) {
                Text(model.t("campaign.teaser_kicker")).font(.body(12.5, .semibold)).foregroundStyle(primary)
                Text(tz["name"].str).font(.display(compact ? 18 : 24)).foregroundStyle(text)
                Text(tz["hook"].on ? tz["hook"].str : tz["tagline"].str).font(.system(size: 14, design: .serif)).italic().foregroundStyle(text.opacity(0.85))
                Text(tz["days_left"].i <= 1 ? model.t("campaign.teaser_day") : model.t("campaign.teaser_days", ["n": tz["days_left"].i]))
                    .font(.body(12.5)).foregroundStyle(primary)
            }
            Spacer()
            if compact { Button(model.t("campaign.teaser_link")) { model.show(.season) }.arenaButton(.plain, .sm) }
        }
        .padding(20)
        .background(bg, in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(primary.opacity(0.5), lineWidth: 1))
    }
}

private struct RankedHero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let s = model.state
        let sn = s["season"]
        let top = model.activeChampions.max { $0["season_lp"].n < $1["season_lp"].n }
        DecoFrame {
            HStack(alignment: .center, spacing: 26) {
                Crest(tier: top?.at("rank.crest_tier").str ?? "Iron", size: 110)
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.t("season.current", ["n": sn["number"].i, "theme": sn["theme"].str])).font(.display(24)).foregroundStyle(p.ivory.color)
                    Text(model.t("season.dates", ["start": Fmt.longDate(sn["start_date"].str), "end": Fmt.longDate(sn["end_date"].str)])).font(.body(13.5)).foregroundStyle(p.slate.color)
                    Meter(value: sn["week_number"].n / max(1, sn["total_weeks"].n), color: p.accent2.color, height: 8).padding(.top, 8)
                    HStack {
                        Text(model.t("season.week", ["week": sn["week_number"].i, "total": sn["total_weeks"].i]))
                        Spacer()
                        Text(model.t("season.days_left", ["n": sn["days_left"].i]))
                    }
                    .font(.body(12.5)).foregroundStyle(p.slate.color)
                    HStack(spacing: 10) {
                        Button { playRecap(model, s["pending_recap"].on ? s["pending_recap"].str : sn["key"].str) } label: {
                            HStack { Image(systemName: "play.fill"); Text(model.t("season.play_recap")) }
                        }.arenaButton(.gold)
                        Button { playWrapped(model, sn["year"].i) } label: {
                            HStack { Image(systemName: "sparkles"); Text(model.t("season.play_wrapped", ["year": sn["year"].i])) }
                        }.arenaButton()
                    }
                    .padding(.top, 10)
                }
            }
        }
    }
}

private struct RulesSection: View {
    var cur: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let r = cur["rewards"]
        VStack(alignment: .leading, spacing: 14) {
            SectionHead(model.t("campaign.rules")).padding(.bottom, -14)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 14)], alignment: .leading, spacing: 14) {
                LoreCard(label: model.t("campaign.mechanic"), name: cur.at("mechanic.name").str, about: cur.at("mechanic.about").str, lore: cur.at("mechanic.lore").str)
                LoreCard(label: model.t("campaign.rule"), name: model.t("campaign.kinds.\(cur["kind"].str)"), about: cur.at("rule.about").str, lore: "")
                LoreCard(label: model.t("campaign.event", ["week": cur.at("event.week").i]), name: cur.at("event.name").str, about: cur.at("event.about").str, lore: cur.at("event.lore").str)
                LoreCard(label: model.t("campaign.finale"), name: cur.at("finale.name").str, about: cur.at("finale.about").str, lore: cur.at("finale.lore").str)
            }
            FlowRow(spacing: 18) {
                Text(model.t("campaign.rewards")).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                Text.join(Text("\(model.t("campaign.reward_title")): ").fontWeight(.semibold), Text(r["title"].str))
                Text.join(Text("\(model.t("campaign.reward_crest")): ").fontWeight(.semibold), Text(r["crest"].str))
                Text.join(Text("\(model.t("campaign.reward_border")): ").fontWeight(.semibold), Text(r["border"].str))
            }
            .font(.body(13)).foregroundStyle(p.ivory.color)
        }
        .padding(.top, 36)
    }
}

private struct LoreCard: View {
    var label: String
    var name: String
    var about: String
    var lore: String
    @Environment(\.palette) private var p
    var body: some View {
        DecoFrame(tone: .quiet, padding: EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18)) {
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.body(12, .semibold)).foregroundStyle(p.gold.color)
                Text(name).font(.display(17)).foregroundStyle(p.ivory.color)
                Text(about).font(.body(13.5)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
                if !lore.isEmpty { Text(lore).font(.system(size: 13, design: .serif)).italic().foregroundStyle(p.faint.color).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct UnlockTimeline: View {
    var u: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("season.unlocks")) {
                Text(u["event_badges"].i == 1 ? model.t("season.event_badges_one") : model.t("season.event_badges", ["n": u["event_badges"].i]))
                    .font(.body(13)).foregroundStyle(p.slate.color)
            }
            // Six equal columns on one line, like the web's .timeline grid. A rail joins the
            // nodes; it is gold up to the last unlock.
            let items = u["calendar"].list
            let lastOn = items.lastIndex { $0["unlocked"].on }
            ZStack(alignment: .top) {
                GeometryReader { g in
                    let n = CGFloat(max(1, items.count)), step = g.size.width / n
                    Rectangle().fill(p.line).frame(width: step * (n - 1), height: 1).offset(x: step / 2, y: 20)
                    if let lastOn, lastOn > 0 {
                        Rectangle().fill(p.gold.color(0.8)).frame(width: step * CGFloat(lastOn), height: 1).offset(x: step / 2, y: 20)
                    }
                }
                .frame(height: 41)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                        let on = it["unlocked"].on, wait = !on && it["reached"].on
                        VStack(spacing: 7) {
                            ZStack {
                                Circle().fill(on ? p.gold.color(0.18) : p.well.color).frame(width: 40, height: 40)
                                Circle().strokeBorder(on ? p.gold.color : wait ? p.amber.color : p.line, style: StrokeStyle(lineWidth: 1, dash: wait ? [3, 3] : []))
                                    .frame(width: 40, height: 40)
                                Image(systemName: on ? (KIND_SYMBOL[it["kind"].str] ?? "diamond") : "lock")
                                    .font(.system(size: 15)).foregroundStyle(on ? p.goldHi.color : p.faint.color)
                            }
                            .background(p.abyss.color, in: Circle())
                            Text(model.t("season.week_short", ["n": it["week"].i])).font(.body(12, .semibold)).foregroundStyle(on ? p.gold.color : p.faint.color)
                                .padding(.top, 2)
                            Text(model.t("season.items.\(it["id"].str)")).font(.body(12.5, .medium)).foregroundStyle(on ? p.ivory.color : p.slate.color)
                                .multilineTextAlignment(.center).lineSpacing(1.5)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(on ? model.t("season.unlocked") : wait ? model.t("season.needs_win") : model.t("season.locked", ["date": Fmt.shortDate(it["date"].str)]))
                                .font(.body(11.5)).foregroundStyle(on ? p.sageInk : wait ? p.amberInk : p.faint.color)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            Text(model.t("season.unlocks_note")).font(.body(12.5)).foregroundStyle(p.faint.color).padding(.top, 14)
        }
        .padding(.top, 36)
    }
}

private struct Milestones: View {
    var u: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("season.milestones")) {
                Text(model.t("profile.lifetime", ["h": u["lifetime_hours"]])).font(.body(13)).foregroundStyle(p.slate.color)
            }
            // Six to a row that fill the width (.gems).
            let list = u["milestones"].list
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: max(1, min(6, list.count))), spacing: 14) {
                ForEach(Array(list.enumerated()), id: \.offset) { _, m in
                    let on = m["unlocked"].on
                    VStack(spacing: 8) {
                        Image(systemName: on ? (KIND_SYMBOL[m["kind"].str] ?? "diamond") : "lock")
                            .font(.system(size: 22, weight: .light)).foregroundStyle(on ? p.goldHi.color : p.faint.color)
                            .frame(height: 30)
                        Text(model.t("season.items.\(m["id"].str)")).font(.body(13, .semibold)).foregroundStyle(on ? p.ivory.color : p.slate.color)
                            .multilineTextAlignment(.center)
                        Text(model.t("season.milestone_hours", ["h": m["hours"]])).font(.body(12)).foregroundStyle(p.faint.color)
                        if !on { Meter(value: m["progress_pct"].n / 100).padding(.top, 2) }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 130)
                    .background(on ? p.gold.color(0.07) : p.lacquer.color(0.5), in: DecoShape(cut: 8))
                    .overlay(DecoShape(cut: 8).strokeBorder(on ? p.lineStrong : p.lineSoft, lineWidth: 1))
                }
            }
        }
        .padding(.top, 36)
    }
}

private struct SeasonHistory: View {
    var h: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let past = h["seasons"].list.filter { !$0["is_current"].on }
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(model.t("season.history"))
            if past.isEmpty { Text(model.t("season.no_history")).font(.body(14)).foregroundStyle(p.slate.color) }
            ForEach(Array(past.enumerated()), id: \.offset) { _, x in
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.t("season.current", ["n": x["number"].i, "theme": x["theme"].str])).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                        Text(x["year"].str).font(.body(12.5)).foregroundStyle(p.faint.color)
                    }
                    .frame(width: 200, alignment: .leading)
                    FlowRow(spacing: 14) {
                        ForEach(Array(x["champions"].list.enumerated()), id: \.offset) { _, c in
                            HStack(spacing: 6) { Crest(tier: c["tier"].str, size: 22); Text(c["name"].str); Text(c["rank"].str).foregroundStyle(p.faint.color) }
                                .font(.body(13)).foregroundStyle(p.ivory.color).help(c["name"].str)
                        }
                    }
                    Spacer()
                    if x["has_recap"].on {
                        Button { playRecap(model, x["key"].str) } label: { HStack { Image(systemName: "play.fill"); Text(model.t("season.play_recap")) } }.arenaButton(.plain, .sm)
                    }
                }
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
            }
            let years = h["wrapped_years"].list
            if !years.isEmpty {
                HStack(spacing: 10) {
                    ForEach(Array(years.enumerated()), id: \.offset) { _, y in
                        Button { playWrapped(model, y.i) } label: { HStack { Image(systemName: "sparkles"); Text(model.t("season.play_wrapped", ["year": y.i])) } }.arenaButton(.plain, .sm)
                    }
                }
                .padding(.top, 14)
            }
        }
        .padding(.top, 36)
    }
}

// MARK: - Story

private struct LockedTab: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if c["teaser"].on { TeaserCard(tz: c["teaser"]) } else { PrologueCard(c: c) }
            Text(model.t("campaign.locked_tab")).font(.body(14)).foregroundStyle(p.slate.color)
        }
    }
}

private struct StoryTab: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        if !c["current"].on && c["past"].list.isEmpty {
            LockedTab(c: c)
        } else {
            let cur = c["current"]
            VStack(alignment: .leading, spacing: 0) {
                if cur.on {
                    Verse(verse: cur["invocation"])
                    Text(cur["premise"].str).font(.body(15)).foregroundStyle(p.ivory.color).frame(maxWidth: 680, alignment: .leading).padding(.top, 18)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], alignment: .leading, spacing: 12) {
                        ForEach(Array(cur["acts"].list.enumerated()), id: \.offset) { _, a in
                            let open = cur["week"].i >= a["weeks"][0].i
                            let now = open && cur["week"].i <= a["weeks"][1].i
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(model.t("campaign.act", ["n": roman(a["act"].i)])).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                                    Spacer()
                                    Text(model.t("campaign.act_weeks", ["a": a["weeks"][0].i, "b": a["weeks"][1].i])).font(.body(11.5)).foregroundStyle(p.faint.color)
                                }
                                Text(a["name"].str).font(.display(16)).foregroundStyle(open ? p.ivory.color : p.faint.color)
                                Text(open ? a["summary"].str : model.t("campaign.act_locked", ["week": a["weeks"][0].i])).font(.body(13)).foregroundStyle(p.slate.color)
                                if open && a["twist"].on {
                                    HStack(alignment: .top, spacing: 6) { Image(systemName: "sparkles").foregroundStyle(p.gold.color); Text(a["twist"].str) }
                                        .font(.body(13)).foregroundStyle(p.ivory.color)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .background(now ? p.gold.color(0.07) : p.lacquer.color(0.5), in: RoundedRectangle(cornerRadius: 3))
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(now ? p.lineStrong : p.lineSoft, lineWidth: 1))
                            .opacity(open ? 1 : 0.7)
                        }
                    }
                    .padding(.top, 22)
                    SectionHead(model.t("campaign.chapters")).padding(.top, 36)
                    ChapterList(s: cur)
                    let whispers = cur["whispers"].list
                    if !whispers.isEmpty {
                        SectionHead(model.t("campaign.whispers")).padding(.top, 36)
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(whispers.enumerated().reversed()), id: \.offset) { i, w in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(model.t("campaign.rail_week", ["week": i + 1])).font(.body(12, .semibold)).foregroundStyle(p.gold.color).frame(width: 70, alignment: .leading)
                                    Text(w.str).font(.system(size: 14, design: .serif)).italic().foregroundStyle(p.ivory.color)
                                }
                            }
                        }
                    }
                }
                SectionHead(model.t("campaign.past")).padding(.top, 36)
                let past = c["past"].list
                if past.isEmpty { Text(model.t("campaign.past_none")).font(.body(14)).foregroundStyle(p.slate.color) }
                ForEach(Array(past.reversed().enumerated()), id: \.offset) { _, ps in PastSeason(ps: ps) }
            }
        }
    }
}

struct ChapterList: View {
    var s: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let all = s["chapters"].list
        let total = all.count + s["chapters_locked"].i
        let weeks = model.rules.at("campaign.chapter_weeks").list.map(\.i)
        VStack(spacing: 0) {
            ForEach(0..<total, id: \.self) { i in
                if i < all.count {
                    let ch = all[i]
                    let read = Seen.isRead(s["key"].str, ch["n"].i)
                    Button { model.sheet = .chapter(key: s["key"].str, n: ch["n"].i) } label: {
                        HStack(spacing: 14) {
                            Text(roman(ch["n"].i)).font(.display(15, bold: true)).foregroundStyle(p.gold.color).frame(width: 36)
                            Text(ch["title"].str).font(.body(14.5, read ? .regular : .semibold)).foregroundStyle(p.ivory.color)
                            Spacer()
                            if read { Image(systemName: "checkmark").foregroundStyle(p.faint.color) } else { Chip(model.t("campaign.chapter_read"), tone: .gold) }
                        }
                        .padding(.vertical, 12).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle(depth: 0.99))
                } else {
                    HStack(spacing: 14) {
                        Text(roman(i + 1)).font(.display(15, bold: true)).foregroundStyle(p.faint.color).frame(width: 36)
                        Image(systemName: "lock").foregroundStyle(p.faint.color)
                        Text(model.t("campaign.chapter_locked", ["week": i < weeks.count ? weeks[i] : 0])).font(.body(13.5)).foregroundStyle(p.faint.color)
                        Spacer()
                    }
                    .padding(.vertical, 12)
                }
                Rectangle().fill(p.lineSoft).frame(height: 1)
            }
        }
    }
}

private struct PastSeason: View {
    var ps: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { open.toggle() } } label: {
                HStack(spacing: 14) {
                    Emblem(kind: ps["kind"].str, size: 44, colors: ps.at("theme.colors"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ps["name"].str).font(.display(16)).foregroundStyle(p.ivory.color)
                        Text("\(ps["key"].str.replacingOccurrences(of: "-S", with: " · Season ")) · \(model.t("campaign.kinds.\(ps["kind"].str)"))")
                            .font(.body(12.5)).foregroundStyle(p.faint.color)
                    }
                    Spacer()
                    Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 180 : 0)).foregroundStyle(p.slate.color)
                }
                .padding(.vertical, 10).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 12) {
                    if ps["epilogue"].on { Verse(verse: ps["epilogue"]) }
                    if ps["gift"].on { Chip(tone: .gold) { Image(systemName: "diamond"); Text(model.t("campaign.gift", ["name": ps.at("gift.name").str])) } }
                    ChapterList(s: ps)
                }
                .padding(.leading, 58).padding(.bottom, 12)
                .transition(.opacity)
            }
            Rectangle().fill(p.lineSoft).frame(height: 1)
        }
    }
}

// MARK: - Legends

private struct LegendsTab: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let legends = c.at("world.legends").list
        if legends.isEmpty {
            if c["current"].on || !c["past"].list.isEmpty { Text(model.t("campaign.legends_empty")).font(.body(14)).foregroundStyle(p.slate.color) }
            else { LockedTab(c: c) }
        } else {
            let regions = Dictionary(c.at("world.regions").list.map { ($0["id"].str, $0["name"].str) }, uniquingKeysWith: { a, _ in a })
            let newID = c.at("current.legend.id").str
            let ordered = legends.sorted { a, b in
                if a["id"].str == newID { return true }
                if b["id"].str == newID { return false }
                return a["debut"].str > b["debut"].str
            }
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                    ForEach(Array(ordered.enumerated()), id: \.offset) { _, lg in
                        Button { model.sheet = .legend(id: lg["id"].str) } label: {
                            HStack(spacing: 14) {
                                Monogram(name: lg["name"].str, size: 52)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(lg["name"].str).font(.display(16)).foregroundStyle(p.ivory.color)
                                    if lg["title"].on { Text(lg["title"].str).font(.body(12.5)).foregroundStyle(p.gold.color) }
                                    if let r = regions[lg["region"].str] { Text(model.t("campaign.from_region", ["region": r])).font(.body(12)).foregroundStyle(p.faint.color) }
                                }
                                Spacer()
                                if lg["id"].str == newID { Chip(model.t("campaign.new_legend"), tone: .gold) }
                            }
                            .padding(14)
                            .background(p.lacquer.color(0.6), in: DecoShape(cut: 8))
                            .overlay(DecoShape(cut: 8).strokeBorder(p.line, lineWidth: 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle(depth: 0.98))
                    }
                }
                Text(model.t("campaign.legends_more")).font(.body(12.5)).foregroundStyle(p.faint.color)
            }
        }
    }
}

// MARK: - World

private struct WorldTab: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let w = c["world"]
        let lore = w["lore"]
        if lore.objectValue.isEmpty {
            LockedTab(c: c)
        } else {
            let reached = Dictionary(lore["stair"].list.map { ($0["tier"].i, $0) }, uniquingKeysWith: { a, _ in a })
            let built = (model.pageData["shop"] ?? .null).at("projects.built").list
            VStack(alignment: .leading, spacing: 0) {
                Text(w["name"].str).font(.display(24)).foregroundStyle(p.ivory.color)
                ForEach(Array(w["premise"].list.enumerated()), id: \.offset) { _, x in
                    Text(x.str).font(.body(14.5)).foregroundStyle(p.ivory.color(0.9)).frame(maxWidth: 680, alignment: .leading).padding(.top, 10)
                }
                if w["rule_of_tone"].on {
                    Text.join(Text("\(model.t("campaign.tone"))  ").font(.body(12.5, .semibold)).foregroundStyle(p.gold.color), Text(w["rule_of_tone"].str).foregroundStyle(p.slate.color))
                        .font(.body(13.5)).padding(.top, 12)
                }
                if lore["creation"].on { Verse(verse: lore["creation"], center: true).padding(.top, 30) }
                SectionHead(model.t("campaign.tower")).padding(.top, 36)
                VStack(spacing: 6) {
                    ForEach([10, 9, 8, 7, 6, 5, 4, 3, 2, 1], id: \.self) { n in
                        let tr = reached[n]
                        HStack(spacing: 14) {
                            Text(roman(n)).font(.display(14, bold: true)).foregroundStyle(tr != nil ? p.goldHi.color : p.faint.color).frame(width: 40)
                            if let tr {
                                Text(tr["name"].str).font(.body(13.5, .semibold)).foregroundStyle(p.ivory.color)
                                Text(tr["inscription"].list.map(\.str).joined(separator: " ")).font(.system(size: 13, design: .serif)).italic().foregroundStyle(p.slate.color).lineLimit(1)
                            } else {
                                Text(model.t("campaign.tier_locked")).font(.body(13)).foregroundStyle(p.faint.color)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 14).frame(height: 36)
                        .frame(maxWidth: 760 * (1 - Double(n - 1) * 0.06))
                        .background(tr != nil ? p.gold.color(0.08) : p.lacquer.color(0.4), in: RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(tr != nil ? p.lineStrong : p.lineSoft, lineWidth: 1))
                    }
                }
                .frame(maxWidth: .infinity)
                SectionHead(model.t("campaign.history")).padding(.top, 36)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(lore["history"].list.enumerated()), id: \.offset) { _, hh in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Text(hh["era"].str).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color).frame(width: 120, alignment: .leading)
                            Text(hh["text"].str).font(.body(14)).foregroundStyle(p.ivory.color(0.9))
                        }
                    }
                    if lore["bell"].on { Text(lore["bell"].str).font(.body(14)).foregroundStyle(p.slate.color) }
                    if lore["undertow"].on { Text(lore["undertow"].str).font(.body(14)).foregroundStyle(p.slate.color) }
                }
                let regions = w["regions"].list
                if !regions.isEmpty {
                    SectionHead(model.t("campaign.regions")).padding(.top, 36)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 14)], alignment: .leading, spacing: 14) {
                        ForEach(Array(regions.enumerated()), id: \.offset) { _, r in
                            DecoFrame(tone: .quiet) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(r["name"].str).font(.display(17)).foregroundStyle(p.ivory.color)
                                    ForEach(Array(r["lore"].list.enumerated()), id: \.offset) { _, x in Text(x.str).font(.body(13.5)).foregroundStyle(p.slate.color) }
                                    Text("“\(r["saying"].str)”").font(.system(size: 13.5, design: .serif)).italic().foregroundStyle(p.faint.color)
                                    let mine = built.filter { $0["region_id"].str == r["id"].str }
                                    if !mine.isEmpty {
                                        Text(model.t("campaign.you_built")).font(.body(12, .semibold)).foregroundStyle(p.gold.color).padding(.top, 4)
                                        ForEach(Array(mine.enumerated()), id: \.offset) { _, b in
                                            HStack(alignment: .top, spacing: 6) { EmberGem(size: 13); Text.join(Text("\(b["name"].str). ").fontWeight(.semibold), Text(b["built"].str)) }
                                                .font(.body(13)).foregroundStyle(p.ivory.color)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
                let factions = lore["factions"].list
                if !factions.isEmpty {
                    SectionHead(model.t("campaign.factions")).padding(.top, 36)
                    TermList(pairs: factions.map { ($0["name"].str, $0["text"].str) })
                }
                HStack(alignment: .top, spacing: 28) {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHead(model.t("campaign.sayings"))
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(lore["sayings"].list.enumerated()), id: \.offset) { _, x in
                                Text(x.str).font(.system(size: 14, design: .serif)).italic().foregroundStyle(p.ivory.color(0.9))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHead(model.t("campaign.words"))
                        TermList(pairs: w["terms"].objectValue.pairs.map { ($0.0, $0.1.str) })
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 36)
            }
        }
    }
}

private struct TermList: View {
    var pairs: [(String, String)]
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, it in
                VStack(alignment: .leading, spacing: 2) {
                    Text(it.0).font(.body(13.5, .semibold)).foregroundStyle(p.ivory.color)
                    Text(it.1).font(.body(13.5)).foregroundStyle(p.slate.color)
                }
            }
        }
    }
}
