// The Weeping Sanctum's own sound (docs/SANCTUM_SOUND.md): its music and its water, made piece
// by piece for as long as the page is open, as a break's sound is (Stream.swift).
//
// The music (its second design, November 30, 2026: Will asked for a fairy fountain, and for music
// that sits under the page's other sounds and does not cover them). A harp is the fountain: even,
// unhurried notes that fall through a chord in small steps and rise again, then rest. Around it,
// only light things: a hummed choir on the chord's root and fifth, a few piano notes with long
// rests (as in Breath of the Wild), glass notes that answer the harp's highest note, and a bowl
// each time the music comes home. Every chord is in D Dorian, a church mode, and none of them
// leads anywhere: each only rests. Plucked notes die away at once, so the bells, the choir and
// the voice of the page's moments are heard through the music, not over it.

import Foundation

/// The Sanctum's music: bars of 32 even steps, each on one chord of D Dorian.
final class SanctumScore: Score {
    let room = Room(t60: 6.5, wet: 0.42, damp: 4200, size: 1.6, predelay: 0.04)
    var musicGain: Double { Self.level }
    /// The music's level as composed: "100%". At this level its loudest moments are about as loud
    /// as the page's great moments and as the waterfall at its 100% (the loudest 300 ms: about
    /// -21 dB, by measurement: `arena-sounds --sanctum`; plucked notes are short, so its average
    /// is lower). The page plays it at rules insider.sanctum_music_volume of that.
    static let level = 1.6

    /// One harp note every `step` seconds; a bar is 32 steps.
    static let step = 0.42
    static let bar = step * 32
    /// The chords: a root (MIDI) and the pitch classes the harp plays over it. Home is D minor 9.
    static let chords: [(root: Double, tones: [Int])] = [
        (50, [2, 5, 9, 0, 4]),    // D minor 9:  D F A C E
        (45, [9, 0, 4, 7]),       // A minor 7:  A C E G
        (53, [5, 9, 0, 4]),       // F major 7:  F A C E
        (43, [7, 11, 2, 9]),      // G add 9:    G B D A
        (48, [0, 4, 7, 11, 2]),   // C major 9:  C E G B D
        (52, [4, 7, 11, 2]),      // E minor 7:  E G B D
    ]
    /// Every pitch class the piece may sound (D Dorian: D E F G A B C).
    static let mode: Set<Int> = [2, 4, 5, 7, 9, 11, 0]
    /// The harp's range (MIDI).
    static let low = 57.0, high = 91.0

    private var dice: Dice
    private var next = 0.0
    private var count = 0
    private var chord = 0

    init(seed: UInt64) { dice = Dice(seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x5A6C) }

    func begin(at t: Double) {
        count = Int(t / Self.bar)
        next = Double(count) * Self.bar
    }

    func end(at t: Double) {}

    func notes(until end: Double) -> [NoteEvent] {
        var out: [NoteEvent] = []
        while next < end {
            out += write(at: next)
            next += Self.bar
            count += 1
        }
        return out
    }

    /// The chord's notes within the harp's range, low to high.
    static func ladder(_ tones: [Int]) -> [Double] {
        stride(from: low, through: high, by: 1).filter { tones.contains(Int($0) % 12) }
    }

