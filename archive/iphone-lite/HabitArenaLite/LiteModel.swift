// The phone app's state and actions. Every log goes through the same commands as the Mac
// (LiteEngine), lands in this phone's own file, and is pushed to iCloud at once.

import ActivityKit
import ArenaCore
import ArenaSound
import Foundation
import Observation
import UIKit
import UserNotifications

struct LiteOptions {
    var demo = false        // --demo: the demo case in a local folder (simulator, screenshots)
    var now: Instant?       // --now ISO: a fixed clock
    var tab = "today"       // --tab today|match|log
    var shots = false       // --shots: no sound, no notifications, no Live Activity
    var setup = false       // --setup: show the first-run screen (screenshots)
    var startMatch = false  // --start-match: start a match on the demo data (screenshots)

    static func parse(_ args: [String] = CommandLine.arguments) -> LiteOptions {
        var o = LiteOptions()
        var i = 1
        while i < args.count {
            switch args[i] {
            case "--demo": o.demo = true
            case "--shots": o.shots = true
            case "--setup": o.setup = true
            case "--start-match": o.startMatch = true
            case "--now": i += 1; if i < args.count, case let .aware(t)? = Timestamps.parse(args[i]) { o.now = t }
            case "--tab": i += 1; if i < args.count { o.tab = args[i] }
            default: break
            }
            i += 1
        }
        if UserDefaults.standard.bool(forKey: "lite.demo") && !o.setup { o.demo = true }
        return o
    }
}

struct Banner: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var error = false
    var undo: String? = nil
}

@MainActor
@Observable
final class LiteModel {
    var options = LiteOptions.parse()
    private(set) var engine: LiteEngine?
    var state: JSON = .null
    var stateAt = Date()
    var words = Words(json: [:])
    var rules: JSON = .null
    var folder: CloudFolder? = CloudFolder.saved()
    var loading = true
    var loadError: String?
    var lastSync: Date?
    var syncProblem: String?
    var banner: Banner?
    var tab: String = "today"
    /// The last finished match (the result card on the Match tab).
    var lastResult: JSON?
    var busy = false

    init() {
        tab = options.tab
        if options.shots { LiteSound.shared.muted = true }
    }

    var needsFolder: Bool { options.setup || (folder == nil && !options.demo) }

    // MARK: Start

