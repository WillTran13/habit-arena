// Settings (static/js/views/settings.js): work and sleep, the Today view, sound and motion,
// links, iPhone, where your data lives, safety copies, and the keyboard. Every change is one
// settings event, written when a field is done (Return or leaving the field), like the web.

import AppKit
import ArenaCore
import SwiftUI

/// The Settings page's tabs, so it is not one long page: work, look and sound, links and the
/// iPhone, data and backups, the keyboard. The tab you are on stays while the app runs.
let SETTINGS_TABS = ["work", "screen", "links", "data", "keys"]

struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let tab = model.pageData["settings_tab"]?.string ?? SETTINGS_TABS[0]
        let pick = Binding<String>(get: { tab }, set: { v in withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { model.pageData["settings_tab"] = .string(v) } })
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("settings.title"), sub: model.t("settings.subtitle"))
            if !model.canWrite {
                Notice(tone: .hex, symbol: "eye", title: model.t("mac.shadow_title"), bodyText: model.t("mac.shadow_settings")).padding(.bottom, 26)
            }
            Segmented(options: SETTINGS_TABS.map { ($0, model.t("settings.tabs.\($0)")) }, selection: pick).padding(.bottom, 26)
            switch tab {
            case "screen": screenTab
            case "links": linksTab
            case "data": DataGroup()
            case "keys": keysTab
            default: workTab
            }
            Text("\(model.t("settings.version")) · \(model.t("settings.timezone", ["h": String(format: "%02d", model.rules.at("time.day_start_hour").int ?? 4)]))")
                .font(.body(12.5)).foregroundStyle(p.faint.color).padding(.top, 34)
        }
    }

    /// Work and sleep, and the Today view.
    @ViewBuilder private var workTab: some View {
        let s = model.state
        let st = s["settings"]
        SettingsGroup(title: model.t("settings.work")) {
            SettingRow(label: model.t("settings.shift_times"), hint: model.t("settings.shift_times_hint")) {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    ForEach(["am", "pm", "full"], id: \.self) { ty in
                        GridRow {
                            Text(model.t("schedule.types_long.\(ty)")).font(.body(12.5)).foregroundStyle(p.faint.color)
                            TimeText(value: st["day_\(ty)_start"].str) { v in save("day_\(ty)_start", .string(v)) }
                                .accessibilityLabel("\(model.t("schedule.types_long.\(ty)")) \(model.t("settings.from"))")
                            Text(model.t("settings.to")).font(.body(12.5)).foregroundStyle(p.faint.color)
                            TimeText(value: st["day_\(ty)_end"].str) { v in save("day_\(ty)_end", .string(v)) }
                                .accessibilityLabel("\(model.t("schedule.types_long.\(ty)")) \(model.t("settings.to"))")
                        }
                    }
                }
            }
            SettingRow(label: model.t("settings.regular_bedtime"), hint: model.t("settings.regular_bedtime_hint", ["h": model.rules.at("limits.bedtime_cutoff_hours")])) {
                TimeText(value: st["regular_bedtime"].str) { v in save("regular_bedtime", .string(v)) }
            }
            minutesRow("get_ready_minutes", "settings.get_ready", st)
            minutesRow("wind_down_minutes", "settings.wind_down", st)
            minutesRow("travel_minutes", "settings.travel", st)
            SettingRow(label: model.t("settings.prime"), hint: model.t("settings.prime_hint")) {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    ForEach(SHIFT_TYPES, id: \.self) { ty in
                        GridRow {
                            Text(model.t("settings.prime_\(ty)")).font(.body(12.5)).foregroundStyle(p.faint.color)
                            OptionalTimeText(value: st["prime_\(ty)_start"].str) { v in save("prime_\(ty)_start", .string(v)) }
                                .accessibilityLabel("\(model.t("settings.prime_\(ty)")) \(model.t("settings.from"))")
                            Text(model.t("settings.to")).font(.body(12.5)).foregroundStyle(p.faint.color)
                            OptionalTimeText(value: st["prime_\(ty)_end"].str) { v in save("prime_\(ty)_end", .string(v)) }
                                .accessibilityLabel("\(model.t("settings.prime_\(ty)")) \(model.t("settings.to"))")
                        }
                    }
                }
            }
            SettingRow(label: model.t("settings.capacity"), hint: model.t("settings.capacity_hint")) {
                HStack(spacing: 8) {
                    NumberText(value: Int(st["capacity"].n), range: 1...80, width: 100) { n in save("capacity", .string(String(n))) }
                    Text(model.t("common.matches")).font(.body(12.5)).foregroundStyle(p.faint.color)
                }
            }
            HStack {
                Spacer()
                Button { model.show(.schedule) } label: { HStack { Image(systemName: "calendar"); Text(model.t("settings.edit_schedule")) } }.arenaButton(.plain, .sm)
            }
            .padding(.top, 10)
        }
        SettingsGroup(title: model.t("settings.focus")) {
            SettingRow(label: model.t("settings.low_decision"), hint: model.t("settings.low_decision_hint")) {
                SettingToggle(on: s["low_decision_mode"].on) { v in save("low_decision_mode", .bool(v)) }
            }
        }
    }

    /// Motion, focus and notifications; sound; the break screen.
    @ViewBuilder private var screenTab: some View {
        let s = model.state
        let st = s["settings"]
        SettingsGroup(title: model.t("settings.experience")) {
            SettingRow(label: model.t("settings.reduce_motion"), hint: model.t("settings.reduce_motion_hint")) {
                SettingToggle(on: s["reduce_motion"].on) { v in save("reduce_motion", .bool(v)) }
            }
            SettingRow(label: model.t("settings.macos_focus"), hint: model.t("settings.macos_focus_hint")) {
                SettingToggle(on: st["focus_mode"].on) { v in save("focus_mode", .bool(v)) }
            }
            SettingRow(label: model.t("settings.notifications"), hint: model.t("mac.notify_hint")) {
                SettingsLink { HStack { Image(systemName: "bell"); Text(model.t("mac.open_settings")) } }.buttonStyle(.plain)
                    .font(.body(13, .medium)).foregroundStyle(p.goldHi.color)
            }
        }
        SoundGroup()
        BreakThemeGroup()
    }

    /// Links (Obsidian, iCloud, Trello) and the iPhone.
    @ViewBuilder private var linksTab: some View {
        let st = model.state["settings"]
        SettingsGroup(title: model.t("settings.links")) {
            SettingRow(label: model.t("settings.obsidian"), hint: model.t("settings.obsidian_hint")) {
                CommitField(value: st["obsidian_vault"].str, placeholder: "~/Obsidian/Vault") { v in save("obsidian_vault", .string(v)) }
            }
            SettingRow(label: model.t("settings.icloud"), hint: model.t("settings.icloud_hint")) {
                CommitField(value: st["icloud_folder"].str, placeholder: "iCloud Drive/HabitArena") { v in save("icloud_folder", .string(v)) }
            }
            TrelloRow(st: st)
        }
        IPhoneGroup()
    }

    /// The keyboard shortcuts.
    @ViewBuilder private var keysTab: some View {
        SettingsGroup(title: model.t("keys.title")) {
            let keys: [(String, String)] = [("Space", "keys.space"), ("N", "keys.n"), ("⌘K", "keys.k"), ("⌥⌘K", "mac.key_global"), ("⌘Z", "keys.undo"),
                                            ("⇧⌘Z", "keys.redo"), ("?", "keys.q"), ("1–5", "keys.digits"), ("Esc", "keys.esc"), ("← →", "keys.arrows"),
                                            ("G then T/C/D/S", "keys.g"), ("⌘1–9", "mac.key_pages")]
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], alignment: .leading, spacing: 10) {
                ForEach(keys, id: \.0) { k, d in
                    HStack(spacing: 12) { Kbd(key: k).frame(minWidth: 64, alignment: .leading); Text(model.t(d)).font(.body(13.5)).foregroundStyle(p.slate.color) }
                }
            }
            .padding(.top, 6)
        }
    }

    private func minutesRow(_ key: String, _ label: String, _ st: JSON) -> some View {
        SettingRow(label: model.t(label), hint: model.t("\(label)_hint")) {
            HStack(spacing: 8) {
                NumberText(value: Int(st[key].n), range: 0...240) { n in save(key, .string(String(n))) }
                Text(model.t("settings.minutes")).font(.body(12.5)).foregroundStyle(p.faint.color)
            }
        }
    }

    private func save(_ key: String, _ value: JSON) {
        Task {
            if let r = await model.post("/api/settings", [key: value]) { model.toast(model.t("settings.saved"), undo: r["action"]["id"].string) }
        }
    }
}

