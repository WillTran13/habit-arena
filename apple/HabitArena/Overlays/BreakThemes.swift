// Break themes (asked for on November 24, 2026; docs/BREAK_THEMES.md): which of the ten scenes a
// break shows, its sound on normal audio, the free break, and their settings.

import ArenaSound
import AVFoundation
import SwiftUI

// MARK: - Which theme

/// The themes in play and the shuffle, kept on this Mac like the sound switch. Settings can keep
/// one theme, or turn single themes off (at least one stays on).
@MainActor
enum BreakThemes {
    static func off(_ model: AppModel) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: model.stateKey("break.themes.off")) ?? [])
    }

    static func setOff(_ ids: Set<String>, _ model: AppModel) {
        let known = ids.intersection(BreakTheme.ids)
        guard known.count < BreakTheme.ids.count else { return }   // one always stays on
        UserDefaults.standard.set(Array(known).sorted(), forKey: model.stateKey("break.themes.off"))
    }

    /// The theme every break shows, or nil for the shuffle.
    static func kept(_ model: AppModel) -> BreakTheme? {
        UserDefaults.standard.string(forKey: model.stateKey("break.themes.keep")).flatMap(BreakTheme.init(rawValue:))
    }

    static func setKept(_ theme: BreakTheme?, _ model: AppModel) {
        if let theme { UserDefaults.standard.set(theme.rawValue, forKey: model.stateKey("break.themes.keep")) }
        else { UserDefaults.standard.removeObject(forKey: model.stateKey("break.themes.keep")) }
    }

    static func inPlay(_ model: AppModel) -> [String] {
        let o = off(model)
        let ids = BreakTheme.ids.filter { !o.contains($0) }
        return ids.isEmpty ? BreakTheme.ids : ids
    }

    /// The theme for a break that starts now: the kept one, or the next card of the shuffle.
    static func next(_ model: AppModel) -> BreakTheme {
        if let k = kept(model) { return k }
        let d = UserDefaults.standard, key = model.stateKey("break.themes.shuffle")
        var shuffle = d.data(forKey: key).flatMap { try? JSONDecoder().decode(ThemeShuffle.self, from: $0) } ?? ThemeShuffle()
        let id = shuffle.draw(from: inPlay(model)) ?? BreakTheme.petals.rawValue
        if let data = try? JSONEncoder().encode(shuffle) { d.set(data, forKey: key) }
        return BreakTheme(rawValue: id) ?? .petals
    }

    static func name(_ theme: BreakTheme, _ model: AppModel) -> String { model.t("break_themes.\(theme.rawValue)") }
}

// MARK: - The sound

/// The break's sound: the theme's own music and nature (ArenaSound/Ambience), made as it plays,
/// for as long as the break lasts. It plays as normal audio (Will chose that on November 24, 2026:
/// exact timing for music; AirPods may switch to the Mac during a break). It starts with the break
/// screen and follows the break, not the screen (November 27, 2026): it plays on when the screen
/// hides, and stops when the break ends (a soft bell), is skipped or done, or you mute it. Its
/// switch and its own volume are on the break screen, the pill at the bottom of the window and the
/// menu bar (BreakSoundControl). The app's short chimes stay sound effects.
@MainActor
enum BreakAmbience {
    private static var music: BreakMusic?
    private static var endTask: Task<Void, Never>?
    /// What every sound control shows, so the break screen, the pill and the menu bar agree.
    static let state = BreakSoundState()

    /// The break screen's own switch (Settings > Sound > Break is the same one), under the app's
    /// sound switch.
    static func isOn(_ model: AppModel) -> Bool {
        SoundPlayer.shared.isOn && (UserDefaults.standard.object(forKey: model.stateKey("break.sound")) as? Bool ?? true)
    }

    static func set(_ on: Bool, _ model: AppModel) {
        UserDefaults.standard.set(on, forKey: model.stateKey("break.sound"))
        if on { start(model) } else { stop() }
    }

    /// The music's own level, 0 ... 1, kept on this Mac (rules match.break_volume_default until
    /// you move a break volume slider). It is under the app's switch and the Mac's own volume.
    static func volume(_ model: AppModel) -> Double {
        let v = UserDefaults.standard.object(forKey: model.stateKey("break.volume")) as? Double
            ?? model.rules.at("match.break_volume_default").double ?? 1
        return max(0, min(1, v))
    }

