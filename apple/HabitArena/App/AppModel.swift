// The interface's store (plan section 5, "How one click flows"): a button calls an intent here,
// the intent sends the command to the Engine actor, and the new state comes back and redraws
// only what changed. The engine is the same ArenaCore that passed parity with Python.

import AppKit
import ArenaCore
import ArenaSound
import Observation
import SwiftUI

// MARK: - Where the data lives

/// How the app was started. Default: your real data, read-only until the switch (shadow mode).
struct LaunchOptions {
    var sandbox: URL?          // --sandbox DIR: a private data folder where writes are allowed
    var demo = false           // --demo: the dev data folder, seeded with the demo contract case
    var repo: URL?             // --repo ROOT: rules, words and seasons from a checkout
    var now: Instant?          // --now ISO: a fixed clock (dev, snapshots)
    var tz: TimeZone?          // --tz NAME
    var snapshots: URL?        // --snapshots DIR: draw every page to PNG, then quit
    var selftest: URL?         // --selftest DIR: check the real window on the demo data (SelfTest.swift)
    var only: String?          // --only break: with --snapshots, only the break scenes (./build.sh breakshots)

    static func parse(_ args: [String] = CommandLine.arguments) -> LaunchOptions {
        var o = LaunchOptions()
        var i = 1
        func next() -> String? { i += 1; return i < args.count ? args[i] : nil }
        while i < args.count {
            switch args[i] {
            case "--sandbox": o.sandbox = next().map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) }
            case "--demo": o.demo = true
            case "--repo": o.repo = next().map { URL(fileURLWithPath: $0, isDirectory: true) }
            case "--now": if let n = next(), case let .aware(t)? = Timestamps.parse(n) { o.now = t }
            case "--tz": o.tz = next().flatMap(TimeZone.init(identifier:))
            case "--snapshots": o.snapshots = next().map { URL(fileURLWithPath: $0, isDirectory: true) }
            case "--selftest": o.selftest = next().map { URL(fileURLWithPath: $0, isDirectory: true) }
            case "--only": o.only = next()
            default: break
            }
            i += 1
        }
        return o
    }

    var resources: ArenaResources {
        if let repo { return .repo(repo) }
        let r = Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")
        return ArenaResources(rules: r.appendingPathComponent("rules.json"), words: r.appendingPathComponent("en.json"),
                              content: r.appendingPathComponent("content", isDirectory: true))
    }

    /// The dev data folder: writes are tested here, never in your real data (plan P8).
    static var devFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/HabitArena-Dev", isDirectory: true)
    }
}

enum DataMode: Equatable {
    case real            // your data; read-only until events/.writer says swift
    case dev(URL)        // a private folder where the Swift app is the writer
}

// MARK: - The engine actor

/// The one place that touches the engine, so writes and rebuilds happen one at a time.
actor Engine {
    private let arena: Arena

    init(folders: Folders, resources: ArenaResources, clock: EngineClock?, readOnly: Bool) throws {
        arena = try Arena(folders: folders, resources: resources, clock: clock, device: "mac", readOnly: readOnly)
    }

    var canWrite: Bool { arena.canWrite }
    func claimWriterLockIfNew() -> Bool { (try? arena.claimWriterLockIfNew()) ?? false }
    var words: Words { arena.words }
    var rules: JSON { arena.rules.json }
    var eventsFolder: URL { arena.folders.events }
    var folders: Folders { arena.folders }

    func setHooks(_ h: ArenaHooks) { arena.hooks = h }
    func setDetectedBackup(_ j: JSON) { arena.detectedBackup = j }

    func state() throws -> JSON { try arena.currentAppState() }
    func perform(_ path: String, _ body: JSON) -> (status: Int, body: JSON) { arena.performResponse(path, body) }
    func seasonChange() throws -> JSON { try arena.checkAndApplySeasonTransition() }

    func shop() throws -> JSON { try arena.shop() }
    func stats(_ period: String, _ champion: String?) throws -> JSON { try arena.statsSummary(period: period, championID: champion) }
    func recap() throws -> JSON { try arena.weeklyRecap() }
    func schedule(_ week: String?) throws -> JSON { try arena.schedule(week) }
    func wellbeing(_ week: String?) throws -> JSON { try arena.wellbeing(week) }
    func deadlinePlan(rest: [String] = [], due: [String: String] = [:]) throws -> JSON { try arena.deadlinePlan(rest: rest, due: due) }
    func profile(_ id: String) throws -> JSON { try arena.championProfile(id) ?? .null }
    func seasonHistory() throws -> JSON { try arena.seasonHistory() }
    func unlocks() throws -> JSON { try arena.unlocksStatus() }
    func codex() throws -> JSON { ["chapters": .array(arena.codexChapters()), "changelog": .array(try arena.changelog())] }
    func campaign() throws -> JSON { try arena.campaign(arena.campaignToday) }
    func seasonRecap(_ season: Int, _ year: Int) throws -> JSON { try arena.seasonRecapView(season, year) }
    func yearWrapped(_ year: Int) throws -> JSON { try arena.yearWrappedView(year) }
    func summary() throws -> JSON { try arena.summaryJSON() }
    // The All-Being Insider (Insider.swift, InsiderLog.swift).
    func insiderFacts() throws -> JSON { try arena.insiderFacts() }
    func insiderReadings() throws -> JSON { try arena.insiderReadings() }
    func bigIdeas() throws -> JSON { try arena.bigIdeas() }

    // iCloud and backups (core/sync.py, core/backup.py): they write only when this app is the writer.
    func setExportsSummary(_ on: Bool) { arena.exportsSummary = on }
    func pullIfChanged() -> Bool { arena.pullIfChanged() != nil }
    func pushOwnLog() -> Bool { arena.pushOwnLog() }
    func syncStatus() -> JSON { (try? arena.syncStatus()) ?? .null }
    func backups() -> JSON { arena.listBackups() }
    func ensureBackup() { arena.ensureBackup() }
    func importPythonSnapshots() -> Int { (try? arena.importPythonSnapshots()) ?? 0 }
    func trelloCredentials() -> (key: String, token: String, list: String) { (try? arena.trelloCredentials()) ?? ("", "", "") }
    func capturePreview(_ text: String, _ champions: [JSON]) -> JSON { arena.parseQuickCapture(text, champions) }

    /// A cheap fingerprint of the event files: sizes and times. A change means new events
    /// (the iPhone, or Python while the Swift app is in shadow mode).
    func logSignature() -> String {
        let fm = FileManager.default
        let dir = arena.folders.events
        let names = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".jsonl") || $0 == ".writer" }.sorted()
        return names.map { n -> String in
            let a = try? fm.attributesOfItem(atPath: dir.appendingPathComponent(n).path)
            let size = (a?[.size] as? NSNumber)?.intValue ?? 0
            let t = (a?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(n):\(size):\(Int(t * 1000))"
        }.joined(separator: "|")
    }
}

// MARK: - Pages and layers

