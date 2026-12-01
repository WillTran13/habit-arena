// The Weeping Sanctum's sound (docs/SANCTUM_SOUND.md), in two parts, each with its own switch in
// the cave itself (SanctumSoundSwitches):
//   1. Music: the Sanctum's own piece (ArenaSound's SanctumStream, .music). It rests while a
//      break's music plays, so two pieces never play at once.
//   2. Effects: the water (the falls and the cave's drops: SanctumStream, .water) and every
//      short sound of the page (coming in, a prayer, the answer, a lotus released ...). These
//      play on while a break's music plays.
// Both are under the app's own sound switch (Settings > Sound). The music and the water play as
// normal audio, as a break's music does; the short sounds are sound effects (SoundPlayer).

import ArenaCore
import ArenaSound
import AVFoundation
import SwiftUI

/// The two switches, for the controls in the cave.
@MainActor
@Observable
final class SanctumSoundState {
    var music = true
    var effects = true
}

@MainActor
enum SanctumSound {
    static let state = SanctumSoundState()
    private static var player: SanctumPlayer?
    private static var inside = false

    /// The sounds of the page that are long enough to be made ahead of their moment.
    private static let long: [SoundCue] = [.sanctumPray, .sanctumChant, .sanctumAnswer, .sanctumRelease, .sanctumBless, .sanctumRecall, .sanctumLeave]

    private static func read(_ name: String, _ model: AppModel) -> Bool {
        UserDefaults.standard.object(forKey: model.stateKey(name)) as? Bool ?? true
    }

    static func load(_ model: AppModel) {
        state.music = read("sanctum.music", model)
        state.effects = read("sanctum.effects", model)
    }

    static func setMusic(_ on: Bool, _ model: AppModel) {
        UserDefaults.standard.set(on, forKey: model.stateKey("sanctum.music"))
        state.music = on
        refresh(model)
    }

    static func setEffects(_ on: Bool, _ model: AppModel) {
        UserDefaults.standard.set(on, forKey: model.stateKey("sanctum.effects"))
        state.effects = on
        if !on { SoundPlayer.shared.stop(.sanctumChant) }
        refresh(model)
    }

    /// The page opened.
    static func enter(_ model: AppModel) {
        load(model)
        inside = true
        play(.sanctumEnter)
        if state.effects { for cue in long { SoundPlayer.shared.prepare(cue) } }
        refresh(model)
    }

    /// The page closed: its music and water fade, and the way out sounds once.
    static func leave() {
        guard inside else { return }
        inside = false
        SoundPlayer.shared.stop(.sanctumChant)
        play(.sanctumLeave)
        player?.stop(fade: 1.4)
        player = nil
    }

    /// Sets what plays now from the switches, the app's sound switch and the break's music
    /// (call it when any of them changes).
    static func refresh(_ model: AppModel) {
        guard inside else { return }
        let app = SoundPlayer.shared.isOn && !SoundPlayer.shared.muted
        let music = app && state.music && !BreakAmbience.state.playing
        let water = app && state.effects
        guard music || water else {
            player?.stop(fade: 1.2)
            player = nil
            return
        }
        if player == nil {
            let p = SanctumPlayer(seed: UInt64(max(1, Date().timeIntervalSinceReferenceDate.rounded())), silent: SoundPlayer.shared.silentTest)
            guard p.start() else { return }
            player = p
        }
        player?.set(.music, level: music ? model.rules.at("insider.sanctum_music_volume").double ?? 0.8 : 0)
        player?.set(.water, level: water ? model.rules.at("insider.sanctum_water_volume").double ?? 0.7 : 0)
    }

    /// A short sound of the page, if the effects are on.
    static func play(_ cue: SoundCue) {
        guard state.effects else { return }
        Sound.play(cue)
    }

    static func stop(_ cue: SoundCue) { SoundPlayer.shared.stop(cue) }

    /// For the self-test: the parts playing now.
    static var playing: (music: Bool, water: Bool) { (player?.isOn(.music) ?? false, player?.isOn(.water) ?? false) }
}