    /// One bar. The harp falls through the chord in groups of four (each group begins one step
    /// lower than the last), rises straight back up, and rests. Every fourth bar is home (D), with
    /// a bowl; the bar before it is thin, a breath before coming home.
    private func write(at t: Double) -> [NoteEvent] {
        if count % 4 == 0 { chord = 0 } else {
            var k = dice.int(1, Self.chords.count - 1)
            if k == chord { k = k % (Self.chords.count - 1) + 1 }
            chord = k
        }
        let c = Self.chords[chord]
        let ladder = Self.ladder(c.tones)
        let thin = count % 4 == 3
        var e: [NoteEvent] = []
        // The choir: the root and its fifth, hummed, soft. It comes in late and leaves early.
        e.append(NoteEvent(at: t + 0.6, voice: .choir, freq: hz(c.root + 12), velocity: 0.4, length: Self.bar - 4.5, pan: -0.25, reverb: 1.2))
        e.append(NoteEvent(at: t + 1.4, voice: .choir, freq: hz(c.root + 19), velocity: 0.32, length: Self.bar - 5.5, pan: 0.25, reverb: 1.2))
        // A low note under the bar, plucked and left to ring: the fountain's floor.
        e.append(NoteEvent(at: t, voice: .harp, freq: hz(c.root), velocity: 0.42, length: 4, pan: 0, reverb: 0.9, damp: 6))
        if count % 4 == 0 {
            e.append(NoteEvent(at: t + 0.05, voice: .bowl, freq: hz(count % 8 == 0 ? 50 : 57), velocity: 0.6, length: 6, reverb: 1.2))
        }
        // The harp. `steps` holds the ladder index for each of the bar's 32 steps (nil: a rest).
        var steps = [Int?](repeating: nil, count: 32)
        let top = ladder.count - 1 - dice.int(0, 2)
        if thin {
            // Only every second note of a slow fall: room to breathe.
            for k in 0..<8 { steps[k * 2] = max(0, top - k) }
        } else {
            for g in 0..<4 { for j in 0..<4 { steps[g * 4 + j] = max(0, top - g - j) } }       // the fall
            let from = max(0, top - 7)
            for k in 0..<8 { steps[16 + k] = min(ladder.count - 1, from + k) }                  // the rise
            // Steps 24 to 31 rest, but for one or two late notes on the way down again.
            if dice.chance(0.6) { steps[26] = max(0, top - 2) }
            if dice.chance(0.4) { steps[29] = max(0, top - 4) }
        }
        var highest: (at: Double, midi: Double)? = nil
        for (k, i) in steps.enumerated() {
            guard let i else { continue }
            let midi = ladder[i]
            let at = t + Double(k) * Self.step + dice.range(-0.012, 0.012)
            // A swell over each group, and higher notes a little to the right.
            let arc = 0.5 + 0.5 * sin(Double.pi * Double(k % 16) / 15)
            e.append(NoteEvent(at: at, voice: .harp, freq: hz(midi), velocity: 0.26 + 0.2 * arc, length: 1.5,
                               pan: -0.45 + 0.9 * (midi - Self.low) / (Self.high - Self.low), reverb: 1.1, damp: 2.4))
            if highest == nil || midi > highest!.midi { highest = (at, midi) }
        }
        // Glass answers the harp's highest note, an octave up, with two fading echoes.
        if let h = highest, !thin, dice.chance(0.7) {
            for (j, g) in [1.0, 0.4, 0.16].enumerated() {
                e.append(NoteEvent(at: h.at + 0.21 + Double(j) * 0.63, voice: .glass, freq: hz(min(103, h.midi + 12)), velocity: 0.5, length: 2.5,
                                   pan: j % 2 == 0 ? 0.4 : -0.4, gain: g, reverb: 1.4))
            }
        }
        // The piano: two or three notes of the chord in the rest at the bar's end, then silence.
        if !thin, dice.chance(0.55) {
            var i = dice.int(ladder.count / 3, max(ladder.count / 3, ladder.count - 4))
            var at = t + Self.step * 24.5
            for _ in 0..<dice.int(2, 3) {
                e.append(NoteEvent(at: at, voice: .piano, freq: hz(ladder[i]), velocity: dice.range(0.3, 0.42), length: 2.2, pan: dice.range(-0.2, 0.2), reverb: 1.2))
                at += Self.step * Double(dice.int(2, 3))
                i = max(0, min(ladder.count - 1, i + (dice.chance(0.6) ? 1 : -1)))
            }
        }
        return e
    }
}

/// Water sounds made from a sine that rises as a bubble closes.
enum Water {
    /// One drop into still water: a short tone that rises, then is gone.
    static func drip(_ f: Double, rise: Double = 0.5, t60: Double = 0.07, seed: UInt64 = 1) -> [Float] {
        let n = max(1, Int((t60 * 1.6 + 0.01) * soundRate))
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        let decay = pow(0.001, 1 / (t60 * soundRate))
        var amp = 1.0
        for i in 0..<n {
            let t = Double(i) / soundRate
            phase += 2 * Double.pi * f * (1 + rise * min(1, t / 0.025)) / soundRate
            let attack = min(1, Double(i) / (0.0015 * soundRate))
            out[i] = Float(sin(phase) * amp * attack)
            amp *= decay
        }
        return out
    }
}

/// The Sanctum's water: the thin falls from the Saint's hands, as one steady, soft rush. Nothing
/// else: no bubbles and no drops (Will, November 30, 2026: they drew the ear). It is noise through
/// two wide bands (the body of falling water, and its fine spray), a little different left and
/// right, and its level drifts by a hair so it is never a machine's hiss. As composed ("100%") it
/// is as loud as the music at its 100%; the page plays it at rules insider.sanctum_water_volume.
final class SanctumWater: NatureLayer {
    private var nl: Noise, nr: Noise
    private var bodyL = Biquad(.bandpass, 900, q: 0.5), bodyR = Biquad(.bandpass, 1000, q: 0.5)
    private var sprayL = Biquad(.bandpass, 2600, q: 0.6), sprayR = Biquad(.bandpass, 2900, q: 0.6)
    private var lpL = Biquad(.lowpass, 5200), lpR = Biquad(.lowpass, 5200)
    private var flow = 1.0
    private let level: Double