enum Page: String, CaseIterable, Identifiable {
    case today, champions, deadlines, schedule, stats, season, rewards, codex, insider, settings
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .today: "checkmark.rectangle.stack"
        case .champions: "shield.lefthalf.filled"
        case .deadlines: "hourglass"
        case .schedule: "calendar"
        case .stats: "chart.bar.xaxis"
        case .season: "crown"
        case .rewards: "flame"
        case .codex: "book.closed"
        case .insider: "eye"
        case .settings: "gearshape"
        }
    }
}

enum Sheet: Identifiable, Equatable {
    case outcome(fromTimer: Bool)
    case quest(id: String?, champion: String?)
    case champion(id: String?)
    case deadline(id: String?)
    case node(champion: String, branch: String)
    case busy(date: String)
    case wish(id: String?)
    case checkup
    case log
    case confirm(title: String, body: String, confirm: String, token: Int)
    case propose(chapter: String)
    case claim(wish: JSON)
    case chapter(key: String, n: Int)
    case legend(id: String)
    case pauseCheck

    var id: String {
        switch self {
        case .outcome: "outcome"
        case let .quest(id, _): "quest-\(id ?? "new")"
        case let .champion(id): "champion-\(id ?? "new")"
        case let .deadline(id): "deadline-\(id ?? "new")"
        case let .node(c, b): "node-\(c)-\(b)"
        case let .busy(d): "busy-\(d)"
        case let .wish(id): "wish-\(id ?? "new")"
        case .checkup: "checkup"
        case .log: "log"
        case let .confirm(_, _, _, token): "confirm-\(token)"
        case let .propose(c): "propose-\(c)"
        case let .claim(w): "claim-\(w["id"].str)"
        case let .chapter(k, n): "chapter-\(k)-\(n)"
        case let .legend(id): "legend-\(id)"
        case .pauseCheck: "pause-check"
        }
    }
}

/// Full-window moments above the page (overlays.js): season stories, a claimed reward, a built
/// project, the season opening.
enum Layer: Equatable {
    case story(kind: String, title: String, cards: [JSON], index: Int)
    case claimWon(wish: JSON, before: Int, after: Int, actionID: String?)
    case built(project: JSON, region: JSON, actionID: String?)
    case reveal(pages: [JSON], index: Int)
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var error = false
    var actionLabel: String? = nil
    var actionToken: String? = nil   // what the action does: "undo:<id>", "redo:<id>"
}

/// A running Recall break lives in the app, not in a sheet: it keeps going when hidden.
struct Recall: Equatable, Codable {
    var kind: String          // "recall", "long", or "free" (taken any time: no points, nothing logged)
    var minutes: Int
    var started: Date?
    /// When the match that earned it ended. A break never started is dropped after
    /// rules match.break_ready_hours, so "Break ready" does not stay in the menu bar for days.
    var created: Date? = nil
    /// The theme it shows (ArenaSound BreakTheme), drawn when it starts (BreakThemes.next).
    var theme: String? = nil
    /// A long break: the matches in a row that earned it, counted when its match ended.
    var inRow: Int? = nil
}

// MARK: - The store

@MainActor
@Observable
final class AppModel {
    // Engine and data
    private(set) var engine: Engine?
    private(set) var mode: DataMode = .real
    private(set) var canWrite = false
    private(set) var loadError: String?
    private(set) var folders: Folders?
    var options = LaunchOptions.parse()

    // What the screens show
    private(set) var state: JSON = .null
    private(set) var stateAt = Date()
    private(set) var words = Words(json: [:])
    private(set) var rules: JSON = .null
    var palette: Palette = .base
    /// The campaign season's look (SeasonLook.swift); nil keeps today's look.
    var seasonLook: SeasonLook? = nil

    // Navigation and layers
    var page: Page = .today { didSet { if page != oldValue { Sound.play(.page) } } }
    var profileID: String? = nil
    var sheet: Sheet? = nil {
        didSet {
            if (sheet == nil) != (oldValue == nil) { Sound.play(sheet == nil ? .sheetClose : .sheetOpen) }
        }
    }
    var arenaOpen = false
    /// The match just accepted, until the engine has written its start: the match screen opens
    /// at once on it (November 30, 2026). The write can wait in line behind a page's own reads.
    var pendingMatch: JSON? = nil
    @ObservationIgnored var pendingAt = Date()
    /// The sidebar with the pages. It always opens shown; the top bar's sidebar button and
    /// View > Hide Sidebar (Control-Command-S) hide and show it.
    var sidebarShown = true
    var matchFound: MatchFound? = nil   // the Match found moment before a match starts
    var victory: JSON? = nil
    var victoryActionID: String? = nil
    var layer: Layer? = nil
    var recall: Recall? = nil { didSet { saveRecall(); syncBreakWindow() } }
    var recallOpen = false { didSet { if recallOpen != oldValue { syncBreakWindow(); if !recallOpen { expireStaleBreak() } } } }
    var captureOpen = false
    var toasts: [Toast] = []
    var showAllQuests = false
    var unlocks: JSON = .null

    // Page data loaded on demand (the web app's route loaders)
    var pageData: [String: JSON] = [:]

    private var confirmActions: [Int: () async -> Void] = [:]
    private var confirmCounter = 0
    private var lastSignature = ""
    private var timers: [Timer] = []

    init() {
        if let d = UserDefaults.standard.data(forKey: stateKey("recall")), let r = try? JSONDecoder().decode(Recall.self, from: d) { recall = r }
    }

    // MARK: Start

    func boot() async {
        let o = options
        Notifier.muted = o.snapshots != nil || o.selftest != nil
        SoundPlayer.shared.prefix = stateKey("")
        Seen.prefix = stateKey("")
        Notifier.prefix = stateKey("")
        SoundPlayer.shared.muted = o.snapshots != nil || o.selftest != nil
        SoundPlayer.shared.warmUp()
        BreakAmbience.load(self)
        // Snapshots always draw the demo case in a throwaway folder, never your data.
        if o.snapshots != nil {
            var so = o
            let dir = Snapshots.prepare(&so)
            options = so
            await open(.dev(dir))
            return
        }
        if let s = o.sandbox { await open(.dev(s)) }
        else if o.demo { await open(.dev(LaunchOptions.devFolder)) }
        else { await open(.real) }
        startTimers()
    }