// MARK: - Pieces

struct SettingsGroup<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.display(18)).foregroundStyle(p.ivory.color).padding(.bottom, 6)
            content
        }
        .padding(.bottom, 34)
    }
}

/// One setting: the label and its hint on the left, the control on the right.
struct SettingRow<Control: View>: View {
    var label: String
    var hint: String? = nil
    /// A line about how it is going (.status-line): green when fine, amber when it needs you.
    var status: String? = nil
    var statusTone: NoticeTone = .plain
    @ViewBuilder var control: Control
    @Environment(\.palette) private var p
    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                if let hint, !hint.isEmpty { Text(hint).font(.body(12.5)).foregroundStyle(p.faint.color).fixedSize(horizontal: false, vertical: true) }
                if let status, !status.isEmpty {
                    Text(status).font(.body(12.5, .medium))
                        .foregroundStyle(statusTone == .sage ? p.sageInk : statusTone == .amber ? p.amberInk : p.slate.color)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 3)
                }
            }
            .frame(maxWidth: 440, alignment: .leading)
            Spacer(minLength: 12)
            control
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(p.lineSoft).frame(height: 1) }
    }
}

/// The app's switch: a glass track with a gold thumb when on.
struct SettingToggle: View {
    var on: Bool
    var change: (Bool) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        if snap {
            Capsule().fill(on ? p.gold.color : p.well.color).frame(width: 38, height: 22)
                .overlay(alignment: on ? .trailing : .leading) { Circle().fill(Color.white).frame(width: 18, height: 18).padding(2) }
                .overlay(Capsule().strokeBorder(p.ivory.color(0.12), lineWidth: 1))
        } else { toggle }
    }
    private var toggle: some View {
        Toggle("", isOn: Binding(get: { on }, set: { v in Sound.play(v ? .toggleOn : .toggleOff); change(v) }))
            .toggleStyle(.switch).labelsHidden().tint(p.gold.color)
            .writes(model)
    }
}