    /// This phone's copy of the event files: one place for the demo, and one for each folder you
    /// pick, so picking another folder never mixes its events with the first one's.
    private func homeURL() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        if options.demo { return support.appendingPathComponent("HabitArenaLite-demo", isDirectory: true) }
        let base = support.appendingPathComponent("HabitArenaLite", isDirectory: true)
        guard let f = folder else { return base }
        // FNV-1a of the folder's path as the bookmark gives it (no file system lookup, so the same
        // name on every launch; Swift's hashValue changes between launches).
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in f.root.standardizedFileURL.path.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return base.appendingPathComponent("folder-" + String(h, radix: 16), isDirectory: true)
    }

    func boot() async {
        let bundle = Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")
        let res = ArenaResources(rules: bundle.appendingPathComponent("rules.json"), words: bundle.appendingPathComponent("en.json"),
                                 content: bundle.appendingPathComponent("content", isDirectory: true))
        let home = homeURL()
        do {
            let rulesFile = try? Rules.load(from: res.rules)
            let clock = EngineClock(timeZone: .current, fixedNow: options.now, dayStartHour: rulesFile?.dayStartHour ?? 4)
            let e = try LiteEngine(home: home, resources: res, clock: clock)
            if options.demo { await e.seedDemo(from: bundle.appendingPathComponent("events", isDirectory: true)) }
            engine = e
            words = await e.words
            rules = await e.rules
            LiteSound.shared.warmUp()
            Task.detached(priority: .utility) { LiteSound.installNotificationSound() }
            await refresh()
            if options.startMatch, options.demo, !match.on, let c = champions.first {
                await start(state["main_quest"]["champion_id"].str.isEmpty ? c["id"].str : state["main_quest"]["champion_id"].str, energy: "medium")
            }
        } catch {
            loadError = "\(error)"
        }
        loading = false
    }

    /// Pulls from iCloud (when a folder is set), then reads the state.
    func refresh() async {
        guard let e = engine else { return }
        if let f = folder, !options.demo {
            let r = await e.sync(f)
            guard engine === e else { return }
            lastSync = Date()
            syncProblem = r.problem
        }
        do {
            let s = try await e.state()
            guard engine === e else { return }
            loadError = nil   // a read that failed before works again: back to the app
            apply(s)
        } catch {
            guard engine === e else { return }
            // Keep the last good screen when there is one: one failed read (a full disk, a file
            // iCloud holds back) must not hide the app behind an error until the next launch.
            if state["champions"].array != nil {
                show(Banner(text: t("errors.generic"), error: true))
            } else {
                loadError = "\(error)"
            }
        }
    }

    private func apply(_ s: JSON) {
        guard s["champions"].array != nil else { return }
        state = s
        stateAt = Date()
        syncActivity()
        syncTimesUp()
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
        return words.t(key, v)
    }

    // MARK: Commands

    /// One command; on success the state comes back with it, and the new event goes to iCloud.
    @discardableResult
    func post(_ path: String, _ body: JSON = [:], sound: Cue? = nil) async -> JSON? {
        guard let e = engine, !busy else { return nil }
        busy = true
        let res = await e.perform(path, body)
        busy = false
        guard engine === e else { return nil }   // another folder was picked meanwhile
        if res.status != 200 || res.body["success"] == .bool(false) {
            let code = res.body["code"].str
            let text = (!code.isEmpty && words.t("errors.\(code)", [:]) != "errors.\(code)") ? words.t("errors.\(code)", [:]) : (res.body["error"].string ?? t("common.error"))
            show(Banner(text: text, error: true))
            LiteSound.shared.play(.error)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return nil
        }
        if res.body["state"].on { apply(res.body["state"]) } else { apply((try? await e.state()) ?? state) }
        if let sound { LiteSound.shared.play(sound) }
        pushSoon()
        return res.body
    }

    /// Sends the new event to iCloud (and brings in what changed there) without holding up the
    /// screen: the buttons work again as soon as the command is done. The engine still runs one
    /// thing at a time, so a sync never overlaps a command.
    private func pushSoon() {
        guard let e = engine, let f = folder, !options.demo else { return }
        Task {
            let r = await e.sync(f)
            // A folder picked in the meantime has its own engine: this one's news is old.
            guard engine === e else { return }
            lastSync = Date()
            syncProblem = r.problem
            if r.changed, let s = try? await e.state(), engine === e { apply(s) }
        }
    }

    /// Going to the background: one more sync, in the time iOS gives an app for it, so the Mac
    /// gets this phone's last logs even if the app is not opened again for a while.
    func flush() {
        guard let e = engine, let f = folder, !options.demo else { return }
        let task = BackgroundSync()
        task.id = UIApplication.shared.beginBackgroundTask(withName: "sync") { task.end() }
        Task {
            let r = await e.sync(f)
            lastSync = Date()
            syncProblem = r.problem
            task.end()
        }
    }

    func show(_ b: Banner) {
        banner = b
        let id = b.id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(b.undo != nil ? 6 : 3.5))
            if self.banner?.id == id { self.banner = nil }
        }
    }

    func undo(_ actionID: String) async {
        banner = nil
        if await post("/api/actions/undo", ["action_id": .string(actionID)], sound: .undo) != nil {
            show(Banner(text: t("lite.undone")))
        }
    }

    // MARK: Quests and capture

    func complete(_ q: JSON) async {
        guard let r = await post("/api/tasks/complete", ["id": q["id"]], sound: .questDone) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        show(Banner(text: t("quests.done"), undo: r["action"]["id"].string))
    }

    func capture(_ text: String) async -> Bool {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, let r = await post("/api/quick-capture", ["text": .string(s)], sound: .questAdded) else { return false }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let c = champion(r["task"]["champion_id"].str)
        show(Banner(text: t("capture.added", ["name": c?["name"].str ?? ""]), undo: r["action"]["id"].string))
        return true
    }

    // MARK: Vitality and mood

    func care(_ type: String) async {
        guard let r = await post("/api/care/log", ["action_type": .string(type)], sound: .care) else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        let cp = r["care_action"]["cp_awarded"].i
        show(Banner(text: cp > 0 ? t("vitality.logged", ["cp": cp, "action": t("care_actions.\(type)")]) : t("vitality.logged_zero"),
                    undo: r["action"]["id"].string))
    }

    func mood(_ value: Int) async {
        guard let r = await post("/api/mood", ["value": .int(value)], sound: .mood(value)) else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        show(Banner(text: t("lite.mood_saved"), undo: r["action"]["id"].string))
    }

    // MARK: Matches

    var champions: [JSON] { state["champions"].list.filter { !$0["is_benched"].on && !$0["is_vitality"].on } }
    func champion(_ id: String) -> JSON? { state["champions"].list.first { $0["id"].str == id } }

    var match: JSON { state["active_match"] }
    /// Play time from which a match counts as a win (rules.json match.min_win_minutes).
    var minWinSeconds: Double { Double(rules["match"]["min_win_minutes"].int ?? 10) * 60 }
    var matchPaused: Bool { match.on && match["paused"].on }

    /// Planned seconds, seconds played (paused time never counts), seconds left.
    func numbers(at date: Date = Date()) -> (total: Double, elapsed: Double, left: Double)? {
        let m = match
        guard m.on else { return nil }
        let total = max(60, m["planned_minutes"].n * 60)
        let running = m["paused"].on ? 0 : date.timeIntervalSince(stateAt)
        let elapsed = max(0, m["elapsed_seconds"].n + running)
        return (total, elapsed, max(0, total - elapsed))
    }

    func start(_ championID: String, energy: String, task: String? = nil) async {
        var body: JSON = ["champion_id": .string(championID), "is_warmup": false, "energy": .string(energy)]
        if let task { body["task_id"] = .string(task) }
        askForNotifications()
        guard await post("/api/matches/start", body, sound: .matchStart) != nil else { return }
        lastResult = nil
        tab = "match"
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func pauseOrResume() async {
        if matchPaused {
            await post("/api/matches/resume", sound: .resume)
        } else {
            await post("/api/matches/pause", sound: .pause)
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// False when the match could not be finished (the note stays on screen).
    @discardableResult
    func finish(_ outcome: String, note: String, blocker: String) async -> Bool {
        var body: JSON = ["outcome": .string(outcome), "note": .string(note), "complete_task": false]
        if outcome == "stuck" { body["blocker_note"] = .string(blocker) }
        guard let r = await post("/api/matches/finish", body) else { return false }
        let v = r["victory"]
        LiteSound.shared.play(v["is_promoted"].on ? .rankUp : v["is_win"].on ? .win : .care)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        lastResult = v
        return true
    }

    func cancelMatch() async {
        await post("/api/matches/cancel", sound: .endEarly)
    }

    // MARK: Time's up (a local notification with the app's bell) and the Live Activity

    private func askForNotifications() {
        guard !options.shots else { return }
        // Asked once, at the first match; once allowed, the bell is set for the match running now.
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            if ok { Task { @MainActor in self.syncTimesUp() } }
        }
    }

    /// The time's-up bell follows the state: set while a match started on this phone runs, moved
    /// when it is paused or resumed (also from the Mac), gone when it ends anywhere.
    private func syncTimesUp() {
        guard !options.shots else { return }
        if match.on, !matchPaused, match["device"].str == "iphone", let n = numbers(), n.left > 1 {
            scheduleTimesUp(n.left)
        } else {
            cancelTimesUp()
        }
    }

    private func scheduleTimesUp(_ left: Double) {
        let c = UNMutableNotificationContent()
        c.title = match["champion_name"].str
        c.body = t("lite.times_up")
        c.sound = UNNotificationSound(named: UNNotificationSoundName("timesUp.wav"))
        let req = UNNotificationRequest(identifier: "match", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false))
        UNUserNotificationCenter.current().add(req)
    }

    private func cancelTimesUp() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["match"])
    }

    /// Starts, updates or ends the Lock Screen timer to match the state (also a match started on the Mac).
    func syncActivity() {
        guard !options.shots, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let running = Activity<MatchActivityAttributes>.activities
        guard let n = numbers() else {
            for a in running { Task { await a.end(nil, dismissalPolicy: .immediate) } }
            return
        }
        let now = Date()
        let content = MatchActivityAttributes.ContentState(ends: now.addingTimeInterval(n.left), started: now.addingTimeInterval(-n.elapsed),
                                                           pausedLeft: matchPaused ? n.left : nil)
        if let a = running.first {
            Task { await a.update(ActivityContent(state: content, staleDate: nil)) }
        } else {
            let c = champion(match["champion_id"].str)
            let attrs = MatchActivityAttributes(champion: match["champion_name"].str, colorHex: c?["color"].str ?? "#C8AA6E",
                                                plannedMinutes: match["planned_minutes"].i, pausedWord: t("match.paused"), overWord: t("lite.over"))
            _ = try? Activity.request(attributes: attrs, content: ActivityContent(state: content, staleDate: nil), pushType: nil)
        }
    }

    // MARK: Folder

    func pick(_ url: URL) async {
        do {
            let new = try CloudFolder.keep(url)
            // Anything not sent to the old folder yet goes there first; the new folder then gets a
            // place of its own on this phone (homeURL), so the two never mix.
            if let e = engine, let old = folder, !options.demo { _ = await e.sync(old) }
            folder = new
            UserDefaults.standard.set(false, forKey: "lite.demo")
            options.demo = false
            loading = true
            state = .null
            await boot()
        } catch CloudFolder.PickError.notHabitArena {
            show(Banner(text: t("lite.not_folder"), error: true))
        } catch {
            show(Banner(text: t("lite.no_access"), error: true))
        }
    }

    func forgetFolder() {
        CloudFolder.forget()
        folder = nil
    }

    /// The demo case in its own local folder (never your data), or back to your folder.
    func useDemo(_ on: Bool) async {
        UserDefaults.standard.set(on, forKey: "lite.demo")
        options.demo = on
        loading = true
        state = .null
        await boot()
    }
}

/// A background task's id, ended once (by the sync or when iOS runs out of time).
@MainActor
final class BackgroundSync {
    var id = UIBackgroundTaskIdentifier.invalid
    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