/// Plays the Sanctum's music and water on one audio engine, each on its own player with its own
/// level, so one can rest while the other plays. A serial queue renders each a second at a time
/// and keeps three seconds queued (as BreakMusic does). A lane's stream and counts are touched
/// only on `queue`; the engine and the players only on the main thread, hence @unchecked.
final class SanctumPlayer: @unchecked Sendable {
    private final class Lane {
        let part: SanctumStream.Part
        let node = AVAudioPlayerNode()
        var on = false                 // main
        var ramp: Task<Void, Never>?   // main
        var stream: SanctumStream?     // queue
        var pending = 0                // queue
        var generation = 0             // queue
        init(_ part: SanctumStream.Part) { self.part = part }
    }

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: soundRate, channels: 2)
    private let queue = DispatchQueue(label: "HabitArena.SanctumSound", qos: .userInitiated)
    private let lanes: [Lane] = [Lane(.music), Lane(.water)]
    private let seed: UInt64
    private var observer: NSObjectProtocol?
    private var ended = false

    init(seed: UInt64, silent: Bool) {
        self.seed = seed
        for lane in lanes {
            engine.attach(lane.node)
            if let format { engine.connect(lane.node, to: engine.mainMixerNode, format: format) }
        }
        engine.mainMixerNode.outputVolume = silent ? 0 : 1
    }

    private func lane(_ part: SanctumStream.Part) -> Lane { lanes[part == .music ? 0 : 1] }

    @MainActor func isOn(_ part: SanctumStream.Part) -> Bool { lane(part).on }

    /// Starts the engine. False if no output can start.
    @MainActor func start() -> Bool {
        guard format != nil, (try? engine.start()) != nil, engine.isRunning else { return false }
        // A new output (AirPods in or out) stops the engine: start again, each playing part afresh.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.ended else { return }
                guard (try? self.engine.start()) != nil, self.engine.isRunning else { return }
                for lane in self.lanes where lane.on { self.begin(lane) }
            }
        }
        return true
    }

    /// A part's level, 0 ... 1. Above 0 it plays (it comes in softly); at 0 it fades and rests.
    @MainActor func set(_ part: SanctumStream.Part, level: Double) {
        let lane = lane(part)
        let target = Float(max(0, min(1, level)))
        if target > 0 {
            lane.ramp?.cancel()
            lane.ramp = nil
            lane.node.volume = target
            if !lane.on {
                lane.on = true
                begin(lane)
            }
        } else if lane.on {
            lane.on = false
            fade(lane, over: 1.2)
        }
    }

    /// Begins a part from its start (it has its own fade in).
    @MainActor private func begin(_ lane: Lane) {
        guard engine.isRunning else { return }
        queue.sync {
            lane.generation += 1
            lane.pending = 0
            lane.stream = nil
        }
        lane.node.stop()
        lane.node.play()
        let seed = self.seed
        queue.async {
            lane.stream = SanctumStream(lane.part, seed: seed)
            self.fill(lane)
        }
    }

    /// Fades a part's player to silence, then stops it and lets its stream go.
    @MainActor private func fade(_ lane: Lane, over seconds: Double, then: (@MainActor () -> Void)? = nil) {
        lane.ramp?.cancel()
        let from = lane.node.volume
        let steps = max(1, Int(seconds * 30))
        lane.ramp = Task { @MainActor in
            for i in 1...steps {
                try? await Task.sleep(for: .milliseconds(33))
                if Task.isCancelled { return }
                lane.node.volume = from * Float(0.5 + 0.5 * cos(Double.pi * Double(i) / Double(steps)))
            }
            lane.node.stop()
            self.queue.async {
                lane.generation += 1
                lane.pending = 0
                lane.stream = nil
            }
            then?()
        }
    }

    /// Renders and queues pieces until three are waiting (on `queue`).
    private func fill(_ lane: Lane) {
        guard let format, let stream = lane.stream else { return }
        while lane.pending < 3 {
            let b = stream.render(seconds: 1)
            guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(b.count)), let ch = buf.floatChannelData else { return }
            buf.frameLength = AVAudioFrameCount(b.count)
            b.left.withUnsafeBufferPointer { if let p = $0.baseAddress { ch[0].update(from: p, count: b.count) } }
            b.right.withUnsafeBufferPointer { if let p = $0.baseAddress { ch[1].update(from: p, count: b.count) } }
            lane.pending += 1
            let gen = lane.generation
            lane.node.scheduleBuffer(buf, completionCallbackType: .dataConsumed) { [weak self] _ in
                guard let self else { return }
                self.queue.async {
                    guard gen == lane.generation else { return }
                    lane.pending -= 1
                    self.fill(lane)
                }
            }
        }
    }

    /// Fades everything out over `fade` seconds, then stops the engine.
    @MainActor func stop(fade seconds: Double) {
        ended = true
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        var left = lanes.filter(\.on).count
        guard left > 0 else { engine.stop(); return }
        for lane in lanes where lane.on {
            lane.on = false
            fade(lane, over: seconds) {
                left -= 1
                if left == 0 { self.engine.stop() }
            }
        }
    }
}

/// The two small switches in the cave: the music, and the effects (water and short sounds).
/// Quiet marks in the corner, in the cave's own gold: lit when on, dim with a stroke when off.
struct SanctumSoundSwitches: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var over: String? = nil

    var body: some View {
        let s = SanctumSound.state
        HStack(spacing: 6) {
            mark("music.note", on: s.music, key: "music") { SanctumSound.setMusic(!s.music, model) }
            mark("drop", on: s.effects, key: "effects") { SanctumSound.setEffects(!s.effects, model) }
        }
    }

    private func mark(_ symbol: String, on: Bool, key: String, _ action: @escaping () -> Void) -> some View {
        let label = model.t("insider.pool.sound.\(key)_\(on ? "on" : "off")")
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(p.goldHi.color(on ? (over == key ? 0.95 : 0.6) : (over == key ? 0.6 : 0.28)))
                .frame(width: 26, height: 26)
                .overlay {
                    // Off: a thin stroke through the mark (never colour alone).
                    if !on { Rectangle().fill(p.ivory.color(over == key ? 0.6 : 0.35)).frame(width: 17, height: 1).rotationEffect(.degrees(-45)) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 ? key : (over == key ? nil : over) }
        .help(label)
        .accessibilityLabel(label)
    }
}
