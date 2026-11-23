// Things only the Mac can do, outside the event log (plan section 8): macOS Focus during a
// match (your two Shortcuts, as in core/focus.py), the last Time Machine backup (tmutil, as in
// core/timemachine.py), notifications (all off by default), and the quiet chimes.

import AppKit
import ArenaCore
import AVFoundation
import UserNotifications

enum SystemHooks {
    /// Focus runs "Habit Arena Focus On" or "Off" with the shortcuts tool, never in a dev folder.
    static func engineHooks(dev: Bool = false) -> ArenaHooks {
        var h = ArenaHooks()
        if !dev {
            h.focus = { on in
                DispatchQueue.global(qos: .utility).async {
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
                    p.arguments = ["run", "Habit Arena Focus \(on ? "On" : "Off")"]
                    p.standardOutput = FileHandle.nullDevice
                    p.standardError = FileHandle.nullDevice
                    try? p.run()
                }
            }
        }
        return h
    }

    static func detectedBackup() -> JSON { ["date": .null, "source": .null, "checked": false] }

    /// Time Machine settings, like server.py's open_time_machine.
    static func openTimeMachine() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.Time-Machine-Settings.extension") { NSWorkspace.shared.open(u) }
    }

    /// The newest finished Time Machine backup ("tmutil latestbackup"). Slow: run off the main thread.
    static func latestBackup() async -> JSON {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
                p.arguments = ["latestbackup"]
                let pipe = Pipe()
                p.standardOutput = pipe
                p.standardError = FileHandle.nullDevice
                var date: String?
                if (try? p.run()) != nil {
                    p.waitUntilExit()
                    let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    let re = try? NSRegularExpression(pattern: #"(\d{4})-(\d{2})-(\d{2})-(\d{6})"#)
                    let ns = out as NSString
                    if let m = re?.matches(in: out, range: NSRange(location: 0, length: ns.length)).last {
                        date = "\(ns.substring(with: m.range(at: 1)))-\(ns.substring(with: m.range(at: 2)))-\(ns.substring(with: m.range(at: 3)))"
                    }
                }
                cont.resume(returning: ["date": JSON(date), "source": date == nil ? .null : "tmutil", "checked": true])
            }
        }
    }
}

// MARK: - Notifications (all off by default, one switch each; SPEC 4k)

enum Notifier {
    enum Kind: String, CaseIterable { case matchDone = "notify_match", recallDone = "notify_recall", checkupOpen = "notify_checkup" }

    /// Snapshots and the self-test share this Mac's notification list with your app, so they
    /// never add or clear a notification.
    static var muted = false

    static func isOn(_ k: Kind) -> Bool { UserDefaults.standard.bool(forKey: "ha.\(k.rawValue)") }
    static func set(_ k: Kind, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: "ha.\(k.rawValue)")
        if on { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
    }

    /// Scheduled at the start for the planned end; the system delivers it even if the Mac slept.
    static func matchStarted(_ state: JSON, body: String) {
        let m = state["active_match"]
        guard isOn(.matchDone), m.on else { return }
        let left = max(1, m["planned_minutes"].n * 60 - m["elapsed_seconds"].n)
        schedule(id: "match", title: m["champion_name"].str, body: body, after: left)
    }
    static func matchEnded() {
        guard !muted else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["match"])
    }
    static func recallStarted(_ r: Recall, title: String, body: String) {
        guard isOn(.recallDone) else { return }
        schedule(id: "recall", title: title, body: body, after: Double(r.minutes * 60))
    }
    static func recallEnded() {
        guard !muted else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["recall"])
    }

    private static func schedule(id: String, title: String, body: String, after seconds: Double) {
        guard !muted else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        let req = UNNotificationRequest(identifier: id, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false))
        UNUserNotificationCenter.current().add(req)
    }
}

// MARK: - Sound: quiet synthesized chimes, off by default (core.js chime())

enum Sound {
    enum Kind { case win, mark, promo, end, care, found, bell }
    private static let engine = AVAudioEngine()
    private static let player = AVAudioPlayerNode()
    private static var ready = false

    static func chime(_ kind: Kind, _ state: JSON) {
        guard state["settings"]["sound"].on else { return }
        play(kind)
    }