/// Text that commits when done, like the web's change event.
struct CommitField: View {
    var value: String
    var placeholder: String = ""
    var secure = false
    var width: CGFloat = 280
    var commit: (String) -> Void
    @State var text = ""
    @FocusState private var focused: Bool
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        if snap { SnapField(text: value.isEmpty ? placeholder : (secure ? "••••••••" : value), dim: value.isEmpty, width: width) } else { field }
    }
    private var field: some View {
        Group {
            if secure { SecureField("", text: $text, prompt: Text(placeholder).foregroundStyle(p.placeholder.color)) }
            else { TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(p.placeholder.color)) }
        }
        .textFieldStyle(.plain).font(.body(13.5)).foregroundStyle(p.ivory.color)
        .padding(.horizontal, 10).frame(width: width, height: 32)
        .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(focused ? p.gold.color : p.ivory.color(0.1), lineWidth: 1))
        .focused($focused)
        .onAppear { text = value }
        .onChange(of: value) { _, v in if !focused { text = v } }
        .onSubmit { if text != value { commit(text) } }
        .onChange(of: focused) { _, f in if !f && text != value { commit(text) } }
    }
}

/// A prime-hours time: empty is allowed ("Clear both times for none").
struct OptionalTimeText: View {
    var value: String
    var commit: (String) -> Void
    @State var text = ""
    @FocusState private var focused: Bool
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        if snap { SnapField(text: value.isEmpty ? "––:––" : value, dim: value.isEmpty, width: 64, height: 28, align: .center) } else { field }
    }
    private var field: some View {
        TextField("", text: $text, prompt: Text("––:––").foregroundStyle(p.placeholder.color))
            .textFieldStyle(.plain).font(.body(13)).monospacedDigit().multilineTextAlignment(.center)
            .foregroundStyle(p.ivory.color)
            .frame(width: 64, height: 28)
            .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(focused ? p.gold.color : p.ivory.color(0.1), lineWidth: 1))
            .focused($focused)
            .onAppear { text = value }
            .onChange(of: value) { _, v in if !focused { text = v } }
            .onSubmit { send() }
            .onChange(of: focused) { _, f in if !f { send() } }
    }
    private func send() {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { if !value.isEmpty { commit("") }; return }
        guard let c = TimeText.clean(t) else { text = value; return }
        text = c
        if c != value { commit(c) }
    }
}

