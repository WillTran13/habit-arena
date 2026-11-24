// The ten break pieces (docs/BREAK_THEMES.md, docs/BREAK_RESEARCH.md). Original music, made
// fresh from a seed each break: the harmony cycles slowly, the busy layers enter one by one
// (a slow build), thin out every few minutes for a breath, and the melodies are walked from the
// scale, never looped. The tempo starts near 60 beats a minute and slows over six minutes.

import Foundation

/// A chord: a root (MIDI) and its tones in semitones above the root.
struct Chord {
    var root: Double
    var tones: [Double]

    /// Every note of the chord between lo and hi (MIDI), low to high.
    func notes(_ lo: Double, _ hi: Double) -> [Double] {
        var out = Set<Double>()
        for t in tones {
            var m = root + t
            while m - 12 >= lo { m -= 12 }
            while m < lo { m += 12 }
            while m <= hi { out.insert(m); m += 12 }
        }
        return out.sorted()
    }

    /// The pitch classes (0 ... 11).
    var classes: Set<Int> { Set(tones.map { (Int(root + $0) % 12 + 12) % 12 }) }

    /// The root in the octave between lo and lo + 12.
    func bass(_ lo: Double) -> Double {
        var m = root
        while m < lo { m += 12 }
        while m >= lo + 12 { m -= 12 }
        return m
    }
}

/// Every note of a mode (steps above `root`) between lo and hi.
func scale(_ root: Double, _ steps: [Double], _ lo: Double, _ hi: Double) -> [Double] {
    var out: [Double] = []
    for octave in -8...8 {
        for s in steps {
            let m = root + s + 12 * Double(octave)
            if m >= lo && m <= hi { out.append(m) }
        }
    }
    return out.sorted()
}

/// A melody that walks the scale: mostly steps, sometimes a leap, chord tones on strong beats,
/// phrases of a few notes with rests between, never far from the middle of its range.
final class Melody {
    var prev: Double?
    private var left = 0
    private var rest = 0
    let shortest: Int, longest: Int

    init(phrase: ClosedRange<Int> = 3...7) {
        shortest = phrase.lowerBound
        longest = phrase.upperBound
    }

    /// The next note, or nil for a rest.
    func next(_ pool: [Double], chord: Chord, strong: Bool, dice: inout Dice) -> Double? {
        guard let lo = pool.first, let hi = pool.last else { return nil }
        if rest > 0 { rest -= 1; return nil }
        if left == 0 { left = dice.int(shortest, longest) }
        let mid = (lo + hi) / 2
        let tones = chord.classes
        var weights: [Double] = []
        for p in pool {
            var w = 1.0
            if let q = prev {
                let d = abs(p - q)
                w = d == 0 ? 0.25 : d <= 2 ? 3 : d <= 4 ? 2 : d <= 7 ? 0.7 : 0.08
            }
            if strong && tones.contains((Int(p) % 12 + 12) % 12) { w *= 2.5 }
            w *= exp(-pow((p - mid) / 9, 2) * 0.5)
            weights.append(w)
        }
        let total = weights.reduce(0, +)
        var x = dice.unit() * total
        var note = pool[pool.count / 2]
        for (k, w) in weights.enumerated() {
            x -= w
            if x <= 0 { note = pool[k]; break }
        }
        prev = note
        left -= 1
        if left == 0 { rest = dice.int(1, 4) }
        return note
    }
}

/// The shared machinery of every piece: layers that each say what plays next and when, the
/// chord changes, the tempo, the slow swell and the breaths.
class Composer: Score {
    final class Layer {
        var next: Double
        let step: (Double) -> ([NoteEvent], Double)
        init(_ at: Double, _ step: @escaping (Double) -> ([NoteEvent], Double)) {
            next = at
            self.step = step
        }
    }

    let room: Room
    var musicGain = 1.0
    var dice: Dice
    var layers: [Layer] = []
    var tempoFrom = 60.0, tempoTo = 54.0
    var progression: [Chord] = [Chord(root: 48, tones: [0, 7, 16])]
    var beatsPerChord = 8.0
    private var changes: [(t: Double, length: Double, index: Int)] = []
    private let swellPhase: Double

    init(room: Room, seed: UInt64) {
        self.room = room
        dice = Dice(seed)
        swellPhase = dice.unit() * 2 * Double.pi
    }

    /// Seconds per beat: from tempoFrom down to tempoTo over the first six minutes.
    func beat(_ t: Double) -> Double { 60 / (tempoFrom + (tempoTo - tempoFrom) * smooth(0, 360, t)) }

    /// The overall level: it builds over the first minutes, then rises and falls slowly.
    func intensity(_ t: Double) -> Double {
        (0.55 + 0.45 * smooth(0, 150, t)) * (0.86 + 0.14 * sin(2 * Double.pi * t / 211 + swellPhase))
    }

    /// Every five minutes (from minute four) the busy layers rest for about 40 seconds.
    func breath(_ t: Double) -> Double {
        guard t > 240 else { return 1 }
        let p = (t - 240).truncatingRemainder(dividingBy: 300)
        return 1 - 0.8 * smooth(0, 8, p) * (1 - smooth(34, 46, p))
    }

