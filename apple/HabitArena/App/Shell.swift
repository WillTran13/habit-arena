// The window: a glass sidebar with the 9 pages, the season card, Embers and level; the page
// fills the rest, under a top bar with Capture, Undo and Start match. A running match floats
// as a glass pill at the bottom and grows into the full-window Arena (plan section 2).
//
// The window has no title bar toolbar (hiddenTitleBar in HabitArenaApp). The top bar is part
// of the page column instead, so it lines up with the page the same way in a window and in
// full screen.

import ArenaCore
import SwiftUI

struct ShellView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @FocusState private var rootFocus: Bool
    @State var gPressed = Date.distantPast

    var body: some View {
        @Bindable var model = model
        let _ = BootTrace.once("shell body")
        ZStack {
            NavigationSplitView(columnVisibility: Binding(
                get: { model.sidebarShown ? .all : .detailOnly },
                set: { model.sidebarShown = $0 != .detailOnly }
            )) {
                Sidebar()
                    .navigationSplitViewColumnWidth(min: 220, ideal: 236, max: 280)
                    // The system sidebar button would bring back the toolbar band (it looks
                    // wrong in full screen). The top bar has its own sidebar button instead.
                    .toolbar(removing: .sidebarToggle)
            } detail: {
                detail
            }
            .navigationSplitViewStyle(.balanced)
            // The window keeps its name (Window menu, Mission Control), but the toolbar shows no
            // title: macOS 26 puts a toolbar title in a glass capsule, and the page heads itself.
            .navigationTitle(model.t("nav.\(model.page.rawValue)"))
            .toolbar(removing: .title)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)

            BottomPill().zIndex(0.5)
            if let f = model.matchFound {
                MatchFoundView(found: f)
                    .id("\(f.champion ?? "")-\(f.task ?? "")")
                    .transition(.opacity)
                    .zIndex(5.5)
            }
            if model.arenaOpen, model.state["active_match"].on || model.pendingMatch != nil {
                ArenaView()
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)), removal: .opacity))
                    .zIndex(5)
            }
            if let v = model.victory {
                VictoryView(victory: v)
                    .transition(.opacity)
                    .zIndex(6)
            }
            if model.recallOpen, let r = model.recall, r.started == nil {
                RecallView()
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    .zIndex(4)
            }
            if let l = model.layer {
                LayerView(layer: l)
                    .transition(.opacity)
                    .zIndex(6.5)
            }
            ToastStack().zIndex(7)
        }
        .background(Backdrop())
        .sheet(item: $model.sheet) { s in
            SheetHost(sheet: s)
                .environment(model)
                .environment(\.palette, model.palette)
                .environment(\.seasonLook, model.seasonLook)
                .preferredColorScheme(model.palette.scheme)
        }
        // The keyboard's home when no field has the cursor: a tiny focusable spot with nothing
        // inside. Focus on the whole window would pass on to the first text field on the page
        // (the Codex search), and then the one-key shortcuts stop working.
        .background {
            ZStack {
                FocusKeeper().frame(width: 0, height: 0)
                Color.clear.frame(width: 1, height: 1)
                    .focusable()
                    .focusEffectDisabled()
                    .focused($rootFocus)
                    .allowsHitTesting(false)
            }
        }
        .onKeyPress(phases: .down) { press in keyboard(press) }
        .onAppear {
            rootFocus = true
            FieldExit.refocus = {
                // SwiftUI may still think the spot has focus after AppKit moved it: set it again.
                if rootFocus {
                    rootFocus = false
                    DispatchQueue.main.async { MainActor.assumeIsolated { rootFocus = true } }
                } else {
                    rootFocus = true
                }
            }
        }
        .onChange(of: model.sheet == nil) { _, closed in if closed { FieldExit.regain() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.checkLongPause() }
        .overlay(alignment: .center) {
            if let err = model.loadError { LoadErrorView(text: err) }
        }
    }

    @ViewBuilder private var detail: some View {
        if model.page == .insider, model.state["champions"].array != nil {
            // The Still Pool is a place, not a page of rows: it fills the window and does not scroll.
            VStack(spacing: 0) {
                if !model.canWrite { ShadowBanner().padding(.horizontal, 40).padding(.vertical, 10) }
                StillPoolView()
            }
            .id(model.page.rawValue)
            .transition(.opacity)
            .safeAreaInset(edge: .top, spacing: 0) { TopBar() }
        } else {
            scrolled
        }
    }

    @ViewBuilder private var scrolled: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !model.canWrite { ShadowBanner().padding(.bottom, 18) }
                page
            }
            .padding(.horizontal, 40)
            .padding(.top, 14)
            .padding(.bottom, 90)
            .frame(maxWidth: 1240, alignment: .leading)
            .frame(maxWidth: .infinity)
            .id(model.page.rawValue + (model.profileID ?? ""))
            .transition(.opacity.combined(with: .offset(y: 8)))
        }
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) { TopBar() }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    @ViewBuilder private var page: some View {
        if model.state["champions"].array == nil {
            ProgressView().controlSize(.large).frame(maxWidth: .infinity, minHeight: 400)
        } else {
            switch model.page {
            case .today: TodayView()
            case .champions:
                if let id = model.profileID { ChampionProfileView(id: id) } else { ChampionsView() }
            case .deadlines: DeadlinesView()
            case .schedule: ScheduleView()
            case .stats: StatsView()
            case .season: SeasonView()
            case .rewards: RewardsView()
            case .codex: CodexView()
            case .insider: StillPoolView()
            case .settings: SettingsPage()
            }
        }
    }

    /// Today's keys (main.js onKey): Space starts, 1 to 5 start a Champion, N adds a quest,
    /// ? opens the Codex, G then T, C, D or S goes to a page.
    private func keyboard(_ press: KeyPress) -> KeyPress.Result {
        // While a text field has the cursor, every key is text, not a shortcut.
        if TextEntry.active { return .ignored }
        // Match found has its own keys (buttons with shortcuts): Enter, Esc, 1 2 3, the arrows.
        // (An arrow key can also carry "numeric pad" and "function": they are not held keys.)
        let held = press.modifiers.intersection([.command, .option, .control, .shift])
        guard model.sheet == nil, model.victory == nil, model.matchFound == nil, held.isEmpty || held == .shift else { return .ignored }
        // The card that offers a break has its own keys (Return starts it, Esc is Later).
        if model.recallOpen, model.recall != nil {
            if press.key == .escape { model.recallOpen = false; return .handled }
            return .ignored
        }
        // A story steps with the arrows (keys.arrows); Esc closes any full-window moment.
        if let l = model.layer {
            if press.key == .escape { withAnimation(.easeOut(duration: 0.2)) { model.layer = nil }; return .handled }
            if case let .story(kind, title, cards, index) = l, press.key == .leftArrow || press.key == .rightArrow {
                let i = max(0, min(cards.count - 1, index + (press.key == .rightArrow ? 1 : -1)))
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { model.layer = .story(kind: kind, title: title, cards: cards, index: i) }
                return .handled
            }
            return .ignored
        }
        if model.arenaOpen {
            if press.key == .escape { withAnimation { model.arenaOpen = false }; return .handled }
            if press.key == .space || press.characters == " " { Task { await model.togglePause() }; return .handled }
            return .ignored
        }
        // The Still Pool has its own keys (StillPoolView.keys): Space drops the stone, the arrows walk
        // the cave. G then a letter still goes to a page.
        if model.page == .insider, Date().timeIntervalSince(gPressed) >= 0.9, let pool = model.poolKeys, pool(press) { return .handled }
        let k = press.characters
        switch k {
        case " ": model.startMatch(); return .handled
        case "n", "N": model.sheet = .quest(id: nil, champion: nil); return .handled
        case "?": model.show(.codex); return .handled
        case "g": gPressed = Date(); return .handled
        case "1", "2", "3", "4", "5":
            let i = Int(k)! - 1
            if i < model.activeChampions.count { model.startMatch(champion: model.activeChampions[i]["id"].str); return .handled }
            return .ignored
        default:
            if Date().timeIntervalSince(gPressed) < 0.9 {
                gPressed = .distantPast
                let map: [String: Page] = ["t": .today, "c": .champions, "d": .deadlines, "s": .stats]
                if let pg = map[k] { model.show(pg); return .handled }
            }
            return .ignored
        }
    }
}