private struct TrelloRow: View {
    var st: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    @State var key = ""
    @State var token = ""
    @State var list = ""
    @State var champion = ""
    @State var importing = false
    var body: some View {
        let configured = st["trello_configured"].on
        let champs = model.state["champions"].list.filter { !$0["is_vitality"].on }
        SettingRow(label: model.t("settings.trello"), hint: model.t("settings.trello_hint")) {
            VStack(alignment: .trailing, spacing: 8) {
                ArenaField(placeholder: configured ? model.t("settings.trello_saved") : model.t("settings.trello_key"), text: $key).frame(width: 280)
                if snap {
                    SnapField(text: configured ? model.t("settings.trello_saved") : model.t("settings.trello_token"), dim: true, width: 280, height: 40)
                } else {
                    SecureField("", text: $token, prompt: Text(configured ? model.t("settings.trello_saved") : model.t("settings.trello_token")).foregroundStyle(p.placeholder.color))
                        .textFieldStyle(.plain).font(.body(14)).foregroundStyle(p.ivory.color)
                        .padding(.horizontal, 12).frame(width: 280, height: 40)
                        .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.ivory.color(0.1), lineWidth: 1))
                }
                ArenaField(placeholder: model.t("settings.trello_list"), text: $list).frame(width: 280)
                if snap {
                    SnapField(text: champs.first { $0["id"].str == champion }?["name"].str ?? "", width: 280, chevron: true)
                } else {
                    Picker("", selection: $champion) {
                        ForEach(champs, id: \.self["id"].str) { c in Text(c["name"].str).tag(c["id"].str) }
                    }
                    .labelsHidden().frame(width: 280)
                    .accessibilityLabel(model.t("settings.trello_champion"))
                }
                HStack(spacing: 8) {
                    Button(model.t("common.save")) { Task { await saveTrello() } }.arenaButton(.plain, .sm).writes(model)
                    Button { Task { await importCards() } } label: { HStack { Image(systemName: "arrow.down"); Text(model.t("settings.trello_import")) } }
                        .arenaButton(.plain, .sm).disabled(importing).writes(model)
                }
            }
        }
        .onAppear { if champion.isEmpty { champion = st["trello_champion_id"].on ? st["trello_champion_id"].str : (champs.first?["id"].str ?? "") } }
    }
    /// trello-import in actions.js. The app fetches the In Progress cards (the engine never
    /// goes online), then the engine adds the new ones as quests.
    private func importCards() async {
        importing = true
        defer { importing = false }
        let c = await model.trelloCredentials()
        let cards = await TrelloFetch.inProgressCards(key: c.key, token: c.token, list: c.list)
        if let r = await model.post("/api/trello/import", ["cards": .array(cards)]) {
            let n = r["imported_count"].i
            model.toast(n > 0 ? model.t("settings.trello_imported", ["n": n]) : model.t("settings.trello_none"))
        }
    }

    /// submits.trello in actions.js: only the fields you filled in.
    private func saveTrello() async {
        var b: JSON = [:]
        if !key.trimmingCharacters(in: .whitespaces).isEmpty { b["trello_api_key"] = .string(key.trimmingCharacters(in: .whitespaces)) }
        if !token.trimmingCharacters(in: .whitespaces).isEmpty { b["trello_token"] = .string(token.trimmingCharacters(in: .whitespaces)) }
        if !list.trimmingCharacters(in: .whitespaces).isEmpty { b["trello_list_id"] = .string(list.trimmingCharacters(in: .whitespaces)) }
        if !champion.isEmpty { b["trello_champion_id"] = .string(champion) }
        guard b.objectValue.count > 0, let r = await model.post("/api/settings", b) else { return }
        key = ""; token = ""
        model.toast(model.t("settings.saved"), undo: r["action"]["id"].string)
    }
}