    static func setVolume(_ v: Double, _ model: AppModel) {
        let v = max(0, min(1, v))
        UserDefaults.standard.set(v, forKey: model.stateKey("break.volume"))
        state.volume = v
        music?.setLevel(v)
    }

    /// Reads the saved volume into the controls (at launch).
    static func load(_ model: AppModel) { state.volume = volume(model) }

    /// For the self-test: the level the music plays at now, or nil with no music.
    static var level: Double? { music?.level }

    /// The break screen's sound button for these switches: whether it shows the sound on, whether
    /// it can be pressed, and its label (a recall.* key). With the app's sound off (Settings >
    /// Sound) a break plays nothing, so the button shows the sound off, cannot be pressed, and
    /// says why. (It could be pressed: it then showed the sound on while the break stayed silent.)
    static func control(appSound: Bool, breakSound: Bool) -> (on: Bool, enabled: Bool, label: String) {
        guard appSound else { return (false, false, "recall.sound_app_off") }
        return (breakSound, true, breakSound ? "recall.sound_off" : "recall.sound_on")
    }

    /// Starts the music (if the break is not over and sound is on) and plans the bell.
    static func start(_ model: AppModel) {
        guard isOn(model), let r = model.recall, let started = r.started else { return }
        let left = Double(r.minutes * 60) - Date().timeIntervalSince(started)
        guard left > 1 else { return }
        let theme = BreakTheme(rawValue: r.theme ?? "") ?? .petals
        if music == nil {
            // The same break, the same music: the seed comes from when it started, and the music
            // picks up where the break is (after Esc, the sound turned off and on again, or a new
            // output: BreakMusic.realign), in the part of its form that time belongs to, with the
            // same motifs.
            // It knows when the break ends, so it closes on its home chord there.
            // It runs on the scene's clock (seconds since the start of the UTC day, as SceneClock
            // counts): its bed breathes with the light, the shore's waves and the campfire's pops
            // come with the picture.
            let m = BreakMusic(theme: theme, seed: UInt64(max(1, started.timeIntervalSinceReferenceDate.rounded())),
                               from: max(0, Date().timeIntervalSince(started)), ending: Double(r.minutes * 60),
                               sceneClock: started.timeIntervalSinceReferenceDate - SceneClock(started).day)
            state.volume = volume(model)
            m.setLevel(state.volume)
            m.start()
            music = m
        }
        state.playing = true
        endTask?.cancel()
        // The end rings with the screen shown or hidden: the music plays on when it hides.
        endTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled else { return }
            if let m = music {
                // The piece closes on its home chord and rings its own bell, in its key (the
                // app's bell, A and E, rubbed against some of the home chords): let it ring out.
                m.stop(fade: 6)
                music = nil
            } else {
                Sound.play(.breakEnd)
            }
            state.playing = false
        }
    }

    static func stop() {
        endTask?.cancel()
        endTask = nil
        state.playing = false
        fadeOut()
    }

    private static func fadeOut() {
        music?.stop(fade: 3)
        music = nil
    }

    /// For the self-test: a few seconds of a theme's sound, rendered offline and never played.
    static func offlineCheck(_ theme: BreakTheme = .petals) -> String {
        let s = AmbienceStream(theme: theme, seed: 1)
        _ = s.render(seconds: 6)
        let b = s.render(seconds: 4)
        let m = SoundMeter.measure(b)
        let finite = b.left.allSatisfy(\.isFinite) && b.right.allSatisfy(\.isFinite)
        return String(format: "%@: peak %.1f dB, loudest %.1f dB, %@", theme.rawValue, m.peakDB, m.loudDB, finite ? "finite" : "NOT FINITE")
    }
}

/// The break sound as the controls see it. BreakAmbience changes it; the views follow it.
@MainActor
@Observable
final class BreakSoundState {
    /// The music plays now: a started break, its sound on, the piece not over.
    var playing = false
    /// 0 ... 1: the music's own level (BreakAmbience.volume).
    var volume: Double = 1
}