    init(seed: UInt64, level: Double = 1) {
        nl = Noise(seed: seed &+ 5)
        nr = Noise(seed: seed &+ 6)
        self.level = level
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        for i in 0..<count {
            let s = start + i
            if s % 256 == 0 {
                let t = Double(s) / soundRate
                flow = 1 + 0.06 * sin(2 * Double.pi * t / 47) + 0.04 * sin(2 * Double.pi * t / 19 + 2)
            }
            let a = nl.pink(), b = nr.pink()
            let vl = bodyL.run(a) * 0.4 + sprayL.run(a) * 0.185
            let vr = bodyR.run(b) * 0.4 + sprayR.run(b) * 0.185
            l[i] += Float(lpL.run(vl) * flow * level)
            r[i] += Float(lpR.run(vr) * flow * level)
        }
    }
}

/// The sound of a prayer, for as long as the Saint reads: the Keeper's low hummed line, which
/// circles D and never arrives, over a held fifth, with a high, even shimmer of glass above it
/// (light, waiting). Bars of 8 seconds; it goes on until it is faded out.
final class PrayerScore: Score {
    let room = Room(t60: 7.0, wet: 0.5, damp: 3600, size: 1.6, predelay: 0.04)
    var musicGain: Double { 2.2 }
    static let bar = 8.0
    /// The hummed line, one note a bar (MIDI): D E D C, D F E D.
    static let line: [Double] = [50, 52, 50, 48, 50, 53, 52, 50]
    /// The shimmer's notes, in turn.
    static let shimmer: [Double] = [86, 93, 91, 93]

    private var dice: Dice
    private var next = 0.0
    private var count = 0

    init(seed: UInt64) { dice = Dice(seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x7A11) }

    func begin(at t: Double) {
        count = Int(t / Self.bar)
        next = Double(count) * Self.bar
    }

    func end(at t: Double) {}

    func notes(until end: Double) -> [NoteEvent] {
        var e: [NoteEvent] = []
        while next < end {
            let t = next
            // The held fifth (D and A), and the hummed line over it.
            e.append(NoteEvent(at: t, voice: .organ, freq: hz(50), velocity: 0.22, length: Self.bar - 0.2, reverb: 0.9))
            e.append(NoteEvent(at: t, voice: .choir, freq: hz(57), velocity: 0.4, length: Self.bar - 0.6, pan: 0.25, reverb: 1.2))
            e.append(NoteEvent(at: t + 0.2, voice: .choir, freq: hz(Self.line[count % Self.line.count]), velocity: 0.7, length: Self.bar - 1.2,
                               pan: -0.2, reverb: 1.1))
            // The shimmer: one soft glass note every half second, left and right in turn.
            for k in 0..<16 {
                e.append(NoteEvent(at: t + Double(k) * 0.5 + dice.range(-0.02, 0.02), voice: .celesta, freq: hz(Self.shimmer[k % Self.shimmer.count]),
                                   velocity: 0.2 + 0.08 * sin(Double(k) * 0.8), length: 1.2, pan: k % 2 == 0 ? -0.5 : 0.5, reverb: 1.4))
            }
            // A bowl every second bar: the prayer is still going on.
            if count % 2 == 1 { e.append(NoteEvent(at: t + 0.05, voice: .bowl, freq: hz(57), velocity: 0.5, length: 5, reverb: 1.2)) }
            next += Self.bar
            count += 1
        }
        return e
    }
}

/// The Sanctum's sound, one part at a time, so the page can play its water while the break's
/// own music plays in place of the Sanctum's. Not thread-safe: use it from one queue.
public final class SanctumStream {
    /// The music; the waterfall; and the sound of a prayer while the Saint reads (an effect).
    public enum Part: Sendable { case music, water, prayer }

    public let part: Part
    private let stream: AmbienceStream

    public init(_ part: Part, seed: UInt64 = 1, fadeIn: Double = 3) {
        self.part = part
        let k = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0xD1B5_4A32_D192_ED03
        switch part {
        case .prayer:
            stream = AmbienceStream(score: PrayerScore(seed: k), nature: [], seed: k, fadeIn: min(fadeIn, 1.5), parts: .music)
        case .music, .water:
            stream = AmbienceStream(score: SanctumScore(seed: k), nature: [SanctumWater(seed: k &+ 101)], seed: k, fadeIn: fadeIn,
                                    parts: part == .music ? .music : .nature)
        }
    }

    /// Seconds rendered so far.
    public var seconds: Double { stream.seconds }
    /// True once a fade out has reached silence.
    public var isFinished: Bool { stream.isFinished }
    public func fadeOut(seconds: Double) { stream.fadeOut(seconds: seconds) }
    public func render(seconds: Double) -> StereoBuffer { stream.render(seconds: seconds) }

    /// The music's notes for `seconds` (when, which voice, which MIDI note), to check and to draw.
    public static func score(_ part: Part = .music, seed: UInt64, seconds: Double) -> [(at: Double, voice: String, midi: Double)] {
        let k = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0xD1B5_4A32_D192_ED03
        let score: Score = part == .prayer ? PrayerScore(seed: k) : SanctumScore(seed: k)
        return score.notes(until: seconds).map { e in
            (e.at, "\(e.voice)".split(separator: "(").first.map(String.init) ?? "", 69 + 12 * log2(e.freq / 440))
        }
    }
}