private struct IPhoneGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        SettingsGroup(title: model.t("settings.iphone")) {
            Text(model.t("settings.iphone_hint")).font(.body(12.5)).foregroundStyle(p.faint.color).frame(maxWidth: 620, alignment: .leading).padding(.bottom, 8)
            let sync = model.pageData["sync"] ?? .null
            SettingRow(label: model.t("settings.sync_now"), hint: model.canWrite ? syncLine(sync) : model.t("mac.sync_hint")) {
                Button { Task { await syncNow() } } label: { HStack { Image(systemName: "arrow.triangle.2.circlepath"); Text(model.t("settings.sync_now")) } }
                    .arenaButton(.plain, .sm).writes(model)
            }
            SettingRow(label: model.t("settings.summary"), hint: sync["has_summary_file"].on ? prettyPath(sync["icloud_path"].str) : "") {
                Button {
                    let u = URL(fileURLWithPath: sync["icloud_path"].str).appendingPathComponent("summary.json")
                    NSWorkspace.shared.activateFileViewerSelecting([u])
                } label: { HStack { Image(systemName: "doc.text"); Text(verbatim: "summary.json") } }
                    .arenaButton(.ghost, .sm).disabled(!sync["has_summary_file"].on)
            }
            let recipes = (model.pageData["recipes"] ?? .null).list
            if !recipes.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.t("settings.shortcuts")).font(.body(14, .semibold)).foregroundStyle(p.ivory.color).padding(.bottom, 8)
                    ForEach(Array(recipes.enumerated()), id: \.offset) { _, r in RecipeRow(recipe: r) }
                }
                .padding(.vertical, 14)
                .overlay(alignment: .top) { Rectangle().fill(p.lineSoft).frame(height: 1) }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("settings.nfc")).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                Text(model.t("mac.nfc_hint")).font(.body(12.5)).foregroundStyle(p.faint.color)
                ForEach(model.state["champions"].list.filter { !$0["is_vitality"].on && !$0["is_benched"].on }, id: \.self["id"].str) { c in
                    let url = "habitarena://start?champion=\(c["id"].str.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? c["id"].str)"
                    HStack(spacing: 12) {
                        HStack(spacing: 8) { Dot(color: Color(hex: c["color"].str)); Text(c["name"].str) }.font(.body(13.5)).foregroundStyle(p.ivory.color).frame(width: 170, alignment: .leading)
                        Text(url).font(.system(size: 12.5, design: .monospaced)).foregroundStyle(p.faint.color).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button(model.t("settings.copy")) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(url, forType: .string)
                            model.toast(model.t("settings.copied"))
                        }.arenaButton(.ghost, .sm)
                    }
                    .padding(.vertical, 6)
                    .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                }
            }
            .padding(.vertical, 14)
            .overlay(alignment: .top) { Rectangle().fill(p.lineSoft).frame(height: 1) }
        }
    }
}

extension IPhoneGroup {
    /// "Last sync: 2026-11-22 07:30 · Devices: iphone, mac" (settings.js iphoneSection).
    func syncLine(_ sync: JSON) -> String {
        guard sync.on else { return "" }
        let last = sync["last_sync"].on ? String(sync["last_sync"].str.replacingOccurrences(of: "T", with: " ").prefix(16)) : model.t("settings.never")
        let devices = sync["known_devices"].list.map(\.str)
        return "\(model.t("settings.last_sync", ["time": last])) · \(model.t("settings.devices")): \(devices.isEmpty ? "mac" : devices.joined(separator: ", "))"
    }

    func syncNow() async {
        if let r = await model.post("/api/sync/pull") {
            model.toast(model.t("settings.synced", ["n": r["new_events_processed"]]))
            await model.reloadPageData()
        }
    }
}