/// Plays one theme's sound on an audio engine. A serial queue renders it a second at a time and
/// keeps three seconds queued, so the player always has the next piece and there is no seam.
/// Its state is only touched on `queue` (the stream, the counts) or on the main thread (the
/// engine's start and stop), hence @unchecked.
final class BreakMusic: @unchecked Sendable {
    let theme: BreakTheme
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: soundRate, channels: 2)
    private let queue = DispatchQueue(label: "HabitArena.BreakMusic", qos: .userInitiated)
    private let seed: UInt64, ending: Double?, sceneClock: Double
    /// When the piece began on the wall clock (the break's start).
    let zero: Date
    // Touched on `queue` only.
    /// The theme's sound: its recorded music if the bundle has it (RecordedBreaks), else its coded music.
    private var stream: BreakSoundSource
    private var streamFrom: Double
    private var running = false
    private var pending = 0
    private var generation = 0
    private var observer: NSObjectProtocol?
    /// The break volume, 0 ... 1 (main thread). The test copies play at 0 (SoundPlayer.muted).
    private(set) var level: Double = 1
    private var outputLevel: Float = 1

    init(theme: BreakTheme, seed: UInt64, from: Double = 0, ending: Double? = nil, sceneClock: Double = 0) {
        self.theme = theme
        self.seed = seed
        self.ending = ending
        self.sceneClock = sceneClock
        zero = Date().addingTimeInterval(-max(0, from))
        streamFrom = max(0, from)
        stream = RecordedBreaks.source(theme: theme, seed: seed, from: from, ending: ending, sceneClock: sceneClock)
        engine.attach(player)
        if let format { engine.connect(player, to: engine.mainMixerNode, format: format) }
    }

    /// Where the music is in its piece, as rendered: seconds from its start (on `queue`).
    var streamTime: Double { streamFrom + stream.seconds }

    /// Begins the piece again where the break is at `now`, as a break picked up after Esc does
    /// (on `queue`). After an output change the queued seconds are dropped and the output was
    /// silent for a moment; going on from the stream ran up to 3 seconds off the picture (the
    /// waves, the pops, the light) and the break's end.
    func realign(now: Date) {
        streamFrom = max(0, now.timeIntervalSince(zero))
        stream = RecordedBreaks.source(theme: theme, seed: seed, from: streamFrom, ending: ending, sceneClock: sceneClock)
    }

    /// The music's own level, on the mixer: the fades work on the player, so the two never fight.
    @MainActor func setLevel(_ v: Double) {
        level = max(0, min(1, v))
        outputLevel = SoundPlayer.shared.muted ? 0 : Float(level)
        engine.mainMixerNode.outputVolume = outputLevel
    }

    func start() {
        guard format != nil else { return }
        do { try engine.start() } catch { return }
        player.play()
        // A new output (AirPods in or out) stops the engine: start again with fresh pieces, from
        // where the break is now (realign), so the sound keeps time with the picture.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.queue.async {
                self.generation += 1
                self.pending = 0
                self.realign(now: Date())
                DispatchQueue.main.async {
                    self.player.stop()
                    // play() on a stopped engine ends the app ("player started when engine not
                    // running"). If no output can start yet, stay quiet: the next change, when
                    // an output appears, tries again.
                    guard (try? self.engine.start()) != nil, self.engine.isRunning else { return }
                    self.engine.mainMixerNode.outputVolume = self.outputLevel
                    self.player.play()
                    self.queue.async { self.fill() }
                }
            }
        }
        queue.async {
            self.running = true
            self.fill()
        }
    }

    /// Renders and queues pieces until three are waiting (on `queue`).
    private func fill() {
        guard running, let format else { return }
        while pending < 3 && !stream.isFinished {
            let b = stream.render(seconds: 1)
            guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(b.count)), let ch = buf.floatChannelData else { return }
            buf.frameLength = AVAudioFrameCount(b.count)
            b.left.withUnsafeBufferPointer { if let p = $0.baseAddress { ch[0].update(from: p, count: b.count) } }
            b.right.withUnsafeBufferPointer { if let p = $0.baseAddress { ch[1].update(from: p, count: b.count) } }
            pending += 1
            let gen = generation
            player.scheduleBuffer(buf, completionCallbackType: .dataConsumed) { [weak self] _ in
                guard let self else { return }
                self.queue.async {
                    guard gen == self.generation else { return }
                    self.pending -= 1
                    self.fill()
                }
            }
        }
    }

    /// Fades the player out over `fade` seconds, then stops it all.
    func stop(fade: Double) {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        let steps = max(1, Int(fade * 30))
        let from = player.volume
        Task { @MainActor in
            for i in 1...steps {
                try? await Task.sleep(for: .milliseconds(33))
                let x = Double(i) / Double(steps)
                self.player.volume = from * Float(0.5 + 0.5 * cos(Double.pi * x))
            }
            self.queue.async {
                self.running = false
                self.generation += 1
            }
            self.player.stop()
            self.engine.stop()
        }
    }
}