/// Esc in a text field on a page leaves the field (SwiftUI keeps the cursor there by itself), so
/// the one-key shortcuts work again at once. Page fields use .leavesOnEscape(); fields in sheets
/// do not, so Esc there still closes the sheet.
@MainActor
enum FieldExit {
    static var refocus: (() -> Void)?
    /// The main window (FocusKeeper sets it).
    static weak var window: NSWindow?
    /// For the self-test: how many times a field was left with Esc.
    static var count = 0
    static func leave() {
        count += 1
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                // AppKit's field editor keeps the cursor unless the window lets it go.
                if let w = NSApp.keyWindow, w.firstResponder is NSTextView { _ = w.makeFirstResponder(nil) }
                refocus?()
            }
        }
    }

    /// When the window itself has the keyboard (a field with the cursor went away, or a sheet
    /// closed), no shortcut works: give the keyboard back to the shortcuts' spot.
    static func regain() {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let w = window, w.firstResponder === w, w.attachedSheet == nil else { return }
                refocus?()
            }
        }
    }
}

/// Watches who has the keyboard in the main window. A text field that goes away while it has
/// the cursor (the page changes, a prompt closes) leaves the keyboard with the window itself;
/// then FieldExit.regain() gives it back to the shortcuts.
private struct FocusKeeper: NSViewRepresentable {
    func makeNSView(context: Context) -> KeeperView { KeeperView() }
    func updateNSView(_ v: KeeperView, context: Context) {}