    /// Open the engine on a data folder. The real folder is read-only unless the writer lock
    /// names the Swift app (decision 14); a dev folder is always writable.
    func open(_ m: DataMode) async {
        BootTrace.note("open \(m == .real ? "real" : "dev")")
        let o = options
        let folders: Folders
        switch m {
        case .real: folders = Folders.real(projectRoot: nil)
        case let .dev(url):
            folders = Folders.sandbox(home: url)
            seedDevFolder(folders)
        }
        let rulesFile = (try? Rules.load(from: o.resources.rules))
        let clock = EngineClock(timeZone: o.tz ?? .current, fixedNow: o.now, dayStartHour: rulesFile?.dayStartHour ?? 4)
        do {
            let e = try Engine(folders: folders, resources: o.resources, clock: clock, readOnly: false)
            BootTrace.note("engine ready")
            engine = e
            mode = m
            DemoLook.apply()   // the demo copy's Dock icon carries a DEMO band
            words = await e.words
            rules = await e.rules
            // A new Mac (no events, no lock file yet): this app becomes the writer, so the first launch can log.
            if m == .real, await e.claimWriterLockIfNew() { BootTrace.note("new install: this app writes") }
            canWrite = await e.canWrite
            self.folders = await e.folders
            // Focus and the Time Machine check touch the Mac, so a dev folder never runs them.
            await e.setHooks(SystemHooks.engineHooks(dev: m != .real))
            await e.setDetectedBackup(SystemHooks.detectedBackup())
            loadError = nil
            await e.setExportsSummary(true)   // summary.json follows each change, as in Python's app
            // Switch day: the first time this app writes your data, Python's frozen recaps come in once.
            if m == .real && canWrite { _ = await e.importPythonSnapshots() }
            if canWrite { _ = try? await e.seasonChange() }   // once per season, like Python at launch
            await housekeeping()
            await refresh(force: true)
            BootTrace.note("state: \(state["champions"].list.count) champions")
            await loadUnlocks()
            if m == .real {
                Task { [weak self] in
                    let b = await SystemHooks.latestBackup()
                    await e.setDetectedBackup(b)
                    await self?.refresh(force: true)
                }
            }
        } catch {
            loadError = "\(error)"
        }
    }

