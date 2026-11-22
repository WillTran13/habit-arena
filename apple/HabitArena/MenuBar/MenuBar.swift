// The menu bar item (plan section 2): a flame and today's daily streak when idle; the time
// left during a match (gold when it ends); sage during a Recall break. Click it: a glass
// panel with Now, Today, Care, Status and Capture. Plus the Capture panel (like Spotlight,
// also from the global shortcut Option+Cmd+K), the Dock ring and the Dock menu.

import AppKit
import ArenaCore
import Carbon.HIToolbox
import SwiftUI

/// The status item. Each branch is one Text (symbols inline): macOS draws a plain Text in the
/// menu bar's own ink, light or dark. An HStack is drawn once as a picture in the app's
/// colors, and it was too dark to read on a dark menu bar.
/// It reads MenuTicker, not a TimelineView: a TimelineView in a menu bar
/// label redraws in a tight loop at launch (the app hung and grew to 38 GB).
struct MenuBarLabel: View {
    var model: AppModel
    var body: some View {
        let _ = BootTrace.once("menu bar label")
        if model.state["active_match"].on, let n = model.matchNumbers(at: MenuTicker.shared.now) {
            Text(n.left > 0 ? Fmt.clock(n.left) : "00:00").monospacedDigit()
        } else if let r = model.recall, let s = r.started {
            let left = Double(r.minutes * 60) - MenuTicker.shared.now.timeIntervalSince(s)
            Text("\(Image(systemName: "cup.and.saucer")) \(left > 0 ? Fmt.clock(left) : "✓")").monospacedDigit()
        } else {
            Text("\(Image(systemName: "flame")) \(model.state.at("daily_streak.current").i)").monospacedDigit()
        }
    }
}

/// Once a second, for the menu bar label only. Only a label that shows a clock reads `now`,
/// so the idle label (flame and streak) redraws only when the state changes.
@MainActor @Observable
final class MenuTicker {
    static let shared = MenuTicker()
    var now = Date()
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { _ in
            Task { @MainActor in MenuTicker.shared.now = Date() }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)   // keeps ticking while a menu is open
        timer = t
    }
}

struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.openWindow) private var openWindow
    @State var capture = ""

    var body: some View {
        let s = model.state
        VStack(alignment: .leading, spacing: 14) {
            // 1. Now
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                if let n = model.matchNumbers(at: ctx.date) {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().stroke(p.track.color, lineWidth: 5)
                            Circle().trim(from: 0, to: n.progress).stroke(Magic.of(n.m["champion_color"].string).bright.color, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                            Text(Fmt.clock(n.left)).font(.body(13, .semibold)).monospacedDigit().foregroundStyle(n.left > 0 ? p.ivory.color : p.goldHi.color)
                        }.frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(n.m["champion_name"].str).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                            Text(n.m["task_title"].on ? n.m["task_title"].str : model.t("match.no_quest")).font(.body(12.5)).foregroundStyle(p.slate.color).lineLimit(2)
                            HStack(spacing: 6) {
                                Button(model.t("match.resume")) { open(); model.arenaOpen = true }.arenaButton(.plain, .sm)
                                if n.elapsed >= model.minWinSeconds {
                                    Button(model.t("match.finish")) { open(); model.sheet = .outcome(fromTimer: false) }.arenaButton(.gold, .sm).writes(model)
                                }
                            }
                        }
                    }
                } else if let r = model.recall, let st = r.started {
                    let left = Double(r.minutes * 60) - ctx.date.timeIntervalSince(st)
                    HStack(spacing: 12) {
                        Image(systemName: "cup.and.saucer").font(.system(size: 22)).foregroundStyle(p.sage.color)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(left > 0 ? Fmt.clock(left) : model.t("recall.ready")).font(.body(15, .semibold)).monospacedDigit().foregroundStyle(left > 0 ? p.sage.color : p.goldHi.color)
                            if left <= 0 {
                                Button(model.t("recall.done")) { Task { await model.finishRecall() } }.arenaButton(.gold, .sm).writes(model)
                            }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(model.t("home.start_match")).font(.body(12.5, .semibold)).foregroundStyle(p.slate.color)
                        FlowRow(spacing: 6) {
                            ForEach(Array(model.activeChampions.prefix(5).enumerated()), id: \.offset) { i, c in
                                Button { open(); model.startMatch(champion: c["id"].str) } label: {
                                    HStack(spacing: 6) { Dot(color: Color(hex: c["color"].str)); Text(c["name"].str); Text("\(i + 1)").foregroundStyle(p.faint.color) }
                                }.arenaButton(.plain, .sm).writes(model)
                            }
                        }
                    }
                }
            }
            Divider()
            // 2. Today
            if s["main_quest"].on || !s["open_tasks"].list.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.t("home.up_next")).font(.body(12.5, .semibold)).foregroundStyle(p.slate.color)
                    ForEach(Array(s["open_tasks"].list.prefix(4)), id: \.self["id"].str) { q in
                        HStack(spacing: 8) {
                            Button { Task { await model.completeQuest(q["id"].str) } } label: { Image(systemName: "circle").foregroundStyle(p.gold.color) }
                                .buttonStyle(.plain).writes(model)
                            Text(q["title"].str).font(.body(13)).foregroundStyle(p.ivory.color).lineLimit(1)
                            if q["is_main_quest"].on { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(p.gold.color) }
                        }
                    }
                }
                Divider()
            }
            // 3. Care
            VStack(alignment: .leading, spacing: 6) {
                Text(model.t("vitality.title")).font(.body(12.5, .semibold)).foregroundStyle(p.slate.color)
                FlowRow(spacing: 6) {
                    ForEach(CARE_ACTIONS, id: \.0) { key, symbol in
                        Button { Task { await model.logCare(key) } } label: {
                            HStack(spacing: 5) { Image(systemName: symbol); Text("+\(model.rules.at("care_points.\(key)").i)") }
                        }.arenaButton(.plain, .sm).help(model.t("care_actions.\(key)")).writes(model)
                    }
                }
            }
            Divider()
            // 4. Status
            HStack(spacing: 16) {
                HStack(spacing: 5) { Flame(weeks: s.at("weekly_streak.current").i, base: 14); Text("\(s.at("weekly_streak.current").i)w") }
                HStack(spacing: 5) { Image(systemName: "flame").foregroundStyle(p.gold.color); Text("\(s.at("daily_streak.current").i)d") }
                HStack(spacing: 5) { EmberGem(size: 13); Text(grouped(s.at("embers.balance").i)) }
                Spacer()
                Text(model.t("board.balance_value", ["cp": Int(s.at("balance.cp_percent").n.rounded())])).foregroundStyle(p.faint.color)
            }
            .font(.body(12.5, .medium)).monospacedDigit().foregroundStyle(p.ivory.color)
            // 5. Capture
            ArenaField(placeholder: model.t("capture.placeholder"), text: $capture) {
                let text = capture
                capture = ""
                Task { _ = await model.capture(text) }
            }
            .disabled(!model.canWrite)
            Divider()
            // 6. Footer
            HStack {
                Button(model.t("mac.open_app")) { open() }.buttonStyle(.plain)
                Spacer()
                SettingsLink { Text(model.t("nav.settings")) }.buttonStyle(.plain)
                Button(model.t("mac.quit")) { NSApp.terminate(nil) }.buttonStyle(.plain)
            }
            .font(.body(12.5)).foregroundStyle(p.slate.color)
        }
        .padding(16)
        .frame(width: 340)
    }

    private func open() {
        openWindow(id: "main")
        NSApp.activate()
    }
}

// MARK: - Capture panel (floating, like Spotlight)

@MainActor
final class CapturePanel {
    static let shared = CapturePanel()
    private var panel: NSPanel?

    func toggle(_ model: AppModel) { if panel?.isVisible == true { close() } else { show(model) } }

    func show(_ model: AppModel) {
        if panel == nil {
            let p = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 230), styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                             backing: .buffered, defer: false)
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isFloatingPanel = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isMovableByWindowBackground = true
            p.backgroundColor = .clear
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel = p
        }
        guard let panel else { return }
        panel.contentView = NSHostingView(rootView: CaptureView(close: { [weak self] in self?.close() })
            .environment(model).environment(\.palette, model.palette).preferredColorScheme(model.palette.scheme))
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: f.midX - 310, y: f.maxY - f.height * 0.28 - 115))
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func close() { panel?.orderOut(nil) }
}

final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