    final class KeeperView: NSView {
        private var watch: NSKeyValueObservation?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            watch = nil
            guard let w = window else { return }
            FieldExit.window = w
            watch = w.observe(\.firstResponder, options: [.new]) { w, _ in
                guard w.firstResponder === w else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated { FieldExit.regain() } }
            }
        }
    }
}

extension View {
    /// Esc leaves this field and gives the keyboard back to the window's shortcuts.
    func leavesOnEscape(_ on: Bool = true) -> some View { modifier(LeaveOnEscape(on: on)) }
}

private struct LeaveOnEscape: ViewModifier {
    var on: Bool
    func body(content: Content) -> some View {
        if on { content.onExitCommand { FieldExit.leave() } } else { content }
    }
}

/// True while the user types in a text field or text box (the Codex search, a form, a note).
/// Then a plain key is text: the one-key shortcuts must leave it alone.
enum TextEntry {
    @MainActor static var active: Bool {
        guard let text = NSApp.keyWindow?.firstResponder as? NSTextView else { return false }
        return text.isEditable
    }
}

/// The bar on top of every page: the sidebar button and Capture on the left; Undo and Start
/// match on the right.
/// It is part of the page column (same 1240-point width and 40-point sides as the page), so
/// in a window and in full screen it sits right above the page, never at the far screen edge.
/// The page scrolls under it with a soft edge. Its empty parts drag the window.
struct TopBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var logOpen = false

    var body: some View {
        HStack(spacing: 10) {
            IconButton(symbol: "sidebar.left", label: model.t(model.sidebarShown ? "nav.hide_sidebar" : "nav.show_sidebar"),
                       tint: model.sidebarShown ? nil : p.gold.color) {
                withAnimation(.easeInOut(duration: 0.25)) { model.sidebarShown.toggle() }
            }
            .help("\(model.t(model.sidebarShown ? "nav.hide_sidebar" : "nav.show_sidebar")) (⌃⌘S)")
            Button { CapturePanel.shared.show(model) } label: {
                HStack(spacing: 9) {
                    Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(p.gold.color)
                    Text(model.t("nav.capture")).font(.body(13.5, .semibold)).foregroundStyle(p.ivory.color)
                    Text(model.t("capture.placeholder")).font(.body(13.5)).foregroundStyle(p.placeholder.color).lineLimit(1)
                    Spacer(minLength: 8)
                    Kbd(key: "⌘K")
                }
                .padding(.leading, 12).padding(.trailing, 8)
                .frame(maxWidth: 430, minHeight: 36)
                .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.ivory.color(0.1), lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(depth: 0.985))
            .help("\(model.t("nav.capture")) (⌘K)")

            Spacer(minLength: 16)

            IconButton(symbol: "arrow.uturn.backward", label: model.t("common.undo")) { logOpen.toggle() }
                .help("\(model.t("log.title")) (⌘Z)")
                .popover(isPresented: $logOpen, arrowEdge: .bottom) {
                    ActionLog(limit: 50).frame(width: 380).padding(16)
                        .environment(model).environment(\.palette, model.palette).environment(\.seasonLook, model.seasonLook)
                }
            Button { model.startMatch() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill").font(.system(size: 11))
                    Text(model.state["active_match"].on ? model.t("match.resume") : model.t("home.start_match"))
                }
            }
            .arenaButton(.gold)
            .help("\(model.t("home.start_match")) (Space)")
        }
        .padding(.horizontal, 40)
        .padding(.top, 12).padding(.bottom, 8)
        .frame(maxWidth: 1240)
        .frame(maxWidth: .infinity)
        .background { Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture()) }
    }
}