    /// Adds the conductor, the first layer: it moves to the next chord every beatsPerChord beats.
    func conduct() {
        layers.insert(Layer(0) { [unowned self] t in
            let length = self.beat(t) * self.beatsPerChord
            self.changes.append((t, length, self.changes.count % self.progression.count))
            return ([], t + length)
        }, at: 0)
    }

    /// The chord sounding at t, when it started and how long it lasts.
    func chord(at t: Double) -> (chord: Chord, start: Double, length: Double, index: Int) {
        guard !changes.isEmpty else { return (progression[0], 0, beat(0) * beatsPerChord, 0) }
        var k = changes.count - 1
        while k > 0 && changes[k].t > t + 1e-6 { k -= 1 }
        let c = changes[k]
        return (progression[c.index], c.t, c.length, c.index)
    }

    /// Where t falls on a grid of `per` steps in each chord, and the next step's time. Layers on a
    /// grid stay locked to the chord changes however the tempo moves.
    func grid(_ t: Double, _ per: Int) -> (chord: Chord, k: Int, next: Double, step: Double) {
        let (c, start, length, _) = chord(at: t)
        let step = length / Double(per)
        let k = max(0, Int(((t - start) / step).rounded()))
        let next = k + 1 >= per ? start + length : start + Double(k + 1) * step
        return (c, k, next, step)
    }

    /// The layers step in time order (the earliest first; at a tie, the first layer), so the
    /// dice fall the same way however the sound is cut into pieces.
    func notes(until end: Double) -> [NoteEvent] {
        var out: [NoteEvent] = []
        for _ in 0..<100_000 {
            var best = -1
            var bestTime = end
            for (k, layer) in layers.enumerated() where layer.next < bestTime {
                best = k
                bestTime = layer.next
            }
            guard best >= 0 else { break }
            let layer = layers[best]
            let (events, next) = layer.step(layer.next)
            out += events
            layer.next = max(next, layer.next + 0.02)
        }
        return out
    }
}

// MARK: - 1. Petals: "Dusk garden"

/// A slow build in the manner of a film-score crescendo: a pad, then a soft piano figure that
/// repeats over a four-chord cycle in D-flat, then low and high strings, then a melody walked
/// from the pentatonic scale. Far birds and glass chimes.
final class DuskGarden: Composer {
    private let melody = Melody()

    init(seed: UInt64) {
        super.init(room: Room(t60: 3.4, wet: 0.34, damp: 3800, size: 1.15, predelay: 0.025), seed: seed)
        tempoFrom = 60; tempoTo = 54; beatsPerChord = 8
        progression = [
            Chord(root: 46, tones: [0, 7, 12, 15, 19, 26]),   // B-flat minor, added 9th
            Chord(root: 42, tones: [0, 7, 11, 16, 19]),       // G-flat major 7th
            Chord(root: 49, tones: [0, 7, 12, 16, 19, 26]),   // D-flat, added 9th
            Chord(root: 44, tones: [0, 7, 12, 17, 19, 24]),   // A-flat, suspended 4th
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // the pad
            let (c, _, length, _) = self.chord(at: t)
            let v = 0.5 * self.intensity(t)
            let events = c.notes(53, 70).prefix(4).map {
                NoteEvent(at: t, voice: .pad(bright: 1600), freq: hz($0), velocity: v, length: length + 1.4, gain: 0.9, reverb: 0.7)
            }
            return (events, t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // low strings, from 0:40
            let (c, _, length, _) = self.chord(at: t)
            guard t >= 40 else { return ([], t + length) }
            let v = 0.5 * smooth(40, 100, t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .strings(attack: 2.5), freq: hz(c.bass(34)), velocity: v, length: length + 0.4, reverb: 0.8)], t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the piano figure, eighth notes, from 0:20
            let g = self.grid(t, 16)
            guard t >= 20 else { return ([], g.next) }
            let tones = g.chord.notes(61, 78)
            let shape = [0, 1, 2, 1, 3, 1, 2, 1]
            let note = tones[shape[g.k % shape.count] % tones.count]
            let density = smooth(20, 60, t) * self.breath(t)
            guard self.dice.unit() < 0.12 + 0.88 * density else { return ([], g.next) }
            let accent = g.k % 4 == 0 ? 0.07 : 0
            let v = (0.24 + accent + 0.05 * self.dice.unit()) * (0.6 + 0.4 * density) * self.intensity(t)
            return ([NoteEvent(at: t + self.dice.range(0, 0.012), voice: .piano, freq: hz(note), velocity: v,
                               length: g.step * 2.5, pan: g.k % 2 == 0 ? -0.18 : 0.12, reverb: 0.9)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // high strings, from 1:40
            let (c, _, length, _) = self.chord(at: t)
            guard t >= 100 else { return ([], t + length) }
            let v = 0.36 * smooth(100, 170, t) * self.breath(t) * self.intensity(t)
            let events = c.notes(70, 84).suffix(2).map {
                NoteEvent(at: t, voice: .strings(attack: 3), freq: hz($0), velocity: v, length: length + 0.6, pan: 0.1, reverb: 1)
            }
            return (events, t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the melody, half notes, from 2:40
            let g = self.grid(t, 4)
            guard t >= 160 else { return ([], g.next) }
            let pool = scale(61, [0, 2, 4, 7, 9], 68, 84)
            guard let note = self.melody.next(pool, chord: g.chord, strong: g.k == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.42 * smooth(160, 200, t) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .piano, freq: hz(note), velocity: v, length: g.step * 1.8, pan: 0.22, reverb: 1)], g.next)
        })
    }
}

