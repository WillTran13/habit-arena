// Match: pick a Champion and your energy, then a big clock (the Lock Screen shows it too).
// Pause, Finish with Shipped / Progress / Stuck, or end without logging. A match started on the
// Mac shows here as well.

import ArenaCore
import SwiftUI

struct MatchTab: View {
    @Environment(LiteModel.self) private var model
    var body: some View {
        NavigationStack {
            Group {
                if model.match.on {
                    RunningMatch()
                } else if let r = model.lastResult {
                    ResultCard(v: r)
                } else {
                    StartMatch()
                }
            }
            .navigationTitle(model.t("lite.tab_match"))
        }
    }
}

struct StartMatch: View {
    @Environment(LiteModel.self) private var model
    @State private var champion = ""
    @State private var energy = "medium"
    var body: some View {
        let list = model.champions
        Form {
            Section(model.t("match.pick_champion")) {
                ForEach(list, id: \.self["id"].str) { c in
                    Button { champion = c["id"].str } label: {
                        HStack {
                            ChampionRow(c: c)
                            if chosen(list) == c["id"].str { Image(systemName: "checkmark").foregroundStyle(Lite.gold) }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Section(model.t("match.energy")) {
                Picker(model.t("match.energy"), selection: $energy) {
                    Text(model.t("match.energy_low")).tag("low")
                    Text(model.t("match.energy_medium")).tag("medium")
                    Text(model.t("match.energy_high")).tag("high")
                }
                .pickerStyle(.segmented)
            }
            Section {
                Button {
                    Task { await model.start(chosen(list), energy: energy) }
                } label: {
                    Label(model.t("match.start"), systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(chosen(list).isEmpty || model.busy)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
    }

    /// The one you tapped, else the Main Quest's Champion, else the first.
    private func chosen(_ list: [JSON]) -> String {
        if !champion.isEmpty { return champion }
        let main = model.state["main_quest"]["champion_id"].str
        if list.contains(where: { $0["id"].str == main }) { return main }
        return list.first?["id"].str ?? ""
    }
}

struct RunningMatch: View {
    @Environment(LiteModel.self) private var model
    @State private var finishing = false
    @State private var ending = false
    var body: some View {
        let m = model.match
        let color = Lite.color(model.champion(m["champion_id"].str)?["color"].str ?? "")
        VStack(spacing: 28) {
            Spacer(minLength: 8)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let n = model.numbers(at: ctx.date) ?? (1, 0, 0)
                ZStack {
                    Circle().stroke(color.opacity(0.15), lineWidth: 14)
                    Circle().trim(from: 0, to: min(1, n.elapsed / n.total))
                        .stroke(color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: n.elapsed)
                    VStack(spacing: 6) {
                        Text(n.left > 0 ? Fmt.clock(n.left) : "+" + Fmt.clock(n.elapsed - n.total))
                            .font(.system(size: 56, weight: .light, design: .rounded)).monospacedDigit()
                        Text(model.matchPaused ? model.t("match.paused") : m["champion_name"].str)
                            .font(.headline).foregroundStyle(model.matchPaused ? .orange : .secondary)
                    }
                }
                .frame(width: 260, height: 260)
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 14) {
                Button {
                    Task { await model.pauseOrResume() }
                } label: {
                    Label(model.matchPaused ? model.t("match.resume_play") : model.t("match.pause"),
                          systemImage: model.matchPaused ? "play.fill" : "pause.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).controlSize(.large)
                Button { finishing = true } label: {
                    Label(model.t("lite.finish"), systemImage: "flag.checkered").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .disabled(model.busy)
            .padding(.horizontal, 24)
            // Ending without logging is only for a match under the win line (10 minutes); after it,
            // the match counts, so Finish is the way out (as on the Mac).
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let under = (model.numbers(at: ctx.date)?.elapsed ?? 0) < model.minWinSeconds
                Button(model.t("lite.end_without"), role: .destructive) { ending = true }
                    .font(.subheadline)
                    .opacity(under ? 1 : 0)
                    .disabled(!under)
            }
            Spacer()
        }
        .confirmationDialog(model.t("lite.end_without"), isPresented: $ending, titleVisibility: .visible) {
            Button(model.t("lite.end_without"), role: .destructive) { Task { await model.cancelMatch() } }
        } message: { Text(model.t("match.end_confirm")) }
        .sheet(isPresented: $finishing) { OutcomeSheet().presentationDetents([.medium, .large]) }
    }
}

struct OutcomeSheet: View {
    @Environment(LiteModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var outcome = "progress"
    @State private var note = ""
    @State private var blocker = ""
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(["shipped", "progress", "stuck"], id: \.self) { o in
                        Button { outcome = o } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.t("outcomes.\(o)")).font(.body.weight(.semibold))
                                    Text(model.t("outcomes.\(o)_desc")).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if outcome == o { Image(systemName: "checkmark.circle.fill").foregroundStyle(Lite.gold) }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                if outcome == "stuck" {
                    Section(model.t("outcome.stuck_prompt")) { TextField(model.t("outcome.stuck_hint"), text: $blocker) }
                }
                Section(model.t("outcome.note")) { TextField(model.t("outcome.note_hint"), text: $note) }
            }
            .navigationTitle(model.t("outcome.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(model.t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.t("outcome.save")) {
                        Task { if await model.finish(outcome, note: note, blocker: blocker) { dismiss() } }
                    }
                    .disabled(model.busy)
                }
            }
        }
    }
}

struct ResultCard: View {
    @Environment(LiteModel.self) private var model
    var v: JSON
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: v["is_promoted"].on ? "crown.fill" : v["is_win"].on ? "checkmark.seal.fill" : "hand.thumbsup")
                .font(.system(size: 54)).foregroundStyle(Lite.gold)
            Text(v["is_promoted"].on ? model.t("lite.promoted", ["rank": v["new_rank"]["display_name"].str])
                 : v["is_win"].on ? model.t("lite.win") : model.t("lite.logged"))
                .font(.title2.weight(.semibold)).multilineTextAlignment(.center)
            if v["lp_earned"].i > 0 {
                Text(model.t("lite.lp", ["lp": v["lp_earned"].i])).font(.title3).monospacedDigit().foregroundStyle(Lite.gold)
            }
            Text(v["champion_name"].str).foregroundStyle(.secondary)
            Spacer()
            Button(model.t("common.done")) { model.lastResult = nil }
                .buttonStyle(.borderedProminent).controlSize(.large)
            Spacer(minLength: 24)
        }
        .padding()
    }
}
