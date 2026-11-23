// Habit Arena Lite: the phone companion (SPEC 4n). Simple on purpose: run a match, log Vitality
// and mood, capture and check off quests, and glance at streaks and ranks.

import ArenaCore
import SwiftUI

@main
struct LiteApp: App {
    @State private var model = LiteModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Lite.gold)
                .task { await model.boot() }
                .onChange(of: phase) { _, p in
                    if p == .active { Task { await model.refresh() } }
                    if p == .background { model.flush() }
                }
        }
    }
}

enum Lite {
    static let gold = Color(red: 0.78, green: 0.66, blue: 0.43)
    static func color(_ hex: String) -> Color {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return gold }
        return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

struct RootView: View {
    @Environment(LiteModel.self) private var model
    var body: some View {
        @Bindable var m = model
        Group {
            if model.loading {
                ProgressView().controlSize(.large)
            } else if let err = model.loadError {
                ContentUnavailableView(model.t("common.error"), systemImage: "exclamationmark.triangle", description: Text(err))
            } else if model.needsFolder {
                SetupView()
            } else {
                TabView(selection: $m.tab) {
                    Tab(model.t("lite.tab_today"), systemImage: "sun.horizon", value: "today") { TodayTab() }
                    Tab(model.t("lite.tab_match"), systemImage: "timer", value: "match") { MatchTab() }
                    Tab(model.t("lite.tab_log"), systemImage: "leaf", value: "log") { LogTab() }
                }
            }
        }
        .overlay(alignment: .top) { BannerView() }
    }
}

/// The short message after a log, with Undo when the log can be undone.
struct BannerView: View {
    @Environment(LiteModel.self) private var model
    var body: some View {
        if let b = model.banner {
            HStack(spacing: 12) {
                Image(systemName: b.error ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(b.error ? .red : Lite.gold)
                Text(b.text).font(.subheadline).lineLimit(2)
                Spacer(minLength: 8)
                if let u = b.undo {
                    Button(model.t("common.undo")) { Task { await model.undo(u) } }.font(.subheadline.weight(.semibold))
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 12).padding(.top, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
            .animation(.spring(duration: 0.35), value: b.id)
        }
    }
}
