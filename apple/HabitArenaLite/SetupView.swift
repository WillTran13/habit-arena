// First run: pick the HabitArena folder in iCloud Drive (the one the Mac uses), or try the demo.
// Settings: the folder, syncing, sound, and the 7-day reminder of a free Apple ID.

import ArenaCore
import SwiftUI
import UniformTypeIdentifiers

struct SetupView: View {
    @Environment(LiteModel.self) private var model
    @State private var picking = false
    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image("AppLogo").resizable().frame(width: 88, height: 88)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                .accessibilityHidden(true)
            Text(model.t("lite.setup_title")).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
            Text(model.t("lite.setup_body")).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button { picking = true } label: {
                Label(model.t("lite.pick"), systemImage: "folder").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            Button(model.t("lite.try_demo")) { Task { await model.useDemo(true) } }
            Spacer()
        }
        .padding(28)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { r in
            if case let .success(url) = r { Task { await model.pick(url) } }
        }
    }
}

struct SettingsSheet: View {
    @Environment(LiteModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var sound = LiteSound.shared.on
    var body: some View {
        NavigationStack {
            Form {
                Section(model.t("lite.folder")) {
                    if model.options.demo {
                        Text(model.t("lite.demo_note")).foregroundStyle(.secondary)
                        Button(model.t("lite.use_folder")) { Task { await model.useDemo(false); dismiss() } }
                    } else {
                        if let f = model.folder {
                            LabeledContent(model.t("lite.folder"), value: f.root.lastPathComponent)
                        }
                        Button(model.t("lite.sync_now")) { Task { await model.refresh() } }
                        Button(model.t("lite.change_folder")) { picking = true }
                        SyncLine()
                    }
                }
                Section {
                    Toggle(model.t("lite.sound"), isOn: $sound).onChange(of: sound) { _, v in LiteSound.shared.on = v }
                } footer: { Text(model.t("lite.sound_hint")) }
                Section {
                    Text(model.t("lite.reinstall")).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(model.t("lite.settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(model.t("common.done")) { dismiss() } } }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { r in
                if case let .success(url) = r { Task { await model.pick(url) } }
            }
        }
    }
}
