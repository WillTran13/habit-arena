// ./build.sh shots: draw every page and moment to PNG, then quit. Always in a throwaway folder
// seeded with the demo contract case (three months of made-up use, default 2026 season), with
// a fixed clock. Your real data is never opened here.

import AppKit
import ArenaCore
import SwiftUI

@MainActor
enum Snapshots {
    /// The demo case's own clock and time zone (contract/cases/demo-three-months/case.json).
    static let demoNow = "2026-11-20T23:00:00Z"
    static let demoTZ = "America/Los_Angeles"

    static var folder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("HabitArena-Shots", isDirectory: true) }

    /// A fresh sandbox for this run (the old one is removed: it only ever holds demo data).
    static func prepare(_ options: inout LaunchOptions) -> URL {
        let fm = FileManager.default
        try? fm.removeItem(at: folder)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if options.now == nil, case let .aware(t)? = Timestamps.parse(demoNow) { options.now = t }
        if options.tz == nil { options.tz = TimeZone(identifier: demoTZ) }
        return folder
    }

    static func render(_ model: AppModel, to out: URL) async {
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var log: [String] = []
        func note(_ s: String) { log.append(s); print("shot: \(s)") }
        guard model.mode != .real else { note("refused: real data"); return }
        await pause(0.8)

        // 1. The window, page by page.
        for page in Page.allCases {
            model.show(page)
            await model.reloadPageData()
            await pause(0.9)
            if let w = mainWindow() { save(capture(w), out, "main-\(page.rawValue)", &log) }
        }
        // 2. Each page at full length.
        for page in Page.allCases {
            model.show(page)
            await model.reloadPageData()
            save(await hosted(PageBody(page: page), model, width: 1240), out, "page-\(page.rawValue)", &log)
        }
        if let c = model.activeChampions.first {
            model.showProfile(c["id"].str)
            await model.reloadPageData()
            save(await hosted(PageBody(page: .champions, profile: c["id"].str), model, width: 1240), out, "page-profile", &log)
        }
        model.pageData["rewards_tab"] = "world"
        model.show(.rewards); await model.reloadPageData()
        save(await hosted(PageBody(page: .rewards), model, width: 1240), out, "page-rewards-world", &log)
        model.pageData["rewards_tab"] = "wishlist"
        model.pageData["season_tab"] = "story"
        model.show(.season); await model.reloadPageData()
        save(await hosted(PageBody(page: .season), model, width: 1240), out, "page-season-story", &log)
        model.pageData["season_tab"] = "overview"

        // 3. Sheets and panels.
        let first = model.activeChampions.first?["id"].str
        save(await hosted(StartSheet(champion: first, task: nil, deadline: nil), model, width: 560), out, "sheet-start", &log)
        for i in 0..<4 { save(await hosted(CheckupSheet(step: i), model, width: 760, wait: 1.2), out, "sheet-checkup-\(i + 1)", &log) }
        save(await hosted(CaptureView(close: {}), model, width: 620), out, "panel-capture", &log)
        save(await hosted(MenuBarPanel(), model, width: 340), out, "panel-menubar", &log)
        save(await hosted(SettingsView(), model, width: 560, height: 420), out, "window-settings", &log)

        // 4. The match loop, in the sandbox: start, the arena, then 30 minutes later.
        if let c = first {
            await model.beginMatch(champion: c, task: nil, deadline: nil, warmup: false, energy: "medium")
            model.arenaOpen = false
            save(await hosted(ArenaView(), model, width: 1440, height: 900, wait: 2.2), out, "arena-start", &log)
            if case let .aware(t)? = Timestamps.parse("2026-11-20T23:30:00Z") { model.options.now = t }
            await model.open(model.mode)
            model.arenaOpen = false
            save(await hosted(ArenaView(), model, width: 1440, height: 900, wait: 2.2), out, "arena-late", &log)
            await model.finishMatch(outcome: "shipped", note: "", blocker: "", complete: false)
            if let v = model.victory {
                save(await hosted(VictoryView(victory: v), model, width: 1440, height: 900, wait: 3.6), out, "victory", &log)
                model.finishVictory()
                if model.recall != nil {
                    save(await hosted(RecallView(), model, width: 900, height: 640, wait: 0.8), out, "recall", &log)
                    model.recall = nil
                    model.recallOpen = false
                }
            } else {
                note("no victory")
            }
        }

        // 5. The season story (the demo season's recap).
        if let e = model.engine {
            let sn = model.state["season"]
            if let data = try? await e.seasonRecap(sn["number"].i, sn["year"].i), !data["cards"].list.isEmpty {
                let cards = data["cards"].list
                save(await hosted(StoryView(kind: "season", title: model.t("season.recap"), cards: cards, index: 0), model, width: 1200, height: 800, wait: 1),
                     out, "story-1", &log)
                if cards.count > 3 {
                    save(await hosted(StoryView(kind: "season", title: model.t("season.recap"), cards: cards, index: 3), model, width: 1200, height: 800, wait: 1),
                         out, "story-4", &log)
                }
            }
        }
        note("done: \(log.count) files")
        try? log.joined(separator: "\n").write(to: out.appendingPathComponent("shots.txt"), atomically: true, encoding: .utf8)
    }

    // MARK: Drawing

    private static func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

    private static func mainWindow() -> NSWindow? {
        NSApp.windows.first { $0.isVisible && $0.identifier?.rawValue.contains("main") == true }
            ?? NSApp.windows.first { $0.isVisible && $0.contentView != nil && $0.frame.width > 800 }
    }

    /// The whole window, titlebar and toolbar included.
    private static func capture(_ w: NSWindow) -> NSBitmapImageRep? {
        guard let view = w.contentView?.superview ?? w.contentView else { return nil }
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    /// A view in its own borderless window far off screen, sized to fit, then drawn.
    private static func hosted<V: View>(_ v: V, _ model: AppModel, width: CGFloat, height: CGFloat? = nil, wait: Double = 0.7) async -> NSBitmapImageRep? {
        let root = v
            .environment(model)
            .environment(\.palette, model.palette)
            .environment(\.colorScheme, model.palette.scheme)
            .frame(width: width)
            .frame(height: height)
            .background(Backdrop())
        let host = NSHostingView(rootView: root)
        host.sizingOptions = [.intrinsicContentSize]
        let fit = host.fittingSize
        let size = NSSize(width: width, height: height ?? max(200, min(9000, fit.height)))
        let win = OffscreenWindow(contentRect: NSRect(origin: NSPoint(x: -30000, y: -30000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        win.appearance = NSAppearance(named: model.palette.isLight ? .aqua : .darkAqua)
        win.isReleasedWhenClosed = false
        win.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        win.orderFrontRegardless()
        await pause(wait)
        // Content that loaded while waiting can change the height: fit again.
        if height == nil {
            let fit2 = host.fittingSize
            if abs(fit2.height - size.height) > 1 {
                let size2 = NSSize(width: width, height: max(200, min(9000, fit2.height)))
                win.setContentSize(size2)
                host.frame = NSRect(origin: .zero, size: size2)
                await pause(0.3)
            }
        }
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)
        if let rep { host.cacheDisplay(in: host.bounds, to: rep) }
        win.orderOut(nil)
        win.contentView = nil
        return rep
    }

    private static func save(_ rep: NSBitmapImageRep?, _ out: URL, _ name: String, _ log: inout [String]) {
        guard let rep, let data = rep.representation(using: .png, properties: [:]) else { log.append("\(name): failed"); print("shot: \(name) failed"); return }
        let u = out.appendingPathComponent("\(name).png")
        do { try data.write(to: u); log.append("\(name).png \(rep.pixelsWide)x\(rep.pixelsHigh)"); print("shot: \(name).png") }
        catch { log.append("\(name): \(error)") }
    }
}

/// A window that may sit off screen.
private final class OffscreenWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The page as the shell shows it, without the scroll view (so it can be drawn at full length).
private struct PageBody: View {
    var page: Page
    var profile: String? = nil
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !model.canWrite { ShadowBanner().padding(.bottom, 18) }
            switch page {
            case .today: TodayView()
            case .champions: if let profile { ChampionProfileView(id: profile) } else { ChampionsView() }
            case .deadlines: DeadlinesView()
            case .schedule: ScheduleView()
            case .stats: StatsView()
            case .season: SeasonView()
            case .rewards: RewardsView()
            case .codex: CodexView()
            case .settings: SettingsPage()
            }
        }
        .padding(.horizontal, 40).padding(.vertical, 30)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
