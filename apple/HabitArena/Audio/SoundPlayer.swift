// Plays the app's sounds (docs/SOUND.md). ArenaSound makes them; this plays them as the Mac's
// sound effects (System Sound Services), the way Apple asks apps to play chimes. The Mac then
// treats them as sound effects, not as media: they go to the output picked under System
// Settings > Sound > "Play sound effects through", at the Alert volume, and they do not pull
// AirPods over from your iPhone the way a media player does (WWDC23 "Enhance your app's audio
// experience with AirPods"). The app opens no audio device of its own.
//
// Each sound is made once and kept in memory, written once as a small WAV at the level it
// plays at (the volume here, and 6 dB lower for actions during a match), and registered once.

import ArenaCore
import ArenaSound
import AudioToolbox
import Foundation

typealias SoundCue = ArenaSound.Cue

@MainActor
final class SoundPlayer {
    static let shared = SoundPlayer()

    /// Where the switches live: "ha." for your data, "ha.dev." for the demo copy (AppModel.stateKey).
    var prefix = "ha."
    /// Snapshots and the self-test never make a sound.
    var muted = false
    /// A match is running (not paused): interface sounds rest, action sounds play 6 dB lower.
    var inMatch = false
    /// The self-test plays through the whole path at level 0 (nothing is heard, nothing is saved).
    var silentTest = false

    /// For the self-test: a sound playing right now.
    func isPlaying(_ cue: SoundCue) -> Bool { playing.values.contains { $0.cue == cue && $0.ends > Date() } }

    /// For the self-test: sounds made, sounds playing, and sounds registered as sound effects.
    var stats: (cached: Int, playing: Int, registered: Int) {
        (cache.count, playing.values.filter { $0.ends > Date() }.count, ids.count)
    }

    // MARK: Settings (each device keeps its own)