/// The page background: lacquer with a soft glow at the top right (body background in app.css).
struct Backdrop: View {
    @Environment(\.palette) private var p
    @Environment(\.seasonLook) private var look
    var body: some View {
        ZStack {
            p.abyss.color
            RadialGradient(colors: [p.pageGlow.color(p.pageGlowAlpha), .clear], center: UnitPoint(x: 0.72, y: -0.15), startRadius: 0, endRadius: 900)
            // A campaign season's texture and light (SeasonLook.swift).
            if let look { SeasonAtmosphere(look: look) }
        }
        .ignoresSafeArea()
    }
}

/// Shadow mode (plan section 9): the Swift app reads your real data and never writes it.
struct ShadowBanner: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        Notice(tone: .hex, symbol: "eye", title: model.t("mac.shadow_title"), bodyText: model.t("mac.shadow_body")) {
            Button(model.t("mac.open_data")) { model.show(.settings) }.arenaButton(.plain, .sm)
        }
    }
}

struct LoadErrorView: View {
    var text: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.t("mac.load_error")).font(.display(20)).foregroundStyle(p.ivory.color)
            Text(text).font(.body(13)).foregroundStyle(p.slate.color).textSelection(.enabled)
        }
        .padding(28).frame(maxWidth: 560)
        .background(p.lacquer.color, in: DecoShape())
        .overlay(DecoShape().strokeBorder(p.lineStrong, lineWidth: 1))
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let s = model.state
        let _ = BootTrace.once("sidebar body")
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                LogoMark(size: 32)
                    // The demo copy wears the Dock icon's DEMO band on its logo too (DemoLook).
                    .overlay(alignment: .bottom) {
                        if model.mode != .real {
                            Text(model.t("mac.demo_badge")).font(.body(8, .heavy)).tracking(0.6).foregroundStyle(.white)
                                .fixedSize()
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .background(Color(nsColor: DemoLook.band), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color(nsColor: DemoLook.edge).opacity(0.85), lineWidth: 0.75))
                                .offset(y: 8)
                                .help(model.t("mac.demo_badge_help"))
                        }
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Text("HABIT ARENA").font(.display(14, bold: true)).tracking(2.2).foregroundStyle(p.goldHi.color)
                    Text(model.t("tagline")).font(.body(11.5, .medium)).foregroundStyle(p.faint.color)
                }
            }
            .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 18)

            VStack(spacing: 2) {
                ForEach(Page.allCases) { page in
                    NavRow(page: page, badge: badge(page))
                }
            }
            .padding(.horizontal, 8)

            Spacer(minLength: 16)

            VStack(alignment: .leading, spacing: 12) {
                if s["season"].on { SeasonChip() }
                if s["embers"].on {
                    Button { model.show(.rewards) } label: {
                        HStack {
                            HStack(spacing: 6) { EmberGem(size: 15); Text(model.t("rewards.embers")) }
                            Spacer()
                            Text(grouped(s.at("embers.balance").i)).font(.body(12.5, .semibold)).monospacedDigit().foregroundStyle(p.ivory.color)
                                .contentTransition(.numericText())
                        }
                        .font(.body(12.5)).foregroundStyle(p.slate.color).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle(depth: 0.975))
                    .help(model.t("rewards.embers_help"))
                }
                HStack {
                    Text(model.t("board.level", ["n": ""]).trimmingCharacters(in: .whitespaces))
                    Spacer()
                    Text("\(s["account_level"].i)").font(.body(12.5, .semibold)).monospacedDigit().foregroundStyle(p.ivory.color)
                }
                .font(.body(12.5)).foregroundStyle(p.slate.color)
                .help(model.t("board.level_help", ["points": s["account_points"].i]))
            }
            .padding(.horizontal, 14).padding(.bottom, 14)
        }
        .padding(.top, 6)
    }

    private func badge(_ page: Page) -> String? {
        let s = model.state
        switch page {
        case .today: return s["is_checkup_ready"].on ? "1" : nil
        case .deadlines:
            let n = s["deadlines"].list.filter { !$0["is_done"].on && $0.at("pace.status").str == "Behind" }.count
            return n > 0 ? "\(n)" : nil
        case .schedule:
            let n = s.at("schedule.health").objectValue.values.filter { $0["days_set"].i > 0 }.reduce(0) { $0 + $1["to_fix"].i }
            return n > 0 ? "\(n)" : nil
        default: return nil
        }
    }
}

