// Log: Vitality (one tap each, the Mac applies the daily cap) and the evening mood face.

import ArenaCore
import SwiftUI

struct LogTab: View {
    @Environment(LiteModel.self) private var model
    // The care you log by hand (rules.json care_manual): a recall break and a planned rest day count by themselves.
    private let symbols = ["workout_or_run": "figure.run", "meal_outside_people": "person.2", "sleep_in_window": "moon.stars"]
    private var actions: [(String, String)] { model.rules["care_manual"].list.map { ($0.str, symbols[$0.str] ?? "heart") } }
    var body: some View {
        let b = model.state["balance"]
        NavigationStack {
            List {
                Section {
                    ForEach(actions, id: \.0) { a in
                        Button { Task { await model.care(a.0) } } label: {
                            HStack {
                                Label(model.t("care_actions.\(a.0)"), systemImage: a.1)
                                Spacer()
                                Text("+\(model.rules["care_points"][a.0].i)").monospacedDigit().foregroundStyle(Lite.gold)
                            }
                        }
                        .disabled(model.busy)
                    }
                } header: {
                    Text(model.t("vitality.title"))
                } footer: {
                    Text(model.t("vitality.today", ["cp": b["today_cp"].i, "cap": b["daily_cp_cap"].i]))
                }
                Section(model.t("wellbeing.mood_prompt")) {
                    MoodFaces()
                }
            }
            .navigationTitle(model.t("lite.tab_log"))
            .refreshable { await model.refresh() }
        }
    }
}

struct MoodFaces: View {
    @Environment(LiteModel.self) private var model
    private let faces = ["face.dashed", "cloud.rain", "cloud", "sun.haze", "sun.max"]
    var body: some View {
        let today = model.state["mood_today"]
        let current = today.on ? (today["value"].int ?? today.int ?? 0) : 0
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { v in
                Button { Task { await model.mood(v) } } label: {
                    VStack(spacing: 6) {
                        Image(systemName: faces[v - 1]).font(.title2)
                            .foregroundStyle(current == v ? Lite.gold : .secondary)
                        Text(model.t("wellbeing.mood_names.\(v)")).font(.caption2)
                            .foregroundStyle(current == v ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.busy)
                .accessibilityLabel(model.t("wellbeing.mood_names.\(v)"))
            }
        }
    }
}