/// One iPhone Shortcut to build (settings.js iphoneSection): its steps and the line it writes.
private struct RecipeRow: View {
    var recipe: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(open ? 90 : 0))
                        .foregroundStyle(p.faint.color)
                    Text(recipe["name"].str).font(.body(13.5, .semibold)).foregroundStyle(p.ivory.color)
                    Text("· \(recipe["voice_trigger"].str)").font(.body(12.5)).foregroundStyle(p.faint.color)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 8) {
                    Text(recipe["description"].str).font(.body(12.5)).foregroundStyle(p.slate.color)
                    ForEach(Array(recipe["steps"].list.enumerated()), id: \.offset) { i, st in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1).").font(.body(12.5)).monospacedDigit().foregroundStyle(p.faint.color).frame(width: 18, alignment: .trailing)
                            Text(st.str).font(.body(12.5)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text(model.t("settings.event_line")).font(.body(12, .semibold)).foregroundStyle(p.slate.color).padding(.top, 4)
                    Text(recipe["event_line"].str).font(.system(size: 12, design: .monospaced)).foregroundStyle(p.ivory.color)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
                    Button(model.t("settings.copy")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(recipe["event_line"].str, forType: .string)
                        model.toast(model.t("settings.copied"))
                    }
                    .arenaButton(.ghost, .sm)
                }
                .padding(.leading, 18)
            }
        }
        .padding(.vertical, 8)
    }
}

/// A path as the web shows it: iCloud Drive and ~ instead of the long forms.
func prettyPath(_ path: String) -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    var s = path.replacingOccurrences(of: "\(home)/Library/Mobile Documents/com~apple~CloudDocs", with: "iCloud Drive")
    if s.hasPrefix(home) { s = "~" + s.dropFirst(home.count) }
    return s
}

