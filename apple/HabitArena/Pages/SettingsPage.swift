// Settings (static/js/views/settings.js): work and sleep, the Today view, sound and motion,
// links, iPhone, where your data lives, safety copies, and the keyboard. Every change is one
// settings event, written when a field is done (Return or leaving the field), like the web.

import AppKit
import ArenaCore
import SwiftUI

struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let s = model.state
        let st = s["settings"]
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("settings.title"), sub: model.t("settings.subtitle"))
            if !model.canWrite {
                Notice(tone: .hex, symbol: "eye", title: model.t("mac.shadow_title"), bodyText: model.t("mac.shadow_settings")).padding(.bottom, 26)
            }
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
            SettingsGroup(title: model.t("settings.experience")) {
                SettingRow(label: model.t("settings.sound"), hint: model.t("settings.sound_hint")) {
                    SettingToggle(on: st["sound"].on) { v in save("sound", .bool(v)) }
                }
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
            DataGroup()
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
            Text("\(model.t("settings.version")) · \(model.t("settings.timezone", ["h": String(format: "%02d", model.rules.at("time.day_start_hour").int ?? 4)]))")
                .font(.body(12.5)).foregroundStyle(p.faint.color).padding(.top, 34)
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
    @ViewBuilder var control: Control
    @Environment(\.palette) private var p
    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                if let hint, !hint.isEmpty { Text(hint).font(.body(12.5)).foregroundStyle(p.faint.color).fixedSize(horizontal: false, vertical: true) }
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
        Toggle("", isOn: Binding(get: { on }, set: { change($0) }))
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
                }
                HStack(spacing: 8) {
                    Button(model.t("common.save")) { Task { await saveTrello() } }.arenaButton(.plain, .sm).writes(model)
                    Button { } label: { HStack { Image(systemName: "arrow.down"); Text(model.t("settings.trello_import")) } }
                        .arenaButton(.plain, .sm).disabled(true).help(model.t("mac.web_only"))
                }
            }
        }
        .onAppear { if champion.isEmpty { champion = st["trello_champion_id"].on ? st["trello_champion_id"].str : (champs.first?["id"].str ?? "") } }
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
            SettingRow(label: model.t("settings.sync_now"), hint: model.t("mac.sync_hint")) {
                Button { } label: { HStack { Image(systemName: "arrow.triangle.2.circlepath"); Text(model.t("settings.sync_now")) } }
                    .arenaButton(.plain, .sm).disabled(true).help(model.t("mac.web_only"))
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

private struct DataGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var eventsMeta: (count: Int, bytes: Int)? = nil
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
                    pathRow(model.t("settings.where_cloud"), model.t("settings.where_cloud_hint"), f.cloud)
                }
            }
            SettingsGroup(title: model.t("settings.safety_title")) {
                SettingRow(label: model.t("settings.backups"), hint: model.t("mac.backups_hint")) {
                    if let f { showButton(f.backups) }
                }
                SettingRow(label: model.t("settings.history"), hint: model.t("settings.history_hint")) {
                    Text(model.t("mac.web_only")).font(.body(12.5)).foregroundStyle(p.faint.color)
                }
                SettingRow(label: model.t("settings.drill"), hint: model.t("settings.drill_hint")) { EmptyView() }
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
