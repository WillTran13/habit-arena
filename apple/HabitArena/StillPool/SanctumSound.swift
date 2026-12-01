// The Weeping Sanctum's sound (docs/SANCTUM_SOUND.md), in three parts, each with its own switch in
// the cave itself (SanctumSoundSwitches):
//   1. Music: the Sanctum's own piece: Will's recorded takes (SanctumRecorded, FilePiece), or the
//      coded piece if they are missing (ArenaSound's SanctumStream, .music). It rests while a
//      break's music plays, so two pieces never play at once.
//   2. Waterfall: the falls from the Saint's hands (SanctumStream, .water).
//   3. Effects: every sound of a moment (coming in, the answer, a lotus released ...) and the
//      sound of a prayer, which lasts for as long as the Saint reads (SanctumStream, .prayer).
// The waterfall and the effects play on while a break's music plays. With all three on, the
// effects are the loudest: the music plays at half their level and the waterfall at three tenths
// (rules insider.sanctum_music_volume, sanctum_water_volume; each part's "100%" is the same
// loudness, by measurement). All are under the app's own sound switch (Settings > Sound). The
// music, the waterfall and the prayer play as normal audio, as a break's music does; the short
// sounds are sound effects (SoundPlayer).

import ArenaCore
import ArenaSound
import AVFoundation
import SwiftUI

/// The three switches, for the controls in the cave.
@MainActor
@Observable
final class SanctumSoundState {
    var music = true
    var water = true
    var effects = true
}

@MainActor
enum SanctumSound {
    static let state = SanctumSoundState()
    private static var player: SanctumPlayer?
    private static var inside = false
    /// A prayer is going on (the Saint reads): its sound plays until the answer.
    private static var praying = false
    /// The music steps back until then, under a great moment's sound (the answer, a lotus released).
    private static var softUntil = Date.distantPast

    /// The sounds of the page that are long enough to be made ahead of their moment.
    private static let long: [SoundCue] = [.sanctumPray, .sanctumAnswer, .sanctumRelease, .sanctumBless, .sanctumRecall, .sanctumLeave]

    private static func read(_ name: String, _ model: AppModel) -> Bool {
        UserDefaults.standard.object(forKey: model.stateKey(name)) as? Bool ?? true
    }

    static func load(_ model: AppModel) {
        state.music = read("sanctum.music", model)
        state.water = read("sanctum.water", model)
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
        refresh(model)
    }

    static func setWater(_ on: Bool, _ model: AppModel) {
        UserDefaults.standard.set(on, forKey: model.stateKey("sanctum.water"))
        state.water = on
        refresh(model)
    }

    /// A prayer begins or ends: its long sound plays for as long as the Saint reads.
    static func prayer(_ on: Bool, _ model: AppModel) {
        praying = on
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
        praying = false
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
        let water = app && state.water
        let prayer = app && state.effects && praying
        guard music || water || prayer else {
            player?.stop(fade: 1.2)
            player = nil
            return
        }
        if player == nil {
            let p = SanctumPlayer(seed: UInt64(max(1, Date().timeIntervalSinceReferenceDate.rounded())), silent: SoundPlayer.shared.silentTest)
            guard p.start() else { return }
            player = p
        }
        // During a prayer the music fades slowly to silence (it keeps its place and comes back
        // when the prayer is done); under a great moment it steps back, so that is heard through.
        let soft = Date() < softUntil ? model.rules.at("insider.sanctum_music_under").double ?? 0.45 : 1
        let slow = model.rules.at("insider.sanctum_music_fade_seconds").double ?? 3
        if music && praying {
            player?.set(.music, level: 0, keep: true, over: slow)
        } else {
            player?.set(.music, level: music ? (model.rules.at("insider.sanctum_music_volume").double ?? 0.5) * soft : 0, over: slow)
        }
        player?.set(.water, level: water ? model.rules.at("insider.sanctum_water_volume").double ?? 0.3 : 0)
        player?.set(.prayer, level: prayer ? model.rules.at("insider.sanctum_prayer_volume").double ?? 0.7 : 0)
    }

    /// A sound of the page, if the effects are on.
    static func play(_ cue: SoundCue) {
        guard state.effects else { return }
        Sound.play(cue)
    }

    /// A great moment's sound (the answer, a lotus released): the music steps back under it for
    /// `seconds`, then returns.
    static func moment(_ cue: SoundCue, seconds: Double, _ model: AppModel) {
        guard state.effects else { return }
        Sound.play(cue)
        softUntil = Date().addingTimeInterval(seconds)
        refresh(model)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds + 0.05))
            refresh(model)
        }
    }

    /// For the self-test: the parts playing now.
    /// For the self-test: the parts that play from Will's recordings.
    static var recorded: (music: Bool, prayer: Bool) { (SanctumRecorded.parts[.music] != nil, SanctumRecorded.parts[.prayer] != nil) }

    static var playing: (music: Bool, water: Bool, prayer: Bool) {
        (player?.isOn(.music) ?? false, player?.isOn(.water) ?? false, player?.isOn(.prayer) ?? false)
    }
}