// MARK: - The free break

/// Take a break any time (asked for on November 24, 2026): pick 5, 10, 15 or 20 minutes (rules
/// match.free_break_minutes). No points and nothing in the log; the scene and sound are the same.
struct FreeBreakRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "leaf").font(.system(size: 11)).foregroundStyle(p.slate.color)
            Text(model.t("recall.free_start")).font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
                .lineLimit(1).fixedSize()
            Spacer(minLength: 4)
            ForEach(model.freeBreakMinutes, id: \.self) { m in
                Button("\(m)") { model.startFreeBreak(minutes: m) }.arenaButton(.ghost, .sm)
                    .help(model.t("recall.minutes", ["min": m]))
                    .accessibilityLabel(model.t("recall.minutes", ["min": m]))
            }
            Text(model.t("recall.min_unit")).font(.body(12)).foregroundStyle(p.slate.color).fixedSize()
        }
        .help(model.t("recall.free_hint"))
    }
}

// MARK: - Settings > Break screen

/// Shuffle (every scene once before any comes again) or keep one scene, and which scenes are in
/// the shuffle, each with a still preview. These live on this Mac, like the sound settings.
struct BreakThemeGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    @State private var kept = ""
    @State private var off: Set<String> = []

    var body: some View {
        SettingsGroup(title: model.t("settings.break_title")) {
            SettingRow(label: model.t("settings.break_scene"), hint: model.t("settings.break_scene_hint")) {
                if snap {
                    Text(kept.isEmpty ? model.t("settings.break_shuffle") : BreakThemes.name(BreakTheme(rawValue: kept) ?? .petals, model))
                        .font(.body(13)).foregroundStyle(p.ivory.color)
                } else {
                    Picker("", selection: $kept) {
                        Text(model.t("settings.break_shuffle")).tag("")
                        ForEach(BreakTheme.allCases, id: \.self) { t in Text(BreakThemes.name(t, model)).tag(t.rawValue) }
                    }
                    .labelsHidden()
                    .frame(width: 200)
                    .onChange(of: kept) { _, v in BreakThemes.setKept(BreakTheme(rawValue: v), model) }
                }
            }
            ForEach(BreakTheme.allCases, id: \.self) { t in
                SettingRow(label: BreakThemes.name(t, model)) {
                    HStack(spacing: 12) {
                        // The scene's picture (thumb.jpg), never its live art: ten scenes at once.
                        // A drawn scene (no painted art) is drawn at four times the size and scaled
                        // down, so stars and flakes keep their proportions.
                        BreakScene(theme: t, still: true, time: 120, picture: true)
                            .frame(width: 288, height: 180)
                            .scaleEffect(0.25)
                            .frame(width: 72, height: 45)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(p.ivory.color(0.12), lineWidth: 1))
                        SoundSwitch(on: !off.contains(t.rawValue)) { v in
                            var o = off
                            if v { o.remove(t.rawValue) } else if o.count < BreakTheme.allCases.count - 1 { o.insert(t.rawValue) }
                            off = o
                            BreakThemes.setOff(o, model)
                        }
                    }
                }
                .opacity(kept.isEmpty ? 1 : 0.45)
                .disabled(!kept.isEmpty)
            }
        }
        .onAppear {
            kept = BreakThemes.kept(model)?.rawValue ?? ""
            off = BreakThemes.off(model)
        }
    }
}