struct NavRow: View {
    var page: Page
    var badge: String?
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var hover = false
    var body: some View {
        let current = model.page == page
        Button { model.show(page) } label: {
            HStack(spacing: 12) {
                Image(systemName: page.symbol).font(.system(size: 14, weight: .medium)).frame(width: 20)
                Text(model.t("nav.\(page.rawValue)")).font(.body(14, .medium))
                Spacer()
                if let badge {
                    Text(badge).font(.body(11, .bold)).foregroundStyle(p.goldInk.color)
                        .padding(.horizontal, 6).frame(height: 18).background(p.gold.color, in: RoundedRectangle(cornerRadius: 3))
                }
            }
            .padding(.horizontal, 10).frame(height: 36)
            .foregroundStyle(current ? p.goldHi.color : hover ? p.ivory.color : p.slate.color)
            .background(current ? p.gold.color(0.08) : hover ? p.ivory.color(0.04) : .clear, in: RoundedRectangle(cornerRadius: 3))
            .overlay(alignment: .leading) {
                if current { Rectangle().fill(p.gold.color).frame(width: 2).padding(.vertical, 9).offset(x: -8) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.975))
        .onHover { hover = $0 }
    }
}

struct SeasonChip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let s = model.state
        let cur = s.at("campaign.current")
        let week = cur.on ? cur["week"].i : s.at("season.week_number").i
        let total = max(1, s.at("season.total_weeks").i)
        let name = cur.on ? cur["name"].str : model.t("season.current", ["n": s.at("season.number").i, "theme": s.at("season.theme").str])
        Button { model.show(.season) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.display(14)).foregroundStyle(p.accent2.color).lineLimit(1)
                Text(model.t("season.week", ["week": week, "total": total])).font(.body(12)).foregroundStyle(p.slate.color)
                    .padding(.bottom, 6)
                Meter(value: Double(week) / Double(total), color: p.accent2.color, height: 4)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.985))
    }
}

// MARK: - The match pill and the Recall pill