    var isOn: Bool {
        get { UserDefaults.standard.object(forKey: prefix + "sound.on") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: prefix + "sound.on"); if !newValue { stopAll() } }
    }

    /// 0 ... 1 (the app's own level, under the Mac's Alert volume). A new level writes each
    /// sound again the next time it plays.
    var volume: Double {
        get { UserDefaults.standard.object(forKey: prefix + "sound.volume") as? Double ?? 0.8 }
        set { UserDefaults.standard.set(max(0, min(1, newValue)), forKey: prefix + "sound.volume"); releaseAll() }
    }

    /// The Break switch is the break screen's own sound switch (BreakAmbience), so they never disagree.
    private func key(_ k: SoundKind) -> String { k == .rest ? prefix + "break.sound" : prefix + "sound.\(k.rawValue)" }
    func isOn(_ k: SoundKind) -> Bool { UserDefaults.standard.object(forKey: key(k)) as? Bool ?? true }
    func set(_ k: SoundKind, _ on: Bool) { UserDefaults.standard.set(on, forKey: key(k)) }

    /// macOS Settings > Sound > "Play user interface sound effects" (interface sounds follow it).
    private var systemUISounds: Bool {
        (UserDefaults(suiteName: "com.apple.systemsound")?.object(forKey: "com.apple.sound.uiaudio.enabled") as? Int ?? 1) != 0
    }

    // MARK: Playing

    /// Plays a sound if its kind is on. `force`: plays even when the kind is off (Settings preview).
    func play(_ cue: SoundCue, force: Bool = false) {
        guard !muted, isOn else { return }
        let kind = cue.kind
        guard force || isOn(kind) else { return }
        let now = Date()
        if kind == .interface && !force {
            if inMatch || !systemUISounds { return }
            if now.timeIntervalSince(lastInterface) < 0.06 {
                // Two at once (a click that also changes the page): the more telling one plays.
                guard lastInterfaceCue == .tap, cue != .tap else { return }
                stop { $0.kind == .interface }
            }
            lastInterface = now
            lastInterfaceCue = cue
        }
        if let last = lastPlay[cue], now.timeIntervalSince(last) < 1.0 / 12 { return }
        lastPlay[cue] = now
        let level = self.level(kind == .actions && inMatch ? 0.5 : 1)
        let v = nextVariant(cue)
        let key = "\(cue.rawValue).\(v)"
        if let b = cache[key] {
            used[key] = now
            fire(key, b, cue, level: level)
            return
        }
        if ids["\(key).\(level)"] != nil, lengths[key] != nil {
            fire(key, nil, cue, level: level)
            return
        }
        // Not made yet (a rare or long sound): make it off the main thread, then play it if it is
        // still in time (a sound that comes late is worse than none).
        renderQueue.async {
            let b = SoundBook.render(cue, variant: v)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.store(key, b)
                    if Date().timeIntervalSince(now) < 0.35 { self.fire(key, b, cue, level: level) }
                }
            }
        }
    }

    /// Makes the frequent sounds at launch, in the background, and registers them, so the first
    /// ones play at once. The rest are made the first time they play (a few milliseconds each).
    func warmUp() {
        guard !muted else { return }
        let cues = SoundCue.allCases.filter { $0.kind == .interface || [.questDone, .questAdded, .care, .saved, .points, .pause, .resume].contains($0) }
        let level = self.level(1)
        let dir = cueFolder
        renderQueue.async {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            // Each one is kept as soon as it is made, so the first ones are ready first.
            for c in cues {
                for v in 0..<SoundBook.variants(c) {
                    let b = SoundBook.render(c, variant: v)
                    let name = "\(c.rawValue).\(v).\(level)"
                    if b.count > 0 { try? WAV.data(b, gain: Float(level) / 50).write(to: dir.appendingPathComponent("\(name).wav")) }
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            self.store("\(c.rawValue).\(v)", b)
                            if b.count > 0, self.ids[name] == nil { _ = self.register(name, b, level: level, interface: c.kind == .interface) }
                        }
                    }
                }
            }
        }
    }

    /// Makes a long sound ahead of its moment, off the main thread (the claim's fanfare, while its
    /// sheet is open): a sound made only when it plays is dropped if it takes over 0.35 s.
    func prepare(_ cue: SoundCue) {
        guard !muted, isOn, isOn(cue.kind), SoundBook.variants(cue) == 1 else { return }
        let key = "\(cue.rawValue).0"
        guard cache[key] == nil else { return }
        renderQueue.async {
            let b = SoundBook.render(cue, variant: 0)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.store(key, b) } }
        }
    }

    func stopAll() { stop { _ in true } }

    /// Ends one sound if it plays now (the Sanctum's chant, when the answer comes).
    func stop(_ cue: SoundCue) { stop { $0 == cue } }

    // MARK: Sound effects

    /// This run's files: one folder per running copy of the app (a test copy has its own).
    /// Folders left by copies no longer running are removed at launch.
    let folder: URL = {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        let head = "HabitArena-sounds-"
        for u in (try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)) ?? [] {
            let n = u.lastPathComponent
            if n.hasPrefix(head), let pid = Int32(n.dropFirst(head.count)), kill(pid, 0) != 0, errno == ESRCH {
                try? fm.removeItem(at: u)
            }
        }
        return tmp.appendingPathComponent(head + "\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
    }()
    private var cueFolder: URL { folder.appendingPathComponent("cues", isDirectory: true) }

    /// Registered sounds by "cue.variant.level"; what plays now; the made sounds and their lengths.
    private var ids: [String: SystemSoundID] = [:]
    private var playing: [Int: (cue: SoundCue, name: String, ends: Date)] = [:]
    private var turn = 0
    private var cache: [String: StereoBuffer] = [:]
    private var lengths: [String: Double] = [:]
    private var used: [String: Date] = [:]
    private var cacheBytes = 0
    private var lastPlay: [SoundCue: Date] = [:]
    private var lastInterface = Date.distantPast
    private var lastInterfaceCue: SoundCue = .tap
    private var variantTurn: [SoundCue: Int] = [:]
    private let renderQueue = DispatchQueue(label: "habitarena.sounds", qos: .userInitiated)
    /// Sounds kept in memory, at most (the frequent ones are small; long ones come and go).
    private let budget = 12 << 20

    /// The level a sound is written at, in 2% steps: the volume times `gain` (0 in the self-test).
    private func level(_ gain: Double) -> Int {
        silentTest ? 0 : Int((max(0, min(1, volume * gain)) * 50).rounded())
    }

    /// Plays a sound at its level, registering it first if this level is new.
    private func fire(_ key: String, _ b: StereoBuffer?, _ cue: SoundCue, level: Int) {
        // A new big moment ends the big one before it (never the small sounds over it).
        if cue.isBig { stop { $0.isBig } }
        let name = "\(key).\(level)"
        guard let seconds = lengths[key] ?? b?.seconds,
              let id = ids[name] ?? register(name, b, level: level, interface: cue.kind == .interface) else { return }
        let now = Date()
        playing = playing.filter { $0.value.ends > now.addingTimeInterval(-1) }
        turn += 1
        let token = turn
        playing[token] = (cue, name, now.addingTimeInterval(seconds))
        AudioServicesPlaySystemSoundWithCompletion(id) {
            DispatchQueue.main.async { MainActor.assumeIsolated { SoundPlayer.shared.playing[token] = nil } }
        }
    }

    /// Writes the sound at its level (once) and registers it as a sound effect.
    private func register(_ name: String, _ b: StereoBuffer?, level: Int, interface: Bool) -> SystemSoundID? {
        let fm = FileManager.default
        let url = cueFolder.appendingPathComponent("\(name).wav")
        if !fm.fileExists(atPath: url.path) {
            guard let b, b.count > 0 else { return nil }
            try? fm.createDirectory(at: cueFolder, withIntermediateDirectories: true)
            guard (try? WAV.data(b, gain: Float(level) / 50).write(to: url, options: .atomic)) != nil else { return nil }
        }
        var id: SystemSoundID = 0
        guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == noErr else { return nil }
        // Interface sounds also follow "Play user interface sound effects"; the others always play.
        var ui: UInt32 = interface ? 1 : 0
        AudioServicesSetProperty(kAudioServicesPropertyIsUISound, UInt32(MemoryLayout<SystemSoundID>.size), &id,
                                 UInt32(MemoryLayout<UInt32>.size), &ui)
        ids[name] = id
        return id
    }

    /// Ends the sounds playing now that match. A sound effect stops when it is let go; it is
    /// registered again (from its file) the next time it plays.
    private func stop(_ which: (SoundCue) -> Bool) {
        let now = Date()
        for (token, p) in playing where which(p.cue) {
            playing[token] = nil
            if p.ends > now, let id = ids.removeValue(forKey: p.name) { AudioServicesDisposeSystemSoundID(id) }
        }
    }

    /// Lets go of every registered sound and its file (a new volume: each is written again).
    private func releaseAll() {
        stopAll()
        for id in ids.values { AudioServicesDisposeSystemSoundID(id) }
        ids.removeAll()
        try? FileManager.default.removeItem(at: cueFolder)
    }

    private func nextVariant(_ cue: SoundCue) -> Int {
        let n = SoundBook.variants(cue)
        guard n > 1 else { return 0 }
        let v = (variantTurn[cue] ?? 0) % n
        variantTurn[cue] = v + 1
        return v
    }

    private func store(_ key: String, _ b: StereoBuffer) {
        // An empty sound has nothing to play.
        guard cache[key] == nil, b.count > 0, b.left.count >= b.count, b.right.count >= b.count else { return }
        cache[key] = b
        lengths[key] = b.seconds
        used[key] = Date()
        cacheBytes += b.count * 8
        // Over the budget: let go of the long sounds not played for the longest time (the frequent,
        // short kinds stay). Their registered files still play; only a new level makes them again.
        func long(_ k: String) -> Bool {
            guard let c = SoundCue(rawValue: String(k.split(separator: ".").first ?? "")) else { return true }
            return c.kind != .interface
        }
        while cacheBytes > budget, let old = used.filter({ k, _ in k != key && long(k) }).min(by: { $0.value < $1.value })?.key {
            if let gone = cache.removeValue(forKey: old) { cacheBytes -= gone.count * 8 }
            used.removeValue(forKey: old)
        }
    }
}
