// Plays the app's sounds (docs/SOUND.md). ArenaSound makes them; this keeps them in memory and
// plays them at once through one audio engine, with a mixer per kind (its switch in Settings).

import ArenaCore
import ArenaSound
import AVFoundation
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
    /// The self-test plays through the whole path at volume 0 (nothing is heard, nothing is saved).
    var silentTest = false { didSet { engine.mainMixerNode.outputVolume = silentTest ? 0 : Float(volume) } }

    /// For the self-test: sounds kept, and players playing right now.
    func isPlaying(_ cue: SoundCue) -> Bool { playing.values.contains { $0.cue == cue && $0.ends > Date() } }

    var stats: (cached: Int, playing: Int, running: Bool) {
        (cache.count, playing.count, engine.isRunning)
    }

    // MARK: Settings (each device keeps its own)

    var isOn: Bool {
        get { UserDefaults.standard.object(forKey: prefix + "sound.on") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: prefix + "sound.on"); if !newValue { stopAll() } }
    }

    /// 0 ... 1 (the app's own level, under the system volume).
    var volume: Double {
        get { UserDefaults.standard.object(forKey: prefix + "sound.volume") as? Double ?? 0.8 }
        set { UserDefaults.standard.set(max(0, min(1, newValue)), forKey: prefix + "sound.volume"); engine.mainMixerNode.outputVolume = Float(newValue) }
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
                players[.interface]?.forEach { generation[ObjectIdentifier($0), default: 0] += 1; $0.stop(); playing[ObjectIdentifier($0)] = nil }
            }
            lastInterface = now
            lastInterfaceCue = cue
        }
        if let last = lastPlay[cue], now.timeIntervalSince(last) < 1.0 / 12 { return }
        lastPlay[cue] = now
        let gain: Float = kind == .actions && inMatch ? 0.5 : 1
        let v = nextVariant(cue)
        let key = "\(cue.rawValue).\(v)"
        if let buf = cache[key] {
            used[key] = now
            schedule(buf, cue, gain)
            return
        }
        // Not made yet (a rare or long sound): make it off the main thread, then play it if it is
        // still in time (a sound that comes late is worse than none).
        renderQueue.async {
            let b = SoundBook.render(cue, variant: v)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let pcm = self.store(key, b)
                    if Date().timeIntervalSince(now) < 0.35, let pcm { self.schedule(pcm, cue, gain) }
                }
            }
        }
    }

    /// Makes the frequent sounds at launch, in the background, so the first ones play at once.
    /// The rest are made the first time they play (a few milliseconds each).
    func warmUp() {
        guard !muted else { return }
        let cues = SoundCue.allCases.filter { $0.kind == .interface || [.questDone, .questAdded, .care, .saved, .points, .pause, .resume].contains($0) }
        renderQueue.async {
            // Each one is kept as soon as it is made, so the first ones are ready first.
            for c in cues {
                for v in 0..<SoundBook.variants(c) {
                    let b = SoundBook.render(c, variant: v)
                    DispatchQueue.main.async { MainActor.assumeIsolated { _ = self.store("\(c.rawValue).\(v)", b) } }
                }
            }
        }
    }

    func stopAll() {
        for list in players.values { for p in list { p.stop() } }
        playing.removeAll()
    }

    // MARK: The engine

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: soundRate, channels: 2)!
    private var players: [SoundKind: [AVAudioPlayerNode]] = [:]
    /// What each voice plays, since when and until when; and a count per voice, so an old
    /// callback is ignored.
    private var playing: [ObjectIdentifier: (cue: SoundCue, at: Date, ends: Date)] = [:]
    private var generation: [ObjectIdentifier: Int] = [:]
    private var built = false
    private var cache: [String: AVAudioPCMBuffer] = [:]
    private var used: [String: Date] = [:]
    private var cacheBytes = 0
    private var lastPlay: [SoundCue: Date] = [:]
    private var lastInterface = Date.distantPast
    private var lastInterfaceCue: SoundCue = .tap
    private var variantTurn: [SoundCue: Int] = [:]
    private var idle: Timer?
    private let renderQueue = DispatchQueue(label: "habitarena.sounds", qos: .userInitiated)
    /// Sounds kept in memory, at most (the frequent ones are small; long ones come and go).
    private let budget = 12 << 20

    private func build() {
        guard !built else { return }
        built = true
        let voices: [SoundKind: Int] = [.interface: 3, .actions: 4, .cues: 3, .moments: 5, .rest: 2]
        for k in SoundKind.allCases {
            let mixer = AVAudioMixerNode()
            engine.attach(mixer)
            engine.connect(mixer, to: engine.mainMixerNode, format: format)
            var list: [AVAudioPlayerNode] = []
            for _ in 0..<(voices[k] ?? 2) {
                let p = AVAudioPlayerNode()
                engine.attach(p)
                engine.connect(p, to: mixer, format: format)
                list.append(p)
            }
            players[k] = list
        }
        engine.mainMixerNode.outputVolume = silentTest ? 0 : Float(volume)
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { _ in
            // The output changed (headphones, a display's speakers): start again on the next sound.
            // Every voice stopped with the engine, and an end-of-sound call may never come: free
            // them all, or the engine would never sleep again.
            MainActor.assumeIsolated {
                self.engine.stop()
                for id in self.playing.keys { self.generation[id, default: 0] += 1 }
                self.playing.removeAll()
            }
        }
    }

    private func schedule(_ buf: AVAudioPCMBuffer, _ cue: SoundCue, _ gain: Float) {
        build()
        if !engine.isRunning {
            engine.prepare()
            guard (try? engine.start()) != nil else { return }
        }
        let kind = cue.kind
        guard let list = players[kind], !list.isEmpty else { return }
        // A new big moment fades out the big one before it (never the small sounds over it).
        if cue.isBig { for p in list where playing[ObjectIdentifier(p)]?.cue.isBig ?? false { fadeOut(p) } }
        // A free voice first; when all are busy, the one that started first gives way, but a big
        // moment only gives way to another big moment. (A player node stays "playing" after its
        // sound ends, so `playing` is cleared by the end-of-sound callback, not by isPlaying.)
        let free = list.first { playing[ObjectIdentifier($0)] == nil }
        let busy = list.filter { cue.isBig || !(playing[ObjectIdentifier($0)]?.cue.isBig ?? false) }
            .min { (playing[ObjectIdentifier($0)]?.at ?? .distantPast) < (playing[ObjectIdentifier($1)]?.at ?? .distantPast) }
        guard let p = free ?? busy else { return }
        let id = ObjectIdentifier(p)
        let gen = (generation[id] ?? 0) + 1
        generation[id] = gen
        p.stop()
        let start = Date()
        playing[id] = (cue, start, start.addingTimeInterval(Double(buf.frameLength) / buf.format.sampleRate))
        p.volume = gain
        p.scheduleBuffer(buf, at: nil, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    // Only the latest sound on this voice frees it (stop() calls back for the old one).
                    if self?.generation[id] == gen { self?.playing[id] = nil }
                }
            }
        }
        p.play()
        sleepLater()
    }

    /// The engine sleeps after a quiet minute (no CPU, no audio device held). A sound still
    /// playing then (a long one) moves the check a minute on; one that should have ended long
    /// ago (its end-of-sound call never came) does not keep the engine awake.
    private func sleepLater() {
        idle?.invalidate()
        idle = Timer.scheduledTimer(withTimeInterval: 60, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = Date()
                if self.playing.values.contains(where: { $0.ends.addingTimeInterval(1) > now }) { self.sleepLater(); return }
                for id in self.playing.keys { self.generation[id, default: 0] += 1 }
                self.playing.removeAll()
                self.engine.pause()
            }
        }
    }

    private func fadeOut(_ p: AVAudioPlayerNode) {
        let id = ObjectIdentifier(p)
        let gen = generation[id] ?? 0
        let start = p.volume
        for step in 1...4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02 * Double(step)) {
                MainActor.assumeIsolated {
                    // Only if the voice still plays the sound being faded (not a newer one).
                    guard self.generation[id] == gen else { return }
                    p.volume = start * Float(4 - step) / 4
                    if step == 4 { p.stop(); self.playing[id] = nil }
                }
            }
        }
    }

    private func nextVariant(_ cue: SoundCue) -> Int {
        let n = SoundBook.variants(cue)
        guard n > 1 else { return 0 }
        let v = (variantTurn[cue] ?? 0) % n
        variantTurn[cue] = v + 1
        return v
    }

    @discardableResult
    private func store(_ key: String, _ b: StereoBuffer) -> AVAudioPCMBuffer? {
        if let have = cache[key] { return have }
        // An empty sound has no samples to copy (and no address to copy them from).
        guard b.count > 0, b.left.count >= b.count, b.right.count >= b.count,
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(b.count)),
              let ch = pcm.floatChannelData else { return nil }
        pcm.frameLength = AVAudioFrameCount(b.count)
        b.left.withUnsafeBufferPointer { ch[0].update(from: $0.baseAddress!, count: b.count) }
        b.right.withUnsafeBufferPointer { ch[1].update(from: $0.baseAddress!, count: b.count) }
        cache[key] = pcm
        used[key] = Date()
        cacheBytes += b.count * 8
        // Over the budget: let go of the long sounds not played for the longest time (the frequent,
        // short kinds stay).
        func long(_ k: String) -> Bool {
            guard let c = SoundCue(rawValue: String(k.split(separator: ".").first ?? "")) else { return true }
            return c.kind != .interface
        }
        while cacheBytes > budget, let old = used.filter({ k, _ in k != key && long(k) }).min(by: { $0.value < $1.value })?.key {
            if let gone = cache.removeValue(forKey: old) { cacheBytes -= Int(gone.frameLength) * 8 }
            used.removeValue(forKey: old)
        }
        return pcm
    }
}