    /// The dev folder starts as a copy of the demo contract case (when the repo is known).
    /// When the demo gets new examples (case.json "demo_version", 2 since the rank revamp), a dev
    /// folder made from an older demo moves its events and database aside (before-demo-N) and
    /// starts from the new demo. Nothing is deleted, and your real data is never here.
    private func seedDevFolder(_ f: Folders) {
        let fm = FileManager.default
        try? fm.createDirectory(at: f.events, withIntermediateDirectories: true)
        guard let repo = options.repo else { return }
        let demo = repo.appendingPathComponent("contract/cases/demo-three-months")
        let caseText = (try? String(contentsOf: demo.appendingPathComponent("case.json"), encoding: .utf8)) ?? ""
        let want = (try? JSON.parse(caseText))?["demo_version"].int ?? 1
        let root = f.events.deletingLastPathComponent()
        let marker = root.appendingPathComponent(".demo-version")
        let have = Int(((try? String(contentsOf: marker, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 1
        let existing = ((try? fm.contentsOfDirectory(atPath: f.events.path)) ?? []).filter { $0.hasSuffix(".jsonl") }
        if !existing.isEmpty {
            guard have < want else { return }
            var aside = root.appendingPathComponent("before-demo-\(want)", isDirectory: true)
            var n = 2
            while fm.fileExists(atPath: aside.path) { aside = root.appendingPathComponent("before-demo-\(want)-\(n)", isDirectory: true); n += 1 }
            try? fm.createDirectory(at: aside, withIntermediateDirectories: true)
            for dir in [f.events, f.data] where fm.fileExists(atPath: dir.path) {
                try? fm.moveItem(at: dir, to: aside.appendingPathComponent(dir.lastPathComponent))
            }
            try? fm.createDirectory(at: f.events, withIntermediateDirectories: true)
        }
        let src = demo.appendingPathComponent("events")
        for n in (try? fm.contentsOfDirectory(atPath: src.path)) ?? [] where n.hasSuffix(".jsonl") {
            try? fm.copyItem(at: src.appendingPathComponent(n), to: f.events.appendingPathComponent(n))
        }
        try? "\(want)\n".write(to: marker, atomically: true, encoding: .utf8)
    }

    func refresh(force: Bool = false) async {
        guard let e = engine else { return }
        // The iPhone's file changes in iCloud, not in the event folder: look there first.
        if await e.canWrite { _ = await e.pullIfChanged() }
        let sig = await e.logSignature()
        if !force && sig == lastSignature { return }
        lastSignature = sig
        let wasWriter = canWrite
        canWrite = await e.canWrite
        if !wasWriter && canWrite && mode == .real {
            // The writer lock just named this app (switch day): the same steps as opening.
            _ = await e.importPythonSnapshots()
            await housekeeping()
        }
        do {
            // A write (post) can land while this read waits for the engine: its state is newer,
            // and this one may not have it (a quest done would come back, the arena would close
            // right after its match started). Then this read is dropped; the write's stands.
            let before = applied
            let s = try await e.state()
            if applied == before { apply(s) }
            await maybeReveal()
        } catch {
            toast("\(error)", error: true)
        }
        await reloadWellbeing()
    }

    /// Opens the main window from code (set by the app's menu commands, which always exist).
    @ObservationIgnored var openMainWindow: (() -> Void)?
    /// The Still Pool's keys while it is open (StillPoolView.keys); Shell asks it first. True: used.
    @ObservationIgnored var poolKeys: ((KeyPress) -> Bool)? = nil
    /// The thing whose card is open in the Still Pool (for the self-test).
    @ObservationIgnored var poolOpen: String? = nil
    /// The last step of a prayer in the Still Pool, in a few words (for the self-test, when one fails).
    @ObservationIgnored var poolStep = "none"
    /// Asks for a reading as the card's held "Pray again" does: past the once-a-day rule (for the self-test).
    @ObservationIgnored var poolPrayAgain: (() -> Void)? = nil
    /// When the Still Pool's last reading came (this run of the app): a new prayer waits `insider.pray_cooldown_seconds` after it.
    @ObservationIgnored var poolAnsweredAt: Date? = nil
    /// Where a thing of the Still Pool is in the window, by its id or its kind (for the self-test).
    @ObservationIgnored var poolSpot: ((String) -> CGPoint?)? = nil

    // MARK: Wellbeing (Planning/Wellbeing.swift; the views are in Pages/WellbeingViews.swift)

    /// This week's wellbeing check, and the one calm note it gives today (nil: none).
    var wellbeing: JSON = .null
    var calmNote: JSON?
    private var wellbeingKey = ""
    private var wellbeingAt = Date.distantPast

    /// Reloads the check when something happened (new events), the day changed, or after
    /// 15 minutes; otherwise only picks the note again.
    func reloadWellbeing(force: Bool = false) async {
        guard let e = engine else { return }
        let key = "\(lastSignature)|\(today)"
        if force || key != wellbeingKey || Date().timeIntervalSince(wellbeingAt) > 900 {
            if let w = try? await e.wellbeing(nil) {
                wellbeing = w
                wellbeingKey = key
                wellbeingAt = Date()
            }
        }
        pickCalmNote()
    }

    /// At most one calm note a day: the first step that needs care. The day's note stays the
    /// same all day (or goes once it is resolved); Not today sets it aside until tomorrow, and a
    /// note set aside does not come back that week unless it gets worse. A note that repeats a
    /// Today notice (the rest day, tonight's short night) is skipped.
    func pickCalmNote() {
        let d = UserDefaults.standard
        guard wellbeing["week_start"].on, d.string(forKey: stateKey("calm.day")) != today else { calmNote = nil; return }
        let week = wellbeing["week_start"].str
        let seen = Set((d.array(forKey: stateKey("calm.seen")) as? [String]) ?? [])
        let sc = state["schedule"]
        let tomorrow = Fmt.addDays(today, 1)
        let picked = d.string(forKey: stateKey("calm.pick")) ?? ""
        let todays = picked.hasPrefix(today + "|") ? String(picked.dropFirst(today.count + 1)) : nil
        let note = wellbeing["suggestions"].list.first { s in
            let code = s["code"].str
            if s["level"].i < 1 || seen.contains("\(week)|\(code)|\(s["level"].i)") { return false }
            if let todays, code != todays { return false }
            if code == "no_rest" && (sc["today_rest"].on || sc.at("health.this_week.rest_plan.best").str == today) { return false }
            if code == "short_night_ahead" && sc.at("today.short_after").on && s["vars"]["date"].str == tomorrow { return false }
            return true
        }
        if let note, todays == nil { d.set("\(today)|\(note["code"].str)", forKey: stateKey("calm.pick")) }
        if calmNote != note { withAnimation(.easeOut(duration: 0.25)) { calmNote = note } }
    }

    func dismissCalmNote() {
        let d = UserDefaults.standard
        if let n = calmNote {
            let week = wellbeing["week_start"].str
            var seen = ((d.array(forKey: stateKey("calm.seen")) as? [String]) ?? []).filter { $0.hasPrefix(week + "|") }
            seen.append("\(week)|\(n["code"].str)|\(n["level"].i)")
            d.set(seen, forKey: stateKey("calm.seen"))
        }
        d.set(today, forKey: stateKey("calm.day"))
        withAnimation(.easeOut(duration: 0.25)) { calmNote = nil }
    }

    /// maybeReveal() in main.js: the season opening plays once, on its own, when a new
    /// campaign season has begun (never while drawing snapshots).
    func maybeReveal() async {
        // Never over a match, a break or Match Found: the reveal waits for the next refresh.
        guard revealQuiet, revealDue(state["campaign"]), let e = engine else { return }
        guard let c = try? await e.campaign() else { return }
        pageData["campaign"] = c
        let pages = revealPages(c)
        // Again after the wait: a match or a break can have started in it.
        if !pages.isEmpty, revealQuiet { layer = .reveal(pages: pages, index: 0) }
    }

    /// Nothing on the screen that the season opening would cover.
    private var revealQuiet: Bool {
        options.snapshots == nil && layer == nil && sheet == nil && victory == nil && matchFound == nil
            && !state["active_match"].on && breakSecondsLeft() == nil && !(recallOpen && recall != nil)
    }

    /// How many states have been applied (refresh drops a read that a write overtook).
    @ObservationIgnored private var applied = 0

    private func apply(_ s: JSON) {
        guard s["champions"].array != nil else { return }
        applied += 1
        state = s
        stateAt = Date()
        // The season's look before its colors: the frames take their corners when made, and the
        // palette change draws them all again. Set only when it changes (a refresh every 2 s).
        let look = SeasonLook(state: s)
        if look != seasonLook {
            FrameGeometry.current = look?.frame ?? .tower
            seasonLook = look
        }
        palette = Self.palette(for: s)
        SoundPlayer.shared.inMatch = s["active_match"].on && !s["active_match"]["paused"].on
        if !s["active_match"].on && arenaOpen && pendingMatch == nil { arenaOpen = false }
    }

    static func palette(for s: JSON) -> Palette {
        let cur = s.at("campaign.current")
        if cur.on, let colors = cur.at("theme.colors").object {
            var map: [String: String] = [:]
            for (k, v) in colors.pairs { if let str = v.string { map[k] = str } }
            return Palette.campaign(map, mode: cur.at("theme.mode").stringValue)
        }
        return Palette.season(s.at("season.theme").stringValue)
    }

    private func startTimers() {
        // New events (the iPhone, or Python in shadow mode) show up within seconds.
        timers.append(Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        })
        // The day can change with no new event (04:00): a full refresh now and then.
        timers.append(Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refresh(force: true)
                self?.checkLongPause()
                self?.expireStaleBreak()
            }
        })
        // The match cues: one minute left, and time's up (docs/SOUND.md; a match is silent otherwise).
        timers.append(Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkMatchCues() }
        })
        // Every 10 minutes: a backup when one is due. ensureBackup() itself waits for
        // backup.every_minutes and for a change in the event log, so most checks do nothing.
        timers.append(Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.housekeeping() }
        })
    }

    /// Which cues this match has had ("<match id>|last", "<match id>|end"), so each plays once.
    private var cuesPlayed: Set<String> = []

    /// Once a second: one minute left, and the planned time is over. Paused time does not count.
    func checkMatchCues() {
        let m = state["active_match"]
        guard m.on, !m["paused"].on, let n = matchNumbers() else { return }
        let id = m["id"].str
        // Only a fresh crossing plays (not a match that was already over when the app opened).
        if n.total >= 180, n.left <= 60, n.left > 54, cuesPlayed.insert("\(id)|last").inserted { Sound.play(.lastMinute) }
        if n.left <= 0, n.elapsed - n.total < 6, cuesPlayed.insert("\(id)|end").inserted { Sound.play(.timesUp) }
    }

    /// The words of the last command that failed (for a Shortcuts action to say).
    var lastError: String?

    /// A Shortcuts action can arrive while the app is still opening its data.
    func waitUntilReady() async {
        for _ in 0..<50 where engine == nil { try? await Task.sleep(for: .milliseconds(200)) }
    }

    func trelloCredentials() async -> (key: String, token: String, list: String) {
        await engine?.trelloCredentials() ?? ("", "", "")
    }

    /// A backup when one is due (core/backup.py ensure_backup). Only the writer backs up; the other app does it otherwise.
    func housekeeping() async {
        guard let e = engine, await e.canWrite else { return }
        await e.ensureBackup()
    }

    private func loadUnlocks() async {
        unlocks = (try? await engine?.unlocks()) ?? .null
    }

    // MARK: Words

    func t(_ key: String, _ vars: [String: Any] = [:]) -> String {
        var v: [String: String] = [:]
        for (k, x) in vars {
            switch x {
            case let s as String: v[k] = s
            case let i as Int: v[k] = String(i)
            case let d as Double: v[k] = jsNumber(d)
            case let j as JSON: v[k] = j.str
            default: v[k] = "\(x)"
            }
        }
        // One of a count: the key's "_one" form when it has one ("1 day", not "1 days").
        if v["n"] == "1", words.value(key + "_one").string != nil { return words.t(key + "_one", v) }
        return words.t(key, v)
    }
    /// A word that may be missing: nil instead of the key.
    func tOpt(_ key: String, _ vars: [String: Any] = [:]) -> String? {
        let s = t(key, vars)
        return s == key ? nil : s
    }

    // MARK: Commands

    /// Writes that are never meant twice in a row: a quest done, a care action, a capture, a
    /// match start or finish. The same one (path and body) again within a second, or while the
    /// first is still running, is a double click or Return pressed twice: it is dropped
    /// (docs/ERROR_PATTERNS.md, "one rule, many doors"). The engine wrote both before: a
    /// quest done twice made two log lines, an earned break's Done gave its points twice.
    static let oneShotWrites: Set<String> = [
        "/api/tasks", "/api/tasks/complete", "/api/tasks/main", "/api/tasks/archive", "/api/care/log", "/api/care/rest-day",
        "/api/quick-capture", "/api/matches/start", "/api/matches/finish", "/api/matches/cancel", "/api/deadlines",
        "/api/deadlines/complete", "/api/champions", "/api/nodes/create", "/api/checkup/submit", "/api/clash/start",
        "/api/clash/finish", "/api/shop/claim", "/api/shutdown", "/api/codex/propose",
    ]
    @ObservationIgnored private var oneShotSent: [String: Date] = [:]
    @ObservationIgnored private var oneShotRunning: Set<String> = []

    /// POST a command. Errors become a toast; the new state redraws everything.
    @discardableResult
    func post(_ path: String, _ body: JSON = [:], quiet: Bool = false) async -> JSON? {
        guard let e = engine else { return nil }
        guard canWrite || path == "/api/schedule/preview" else {
            toast(t("mac.shadow_tip"), error: true)
            return nil
        }
        var oneShot: String?
        if Self.oneShotWrites.contains(path) {
            let key = path + " " + body.dumps(sortKeys: true)
            let now = Date()
            // Dropped quietly; a Shortcuts action that asked says why (lastError).
            if oneShotRunning.contains(key) { lastError = t("errors.same_write"); return nil }
            if let at = oneShotSent[key], now.timeIntervalSince(at) < 1 { lastError = t("errors.same_write"); return nil }
            oneShotSent = oneShotSent.filter { now.timeIntervalSince($0.value) < 1 }
            oneShotSent[key] = now
            oneShotRunning.insert(key)
            oneShot = key
        }
        defer { if let oneShot { oneShotRunning.remove(oneShot) } }
        let res = await e.perform(path, body)
        if res.status != 200 || res.body["success"] == .bool(false) {
            lastError = errorText(res.body)
            if !quiet { toast(errorText(res.body), error: true); Sound.play(.error) }
            return nil
        }
        if res.body["state"].on { apply(res.body["state"]) }
        if let cue = SoundMap.after(path, body, res.body) { Sound.play(cue) }
        // The iPhone reads this Mac's file in iCloud: send it now, not at the next sync.
        if mode == .real { Task { _ = await e.pushOwnLog() } }
        lastSignature = await e.logSignature()
        return res.body
    }

    func errorText(_ body: JSON) -> String {
        let code = body["code"].stringValue
        if !code.isEmpty, let local = tOpt("errors.\(code)") { return local }
        return body["error"].string ?? t("common.error")
    }

    /// The web app's toast; a logging click offers Undo for a few seconds.
    func toast(_ text: String, error: Bool = false, undo actionID: String? = nil, redo redoID: String? = nil) {
        var tst = Toast(text: text, error: error)
        if let a = actionID { tst.actionLabel = t("common.undo"); tst.actionToken = "undo:\(a)" }
        if let r = redoID { tst.actionLabel = t("common.redo"); tst.actionToken = "redo:\(r)" }
        push(tst, life: (actionID != nil || redoID != nil) ? 7 : (error ? 5 : 3.8))
    }

    private func push(_ tst: Toast, life: Double) {
        withAnimation(.spring(duration: 0.38, bounce: 0.3)) { toasts.append(tst) }
        let id = tst.id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(life))
            withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { self.toasts.removeAll { $0.id == id } }
        }
    }

    /// Leaving the Schedule with unsaved shifts: the draft stays, so say so and offer the way
    /// back (main.js onRoute).
    private func noteLeavingSchedule(to next: Page) {
        guard page == .schedule, next != .schedule, scheduleDraftCount > 0 else { return }
        let n = scheduleDraftCount
        var tst = Toast(text: n == 1 ? t("schedule.left_unsaved_one") : t("schedule.left_unsaved", ["n": n]))
        tst.actionLabel = t("schedule.back_to"); tst.actionToken = "page:\(Page.schedule.rawValue)"
        push(tst, life: 7)
    }

    func runToastAction(_ tst: Toast) async {
        toasts.removeAll { $0.id == tst.id }
        guard let token = tst.actionToken else { return }
        if token.hasPrefix("undo:") { await undo(String(token.dropFirst(5))) }
        if token.hasPrefix("redo:") { await redo(String(token.dropFirst(5))) }
        if token.hasPrefix("page:"), let p = Page(rawValue: String(token.dropFirst(5))) { show(p) }
    }

    func confirm(title: String, body: String, confirm: String, onYes: @escaping () async -> Void) {
        confirmCounter += 1
        confirmActions[confirmCounter] = onYes
        sheet = .confirm(title: title, body: body, confirm: confirm, token: confirmCounter)
    }
    func runConfirm(_ token: Int) async {
        let f = confirmActions.removeValue(forKey: token)
        sheet = nil
        await f?()
    }

    // MARK: Helpers the screens share

    var activeChampions: [JSON] { state["champions"].list.filter { !$0["is_vitality"].on && !$0["is_benched"].on } }
    func champion(_ id: String?) -> JSON? { id.flatMap { cid in state["champions"].list.first { $0["id"].str == cid } } }
    var today: String { state.at("now.logical_day").stringValue }

    /// The match clock: the state's elapsed time plus the time since the state was built.
    func matchNumbers(at date: Date = Date()) -> (m: JSON, total: Double, elapsed: Double, left: Double, progress: Double)? {
        let live = state["active_match"]
        // Until its start is written, the match just accepted (its clock runs from the Accept).
        let m = live.on ? live : (pendingMatch ?? .null)
        guard m.on else { return nil }
        let total = max(60, m["planned_minutes"].n * 60)
        // A paused match's clock stands still: paused time is never match time.
        let running = m["paused"].on ? 0 : date.timeIntervalSince(live.on ? stateAt : pendingAt)
        let elapsed = max(0, m["elapsed_seconds"].n + running)
        return (m, total, elapsed, max(0, total - elapsed), min(1, elapsed / total))
    }
    var minWinSeconds: Double { (rules.at("match.min_win_minutes").int ?? 10).asDouble * 60 }

    /// True while the running match is paused.
    var matchPaused: Bool { state["active_match"].on && state["active_match"]["paused"].on }

    /// How long the current pause has lasted, in seconds (0 while the match plays).
    func pauseSeconds(at date: Date = Date()) -> Double {
        let m = state["active_match"]
        guard m.on, m["paused"].on else { return 0 }
        return max(0, m["pause_seconds"].n + date.timeIntervalSince(stateAt))
    }

    // MARK: Intents: pause

    func togglePause() async {
        guard state["active_match"].on else { return }
        if matchPaused { await resumeMatch() } else { await pauseMatch() }
    }

    func pauseMatch() async {
        guard state["active_match"].on, !matchPaused else { return }
        if await post("/api/matches/pause") != nil {
            Notifier.matchEnded()   // no "time's up" while paused; resume plans it again
            toast(t("match.paused_toast"))
        }
    }

    func resumeMatch() async {
        guard matchPaused else { return }
        if await post("/api/matches/resume") != nil {
            Notifier.matchStarted(state, body: t("mac.notify_match_body"))
        }
    }

    /// The pause already asked about (its start time), so the question comes once per pause.
    private var pauseAskedFor: String?

    /// After a long pause (rules: match.pause_check_minutes), ask once: resume, finish with the
    /// time played so far, or cancel. Runs when the app comes to the front and once a minute.
    func checkLongPause() {
        let m = state["active_match"]
        guard m.on, m["paused"].on, sheet == nil, victory == nil, matchFound == nil, layer == nil else { return }
        let limit = Double(rules.at("match.pause_check_minutes").int ?? 30) * 60
        let key = m["paused_at"].str
        guard pauseSeconds() >= limit, pauseAskedFor != key else { return }
        pauseAskedFor = key
        sheet = .pauseCheck
    }

    // MARK: Intents: the match loop

    /// The hero's quest and Champion, or the first active Champion.
    func heroTarget() -> (champion: String?, task: String?) {
        let q = state["main_quest"].on ? state["main_quest"] : state["today_quests"].list.first { !$0["is_main_quest"].on }
        if let q, q.on { return (q["champion_id"].str, q["id"].str) }
        return (activeChampions.first?["id"].str, nil)
    }

    // MARK: A break and a match never overlap (asked for on November 25, 2026)

    /// Seconds left in the break that is running now, or nil when none runs. A break whose time
    /// is over is not running any more: it only waits for its Done.
    func breakSecondsLeft(now: Date = Date()) -> Double? {
        guard let r = recall, let s = r.started else { return nil }
        let left = Double(max(1, r.minutes) * 60) - now.timeIntervalSince(s)
        return left > 0 ? left : nil
    }

    /// While a break runs, no match starts: a calm note says how long the break has left (the
    /// break screen's Skip ends a break early, on purpose). True when it held the start.
    func holdForBreak() -> Bool {
        guard let left = breakSecondsLeft() else { return false }
        matchFound = nil
        toast(t("recall.no_match_now", ["min": max(1, Int((left / 60).rounded(.up)))]))
        return true
    }

    func startMatch(champion: String? = nil, task: String? = nil, deadline: String? = nil) {
        if state["active_match"].on || pendingMatch != nil { arenaOpen = true; return }
        if holdForBreak() { return }
        if activeChampions.isEmpty { sheet = .champion(id: nil); return }
        var c = champion, tk = task
        if c == nil { (c, tk) = heroTarget() }
        if let cc = self.champion(c), cc["is_vitality"].on { c = activeChampions.first?["id"].str }
        if self.champion(c) == nil { c = activeChampions.first?["id"].str }
        sheet = nil
        withAnimation(.spring(duration: 0.5, bounce: 0.2)) { matchFound = MatchFound(champion: c, task: tk, deadline: deadline) }
    }

    func beginMatch(champion: String, task: String?, deadline: String?, warmup: Bool, energy: String,
                    stretchGoal: String? = nil) async {
        // No match during a running break (every way in passes here or through startMatch).
        if holdForBreak() { return }
        // A second Accept while the first start is being written.
        if pendingMatch != nil { return }
        // An earned break whose time is over keeps its points: its Done comes first.
        if let r = recall, r.started != nil, AppModel.doneWrites(r) { await finishRecall() }
        // A new match ends a break that waits (offered, never started, or a free one that is
        // over), and the notice its end would have sent.
        if recall != nil { recall = nil; Notifier.recallEnded() }
        var body: JSON = ["champion_id": .string(champion), "task_id": JSON(task), "deadline_id": JSON(deadline),
                          "is_warmup": .bool(warmup), "energy": .string(energy)]
        // Rank revamp: a stretch goal set now counts the match 1.25x, hit or missed.
        if let g = stretchGoal?.trimmingCharacters(in: .whitespacesAndNewlines), !g.isEmpty, !warmup {
            body["stretch"] = true
            body["stretch_goal"] = .string(g)
        }
        // The match screen opens now, on the match as the engine will write it; the write follows.
        // It used to open only once the write was done, in line behind any page still loading its
        // data (Today loads none, so it came late from the other pages). A refused start closes it.
        let early = canWrite
        if early {
            pendingMatch = provisionalMatch(champion: champion, task: task, deadline: deadline, warmup: warmup,
                                            energy: energy, stretchGoal: body["stretch_goal"])
            pendingAt = Date()
            sheet = nil
            matchFound = nil
            withAnimation(.spring(duration: 0.5, bounce: 0.2)) { arenaOpen = true }
        }
        let started = await post("/api/matches/start", body) != nil
        pendingMatch = nil
        if started {
            sheet = nil
            matchFound = nil
            if !early { withAnimation(.spring(duration: 0.5, bounce: 0.2)) { arenaOpen = true } }
            Notifier.matchStarted(state, body: t("mac.notify_match_body"))
        } else if early {
            withAnimation(.easeOut(duration: 0.2)) { arenaOpen = false }
        }
    }

    /// The running match as the engine will show it once its start is written (active_match in
    /// State.swift), from what the window already knows. The match screen shows it for that moment.
    private func provisionalMatch(champion: String, task: String?, deadline: String?, warmup: Bool, energy: String,
                                  stretchGoal: JSON) -> JSON {
        let c = self.champion(champion) ?? .null
        let q = task.flatMap { id in state["open_tasks"].list.first { $0["id"].str == id } } ?? .null
        let d = deadline.flatMap { id in state["deadlines"].list.first { $0["id"].str == id } } ?? .null
        let minutes = warmup ? (rules.at("match.warmup_minutes").int ?? 10) : energyMinutes(c["default_duration"].int ?? 25, energy)
        let step = q["physical_action"].on ? q["physical_action"] : d["next_action"].on ? d["next_action"] : state["last_shutdown_note"]
        return ["id": "pending", "champion_id": .string(champion), "champion_name": c["name"], "champion_color": c["color"],
                "champion_icon": c["icon"], "task_id": JSON(task), "task_title": q["title"], "deadline_id": JSON(deadline),
                "deadline_title": d["title"], "next_action": step, "planned_minutes": .int(minutes), "elapsed_seconds": 0,
                "is_warmup": .bool(warmup), "stretch": .bool(stretchGoal.on), "stretch_goal": stretchGoal,
                "paused": false, "pause_seconds": 0]
    }

    /// A match started from the menu bar or the Dock menu: no Match Found screen and no window,
    /// so the app you are in keeps the keyboard. The energy was picked there (Low is the warm-up).
    func quickMatch(champion: String, energy: String) async {
        guard !state["active_match"].on, pendingMatch == nil else { return }
        var c = champion
        if let cc = self.champion(c), cc["is_vitality"].on, let first = activeChampions.first?["id"].string { c = first }
        await beginMatch(champion: c, task: nil, deadline: nil, warmup: energy == "low", energy: energy)
    }

    /// How long a match on this Champion runs at this energy, in minutes (Low is the warm-up).
    func matchMinutes(_ c: JSON, _ energy: String) -> Int {
        energy == "low" ? (rules.at("match.warmup_minutes").int ?? 10) : energyMinutes(c["default_duration"].int ?? 25, energy)
    }

    func endMatch() {
        guard let n = matchNumbers() else { return }
        if n.elapsed >= minWinSeconds { sheet = .outcome(fromTimer: false); return }
        confirm(title: t("match.end"), body: t("match.end_confirm"), confirm: t("match.end")) { [weak self] in
            guard let self else { return }
            if await self.post("/api/matches/cancel") != nil {
                self.arenaOpen = false
                Notifier.matchEnded()
                self.toast(self.t("match.ended"))
            }
        }
    }

    func finishMatch(outcome: String, note: String, blocker: String, complete: Bool, stretchHit: Bool? = nil) async {
        var body: JSON = ["outcome": .string(outcome), "note": .string(note), "complete_task": .bool(complete)]
        if outcome == "stuck" { body["blocker_note"] = .string(blocker) }
        if let stretchHit { body["stretch_result"] = .string(stretchHit ? "hit" : "missed") }
        guard let res = await post("/api/matches/finish", body) else { return }
        sheet = nil
        arenaOpen = false
        Notifier.matchEnded()
        victoryActionID = res["action"]["id"].string
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { victory = res["victory"] }
        let v = res["victory"]
        // A win with 0 LP (a daily limit, bedtime) gets the calm no-points sound, not the fanfare.
        Sound.play(v["is_promoted"].on ? .rankUp : !v["is_win"].on ? .care : v["lp_earned"].i > 0 ? .win : .noPoints)
    }

    /// After the result: a win earns a break. `showBreak`: open its card in the window (the
    /// menu bar passes false and offers the break in the panel instead).
    func finishVictory(showBreak: Bool = true) {
        guard let v = victory else { return }
        victory = nil
        if v["is_win"].on {
            let long = v["suggest_long_break"].on
            recall = Recall(kind: long ? "long" : "recall", minutes: breakMinutes(long ? "long" : "recall"), started: nil, created: Date(),
                            inRow: long ? state["matches_in_row"].i : nil)
            if showBreak { recallOpen = true }
            Sound.play(.breakReady)
        }
    }

    func breakMinutes(_ kind: String) -> Int {
        kind == "long" ? (rules.at("match.long_break_minutes").int ?? 20) : (rules.at("match.recall_break_minutes").int ?? 5)
    }

    func startRecall() {
        guard var r = recall else { return }
        matchFound = nil   // a break and a match never overlap
        r.started = Date()
        if r.theme == nil { r.theme = BreakThemes.next(self).rawValue }
        recall = r
        Sound.play(.breakStart)
        Notifier.recallStarted(r, title: breakTitle(r), body: t("mac.notify_recall_body"))   // a long break's says Long break
    }

    func finishRecall() async {
        // No break, no Done (a second press of Done, or one queued behind the first, used to
        // log the break's care points again).
        guard recall != nil else { return }
        if recall?.kind == "free" {
            recall = nil
            recallOpen = false
            Notifier.recallEnded()
            toast(t("recall.free_finished"))
            return
        }
        // The break screen's Done is the one way a recall break counts (source "break", checkManualCare).
        guard let res = await post("/api/care/log", ["action_type": "recall_break_finished", "source": "break"]) else { return }
        recall = nil
        recallOpen = false
        Notifier.recallEnded()
        let cp = res["care_action"]["cp_awarded"].i
        toast(cp > 0 ? t("recall.finished", ["cp": cp]) : t("vitality.logged_zero"), undo: res["action"]["id"].string)
    }

    func skipRecall() { recall = nil; recallOpen = false; Notifier.recallEnded() }

    /// A break's name: Recall, Long break or Free break.
    func breakTitle(_ r: Recall) -> String {
        r.kind == "long" ? t("recall.long_title") : r.kind == "free" ? t("recall.free_title") : t("recall.title")
    }

    /// Whether a break's Done writes to the log (the care points): an earned break's does; a free
    /// break's does not, so it works in shadow mode too.
    static func doneWrites(_ r: Recall) -> Bool { r.kind != "free" }

    /// The free break's lengths (rules match.free_break_minutes).
    var freeBreakMinutes: [Int] {
        let m = rules.at("match.free_break_minutes").list.compactMap(\.int).filter { $0 > 0 }
        return m.isEmpty ? [5, 10, 15, 20] : m
    }

    /// A break taken any time (asked for on November 24, 2026): the full-screen scene and its
    /// sound for `minutes`, no points, nothing in the log. A break already running comes back to
    /// the screen, and so does an earned one that is over (its Done gives the points); an earned
    /// one waiting to start starts instead, so its points are not lost. A free break that is over
    /// gives way to the new one. Not during a match.
    func startFreeBreak(minutes: Int) {
        switch Self.freeBreakStep(recall, now: Date()) {
        case .reopen: recallOpen = true; return
        case .startEarned: startRecall(); recallOpen = true; return
        case .startNew: break
        }
        guard !state["active_match"].on else { toast(t("recall.free_after_match")); return }
        matchFound = nil
        let r = Recall(kind: "free", minutes: max(1, minutes), started: Date(), created: Date(), theme: BreakThemes.next(self).rawValue)
        recall = r
        recallOpen = true
        Sound.play(.breakStart)
        Notifier.recallStarted(r, title: t("recall.free_title"), body: t("mac.notify_free_body"))
    }

    /// What asking for a free break does, with break `r` at `now`.
    enum FreeBreakStep: Equatable { case startNew, startEarned, reopen }
    static func freeBreakStep(_ r: Recall?, now: Date) -> FreeBreakStep {
        guard let r else { return .startNew }
        guard let started = r.started else { return .startEarned }
        // A free break that is over earned nothing and is done: the new one takes its place.
        // (Mostly it is gone already: expireStaleBreak ends it once its screen is hidden.)
        if r.kind == "free", now.timeIntervalSince(started) >= Double(max(1, r.minutes) * 60) { return .startNew }
        return .reopen
    }

    /// A break that was offered but never started goes away after a while. A free break that is
    /// over and off the screen ends by itself (on hiding the screen, or within the minute): it
    /// earned nothing, and while it stayed, "Take a break" was missing from every menu until
    /// you pressed its Done.
    func expireStaleBreak(now: Date = Date()) {
        if let r = recall, r.kind == "free", r.started != nil, !recallOpen, Self.freeBreakStep(r, now: now) == .startNew {
            recall = nil
            Notifier.recallEnded()
            return
        }
        guard let r = recall, r.started == nil, let made = r.created else { return }
        let hours = Double(rules.at("match.break_ready_hours").int ?? 2)
        if now.timeIntervalSince(made) > hours * 3600, !recallOpen { recall = nil }
    }

    private func saveRecall() {
        if let r = recall, let d = try? JSONEncoder().encode(r) { UserDefaults.standard.set(d, forKey: stateKey("recall")) }
        else { UserDefaults.standard.removeObject(forKey: stateKey("recall")) }
    }

    /// The name a piece of the app's own state is saved under. The demo copy, sandboxes,
    /// snapshots and the self-test share your installed app's ID, so they share its saved
    /// settings: they keep theirs apart ("ha.dev."), and never touch your break or its lines.
    func stateKey(_ name: String) -> String {
        let dev = options.demo || options.sandbox != nil || options.snapshots != nil || options.selftest != nil
        return (dev ? "ha.dev." : "ha.") + name
    }

    /// The full-screen break (BreakScene.swift) shows while a started break is open. Never
    /// while drawing snapshots.
    private func syncBreakWindow() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let want = self.recallOpen && self.recall?.started != nil && self.options.snapshots == nil
            if want, !BreakWindow.isShown { BreakWindow.show(self) }
            if !want, BreakWindow.isShown { BreakWindow.hide() }
            // The music follows the break, not the screen: no started break, no music (Done,
            // Skip, a break let go or a new one offered, with the screen shown or hidden).
            if self.recall?.started == nil, BreakAmbience.state.playing { BreakAmbience.stop() }
        }
    }

    // MARK: Intents: quests, care, undo

    func completeQuest(_ id: String) async {
        if let r = await post("/api/tasks/complete", ["id": .string(id)]) {
            toast(t("quests.done"), undo: r["action"]["id"].string)
        }
    }
    func makeMain(_ id: String) async {
        if let r = await post("/api/tasks/main", ["id": .string(id)]) { toast(t("quests.main_set"), undo: r["action"]["id"].string) }
    }
    /// The care actions you log by hand, with their symbols (rules.json care_manual). The others
    /// count by themselves, so they have no button anywhere: Today, the menu bar, the Dock, Shortcuts.
    var careActions: [(String, String)] {
        rules.at("care_manual").list.map { ($0.str, CARE_SYMBOLS[$0.str] ?? "heart") }
    }

    func logCare(_ type: String) async {
        guard let r = await post("/api/care/log", ["action_type": .string(type)]) else { return }
        let cp = r["care_action"]["cp_awarded"].i
        toast(cp > 0 ? t("vitality.logged", ["cp": cp, "action": t("care_actions.\(type)")]) : t("vitality.logged_zero"), undo: r["action"]["id"].string)
    }
    func capture(_ text: String, champion: String? = nil) async -> Bool {
        var body: JSON = ["text": .string(text)]
        if let champion { body["champion_id"] = .string(champion) }
        guard let r = await post("/api/quick-capture", body) else { return false }
        let c = self.champion(r["task"]["champion_id"].str)
        toast(t("capture.added", ["name": c?["name"].str ?? ""]), undo: r["action"]["id"].string)
        return true
    }
    func undo(_ id: String? = nil) async {
        guard let r = await post("/api/actions/undo", id.map { ["action_id": .string($0)] } ?? [:]) else { return }
        let a = r["action"]
        toast(t("undo.undone", ["label": actionLabel(a)]), redo: a["id"].string)
        await reloadPageData()
    }
    func redo(_ id: String? = nil) async {
        guard let r = await post("/api/actions/redo", id.map { ["action_id": .string($0)] } ?? [:]) else { return }
        toast(t("undo.redone", ["label": actionLabel(r["action"])]))
        await reloadPageData()
    }

    /// "Workout or run logged", "Reading match: Shipped": actionLabel() in components.js.
    func actionLabel(_ a: JSON) -> String {
        guard a.on else { return "" }
        var v: [String: String] = [:]
        for (k, x) in a["vars"].objectValue.pairs { v[k] = x.str }
        let kind = a["kind"].stringValue
        if kind == "care" { v["what"] = t("care_actions.\(v["type"] ?? "recall_break_finished")") }
        if let o = v["outcome"], !o.isEmpty { v["outcome"] = t("outcomes.\(o)") }
        if let s = v["state"], !s.isEmpty { v["state"] = t("tree.\(s)") }
        if let d = v["date"], !d.isEmpty { v["date"] = Fmt.shortDate(d) }
        if kind.hasPrefix("schedule_"), let ty = v["type"], !ty.isEmpty { v["shift"] = ty == "unset" ? t("schedule.not_set") : t("schedule.types.\(ty)") }
        if let r = v["reason"], !r.isEmpty { v["reason"] = busyReason(r) }
        for k in ["title", "name", "champion"] where v[k] == nil { v[k] = "" }
        let key = kind == "schedule_week" && v["n"] == "1" ? "undo.labels.schedule_week_one" : "undo.labels.\(kind)"
        let label = words.t(key, v)
        return label == key ? t("undo.labels.other") : label
    }

    func busyReason(_ reason: String) -> String {
        if reason.isEmpty { return t("deadlines.busy_title") }
        return tOpt("deadlines.busy_reasons.\(reason)") ?? reason
    }

    // MARK: Page data

    func show(_ p: Page) {
        noteLeavingSchedule(to: p)
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { page = p; profileID = nil }
        Task { await reloadPageData() }
    }
    func showProfile(_ id: String) {
        noteLeavingSchedule(to: .champions)
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { page = .champions; profileID = id }
        Task { await reloadPageData() }
    }

    /// The web app's route loaders: data a page needs besides the state.
    func reloadPageData() async {
        guard let e = engine else { return }
        switch page {
        case .champions:
            if let id = profileID { pageData["profile"] = (try? await e.profile(id)) ?? .null }
        case .stats:
            let period = pageData["stats_period"]?.string ?? "season"
            pageData["stats"] = (try? await e.stats(period, pageData["stats_champion"]?.string)) ?? .null
        case .schedule:
            await loadSchedule()
        case .season:
            pageData["season_history"] = (try? await e.seasonHistory()) ?? .null
            pageData["campaign"] = (try? await e.campaign()) ?? .null
            pageData["shop"] = (try? await e.shop()) ?? .null
            await loadUnlocks()
        case .rewards:
            pageData["shop"] = (try? await e.shop()) ?? .null
        case .codex:
            pageData["codex"] = (try? await e.codex()) ?? .null
        case .insider:
            pageData["insider_facts"] = (try? await e.insiderFacts()) ?? .null
            pageData["insider_readings"] = (try? await e.insiderReadings()) ?? .null
            pageData["big_ideas"] = (try? await e.bigIdeas()) ?? .null
        case .settings:
            pageData["sync"] = await e.syncStatus()
            pageData["backups"] = await e.backups()
        default: break
        }
    }
}

extension Int { var asDouble: Double { Double(self) } }