/// Plays the Sanctum's music, waterfall and prayer on one audio engine, each on its own player with its own
/// level, so one can rest while the other plays. A serial queue renders each a second at a time
/// and keeps three seconds queued (as BreakMusic does). A lane's stream and counts are touched
/// only on `queue`; the engine and the players only on the main thread, hence @unchecked.
final class SanctumPlayer: @unchecked Sendable {
    private final class Lane {
        let part: SanctumStream.Part
        let node = AVAudioPlayerNode()
        var on = false                 // main
        var goal: Float = 0            // main: the level it plays at, or is on its way to
        var ramp: Task<Void, Never>?   // main
        var stream: SanctumSource?     // queue
        /// Its recorded takes, if the bundle has them (the music, the prayer); else the coded stream.
        let recorded: SanctumRecorded.Part?
        let format: AVAudioFormat?
        var pending = 0                // queue
        var generation = 0             // queue
        init(_ part: SanctumStream.Part) {
            self.part = part
            recorded = SanctumRecorded.parts[part]
            format = AVAudioFormat(standardFormatWithSampleRate: recorded?.rate ?? soundRate, channels: 2)
        }
    }

    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "HabitArena.SanctumSound", qos: .userInitiated)
    private let lanes: [Lane] = [Lane(.music), Lane(.water), Lane(.prayer)]
    private let seed: UInt64
    private var observer: NSObjectProtocol?
    private var ended = false

    init(seed: UInt64, silent: Bool) {
        self.seed = seed
        for lane in lanes {
            engine.attach(lane.node)
            if let format = lane.format { engine.connect(lane.node, to: engine.mainMixerNode, format: format) }
        }
        engine.mainMixerNode.outputVolume = silent ? 0 : 1
    }

    private func lane(_ part: SanctumStream.Part) -> Lane { lanes[part == .music ? 0 : part == .water ? 1 : 2] }

    @MainActor func isOn(_ part: SanctumStream.Part) -> Bool { lane(part).on }

    /// The part plays from Will's recordings (not from code).
    func isRecorded(_ part: SanctumStream.Part) -> Bool { lane(part).recorded != nil }

    /// Starts the engine. False if no output can start.
    @MainActor func start() -> Bool {
        guard lanes.allSatisfy({ $0.format != nil }), (try? engine.start()) != nil, engine.isRunning else { return false }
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

    /// A part's level, 0 ... 1. Above 0 it plays (it comes in softly, and a new level is reached
    /// smoothly); at 0 it fades and rests.
    /// `keep`: at 0 it only falls silent and plays on unheard, to come back where it is (the music
    /// during a prayer). `over`: seconds to come back from silence, or to fall silent with `keep`.
    @MainActor func set(_ part: SanctumStream.Part, level: Double, keep: Bool = false, over slow: Double = 1.6) {
        let lane = lane(part)
        let target = Float(max(0, min(1, level)))
        if target == 0, keep {
            if lane.on, lane.goal != 0 {
                lane.goal = 0
                glide(lane, to: 0, over: slow, thenStop: false)
            }
            return
        }
        if target > 0 {
            if !lane.on {
                lane.ramp?.cancel()
                lane.ramp = nil
                lane.on = true
                lane.node.volume = target
                begin(lane)
            } else if abs(lane.goal - target) > 0.001 {
                glide(lane, to: target, over: target < lane.goal ? 0.5 : (lane.goal == 0 ? slow : 1.6), thenStop: false)
            }
            lane.goal = target
        } else if lane.on {
            lane.on = false
            lane.goal = 0
            glide(lane, to: 0, over: 1.2, thenStop: true)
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
            lane.stream = lane.recorded.flatMap { FilePiece($0, seed: seed) } ?? SanctumStream(lane.part, seed: seed)
            self.fill(lane)
        }
    }

    /// Moves a part's player to a level over `seconds`. `thenStop`: at the end (silence) it stops
    /// and lets its stream go.
    @MainActor private func glide(_ lane: Lane, to target: Float, over seconds: Double, thenStop: Bool, then: (@MainActor () -> Void)? = nil) {
        lane.ramp?.cancel()
        let from = lane.node.volume
        let steps = max(1, Int(seconds * 30))
        lane.ramp = Task { @MainActor in
            for i in 1...steps {
                try? await Task.sleep(for: .milliseconds(33))
                if Task.isCancelled { return }
                let x = Float(0.5 - 0.5 * cos(Double.pi * Double(i) / Double(steps)))
                lane.node.volume = from + (target - from) * x
            }
            guard thenStop else { return }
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
        guard let format = lane.format, let stream = lane.stream else { return }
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
            lane.goal = 0
            glide(lane, to: 0, over: seconds, thenStop: true) {
                left -= 1
                if left == 0 { self.engine.stop() }
            }
        }
    }
}

/// The three small switches in the cave: the music, the waterfall, and the sound effects.
/// Quiet marks in the corner, in the cave's own gold: lit when on, dim with a stroke when off.
struct SanctumSoundSwitches: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var over: String? = nil

    var body: some View {
        let s = SanctumSound.state
        HStack(spacing: 6) {
            mark("music.note", on: s.music, key: "music") { SanctumSound.setMusic(!s.music, model) }
            mark("drop", on: s.water, key: "water") { SanctumSound.setWater(!s.water, model) }
            mark("bell", on: s.effects, key: "effects") { SanctumSound.setEffects(!s.effects, model) }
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