    /// Plays a chime whatever the Sound setting says. Only the break screen calls it directly:
    /// its bell follows the break's own sound switch (BreakScene.swift).
    static func play(_ kind: Kind) {
        let notes: [Double] = {
            switch kind {
            case .win: [659.25, 987.77]
            case .mark: [880]
            case .promo: [523.25, 659.25, 783.99, 1046.5]
            case .end: [783.99, 659.25]
            case .care: [587.33, 880]
            case .found: [523.25, 783.99, 1046.5]
            case .bell: [440, 659.25]           // A and E: a soft open fifth for the end of a break
            }
        }()
        let rate = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return }
        let length = AVAudioFrameCount(rate * (0.11 * Double(notes.count - 1) + 0.95))
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: length), let data = buf.floatChannelData?[0] else { return }
        buf.frameLength = length
        for i in 0..<Int(length) { data[i] = 0 }
        for (k, f) in notes.enumerated() {
            let start = Int(Double(k) * 0.11 * rate)
            for j in 0..<Int(0.95 * rate) where start + j < Int(length) {
                let t = Double(j) / rate
                let attack = min(1, t / 0.02)
                let env = t < 0.02 ? 0.0001 + (0.06 - 0.0001) * attack : 0.06 * pow(0.0001 / 0.06, (t - 0.02) / 0.88)
                data[start + j] += Float(sin(2 * .pi * f * t) * env)
            }
        }
        if !ready {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            ready = (try? engine.start()) != nil
        }
        guard ready else { return }
        player.scheduleBuffer(buf, at: nil)
        if !player.isPlaying { player.play() }
    }
}

// MARK: - Safety copies (read only)

/// The status files of the safety copies Python's tools keep: the daily history copy
/// (core/history.py, run by its launch agent) and the restore drill (core/recovery.py).
/// The app only reads them, and can ask the history agent to run now.
enum SafetyFiles {
    static let historyLabel = "com.habitarena.history"

    static var historyAgent: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(historyLabel).plist")
    }

    /// history.status(): configured, path, and the last run, copy, push and error.
    static func history(_ f: Folders) -> JSON {
        let fm = FileManager.default
        let dir = f.events.deletingLastPathComponent().appendingPathComponent("history", isDirectory: true)
        var out: JSON = [:]
        if let d = fm.contents(atPath: dir.appendingPathComponent(".status.json").path), let j = try? JSON.parse(data: d), j.object != nil {
            out = j
        }
        out["configured"] = .bool(fm.fileExists(atPath: dir.appendingPathComponent(".git").path))
        out["path"] = .string(dir.path)
        out["agent_installed"] = .bool(fm.fileExists(atPath: historyAgent.path))
        return out
    }

    /// recovery.last_drill(): the last restore drill, or null.
    static func drill(_ f: Folders) -> JSON {
        let u = f.events.deletingLastPathComponent().appendingPathComponent("drill.json")
        guard let d = FileManager.default.contents(atPath: u.path), let j = try? JSON.parse(data: d), j.object != nil else { return .null }
        return j
    }

    /// Ask launchd to run the history agent now (a copy that is already running goes on).
    static func kickHistoryAgent() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = ["kickstart", "gui/\(getuid())/\(historyLabel)"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }
}

// MARK: - Trello

/// fetch_trello_in_progress_cards(): the cards in your In Progress list. Empty when a field is
/// missing, offline, or Trello says no (core/trello.py).
enum TrelloFetch {
    static func inProgressCards(key: String, token: String, list: String) async -> [JSON] {
        guard !key.isEmpty, !token.isEmpty, !list.isEmpty,
              var c = URLComponents(string: "https://api.trello.com/1/lists/\(list)/cards") else { return [] }
        c.queryItems = [URLQueryItem(name: "key", value: key), URLQueryItem(name: "token", value: token),
                        URLQueryItem(name: "fields", value: "id,name,desc,due,labels,url")]
        guard let url = c.url else { return [] }
        var req = URLRequest(url: url, timeoutInterval: 5)
        req.setValue("HabitArena/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let j = try? JSON.parse(data: data) else { return [] }
        return j.array ?? []
    }
}