struct TimerPill: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            if let n = model.matchNumbers(at: ctx.date) {
                Button { withAnimation(.spring(duration: 0.5, bounce: 0.2)) { model.arenaOpen = true } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: model.matchPaused ? "pause.fill" : "timer").foregroundStyle(p.hex.color)
                        if model.matchPaused { Text(model.t("match.paused")).font(.body(13, .semibold)).foregroundStyle(p.hex.color) }
                        Text(Fmt.clock(n.left)).font(.body(15, .semibold)).monospacedDigit().foregroundStyle(p.hex.color)
                            .contentTransition(.numericText(countsDown: true))
                        Text(n.m["champion_name"].str).font(.body(13)).foregroundStyle(p.slate.color).lineLimit(1)
                        Meter(value: n.progress, height: 4).frame(width: 90)
                    }
                    .padding(.horizontal, 18).frame(height: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(depth: 0.97))
                .glassEffect(.regular.tint(p.hex.color(0.12)).interactive(), in: .capsule)
                .help(model.t("match.resume"))
            }
        }
    }
}

/// The break at the bottom of the window while its screen is hidden: a petal and the time left
/// (or Done), or "Break ready" for a break not started yet. A click opens it again.
struct RecallPill: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            if let r = model.recall {
                let left = r.started.map { Double(r.minutes * 60) - ctx.date.timeIntervalSince($0) }
                let over = (left ?? 1) <= 0
                // A running break's music can be muted or turned down here (BreakSoundControl).
                let running = (left ?? 0) > 0
                HStack(spacing: 0) {
                    Button { model.recallOpen = true } label: {
                        HStack(spacing: 10) {
                            PetalShape().fill(Color(red: 1, green: 0.76, blue: 0.85).opacity(over ? 1 : 0.85))
                                .frame(width: 12, height: 15).rotationEffect(.degrees(-24))
                            if let left {
                                Text(left > 0 ? Fmt.clock(left) : model.t("recall.ready")).font(.body(15, .semibold)).monospacedDigit()
                                    .foregroundStyle(over ? p.goldHi.color : p.ivory.color)
                                Text(model.breakTitle(r)).font(.body(13)).foregroundStyle(p.slate.color)
                            } else {
                                Text(model.t("recall.menu_ready")).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                                Text(model.t("recall.minutes", ["min": r.minutes])).font(.body(13)).foregroundStyle(p.slate.color)
                            }
                        }
                        .padding(.leading, 18).padding(.trailing, running ? 10 : 18).frame(height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle(depth: 0.97))
                    if running { BreakSoundControl(width: 80).padding(.trailing, 14) }
                }
                .glassEffect(.regular.tint(Color(red: 1, green: 0.7, blue: 0.82).opacity(0.10)).interactive(), in: .capsule)
            }
        }
    }
}

/// The running match's pill, or the break's, at the bottom of the window. It is centred on the
/// whole window, on the same line as the toasts above it (ToastStack): in the page column it sat
/// half a sidebar to the right of them, which looked off.
struct BottomPill: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let match = model.state["active_match"].on && !model.arenaOpen
        let rest = !match && model.recall != nil && !model.recallOpen
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if match {
                TimerPill().transition(.move(edge: .bottom).combined(with: .opacity))
            } else if rest {
                RecallPill().transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(match || rest)
    }
}

// MARK: - Toasts

struct ToastStack: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(spacing: 8) {
            Spacer()
            ForEach(model.toasts) { t in
                HStack(spacing: 10) {
                    Image(systemName: t.error ? "exclamationmark.triangle" : "checkmark")
                        .foregroundStyle(t.error ? p.amber.color : p.gold.color)
                    Text(t.text).font(.body(13.5)).foregroundStyle(p.ivory.color).lineLimit(3)
                    if let label = t.actionLabel {
                        Button(label) { Task { await model.runToastAction(t) } }.arenaButton(.ghost, .sm)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 11)
                .glassEffect(.regular.tint(t.error ? p.amber.color(0.12) : p.toastBg.color(0.4)), in: .capsule)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 80)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(!model.toasts.isEmpty)
    }
}