// MARK: - 2. Shore: "Tide"

/// Wide, slow chords in E Lydian (the raised fourth sounds open, like light on water), a low
/// swell under them, a few high piano notes left to ring, a far glass bell. Waves.
final class Tide: Composer {
    init(seed: UInt64) {
        super.init(room: Room(t60: 4.5, wet: 0.4, damp: 3400, size: 1.4, predelay: 0.035), seed: seed)
        tempoFrom = 58; tempoTo = 52; beatsPerChord = 12
        progression = [
            Chord(root: 40, tones: [0, 7, 11, 14, 16]),   // E major 9th
            Chord(root: 37, tones: [0, 7, 10, 14, 15]),   // C-sharp minor 9th
            Chord(root: 45, tones: [0, 7, 11, 16, 18]),   // A major 7th, sharp 11th
            Chord(root: 47, tones: [0, 2, 7, 9, 14]),     // B 6/9
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in
            let (c, _, length, _) = self.chord(at: t)
            let v = 0.52 * self.intensity(t)
            let events = c.notes(52, 71).prefix(5).map {
                NoteEvent(at: t, voice: .pad(bright: 1400), freq: hz($0), velocity: v, length: length + 2, gain: 0.85, reverb: 0.8)
            }
            return (events, t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the low swell
            let (c, _, length, _) = self.chord(at: t)
            guard t >= 25 else { return ([], t + length) }
            return ([NoteEvent(at: t, voice: .sub, freq: hz(c.bass(28)), velocity: 0.55 * smooth(25, 70, t), length: length)], t + length)
        })
        layers.append(Layer(9) { [unowned self] t in    // high piano notes
            let pool = scale(40, [0, 2, 4, 7, 9, 11], 71, 88) + (self.dice.chance(0.1) ? [82] : [])   // A-sharp now and then
            let note = self.dice.pick(pool)
            let v = (0.22 + 0.1 * self.dice.unit()) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .piano, freq: hz(note), velocity: v, length: 4, pan: self.dice.range(-0.45, 0.45), reverb: 1.2)],
                    t + self.dice.range(3, 7) * (2 - self.breath(t)))
        })
        layers.append(Layer(30) { [unowned self] t in   // a far glass bell
            let note = self.dice.pick(scale(40, [0, 4, 7, 11], 86, 96))
            return ([NoteEvent(at: t, voice: .glass, freq: hz(note), velocity: 0.35, length: 1, pan: self.dice.range(-0.6, 0.6), reverb: 1.4)],
                    t + self.dice.range(20, 40))
        })
        layers.append(Layer(0) { [unowned self] t in    // low strings, later
            let (c, _, length, _) = self.chord(at: t)
            guard t >= 120 else { return ([], t + length) }
            let v = 0.3 * smooth(120, 200, t) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .strings(attack: 3.5), freq: hz(c.bass(45)), velocity: v, length: length, reverb: 0.9)], t + length)
        })
    }
}

// MARK: - 3. Rain: "Night rain"

/// Late-night electric piano in D: rolled ninth chords, a soft bass, a few melody notes between
/// the drops. Rain on the window.
final class NightRain: Composer {
    private let melody = Melody(phrase: 2...5)