struct CaptureView: View {
    var close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var text = ""
    @State var preview: JSON = .null
    @FocusState private var focused: Bool
    @Environment(\.snapshotting) private var snap

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 18, weight: .medium)).foregroundStyle(p.gold.color)
                if snap {
                    Text(text.isEmpty ? model.t("capture.placeholder") : text).font(.body(19)).foregroundStyle(text.isEmpty ? p.placeholder.color : p.ivory.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField("", text: $text, prompt: Text(model.t("capture.placeholder")).foregroundStyle(p.placeholder.color))
                        .textFieldStyle(.plain).font(.body(19)).foregroundStyle(p.ivory.color)
                        .focused($focused)
                        .accessibilityLabel(model.t("capture.title"))
                        .onSubmit { submit() }
                        .onChange(of: text) { _, new in Task { await updatePreview(new) } }
                }
                Kbd(key: "Enter")
            }
            .padding(.horizontal, 20).frame(height: 62)
            if preview["title"].on {
                Divider().overlay(p.lineSoft)
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                    GridRow {
                        Text(model.t("capture.goes_to")).foregroundStyle(p.faint.color)
                        if let c = model.champion(preview["champion_id"].str) { HStack(spacing: 6) { Dot(color: Color(hex: c["color"].str)); Text(c["name"].str) } } else { Text("") }
                    }
                    GridRow {
                        Text(model.t("quests.title")).foregroundStyle(p.faint.color)
                        HStack(spacing: 8) { Text(preview["title"].str); if preview["is_main_quest"].on { Chip(model.t("capture.main"), tone: .gold) } }
                    }
                    GridRow {
                        Text(model.t("capture.due")).foregroundStyle(p.faint.color)
                        if preview["due_date"].on { Text(Fmt.shortDate(preview["due_date"].str)) } else { Text(model.t("capture.no_due")).foregroundStyle(p.faint.color) }
                    }
                }
                .font(.body(13.5)).foregroundStyle(p.ivory.color)
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
            Divider().overlay(p.lineSoft)
            Text(model.canWrite ? model.t("capture.hint") : model.t("mac.shadow_tip")).font(.body(12.5)).foregroundStyle(p.faint.color)
                .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .frame(width: 620)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .onAppear { focused = true; text = ""; preview = .null }
        .onExitCommand { close() }
    }

    private func updatePreview(_ t: String) async {
        try? await Task.sleep(for: .milliseconds(160))
        guard t == text else { return }
        if t.trimmingCharacters(in: .whitespaces).isEmpty { preview = .null; return }
        preview = await model.engine?.capturePreview(t, model.state["champions"].list) ?? .null
    }

    private func submit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { close(); return }
        Task {
            if await model.capture(t) { text = ""; preview = .null; close() }
        }
    }
}

// MARK: - The global shortcut (Option+Cmd+K; never Ctrl+Space, which switches input sources)

final class HotKey {
    static let shared = HotKey()
    private var ref: EventHotKeyRef?
    private var handler: (() -> Void)?

    func register(_ action: @escaping () -> Void) {
        handler = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ -> OSStatus in
            DispatchQueue.main.async { HotKey.shared.handler?() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x48414B31), id: 1)   // "HAK1"
        RegisterEventHotKey(UInt32(kVK_ANSI_K), UInt32(cmdKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
    }
}

// MARK: - The Dock: a thin gold ring fills as the match runs; sage for a Recall break

@MainActor
enum DockRing {
    private static var timer: Timer?

    static func start(_ model: AppModel) {
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            Task { @MainActor in update(model) }
        }
        update(model)
    }

    static func update(_ model: AppModel) {
        let tile = NSApp.dockTile
        var fraction: Double? = nil
        var color = NSColor(red: 0.78, green: 0.67, blue: 0.43, alpha: 1)
        if let n = model.matchNumbers() { fraction = n.progress }
        else if let r = model.recall, let s = r.started {
            fraction = min(1, Date().timeIntervalSince(s) / Double(r.minutes * 60))
            color = NSColor(red: 0.56, green: 0.72, blue: 0.60, alpha: 1)
        }
        if let f = fraction {
            let view = NSHostingView(rootView: DockRingView(fraction: f, color: Color(nsColor: color)))
            view.frame = NSRect(x: 0, y: 0, width: 128, height: 128)
            tile.contentView = view
        } else {
            tile.contentView = nil
        }
        tile.display()
    }
}

struct DockRingView: View {
    var fraction: Double
    var color: Color
    var body: some View {
        ZStack {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128)
            Circle().trim(from: 0, to: fraction).stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90)).frame(width: 112, height: 112)
                .shadow(color: color.opacity(0.7), radius: 4)
        }
    }
}

@MainActor
enum DockMenu {
    static func make(_ model: AppModel) -> NSMenu {
        let menu = NSMenu()
        for c in model.activeChampions.prefix(5) {
            let item = ClosureMenuItem(title: "\(model.t("home.start_match")): \(c["name"].str)") { NSApp.activate(); model.startMatch(champion: c["id"].str) }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: model.t("nav.capture")) { CapturePanel.shared.show(model) })
        let care = NSMenuItem(title: model.t("vitality.title"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (key, _) in CARE_ACTIONS { sub.addItem(ClosureMenuItem(title: model.t("care_actions.\(key)")) { Task { await model.logCare(key) } }) }
        care.submenu = sub
        menu.addItem(care)
        if model.recall != nil { menu.addItem(ClosureMenuItem(title: model.t("recall.title")) { NSApp.activate(); model.recallOpen = true }) }
        return menu
    }
}

final class ClosureMenuItem: NSMenuItem {
    private let run: () -> Void
    init(title: String, _ run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { run() }
}
