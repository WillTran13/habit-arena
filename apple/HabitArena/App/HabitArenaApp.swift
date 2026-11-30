// One app, two faces (plan section 2): a window in the Dock for planning and review, and a
// menu bar item for the minute-to-minute work. Both read the same engine, so they never
// disagree. Closing the window keeps the app alive in the menu bar; Cmd+Q quits both.

import AppKit
import ArenaCore
import SwiftUI

@main
struct HabitArenaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State var model = AppModel.shared

    init() {
        BootTrace.note("app init")
        BootTrace.startWatchdog(after: 300)
    }

    var body: some Scene {
        Window("Habit Arena", id: "main") {
            ShellView()
                .environment(model)
                .environment(\.palette, model.palette)
                .environment(\.seasonLook, model.seasonLook)
                .preferredColorScheme(model.palette.scheme)
                .frame(minWidth: 980, minHeight: 680)
        }
        .defaultSize(width: 1320, height: 880)
        // A shots run draws offscreen and never opens the window: switching its page ten times a
        // second, the live window could fall into an AppKit resize loop and end the run (b313,
        // b314, b318).
        .defaultLaunchBehavior(model.options.snapshots != nil ? .suppressed : .automatic)
        // No title bar band: the page's own top bar (TopBar in Shell.swift) holds the buttons,
        // so the window looks the same in full screen.
        .windowStyle(.hiddenTitleBar)
        .commands { ArenaCommands(model: model) }

        MenuBarExtra {
            MenuBarPanel()
                .environment(model)
                .environment(\.palette, model.palette)
                .environment(\.seasonLook, model.seasonLook)
                .preferredColorScheme(model.palette.scheme)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
                .environment(\.palette, model.palette)
                .environment(\.seasonLook, model.seasonLook)
                .preferredColorScheme(model.palette.scheme)
        }
    }
}

extension AppModel {
    static let shared = AppModel()
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var dockTimer: Timer?

    func applicationWillFinishLaunching(_ notification: Notification) { BootTrace.note("will finish launching") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        BootTrace.note("did finish launching")
        Fonts.register()
        BootTrace.note("fonts registered")
        let model = AppModel.shared
        Task { @MainActor in
            await model.boot()
            BootTrace.note("booted: \(model.loadError ?? "ok")")
            if let out = model.options.snapshots {
                await Snapshots.render(model, to: out)
                BootTrace.note("render done, quitting")
                NSApp.terminate(nil)
                // A shots run always ends: this soon after launch, AppKit sometimes ignores the
                // quit (runs b27 and b30 never asked the delegate).
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { BootTrace.note("quit held up: exit"); exit(0) }
                return
            }
            if let dir = model.options.selftest {
                // a test copy leaves the global Capture key and the Dock to your own app
                await SelfTest.run(model, dir: dir)
                return
            }
            HotKey.shared.register { CapturePanel.shared.toggle(model) }
            HotKey.shared.registerPause { Task { @MainActor in await model.togglePause() } }
            DockTile.start(model)
            MenuTicker.shared.start()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        BootTrace.note("should terminate: yes")
        return .terminateNow
    }
    func applicationWillTerminate(_ notification: Notification) { BootTrace.note("will terminate") }

    /// Right-click the Dock icon: Start match (one line per Champion), Capture, Log care, Recall.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        DockMenu.make(AppModel.shared)
    }

    /// habitarena://start?champion=ID, capture?text=..., open?page=today (NFC tags, Shortcuts).
    func application(_ application: NSApplication, open urls: [URL]) {
        for u in urls { AppModel.shared.handle(url: u) }
    }
}

extension AppModel {
    func handle(url: URL) {
        guard url.scheme == "habitarena" else { return }
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func item(_ k: String) -> String? { q.first { $0.name == k }?.value }
        NSApp.activate()
        switch url.host ?? url.path {
        case "start": startMatch(champion: item("champion"))
        case "capture":
            if let text = item("text"), !text.isEmpty { Task { _ = await capture(text) } } else { CapturePanel.shared.show(self) }
        case "open": if let p = item("page").flatMap(Page.init(rawValue:)) { show(p) }
        default: break
        }
    }
}

// MARK: - Menus and keys

struct ArenaCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // Lends the app a way to open the main window from code (the self-test, when a test
        // copy starts with no window).
        let _ = (model.openMainWindow = { [openWindow] in openWindow(id: "main") })
        CommandGroup(replacing: .newItem) {
            Button(model.t("nav.capture")) { CapturePanel.shared.show(model) }.keyboardShortcut("k", modifiers: .command)
            Button(model.t("home.add_quest")) { model.sheet = .quest(id: nil, champion: nil) }.keyboardShortcut("n", modifiers: .command)
        }
        CommandGroup(replacing: .undoRedo) {
            // Inside a text field, the field's own undo keeps working.
            Button(model.t("common.undo")) {
                if NSApp.keyWindow?.firstResponder is NSText { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) }
                else { Task { await model.undo() } }
            }.keyboardShortcut("z", modifiers: .command)
            Button(model.t("common.redo")) {
                if NSApp.keyWindow?.firstResponder is NSText { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }
                else { Task { await model.redo() } }
            }.keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandMenu(model.t("mac.match_menu")) {
            Button(model.state["active_match"].on ? model.t("match.resume") : model.t("home.start_match")) { model.startMatch() }
                .keyboardShortcut(.return, modifiers: [.command, .shift])
            Button(model.matchPaused ? model.t("match.resume_menu") : model.t("match.pause_menu")) { Task { await model.togglePause() } }
                .keyboardShortcut("p", modifiers: [.command, .option])
                .disabled(!model.state["active_match"].on)
            Button(model.t("match.finish")) { if model.state["active_match"].on { model.sheet = .outcome(fromTimer: false) } }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!model.state["active_match"].on)
            Menu(model.t("recall.free_start")) {
                ForEach(model.freeBreakMinutes, id: \.self) { m in
                    Button(model.t("recall.minutes", ["min": m])) { model.startFreeBreak(minutes: m) }
                }
            }
            .disabled(model.state["active_match"].on || model.recall?.started != nil)
            Divider()
            ForEach(Array(model.activeChampions.prefix(5).enumerated()), id: \.offset) { i, c in
                Button(c["name"].str) { model.startMatch(champion: c["id"].str) }
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [.command, .option])
            }
        }
        CommandGroup(after: .sidebar) {
            Button(model.t(model.sidebarShown ? "nav.hide_sidebar" : "nav.show_sidebar")) {
                withAnimation(.easeInOut(duration: 0.25)) { model.sidebarShown.toggle() }
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            Divider()
            // Cmd+1 to Cmd+9, then Cmd+0 for the tenth page (Settings since the Insider came, November 30, 2026).
            ForEach(Array(Page.allCases.enumerated()), id: \.offset) { i, p in
                Button(model.t("nav.\(p.rawValue)")) { model.show(p) }
                    .keyboardShortcut(KeyEquivalent(Character(String((i + 1) % 10))), modifiers: .command)
            }
        }
    }
}