    init(seed: UInt64) {
        super.init(room: Room(t60: 1.9, wet: 0.24, damp: 4200, size: 0.9, predelay: 0.015), seed: seed)
        tempoFrom = 66; tempoTo = 60; beatsPerChord = 8
        progression = [
            Chord(root: 50, tones: [0, 4, 7, 11, 14]),        // D major 9th
            Chord(root: 47, tones: [0, 3, 7, 10, 14, 17]),    // B minor 11th
            Chord(root: 43, tones: [0, 4, 11, 14, 21]),       // G major 13th
            Chord(root: 45, tones: [0, 5, 10, 14, 19]),       // A 13th, suspended
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // rolled chords, a second touch halfway
            let g = self.grid(t, 2)
            let tones = Array(g.chord.notes(57, 77).suffix(4))
            guard g.k == 0 || self.dice.chance(0.55) else { return ([], g.next) }
            let soft = g.k == 0 ? 1.0 : 0.7
            let v = 0.36 * soft * self.intensity(t)
            let picked = g.k == 0 ? tones : Array(tones.suffix(3))
            var events: [NoteEvent] = []
            for (k, n) in picked.enumerated() {
                events.append(NoteEvent(at: t + Double(k) * self.dice.range(0.035, 0.07), voice: .rhodes, freq: hz(n),
                                        velocity: v * self.dice.range(0.85, 1), length: g.step * 0.95, pan: -0.25 + 0.5 * Double(k) / 3, reverb: 0.8))
            }
            return (events, g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // the bass
            let g = self.grid(t, 2)
            let root = g.chord.bass(38)
            if g.k == 0 {
                return ([NoteEvent(at: t, voice: .rhodes, freq: hz(root), velocity: 0.42 * self.intensity(t), length: g.step * 0.8, reverb: 0.4)], g.next)
            }
            guard self.dice.chance(0.45) else { return ([], g.next) }
            return ([NoteEvent(at: t, voice: .rhodes, freq: hz(root + 7), velocity: 0.3 * self.intensity(t), length: g.step * 0.6, reverb: 0.4)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // a few melody notes, from 0:30
            let g = self.grid(t, 8)
            guard t >= 30, self.dice.chance(0.4) else { return ([], g.next) }
            let pool = scale(50, [0, 2, 4, 7, 9], 74, 88)
            guard let note = self.melody.next(pool, chord: g.chord, strong: g.k % 4 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.3 * smooth(30, 70, t) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .rhodes, freq: hz(note), velocity: v, length: g.step * 1.5, pan: 0.3, reverb: 1)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // a faint pad, from 1:00
            let (c, _, length, _) = self.chord(at: t)
            guard t >= 60 else { return ([], t + length) }
            let events = c.notes(55, 67).prefix(3).map {
                NoteEvent(at: t, voice: .pad(bright: 1200), freq: hz($0), velocity: 0.22 * smooth(60, 120, t), length: length + 1, gain: 0.8, reverb: 0.6)
            }
            return (events, t + length)
        })
    }
}

// MARK: - 4. Aurora: "Aurora"

/// A pipe organ under the northern lights: sustained chords over a low pedal note, a hummed
/// voice above, later a slow high figure; glass glints. The lake ice sings now and then.
final class Aurora: Composer {
    init(seed: UInt64) {
        super.init(room: Room(t60: 5.5, wet: 0.46, damp: 3000, size: 1.6, predelay: 0.04), seed: seed)
        tempoFrom = 56; tempoTo = 50; beatsPerChord = 8
        progression = [
            Chord(root: 45, tones: [0, 7, 12, 14, 15]),   // A minor, added 9th
            Chord(root: 41, tones: [0, 7, 11, 16, 18]),   // F major 7th, sharp 11th
            Chord(root: 48, tones: [0, 4, 7, 14]),        // C, added 9th
            Chord(root: 43, tones: [0, 7, 9, 16]),        // G 6th
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // organ chords
            let (c, _, length, _) = self.chord(at: t)
            let v = 0.5 * self.intensity(t)
            let events = c.notes(57, 72).prefix(4).map {
                NoteEvent(at: t, voice: .organ, freq: hz($0), velocity: v, length: length + 0.3, gain: 0.9, reverb: 1.2)
            }
            return (events, t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the pedal note
            let (c, _, length, _) = self.chord(at: t)
            return ([NoteEvent(at: t, voice: .organ, freq: hz(c.bass(33)), velocity: 0.5 * self.intensity(t), length: length, gain: 0.8, reverb: 1)], t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the hummed voice, from 0:50
            let (c, _, length, _) = self.chord(at: t)
            guard t >= 50, let top = c.notes(64, 76).last else { return ([], t + length) }
            let v = 0.55 * smooth(50, 110, t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .choir, freq: hz(top), velocity: v, length: length + 1, pan: 0.15, reverb: 1.3)], t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the high figure, from 1:30
            let g = self.grid(t, 16)
            guard t >= 90 else { return ([], g.next) }
            let tones = g.chord.notes(69, 88)
            let shape = [0, 1, 2, 3, 2, 1]
            let density = smooth(90, 150, t) * self.breath(t)
            guard self.dice.unit() < density else { return ([], g.next) }
            let note = tones[shape[g.k % shape.count] % tones.count]
            return ([NoteEvent(at: t, voice: .organ, freq: hz(note), velocity: 0.2 * self.intensity(t), length: g.step * 1.4,
                               pan: g.k % 2 == 0 ? -0.3 : 0.3, gain: 0.7, reverb: 1.2)], g.next)
        })
        layers.append(Layer(15) { [unowned self] t in   // glass glints
            let note = self.dice.pick(scale(45, [0, 3, 5, 7, 10], 88, 100))
            return ([NoteEvent(at: t, voice: .glass, freq: hz(note), velocity: 0.3, length: 1, pan: self.dice.range(-0.7, 0.7), reverb: 1.5)],
                    t + self.dice.range(12, 30))
        })
    }
}

// MARK: - 5. Fireflies: "Summer night"

/// A harp rolling slowly through G, a breathy low recorder singing long notes above it (one
/// unusual solo voice), a soft pad. Crickets.
final class SummerNight: Composer {
    private let melody = Melody(phrase: 3...6)

    init(seed: UInt64) {
        super.init(room: Room(t60: 2.8, wet: 0.3, damp: 4000, size: 1.05, predelay: 0.02), seed: seed)
        tempoFrom = 58; tempoTo = 52; beatsPerChord = 8
        progression = [
            Chord(root: 43, tones: [0, 7, 14, 16]),   // G, added 9th
            Chord(root: 40, tones: [0, 7, 10, 15]),   // E minor 7th
            Chord(root: 48, tones: [0, 4, 11, 14]),   // C major 9th
            Chord(root: 50, tones: [0, 5, 7, 12]),    // D, suspended 4th
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // the harp, rolling in eighths
            let g = self.grid(t, 16)
            let tones = g.chord.notes(55, 79)
            let shape = [0, 1, 2, 3, 4, 3, 2, 1, 0, 1, 2, 3, 4, 5, 4, 2]
            let density = 0.55 + 0.45 * self.breath(t)
            guard self.dice.unit() < density else { return ([], g.next) }
            let note = tones[shape[g.k % shape.count] % tones.count]
            let v = (g.k % 4 == 0 ? 0.36 : 0.27) * self.intensity(t)
            return ([NoteEvent(at: t + self.dice.range(0, 0.01), voice: .harp, freq: hz(note), velocity: v, length: 1,
                               pan: -0.35 + 0.7 * Double(g.k % 8) / 7, reverb: 0.9)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // the harp's low root
            let (c, _, length, _) = self.chord(at: t)
            return ([NoteEvent(at: t, voice: .harp, freq: hz(c.bass(36)), velocity: 0.4 * self.intensity(t), length: 1, reverb: 0.7)], t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // a soft pad
            let (c, _, length, _) = self.chord(at: t)
            let events = c.notes(52, 67).prefix(3).map {
                NoteEvent(at: t, voice: .pad(bright: 1300), freq: hz($0), velocity: 0.32 * self.intensity(t), length: length + 1.5, gain: 0.8, reverb: 0.6)
            }
            return (events, t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the recorder, half notes, from 0:45
            let g = self.grid(t, 4)
            guard t >= 45 else { return ([], g.next) }
            let pool = scale(43, [0, 2, 4, 7, 9], 62, 79)
            guard let note = self.melody.next(pool, chord: g.chord, strong: g.k % 2 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.55 * smooth(45, 90, t) * self.breath(t) * self.intensity(t)
            let hold = g.step * self.dice.pick([1.0, 1.0, 1.6, 2.0])
            return ([NoteEvent(at: t, voice: .flute(breath: 0.75), freq: hz(note), velocity: v, length: hold, pan: 0.2, reverb: 1.1)], g.next)
        })
    }
}

// MARK: - 6. Deep: "Deep blue"

/// Slow, dark chords in B-flat minor far below the surface, a low swell, calls that slide like
/// far whales, a glass bell high above. Bubbles and the deep's slow pressure.
final class DeepBlue: Composer {
    init(seed: UInt64) {
        super.init(room: Room(t60: 6.5, wet: 0.5, damp: 2200, size: 1.8, predelay: 0.05), seed: seed)
        tempoFrom = 52; tempoTo = 46; beatsPerChord = 12
        progression = [
            Chord(root: 46, tones: [0, 7, 10, 14, 15]),   // B-flat minor 9th
            Chord(root: 42, tones: [0, 7, 11, 16]),       // G-flat major 7th
            Chord(root: 39, tones: [0, 7, 10, 14, 15]),   // E-flat minor 9th
            Chord(root: 41, tones: [0, 5, 7, 12]),        // F, suspended 4th
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in
            let (c, _, length, _) = self.chord(at: t)
            let events = c.notes(50, 67).prefix(4).map {
                NoteEvent(at: t, voice: .pad(bright: 900), freq: hz($0), velocity: 0.56 * self.intensity(t), length: length + 2.5, gain: 0.95, reverb: 0.9)
            }
            return (events, t + length)
        })
        layers.append(Layer(0) { [unowned self] t in
            let (c, _, length, _) = self.chord(at: t)
            return ([NoteEvent(at: t, voice: .sub, freq: hz(c.bass(34)), velocity: 0.6 * self.intensity(t), length: length + 1)], t + length)
        })
        layers.append(Layer(20) { [unowned self] t in   // the calls
            let (c, _, _, _) = self.chord(at: t)
            let start = self.dice.pick(c.notes(46, 60))
            let to = self.dice.pick([1.335, 0.749, 1.498, 0.667, 1.26])
            return ([NoteEvent(at: t, voice: .whale(to: to), freq: hz(start), velocity: 0.55 * self.breath(t), length: self.dice.range(3, 6),
                               pan: self.dice.range(-0.7, 0.7), reverb: 1.4)], t + self.dice.range(14, 28))
        })
        layers.append(Layer(40) { [unowned self] t in   // a glass bell far above
            let (c, _, _, _) = self.chord(at: t)
            let note = self.dice.pick(c.notes(82, 94))
            return ([NoteEvent(at: t, voice: .glass, freq: hz(note), velocity: 0.32, length: 1, pan: self.dice.range(-0.5, 0.5), reverb: 1.5)],
                    t + self.dice.range(18, 35))
        })
    }
}

// MARK: - 7. Dunes: "Desert stars"

/// Generative, after Eno's loops of unequal length: six short bell figures, each repeating on its
/// own period (17 to 38 seconds), so they meet in new combinations and never quite repeat. Under
/// them a drone of strings on D and A. Desert insects.
final class DesertStars: Composer {
    private var loops: [(period: Double, notes: [Double], voice: Voice)] = []

    init(seed: UInt64) {
        super.init(room: Room(t60: 5, wet: 0.45, damp: 3000, size: 1.5, predelay: 0.04), seed: seed)
        tempoFrom = 56; tempoTo = 50; beatsPerChord = 16
        progression = [Chord(root: 38, tones: [0, 7, 12, 16, 19])]
        conduct()
        let periods = [17.3, 19.7, 23.3, 26.9, 31.1, 37.7]
        let high = scale(38, [0, 2, 4, 6, 7, 9, 11], 74, 93)
        let low = scale(38, [0, 4, 7, 9], 62, 74)
        for (k, p) in periods.enumerated() {
            let voice: Voice = k % 3 == 0 ? .celesta : (k % 3 == 1 ? .glass : .bowl)
            let pool = voice.isBowl ? low : high
            var notes = [dice.pick(pool)]
            if dice.chance(0.5) { notes.append(dice.pick(pool)) }
            loops.append((p, notes, voice))
        }
        for k in loops.indices {
            layers.append(Layer(dice.range(2, loops[k].period)) { [unowned self] t in
                let loop = self.loops[k]
                guard self.dice.chance(0.86) else { return ([], t + loop.period) }   // now and then a loop is silent
                let lift = self.dice.chance(0.08) ? 12.0 : 0
                var events: [NoteEvent] = []
                for (j, n) in loop.notes.enumerated() {
                    events.append(NoteEvent(at: t + Double(j) * 0.9, voice: loop.voice, freq: hz(n + lift), velocity: 0.42 * self.intensity(t),
                                            length: 1, pan: -0.6 + 1.2 * Double(k) / 5, reverb: 1.3))
                }
                return (events, t + loop.period)
            })
        }
        layers.append(Layer(0) { [unowned self] t in    // the drone, overlapping swells every 32 s
            let v = 0.36 * self.intensity(t)
            return ([NoteEvent(at: t, voice: .strings(attack: 6), freq: hz(50), velocity: v, length: 34, pan: -0.2, reverb: 0.9),
                     NoteEvent(at: t + 3, voice: .strings(attack: 6), freq: hz(57), velocity: v * 0.85, length: 32, pan: 0.2, reverb: 0.9)], t + 32)
        })
        layers.append(Layer(5) { [unowned self] t in
            ([NoteEvent(at: t, voice: .sub, freq: hz(38), velocity: 0.45 * self.intensity(t), length: 36)], t + 40)
        })
        layers.append(Layer(150) { [unowned self] t in  // a high shimmer, later
            let v = 0.18 * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .strings(attack: 8), freq: hz(81), velocity: v, length: 28, pan: -0.3, reverb: 1.2),
                     NoteEvent(at: t + 6, voice: .strings(attack: 8), freq: hz(85), velocity: v * 0.8, length: 24, pan: 0.3, reverb: 1.2)], t + 46)
        })
    }
}

extension Voice {
    var isBowl: Bool { if case .bowl = self { return true }; return false }
}

// MARK: - 8. Koi: "Water garden"

/// A koto playing short phrases in the yo scale (D, E, G, A, B) with rests between, a breathy
/// bamboo flute now and then, a singing bowl, a faint drone. A small stream.
final class WaterGarden: Composer {
    private let melody = Melody(phrase: 3...7)
    private var inPhrase = 0

    init(seed: UInt64) {
        super.init(room: Room(t60: 2.6, wet: 0.3, damp: 4000, size: 1.0, predelay: 0.02), seed: seed)
        tempoFrom = 60; tempoTo = 54; beatsPerChord = 8
        progression = [Chord(root: 50, tones: [0, 7, 14])]
        conduct()
        let pool = scale(50, [0, 2, 5, 7, 9], 62, 86)
        layers.append(Layer(1) { [unowned self] t in    // the koto
            let strong = self.dice.chance(0.3)
            guard let note = self.melody.next(pool, chord: self.progression[0], strong: strong, dice: &self.dice) else {
                return ([], t + self.dice.range(2.5, 6) * (2 - self.breath(t)))
            }
            var events = [NoteEvent(at: t, voice: .koto, freq: hz(note), velocity: self.dice.range(0.35, 0.5) * self.intensity(t), length: 1,
                                    pan: self.dice.range(-0.25, 0.25), reverb: 0.9)]
            if self.dice.chance(0.15) {
                events.append(NoteEvent(at: t + 0.02, voice: .koto, freq: hz(note - 7), velocity: 0.3 * self.intensity(t), length: 1, pan: -0.2, reverb: 0.9))
            }
            return (events, t + self.beat(t) * self.dice.pick([0.5, 0.75, 1, 1, 1.5]))
        })
        layers.append(Layer(60) { [unowned self] t in   // the bamboo flute
            let first = self.dice.pick(scale(50, [0, 2, 5, 7, 9], 62, 79))
            var events = [NoteEvent(at: t, voice: .flute(breath: 1), freq: hz(first), velocity: 0.45 * self.breath(t), length: self.dice.range(2, 4),
                                    pan: 0.3, reverb: 1.2)]
            if self.dice.chance(0.5), let second = pool.first(where: { $0 > first + 1 }) {
                events.append(NoteEvent(at: t + 4.6, voice: .flute(breath: 1), freq: hz(second), velocity: 0.4 * self.breath(t), length: 2.5, pan: 0.3, reverb: 1.2))
            }
            return (events, t + self.dice.range(16, 32))
        })
        layers.append(Layer(25) { [unowned self] t in   // a singing bowl
            ([NoteEvent(at: t, voice: .bowl, freq: hz(self.dice.pick([50.0, 57])), velocity: 0.4, length: 1, pan: self.dice.range(-0.4, 0.4), reverb: 1)],
             t + self.dice.range(40, 80))
        })
        layers.append(Layer(8) { [unowned self] t in    // a low koto note
            ([NoteEvent(at: t, voice: .koto, freq: hz(self.dice.pick([38.0, 45])), velocity: 0.35 * self.intensity(t), length: 1, reverb: 0.7)],
             t + self.dice.range(12, 20))
        })
        layers.append(Layer(30) { t in   // a faint drone on D and A
            ([NoteEvent(at: t, voice: .pad(bright: 1100), freq: hz(50), velocity: 0.24, length: 22, gain: 0.8, reverb: 0.6),
              NoteEvent(at: t, voice: .pad(bright: 1100), freq: hz(57), velocity: 0.2, length: 22, gain: 0.8, reverb: 0.6)], t + 24)
        })
    }
}

// MARK: - 9. Hearth: "Hearth"

/// A guitar fingerpicking slowly in G, a cello singing long notes over it, a warm pad under.
/// A wood fire.
final class Hearth: Composer {
    private let melody = Melody(phrase: 2...5)

    init(seed: UInt64) {
        super.init(room: Room(t60: 1.8, wet: 0.2, damp: 4500, size: 0.8, predelay: 0.012), seed: seed)
        tempoFrom = 58; tempoTo = 54; beatsPerChord = 8
        progression = [
            Chord(root: 43, tones: [0, 4, 7, 12, 16]),    // G
            Chord(root: 40, tones: [0, 7, 10, 15, 19]),   // E minor 7th
            Chord(root: 48, tones: [0, 4, 7, 14]),        // C, added 9th
            Chord(root: 50, tones: [0, 5, 7, 12]),        // D, suspended 4th
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // fingerpicking: a bass on every beat, the treble between
            let g = self.grid(t, 16)
            let root = g.chord.bass(40)
            if g.k % 2 == 0 {
                let note = (g.k / 2) % 2 == 0 ? root : root + 7
                return ([NoteEvent(at: t, voice: .guitar, freq: hz(note), velocity: 0.42 * self.intensity(t), length: 1, pan: -0.1, reverb: 0.6)], g.next)
            }
            let tones = g.chord.notes(59, 74)
            let shape = [2, 1, 3, 1, 2, 0, 3, 1]
            guard self.dice.unit() < 0.5 + 0.5 * self.breath(t) else { return ([], g.next) }
            let note = tones[shape[(g.k / 2) % shape.count] % tones.count]
            return ([NoteEvent(at: t + self.dice.range(0, 0.015), voice: .guitar, freq: hz(note), velocity: 0.32 * self.intensity(t), length: 1,
                               pan: 0.15, reverb: 0.6)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // the cello, from 0:40
            let g = self.grid(t, 4)
            guard t >= 40 else { return ([], g.next) }
            let pool = scale(43, [0, 2, 4, 5, 7, 9, 11], 45, 64)
            guard let note = self.melody.next(pool, chord: g.chord, strong: g.k % 2 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.5 * smooth(40, 90, t) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .cello, freq: hz(note), velocity: v, length: g.step * self.dice.pick([1.0, 2.0]), pan: 0.25, reverb: 0.9)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // a warm pad, from 1:00
            let (c, _, length, _) = self.chord(at: t)
            guard t >= 60 else { return ([], t + length) }
            let events = c.notes(52, 66).prefix(3).map {
                NoteEvent(at: t, voice: .pad(bright: 1100), freq: hz($0), velocity: 0.25 * smooth(60, 120, t), length: length + 1, gain: 0.8, reverb: 0.5)
            }
            return (events, t + length)
        })
    }
}

// MARK: - 10. Snow: "First snow"

/// Radical minimalism: a felt piano in F Lydian, two notes at a time left to ring, a low note now
/// and then, soft strings much later, a celesta like a falling flake. An owl, and snow sliding
/// off a branch.
final class FirstSnow: Composer {
    init(seed: UInt64) {
        super.init(room: Room(t60: 3.6, wet: 0.36, damp: 3500, size: 1.2, predelay: 0.03), seed: seed)
        tempoFrom = 56; tempoTo = 50; beatsPerChord = 8
        progression = [
            Chord(root: 41, tones: [0, 7, 11, 16, 18]),   // F major 7th, sharp 11th
            Chord(root: 45, tones: [0, 7, 10, 15]),       // A minor 7th
            Chord(root: 48, tones: [0, 4, 11, 14]),       // C major 9th
            Chord(root: 43, tones: [0, 7, 9, 16]),        // G 6th
        ]
        conduct()
        layers.append(Layer(2) { [unowned self] t in    // two notes, left to ring
            let (c, _, _, _) = self.chord(at: t)
            let tones = c.notes(65, 84)
            let tops = Array(tones.dropFirst())
            guard !tops.isEmpty else { return ([], t + 3) }
            let top = self.dice.pick(tops)
            guard let below = tones.last(where: { $0 < top && top - $0 <= 9 }) else { return ([], t + 3) }
            let v = (0.26 + 0.08 * self.dice.unit()) * self.intensity(t)
            var events = [NoteEvent(at: t, voice: .piano, freq: hz(below), velocity: v * 0.85, length: 6, pan: -0.1, reverb: 1),
                          NoteEvent(at: t + self.dice.range(0, 0.04), voice: .piano, freq: hz(top), velocity: v, length: 6, pan: 0.1, reverb: 1)]
            if self.dice.chance(0.25) {   // now and then, a short rising phrase
                let higher = tones.filter { $0 > top }.prefix(2)
                for (k, n) in higher.enumerated() {
                    events.append(NoteEvent(at: t + 0.75 * Double(k + 1), voice: .piano, freq: hz(n), velocity: v * 0.8, length: 5, pan: 0.2, reverb: 1))
                }
            }
            return (events, t + self.dice.range(4, 8) * (2 - self.breath(t)))
        })
        layers.append(Layer(0) { [unowned self] t in    // a low note now and then
            let (c, _, length, _) = self.chord(at: t)
            guard self.dice.chance(0.6) else { return ([], t + length) }
            return ([NoteEvent(at: t, voice: .piano, freq: hz(c.bass(29)), velocity: 0.3 * self.intensity(t), length: length, pan: -0.15, reverb: 0.9)], t + length)
        })
        layers.append(Layer(0) { [unowned self] t in    // soft strings, from 2:30
            let (c, _, length, _) = self.chord(at: t)
            guard t >= 150 else { return ([], t + length) }
            let v = 0.24 * smooth(150, 230, t) * self.breath(t) * self.intensity(t)
            let events = c.notes(65, 79).suffix(2).map {
                NoteEvent(at: t, voice: .strings(attack: 4), freq: hz($0), velocity: v, length: length + 0.5, reverb: 1)
            }
            return (events, t + length)
        })
        layers.append(Layer(20) { [unowned self] t in   // a celesta, like a falling flake
            let note = self.dice.pick(scale(41, [0, 2, 4, 6, 7, 9, 11], 86, 96))
            return ([NoteEvent(at: t, voice: .celesta, freq: hz(note), velocity: 0.28, length: 1, pan: self.dice.range(-0.6, 0.6), reverb: 1.3)],
                    t + self.dice.range(25, 50))
        })
    }
}

// MARK: - The ten pieces

enum Compositions {
    /// A theme's score and its nature, from one seed. The levels put every piece near -25 dB RMS
    /// once it has built up (minutes 3 to 20, b329), the nature 7 to 15 dB under the music.
    static func make(_ theme: BreakTheme, seed: UInt64) -> (score: Score, nature: [NatureLayer]) {
        let k = UInt64((BreakTheme.allCases.firstIndex(of: theme) ?? 0) + 1)
        let s = seed &* 0x9E37_79B9_7F4A_7C15 &+ k &* 0xD1B5_4A32_D192_ED03
        let made: (score: Composer, nature: [NatureLayer], gain: Double)
        switch theme {
        case .petals:
            made = (DuskGarden(seed: s), [Birds(seed: s &+ 101, level: 2.5), Chimes(seed: s &+ 102, notes: [85, 87, 89, 92, 94, 97], level: 2.5)], 0.76)
        case .shore: made = (Tide(seed: s), [Waves(seed: s &+ 101, level: 0.155)], 0.63)
        case .rain: made = (NightRain(seed: s), [Rain(seed: s &+ 101, level: 2.1)], 1.19)
        case .aurora: made = (Aurora(seed: s), [LakeIce(seed: s &+ 101, level: 4)], 0.97)
        case .fireflies: made = (SummerNight(seed: s), [Crickets(seed: s &+ 101, level: 6)], 0.84)
        case .deep: made = (DeepBlue(seed: s), [Undersea(seed: s &+ 101, level: 0.1)], 0.73)
        case .dunes: made = (DesertStars(seed: s), [NightInsects(seed: s &+ 101, level: 3.6)], 1.37)
        case .koi: made = (WaterGarden(seed: s), [Brook(seed: s &+ 101, level: 1.6)], 1.47)
        case .hearth: made = (Hearth(seed: s), [Fire(seed: s &+ 101, level: 0.09)], 0.92)
        case .snow: made = (FirstSnow(seed: s), [SnowNight(seed: s &+ 101, level: 2.5)], 2.0)
        }
        made.score.musicGain = made.gain
        return (made.score, made.nature)
    }
}
