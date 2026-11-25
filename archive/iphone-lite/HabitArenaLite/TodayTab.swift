// Today: capture, the Main Quest and today's quests to check off, then the glance (streaks,
// the day's plan, every Champion's rank and week).

import ArenaCore
import SwiftUI

struct TodayTab: View {
    @Environment(LiteModel.self) private var model
    @State private var text = ""
    @State private var settings = false
    @FocusState private var typing: Bool

    var body: some View {
        let s = model.state
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        TextField(model.t("capture.placeholder"), text: $text)
                            .focused($typing)
                            .submitLabel(.done)
                            .onSubmit { add() }
                        Button { add() } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                            .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || model.busy)
                            .accessibilityLabel(model.t("lite.capture"))
                    }
                } header: { Text(model.t("lite.capture")) }

                let main = s["main_quest"]
                if main.on {
                    Section(model.t("lite.main_quest")) {
                        QuestRow(q: main, main: true)
                        Button {
                            // A Main Quest with no Champion: pick one on the Match tab (a start with none is refused).
                            if main["champion_id"].str.isEmpty { model.tab = "match"; return }
                            Task { await model.start(main["champion_id"].str, energy: "medium", task: main["id"].str) }
                        } label: { Label(model.t("match.start"), systemImage: "play.fill").font(.body.weight(.semibold)) }
                        .disabled(model.match.on || model.busy)
                    }
                }
                let quests = s["today_quests"].list.filter { !$0["is_main_quest"].on }
                Section(model.t("lite.quests_today")) {
                    if quests.isEmpty && !main.on {
                        Text(model.t("lite.no_quests")).foregroundStyle(.secondary)
                    }
                    ForEach(quests, id: \.self["id"].str) { q in QuestRow(q: q, main: false) }
                }

                Section(model.t("lite.glance")) {
                    GlanceRows()
                }
                Section(model.t("lite.champions")) {
                    ForEach(model.champions, id: \.self["id"].str) { c in ChampionRow(c: c) }
                }
                Section { SyncLine() }
            }
            .navigationTitle(model.t("lite.tab_today"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { settings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel(model.t("lite.settings"))
                }
            }
            .refreshable { await model.refresh() }
            .sheet(isPresented: $settings) { SettingsSheet() }
        }
    }

    private func add() {
        let v = text
        Task { if await model.capture(v) { text = ""; typing = false } }
    }
}

struct QuestRow: View {
    @Environment(LiteModel.self) private var model
    var q: JSON
    var main: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button { Task { await model.complete(q) } } label: {
                Image(systemName: "circle").font(.title3).foregroundStyle(Lite.gold)
            }
            .buttonStyle(.plain)
            .disabled(model.busy)
            .accessibilityLabel(model.t("lite.mark_done", ["title": q["title"].str]))
            VStack(alignment: .leading, spacing: 3) {
                Text(q["title"].str).font(main ? .body.weight(.semibold) : .body)
                HStack(spacing: 6) {
                    Circle().fill(Lite.color(q["champion_color"].str)).frame(width: 7, height: 7)
                    Text(q["champion_name"].str).font(.caption).foregroundStyle(.secondary)
                    if q["due_date"].on {
                        Text(Fmt.shortDate(q["due_date"].str)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if q["physical_action"].on {
                    Text(q["physical_action"].str).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct GlanceRows: View {
    @Environment(LiteModel.self) private var model
    var body: some View {
        let s = model.state
        let season = s["season"]
        HStack {
            Label(model.t("lite.daily_streak"), systemImage: "flame")
            Spacer()
            let d = s["daily_streak"]["current"].i
            Text(model.t(d == 1 ? "lite.day_one" : "lite.days", ["n": d])).monospacedDigit().foregroundStyle(.secondary)
        }
        HStack {
            Label(model.t("lite.weekly_streak"), systemImage: "calendar")
            Spacer()
            let w = s["weekly_streak"]["current"].i
            Text(model.t(w == 1 ? "lite.week_one" : "lite.weeks", ["n": w])).monospacedDigit().foregroundStyle(.secondary)
        }
        HStack {
            Label(model.t("lite.today_plan"), systemImage: s["schedule"]["today_rest"].on ? "leaf" : "briefcase")
            Spacer()
            Text(plan(s)).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
        if season.on {
            HStack {
                Label(model.t("lite.season"), systemImage: "crown")
                Spacer()
                Text(model.t("lite.season_week", ["n": season["number"].i, "theme": season["theme"].str,
                                                  "week": season["week_number"].i, "total": season["total_weeks"].i]))
                    .foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
        }
    }

    private func plan(_ s: JSON) -> String {
        let today = s["schedule"]["today"]
        let rest = s["schedule"]["today_rest"].on
        let shift = today["type"].str
        let kind = rest ? model.t("lite.rest_day") : model.t("lite.shift_\(shift.isEmpty ? "off" : shift)")
        let bed = s["bedtime"].str
        return bed.isEmpty ? kind : model.t("lite.plan_bed", ["plan": kind, "time": bed])
    }
}

struct ChampionRow: View {
    @Environment(LiteModel.self) private var model
    var c: JSON
    var body: some View {
        let r = c["rank"]
        HStack(spacing: 12) {
            Circle().fill(Lite.color(c["color"].str)).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(c["name"].str).font(.body.weight(.medium))
                HStack(spacing: 4) {
                    Text(r["display_name"].str).font(.caption).foregroundStyle(Lite.gold)
                    if !r["is_apex"].on {
                        ForEach(0..<max(0, r["marks_total"].i), id: \.self) { i in
                            Image(systemName: i < r["marks"].i ? "diamond.fill" : "diamond").font(.system(size: 7)).foregroundStyle(Lite.gold)
                        }
                    }
                }
            }
            Spacer()
            Text(model.t("lite.wins_week", ["wins": c["wins_this_week"].i, "goal": c["effective_weekly_goal"].i]))
                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

struct SyncLine: View {
    @Environment(LiteModel.self) private var model
    var body: some View {
        if model.options.demo {
            Label(model.t("lite.demo_note"), systemImage: "theatermasks").font(.footnote).foregroundStyle(.secondary)
        } else if let p = model.syncProblem {
            Label(model.t("lite.sync_problem", ["problem": p]), systemImage: "exclamationmark.icloud").font(.footnote).foregroundStyle(.orange)
        } else if let d = model.lastSync {
            // "Synced 5 minutes ago" keeps counting while the screen is open.
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                Label(model.t("lite.synced", ["time": d.formatted(.relative(presentation: .named))]), systemImage: "checkmark.icloud")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