private struct DataGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var eventsMeta: (count: Int, bytes: Int)? = nil
    @State var showBackups = false
    @State var historyRunning = false
    var body: some View {
        let f = model.folders
        let tm = model.state["backup_reminder"]
        let tmRules = model.rules.at("backup.time_machine")
        let remind: JSON = tm["remind_after_days"].on ? tm["remind_after_days"] : tmRules["remind_after_days"]
        let tmHint = model.t("settings.tm_hint", ["days": remind, "n": tmRules["reward_embers"], "every": tmRules["reward_every_days"]])
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroup(title: model.t("settings.where_title")) {
                Text(f?.configured == true ? model.t("settings.data_hint") : model.t("settings.where_moved_no")).font(.body(12.5)).foregroundStyle(p.faint.color)
                    .frame(maxWidth: 620, alignment: .leading).padding(.bottom, 8)
                if let f {
                    let meta = eventsMeta.map { " · " + model.t("settings.where_events_meta", ["n": grouped($0.count), "kb": String(format: "%.1f", Double($0.bytes) / 1024)]) } ?? ""
                    pathRow(model.t("settings.where_events"), model.t("settings.where_events_hint") + meta, f.events)
                    pathRow(model.t("settings.where_db"), model.t("settings.where_db_hint"), f.data)
                    let sync = model.pageData["sync"] ?? .null
                    let lastSync = sync["last_sync"].on ? " · " + model.t("settings.last_sync", ["time": when(sync["last_sync"].str)]) : ""
                    pathRow(model.t("settings.where_cloud"), model.t("settings.where_cloud_hint") + lastSync,
                            sync["icloud_path"].on ? URL(fileURLWithPath: sync["icloud_path"].str, isDirectory: true) : f.cloud)
                }
            }
            SettingsGroup(title: model.t("settings.safety_title")) {
                let h = f.map { SafetyFiles.history($0) } ?? .null
                SettingRow(label: model.t("settings.history"), hint: model.t("settings.history_hint"),
                           status: historyLine(h), statusTone: h["last_error"].on ? .amber : h["configured"].on ? .sage : .plain) {
                    if h["configured"].on && h["agent_installed"].on {
                        Button { Task { await copyHistory(h) } } label: { HStack { Image(systemName: "arrow.triangle.2.circlepath"); Text(model.t("settings.history_now")) } }
                            .arenaButton(.plain, .sm).disabled(historyRunning)
                    }
                }
                backupsRow()
                let drill = f.map { SafetyFiles.drill($0) } ?? .null
                SettingRow(label: model.t("settings.drill"), hint: model.t("settings.drill_hint"),
                           status: drill.on ? model.t(drill["ok"].on ? "settings.drill_ok" : "settings.drill_fail", ["date": when(drill["at"].str)]) : model.t("settings.drill_never"),
                           statusTone: drill.on ? (drill["ok"].on ? .sage : .amber) : .plain) { EmptyView() }
                let night = f.map { SafetyFiles.nightly($0) } ?? .null
                SettingRow(label: model.t("settings.nightly"), hint: nightlyHint(),
                           status: nightlyLine(night),
                           statusTone: night.on ? (night["ok"].on ? .sage : .amber) : .plain) { EmptyView() }
                SettingRow(label: model.t("settings.tm"), hint: "\(tmHint) \(tmLine(tm))") {
                    HStack(spacing: 10) {
                        Button(model.t("backup.open_tm")) { SystemHooks.openTimeMachine() }.arenaButton(.ghost, .sm)
                        SettingToggle(on: tm["enabled"].on) { v in
                            Task { if let r = await model.post("/api/settings", ["tm_reminder": .bool(v)]) { model.toast(model.t("settings.saved"), undo: r["action"]["id"].string) } }
                        }
                    }
                }
            }
        }
        .onAppear { if let f = model.folders { eventsMeta = eventFilesMeta(f.events) } }
    }

    /// Event lines and bytes in the event folder, like server.py _storage_overview. Read only.
    private func eventFilesMeta(_ folder: URL) -> (count: Int, bytes: Int) {
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? [])
            .filter { $0.pathExtension == "jsonl" }
        var count = 0, bytes = 0
        for f in files {
            bytes += (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if let text = try? String(contentsOf: f, encoding: .utf8) {
                count += text.split(separator: "\n").filter { !$0.allSatisfy(\.isWhitespace) }.count
            }
        }
        return (count, bytes)
    }

    /// "Nov 22 07:30" (settings.js when()).
    private func when(_ iso: String) -> String {
        iso.isEmpty ? "" : "\(Fmt.shortDate(String(iso.prefix(10)))) \(iso.dropFirst(11).prefix(5))"
    }

    /// The nightly check (core/nightly.py): the time comes from rules.json.
    private func nightlyHint() -> String {
        let time = String(format: "%02d:%02d", model.rules.at("backup.nightly.hour").i, model.rules.at("backup.nightly.minute").i)
        return model.t("settings.nightly_hint", ["time": time])
    }

    private func nightlyLine(_ n: JSON) -> String {
        if !n.on { return model.t("settings.nightly_never") }
        if n["ok"].on { return model.t("settings.nightly_ok", ["date": when(n["at"].str)]) }
        let problems = n["problems"].list
        return model.t("settings.nightly_fix", ["n": problems.count, "date": when(n["at"].str), "first": problems.first?.str ?? ""])
    }

    private func historyLine(_ h: JSON) -> String {
        if !h["configured"].on { return model.t("settings.history_none") }
        if h["last_error"].on { return model.t("settings.history_error", ["time": when(h["last_run"].str), "error": h["last_error"].str]) }
        if h["last_pushed"].on && h["last_pushed"] == h["last_ok"] { return model.t("settings.history_ok", ["time": when(h["last_ok"].str)]) }
        if h["last_ok"].on { return model.t("settings.history_local", ["time": when(h["last_ok"].str)]) }
        return model.t("settings.history_none")
    }

    /// The launch agent makes the copy (core/history.py); Copy now asks it to run now and
    /// waits for its status file to change.
    private func copyHistory(_ before: JSON) async {
        guard let f = model.folders else { return }
        historyRunning = true
        defer { historyRunning = false }
        SafetyFiles.kickHistoryAgent()
        for _ in 0..<45 {
            try? await Task.sleep(for: .seconds(2))
            let now = SafetyFiles.history(f)
            if now["last_run"] != before["last_run"] {
                if now["last_error"].on { model.toast(now["last_error"].str, error: true) } else { model.toast(model.t("settings.history_done")) }
                return
            }
        }
        model.toast(model.t("common.error"), error: true)
    }

    /// Backups (settings.js dataSection): how many, the newest, Back up now, and the list to restore from.
    @ViewBuilder private func backupsRow() -> some View {
        let list = (model.pageData["backups"] ?? .null).list
        let schedule: [String: Any] = ["minutes": model.rules.at("backup.every_minutes"), "hours": model.rules.at("backup.keep_all_hours"),
                                       "days": model.rules.at("backup.keep_daily_days"), "weeks": model.rules.at("backup.keep_weekly_weeks")]
        SettingRow(label: model.t("settings.backups"),
                   hint: model.canWrite ? model.t("settings.backups_hint2", schedule) : model.t("mac.backups_hint"),
                   status: list.isEmpty ? nil : model.t("settings.backups_meta", ["n": list.count, "date": when(list[0]["modified"].str)]),
                   statusTone: .sage) {
            HStack(spacing: 10) {
                if let f = model.folders { showButton(f.backups) }
                Button { Task { await backupNow() } } label: { HStack { Image(systemName: "archivebox"); Text(model.t("settings.backup_now")) } }
                    .arenaButton(.plain, .sm).writes(model)
            }
        }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Button { withAnimation(.easeOut(duration: 0.2)) { showBackups.toggle() } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(showBackups ? 90 : 0))
                        Text(model.t("settings.restore_list", ["n": list.count]))
                    }
                    .font(.body(12.5)).foregroundStyle(p.slate.color).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 8)
                if showBackups {
                    ForEach(Array(list.enumerated()), id: \.offset) { _, b in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b["modified"].str.replacingOccurrences(of: "T", with: " ")).font(.body(13.5)).monospacedDigit().foregroundStyle(p.ivory.color)
                                Text("\(b["file_name"].str) · \(b["size_kb"].str) KB").font(.body(12)).foregroundStyle(p.faint.color)
                            }
                            Spacer()
                            Button { restore(b["file_name"].str) } label: { HStack { Image(systemName: "arrow.uturn.backward"); Text(model.t("settings.restore")) } }
                                .arenaButton(.ghost, .sm).writes(model)
                        }
                        .ledgerRow()
                    }
                }
            }
            .padding(.bottom, 10)
        }
    }

    private func backupNow() async {
        if await model.post("/api/backups/create") != nil {
            model.toast(model.t("settings.backup_done"))
            await model.reloadPageData()
        }
    }

    private func restore(_ name: String) {
        model.confirm(title: model.t("settings.restore"), body: model.t("settings.restore_confirm", ["name": name]), confirm: model.t("settings.restore")) {
            if let r = await model.post("/api/backups/restore", ["file_name": .string(name)]) {
                model.toast(model.t("settings.restored", ["n": r["restored_events"]]))
                await model.reloadPageData()
            }
        }
    }

    private func tmLine(_ tm: JSON) -> String {
        if tm["last_backup"].on {
            return model.t(tm["source"].str == "you" ? "settings.tm_last_you" : "settings.tm_last", ["date": Fmt.shortDate(tm["last_backup"].str)])
        }
        return tm["mac_checked"].on ? model.t("settings.tm_none") : model.t("settings.tm_unknown")
    }

    private func pretty(_ u: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var s = u.path
        s = s.replacingOccurrences(of: "\(home)/Library/Mobile Documents/com~apple~CloudDocs", with: "iCloud Drive")
        if s.hasPrefix(home) { s = "~" + s.dropFirst(home.count) }
        return s
    }

    private func pathRow(_ label: String, _ hint: String, _ u: URL) -> some View {
        SettingRow(label: label, hint: hint) {
            VStack(alignment: .trailing, spacing: 6) {
                showButton(u)
                Text(pretty(u)).font(.system(size: 12, design: .monospaced)).foregroundStyle(p.faint.color).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 320, alignment: .trailing).help(u.path)
            }
        }
    }

    /// Reveal in Finder only looks; it never changes a file.
    private func showButton(_ u: URL) -> some View {
        Button {
            if FileManager.default.fileExists(atPath: u.path) { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(u.path, forType: .string)
                model.toast(model.t("settings.copied"))
            }
        } label: { HStack { Image(systemName: "folder"); Text(model.t("settings.show")) } }
            .arenaButton(.ghost, .sm)
    }
}
