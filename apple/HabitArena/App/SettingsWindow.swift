// The Mac's own Settings window (Cmd+,): which data the app reads, notifications, the menu bar
// and the global shortcut, launch at login. The rules and your numbers live on the Settings
// page; this window holds only what belongs to this Mac.

import ArenaCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        TabView {
            DataModeTab().tabItem { Label(model.t("mac.tab_data"), systemImage: "externaldrive") }
            NotifyTab().tabItem { Label(model.t("settings.notifications"), systemImage: "bell") }
            MacTab().tabItem { Label(model.t("mac.tab_mac"), systemImage: "menubar.rectangle") }
        }
        .frame(width: 560, height: 420)
    }
}

/// Which data this app opens: your real data (it saves every action there) or a private dev
/// folder for testing. The writer line shows only on the way back (the web app writes again,
/// SPEC 4t), the one case where this app only reads.
private struct DataModeTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let real = model.mode == .real
        Form {
            Section {
                LabeledContent(model.t("mac.data_now")) {
                    Text(real ? model.t("mac.data_real") : model.t("mac.data_dev")).fontWeight(.semibold)
                }
                if !model.canWrite {
                    LabeledContent(model.t("mac.writer")) { Text(model.t("mac.writer_python")) }
                }
                if let f = model.folders {
                    LabeledContent(model.t("settings.where_events")) {
                        Text(f.events.path).font(.system(size: 11.5, design: .monospaced)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                }
            } footer: {
                Text(!model.canWrite ? model.t("mac.shadow_body") : real ? model.t("mac.data_real_hint") : model.t("mac.data_dev_hint"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section {
                HStack {
                    // Only the switch that does something: to the dev folder, or back to your data.
                    if real {
                        Button(model.t("mac.use_dev")) { Task { await model.open(.dev(LaunchOptions.devFolder)) } }
                    } else {
                        Button(model.t("mac.use_real")) { Task { await model.open(.real) } }
                    }
                    Spacer()
                    Button(model.t("settings.show")) {
                        let u = real ? (model.folders?.events ?? LaunchOptions.devFolder) : LaunchOptions.devFolder
                        if FileManager.default.fileExists(atPath: u.path) { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct NotifyTab: View {
    @Environment(AppModel.self) private var model
    @State var on: [Notifier.Kind: Bool] = [:]
    var body: some View {
        Form {
            Section {
                ForEach(Notifier.Kind.allCases, id: \.self) { k in
                    Toggle(model.t("mac.\(k.rawValue)"), isOn: Binding(get: { on[k] ?? Notifier.isOn(k) }, set: { v in on[k] = v; Notifier.set(k, v) }))
                }
            } footer: {
                Text(model.t("mac.notify_hint")).font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct MacTab: View {
    @Environment(AppModel.self) private var model
    @State var login = SMAppService.mainApp.status == .enabled
    @State var loginError: String? = nil
    var body: some View {
        Form {
            Section {
                LabeledContent(model.t("mac.key_global")) { Text("⌥⌘K").font(.system(.body, design: .rounded)).fontWeight(.semibold) }
                LabeledContent(model.t("mac.menu_bar")) { Text(model.t("mac.menu_bar_value")) }
            } footer: {
                Text(model.t("mac.menu_bar_hint")).font(.callout).foregroundStyle(.secondary)
            }
            Section {
                Toggle(model.t("mac.login"), isOn: Binding(get: { login }, set: { v in
                    do {
                        if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        login = v
                        loginError = nil
                    } catch {
                        loginError = error.localizedDescription
                        login = SMAppService.mainApp.status == .enabled
                    }
                }))
                if let loginError { Text(loginError).font(.callout).foregroundStyle(.red) }
            } footer: {
                Text(model.t("settings.version")).font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
