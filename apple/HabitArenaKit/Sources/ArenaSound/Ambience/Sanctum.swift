// The Weeping Sanctum's own sound (docs/SANCTUM_SOUND.md): its music and its water, made piece
// by piece for as long as the page is open, as a break's sound is (Stream.swift).
//
// The music is written the way sacred places sound in many cultures: a low drone that never
// moves (the ison of Byzantine chant, the tanpura, an organ's pedal), open fifths with no third
// (plainchant's organum), a Dorian mode, struck metal with a long ring (singing bowls, temple
// bells), a hummed choir, a few glass notes with long rests between them, and a stone room whose
// tail lasts about 8 seconds, as a cathedral's does. Nothing in it leads anywhere: each chord
// only rests, then gives way to the next.

import Foundation

/// The Sanctum's music: bars of 16 seconds, each on one open fifth of D Dorian.
final class SanctumScore: Score {
    let room = Room(t60: 8.0, wet: 0.5, damp: 3400, size: 1.7, predelay: 0.045)
    var musicGain: Double { Self.level }
    /// The music's level in the mix (set by measurement: tools, `arena-sounds --sanctum`).
    static let level = 1.0

    static let bar = 16.0
    /// The resting places: a root (MIDI) and the notes a glass figure may play over it. Every
    /// note is in D Dorian, and none of a place's notes rubs against its fifth.
    static let stations: [(root: Double, glass: [Double])] = [
        (50, [74, 77, 79, 81, 84, 86]),   // D and A
        (48, [72, 74, 76, 79, 81, 84]),   // C and G
        (43, [74, 79, 81, 83, 86]),       // G and D
        (45, [76, 79, 81, 84, 88]),       // A and E
        (53, [72, 77, 79, 81, 84]),       // F and C
    ]
    /// Every pitch class the piece may sound (D Dorian: D E F G A B C).
    static let mode: Set<Int> = [2, 4, 5, 7, 9, 11, 0]

    private var dice: Dice
    private var next = 0.0
    private var count = 0
    private var station = 0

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

    /// One bar: the drone, the open fifth on the organ, the choir above it, and now and then a
    /// bowl, a few glass notes or a slow harp.
    private func write(at t: Double) -> [NoteEvent] {
        // Home (D) every fourth bar; otherwise another place, never the same twice.
        if count % 4 == 0 { station = 0 } else {
            var k = dice.int(1, Self.stations.count - 1)
            if k == station { k = k % (Self.stations.count - 1) + 1 }
            station = k
        }
        let s = Self.stations[station]
        var e: [NoteEvent] = []
        // The drone: D, under everything.
        e.append(NoteEvent(at: t, voice: .sub, freq: hz(38), velocity: 0.2, length: Self.bar, reverb: 0.3))
        // The organ: the open fifth, held for the whole bar.
        // (An octave above the root: the low octave is lost on small speakers. Each bar's fifth rings into the next.)
        e.append(NoteEvent(at: t, voice: .organ, freq: hz(s.root + 12), velocity: 0.34, length: Self.bar - 0.3, pan: -0.15, reverb: 0.9))
        e.append(NoteEvent(at: t + 0.4, voice: .organ, freq: hz(s.root + 19), velocity: 0.24, length: Self.bar - 0.7, pan: 0.15, reverb: 0.9))
        // The choir: the fifth and the octave above the organ, and sometimes the ninth, coming in late and leaving early.
        e.append(NoteEvent(at: t + 1.6, voice: .choir, freq: hz(s.root + 19), velocity: 0.55, length: 10.5, pan: -0.3, reverb: 1.2))
        e.append(NoteEvent(at: t + 2.4, voice: .choir, freq: hz(s.root + 24), velocity: 0.45, length: 9.5, pan: 0.3, reverb: 1.2))
        if dice.chance(0.4) {
            e.append(NoteEvent(at: t + 5.0, voice: .choir, freq: hz(s.root + 26), velocity: 0.3, length: 6.5, reverb: 1.3))
        }
        // A bowl as the piece comes home.
        if count % 4 == 0 {
            e.append(NoteEvent(at: t + 0.05, voice: .bowl, freq: hz(count % 8 == 0 ? 50 : 57), velocity: 0.8, length: 6, reverb: 1.2))
        }
        // A few glass notes, each with two fading echoes, then a long rest.
        if dice.chance(0.8) {
            var at = t + dice.range(3.0, 6.5)
            var i = dice.int(0, s.glass.count - 1)
            let n = dice.int(2, 4)
            for k in 0..<n {
                let pan = dice.range(-0.5, 0.5)
                let voice: Voice = k % 2 == 0 ? .glass : .celesta
                let v = dice.range(0.5, 0.72)
                for (j, g) in [1.0, 0.36, 0.14].enumerated() {
                    e.append(NoteEvent(at: at + Double(j) * 0.62, voice: voice, freq: hz(s.glass[i]), velocity: v, length: 2.5,
                                       pan: j % 2 == 0 ? pan : -pan, gain: g, reverb: 1.3))
                }
                at += dice.range(0.95, 1.9)
                // The next note is a neighbour: a step up or down the place's notes.
                i = max(0, min(s.glass.count - 1, i + (dice.chance(0.5) ? 1 : -1) * dice.int(1, 2)))
            }
        } else if dice.chance(0.6) {
            // Or a slow harp, rising through the fifth.
            let at = t + dice.range(8.5, 10.5)
            for (k, step) in [24.0, 31, 36, 38].enumerated() {
                e.append(NoteEvent(at: at + Double(k) * 0.34, voice: .harp, freq: hz(s.root + step), velocity: 0.34 - 0.03 * Double(k),
                                   length: 3, pan: -0.3 + 0.2 * Double(k), reverb: 1.2, damp: 4.5))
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
/// right, and its level drifts by a hair so it is never a machine's hiss.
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
            let vl = bodyL.run(a) * 0.05 + sprayL.run(a) * 0.023
            let vr = bodyR.run(b) * 0.05 + sprayR.run(b) * 0.023
            l[i] += Float(lpL.run(vl) * flow * level)
            r[i] += Float(lpR.run(vr) * flow * level)
        }
    }
}

/// The Sanctum's sound, one part at a time, so the page can play its water while the break's
/// own music plays in place of the Sanctum's. Not thread-safe: use it from one queue.
public final class SanctumStream {
    public enum Part: Sendable { case music, water }

    public let part: Part
    private let stream: AmbienceStream

    public init(_ part: Part, seed: UInt64 = 1, fadeIn: Double = 3) {
        self.part = part
        let k = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0xD1B5_4A32_D192_ED03
        stream = AmbienceStream(score: SanctumScore(seed: k), nature: [SanctumWater(seed: k &+ 101)], seed: k, fadeIn: fadeIn,
                                parts: part == .music ? .music : .nature)
    }

    /// Seconds rendered so far.
    public var seconds: Double { stream.seconds }
    /// True once a fade out has reached silence.
    public var isFinished: Bool { stream.isFinished }
    public func fadeOut(seconds: Double) { stream.fadeOut(seconds: seconds) }
    public func render(seconds: Double) -> StereoBuffer { stream.render(seconds: seconds) }

    /// The music's notes for `seconds` (when, which voice, which MIDI note), to check and to draw.
    public static func score(seed: UInt64, seconds: Double) -> [(at: Double, voice: String, midi: Double)] {
        let k = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0xD1B5_4A32_D192_ED03
        return SanctumScore(seed: k).notes(until: seconds).map { e in
            (e.at, "\(e.voice)".split(separator: "(").first.map(String.init) ?? "", 69 + 12 * log2(e.freq / 440))
        }
    }
}
