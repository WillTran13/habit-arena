// The ten break pieces (docs/BREAK_THEMES.md, docs/BREAK_RESEARCH.md). Original music, made
// fresh from a seed each break. Each piece has a form, a rondo: the opening (A); at 2:30 a second
// progression with its own melody (B); then, in the middle of each breath, the next part: the
// opening again (A), a quiet interlude over a held bass note (C), the second part again (B), and
// home (A). So a five-minute break hears A, B and the return of A; a twenty-minute one the whole
// round. The melodies are built on motifs: stated, answered, varied and brought back with their
// part. The busy layers enter one by one in the first minute and rest for each breath. The tempo
// starts near 60 beats a minute and slows over six minutes.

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
    var classes: Set<Int> { Set(tones.map { pitchClass(root + $0) }) }

    /// The root in the octave between lo and lo + 12.
    func bass(_ lo: Double) -> Double {
        var m = root
        while m < lo { m += 12 }
        while m >= lo + 12 { m -= 12 }
        return m
    }
}

/// A MIDI note's pitch class (0 ... 11).
@inline(__always) func pitchClass(_ m: Double) -> Int { (Int(m.rounded()) % 12 + 12) % 12 }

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

/// A voicing: `count` of a chord's notes (given low to high), taken from the bottom (or the top)
/// and skipping any note closer than `gap` semitones to the last one taken, so that no two
/// neighbours rub (a held minor second sounds harsh, most of all in a pad or high strings).
func voiced(_ notes: [Double], _ count: Int, gap: Double = 2, fromTop: Bool = false) -> [Double] {
    var out: [Double] = []
    for m in (fromTop ? Array(notes.reversed()) : notes) where out.count < count {
        if let last = out.last, abs(m - last) < gap { continue }
        out.append(m)
    }
    return out.sorted()
}

/// A melody built on motifs (docs/BREAK_RESEARCH.md: repetition with variation). Each section of
/// the form gets its own motif of a few notes, made from the seed. The first phrase states it, the
/// next answers it and comes home to the key note, later phrases vary it (moved along the scale,
/// slowed down, turned upside down, given a new end, a turn before the last note) and the plain
/// motif comes back. When a section returns, its motif returns. Rests between the phrases, a
/// longer one after each answer, now and then a long silence.
final class Tune {
    /// One note of a motif: scale steps from the motif's first note, and grid steps held.
    struct Note: Equatable {
        var step: Int
        var length: Int
    }

    let pool: [Double]
    private let tonic: Int
    private let perOctave: Int
    private let sizes: ClosedRange<Int>
    private let lengths: [Int]
    private let pause: ClosedRange<Int>
    private var own: Dice
    private(set) var motifs: [Int: [Note]] = [:]
    private var homes: [Int: Int] = [:]
    private var queue: [(index: Int?, length: Int, place: Int, count: Int, answer: Bool)] = []
    private var hold = 0
    private var part = -1
    private var phrases = 0

    /// pool: the notes the tune may use, low to high; tonic: the key note (any octave); notes: how
    /// many notes a motif has; lengths: how long a note may be (grid steps); pause: the rest after
    /// each answer (grid steps); seed: the motifs (the three sections' are made at once, so a break
    /// has the same motifs however it is started or picked up again).
    init(pool: [Double], tonic: Double, notes: ClosedRange<Int> = 4...6, lengths: [Int] = [1, 1, 1, 2], pause: ClosedRange<Int> = 3...6,
         seed: UInt64 = 1) {
        self.pool = pool
        self.tonic = pitchClass(tonic)
        perOctave = max(1, Set(pool.map(pitchClass)).count)
        sizes = max(2, notes.lowerBound)...max(2, notes.upperBound)
        self.lengths = lengths
        self.pause = pause
        own = Dice(seed &* 0x2545_F491_4F6C_DD1D &+ 0x7A11)
        for section in 0...2 {
            let m = makeMotif()
            motifs[section] = m
            homes[section] = place(m)
        }
    }

    /// A note the tune plays: its pitch, its length in grid steps, its place in its phrase (of
    /// `count` notes), and whether the phrase is an answer.
    struct Played {
        var midi: Double
        var steps: Int
        var place: Int
        var count: Int
        var answer: Bool

        /// The phrase's arch: its first note soft, the middle fullest, the last let go (an answer
        /// a little softer still), within about 1.5 dB either way. Players shape a phrase so.
        var lift: Double {
            let x = count > 1 ? Double(place) / Double(count - 1) : 0
            return 0.86 + 0.22 * sin(Double.pi * x) - (count > 1 && place == count - 1 ? 0.06 : 0) - (answer ? 0.04 : 0)
        }
    }

    /// Called on every grid step: the note to start now, or nil (a rest, or the last note still
    /// sounding). A new part starts a new round of phrases.
    func next(_ now: Composer.Now, strong: Bool, dice: inout Dice) -> Played? {
        if now.part != part {
            part = now.part
            phrases = 0
            hold = 0
            queue = [(nil, 1, 0, 0, false), (nil, 1, 0, 0, false)]
        }
        if hold > 0 { hold -= 1; return nil }
        if queue.isEmpty { phrase(now.section, &dice) }
        let q = queue.removeFirst()
        guard let i = q.index else { return nil }
        hold = q.length - 1
        return Played(midi: fit(i, now.chord, strong, &dice), steps: q.length, place: q.place, count: q.count, answer: q.answer)
    }

    /// The next phrase of a section, into the queue.
    private func phrase(_ section: Int, _ dice: inout Dice) {
        let motif = motifs[section] ?? makeMotif()
        motifs[section] = motif
        let home = homes[section] ?? place(motif)
        homes[section] = home
        var notes = motif, start = home
        var rest = dice.int(1, 2)
        let answering = phrases % 2 == 1
        switch phrases % 4 {
        case 0: break                                     // the motif as it is
        case 1, 3:                                        // the answer, and a longer rest
            notes = answer(motif, home)
            rest = dice.int(pause.lowerBound, pause.upperBound)
        default:                                          // a variation
            (notes, start) = vary(motif, home, &dice)
        }
        phrases += 1
        if phrases % 8 == 0 { rest += dice.int(4, 8) }    // now and then a long silence
        for (k, n) in notes.enumerated() { queue.append((wrap(start + n.step), n.length, k, notes.count, answering)) }
        for _ in 0..<rest { queue.append((nil, 1, 0, 0, false)) }
    }

    /// A motif: mostly steps, at most one leap, rising then falling; the last note held longer.
    private func makeMotif() -> [Note] {
        let n = own.int(sizes.lowerBound, sizes.upperBound)
        var notes = [Note(step: 0, length: own.pick(lengths))]
        var s = 0, leapt = false
        for i in 1..<n {
            var size = own.pick([1, 1, 1, 2, 2, 3])
            if size == 3 { if leapt { size = 1 } else { leapt = true } }
            s += own.chance(i <= n / 2 ? 0.7 : 0.3) ? size : -size
            notes.append(Note(step: s, length: own.pick(lengths)))
        }
        notes[n - 1].length = max(2, notes[n - 1].length + 1)
        return notes
    }

    /// Where a motif starts (a pool index): so that it sits in the middle of the pool.
    private func place(_ motif: [Note]) -> Int {
        let lo = motif.map(\.step).min() ?? 0, hi = motif.map(\.step).max() ?? 0
        let centre = (pool.count - 1) / 2 - (lo + hi) / 2 + own.int(-1, 1)
        return max(-lo, min(pool.count - 1 - hi, centre))
    }

    /// The answer: the motif again, ending on the nearest key note, held a step longer.
    private func answer(_ motif: [Note], _ home: Int) -> [Note] {
        var a = motif
        let last = a.count - 1
        a[last].step = nearestTonic(home + a[last].step) - home
        a[last].length += 1
        if last >= 1 {
            let leap = a[last].step - a[last - 1].step
            if abs(leap) > 2 { a[last - 1].step += leap / 2 }   // no big leap into the last note
        }
        return a
    }

    private func nearestTonic(_ i: Int) -> Int {
        var best = i, distance = Int.max
        for (j, m) in pool.enumerated() where pitchClass(m) == tonic && abs(j - i) < distance {
            best = j
            distance = abs(j - i)
        }
        return best
    }

    /// A variation: moved along the scale, slowed, upside down, a new end, or a turn before the end.
    private func vary(_ motif: [Note], _ home: Int, _ dice: inout Dice) -> ([Note], Int) {
        switch dice.int(0, 4) {
        case 0:
            return (motif, home + dice.pick([-2, -1, 1, 2]))
        case 1:
            return (motif.prefix(max(3, motif.count - 1)).map { Note(step: $0.step, length: $0.length * 2) }, home)
        case 2:
            return (motif.map { Note(step: -$0.step, length: $0.length) }, home)
        case 3:
            var v = Array(motif.prefix((motif.count + 1) / 2))
            var s = v[v.count - 1].step
            while v.count < motif.count {
                s += dice.pick([-2, -1, -1, 1, 1, 2])
                v.append(Note(step: s, length: dice.pick(lengths)))
            }
            v[v.count - 1].length = max(2, v[v.count - 1].length)
            return (v, home)
        default:
            var v = motif
            let end = v.removeLast()
            v.append(Note(step: end.step + 1, length: 1))
            v.append(end)
            return (v, home)
        }
    }

    /// A pool index folded into the pool by octaves.
    private func wrap(_ i: Int) -> Int {
        var j = i
        while j < 0 { j += perOctave }
        while j >= pool.count { j -= perOctave }
        return max(0, min(pool.count - 1, j))
    }

    /// The note at a pool index, fitted to the chord: a note a semitone from a chord tone moves to
    /// the nearest chord tone; on a strong beat a note outside the chord usually does too.
    private func fit(_ i: Int, _ chord: Chord, _ strong: Bool, _ dice: inout Dice) -> Double {
        let classes = chord.classes
        let pc = pitchClass(pool[i])
        guard !classes.contains(pc) else { return pool[i] }
        let clash = classes.contains((pc + 1) % 12) || classes.contains((pc + 11) % 12)
        guard clash || (strong && dice.chance(0.6)) else { return pool[i] }
        for d in [1, -1, 2, -2] where i + d >= 0 && i + d < pool.count {
            if classes.contains(pitchClass(pool[i + d])) { return pool[i + d] }
        }
        return pool[i]
    }
}

/// A slow inner voice: on each chord, the nearest chord tone a little way on in the line's
/// direction (one to four semitones), so it walks smoothly down through the changes, turns at the
/// end of its range and walks up again, instead of rocking between two notes.
final class Line {
    let lo: Double, hi: Double
    private var last: Double?
    private var rising = false

    init(_ lo: Double, _ hi: Double) {
        self.lo = lo
        self.hi = hi
    }

    func next(_ chord: Chord) -> Double {
        let tones = chord.notes(lo, hi)
        guard !tones.isEmpty else { return last ?? (lo + hi) / 2 }
        guard let prev = last else {
            last = tones[tones.count / 2]
            return tones[tones.count / 2]
        }
        var note = onward(tones, from: prev)
        if note == nil {
            rising.toggle()
            note = onward(tones, from: prev)
        }
        let n = note ?? (tones.contains(prev) ? prev : tones.min(by: { abs($0 - prev) < abs($1 - prev) }) ?? prev)
        last = n
        return n
    }

    private func onward(_ tones: [Double], from prev: Double) -> Double? {
        let ahead = tones.filter { (rising ? $0 - prev : prev - $0) >= 1 && (rising ? $0 - prev : prev - $0) <= 4 }
        return rising ? ahead.min() : ahead.max()
    }
}

/// The shared machinery of every piece: layers that each say what plays next and when, the form
/// and its chord changes, the tempo, the slow swell and the breaths.
class Composer: Score {
    final class Layer {
        var next: Double
        let step: (Double) -> ([NoteEvent], Double)
        init(_ at: Double, _ step: @escaping (Double) -> ([NoteEvent], Double)) {
            next = at
            self.step = step
        }
    }

    /// What plays at a moment: the chord, when it began, how long it lasts, its place in its
    /// progression, the part of the form, and the section (which progression) that part plays.
    struct Now {
        var chord: Chord
        var start: Double
        var length: Double
        var index: Int
        var part: Int
        var section: Int
    }

    let room: Room
    var musicGain = 1.0
    var dice: Dice
    var layers: [Layer] = []
    var tempoFrom = 60.0, tempoTo = 54.0
    /// The progressions: A (the opening), B (the second part) and C (the interlude).
    var progressions: [[Chord]] = [[Chord(root: 48, tones: [0, 7, 16])]]
    /// The section each part plays, in order, then round again: a rondo, A B A C B A.
    var form = [0, 1, 0, 2, 1, 0]
    var beatsPerChord = 8.0
    /// The home chord, where the piece closes: the first chord of A unless a piece says otherwise.
    var homeIndex = 0
    /// When the break ends (seconds into the piece), when it is known.
    private(set) var ending: Double?
    private var changes: [Now] = []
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

    /// Every five minutes (from minute four) the busy layers rest for about 40 seconds; and over
    /// the last half minute of a break they let go for good, so the piece closes.
    func breath(_ t: Double) -> Double {
        var b = 1.0
        if t > 240 {
            let p = (t - 240).truncatingRemainder(dividingBy: 300)
            b = 1 - 0.8 * smooth(0, 8, p) * (1 - smooth(34, 46, p))
        }
        if let e = ending { b *= 1 - 0.85 * smooth(e - 40, e - 10, t) }
        return b
    }

    /// The piece's home chord.
    var home: Chord { progressions[0][min(homeIndex, progressions[0].count - 1)] }

    /// The break ends at `t` seconds: the last chord is the home chord, ringing through the end.
    func end(at t: Double) { ending = t }

    /// Whether this chord is the last one (it reaches the end of the break).
    func isLast(_ n: Now) -> Bool {
        guard let e = ending else { return false }
        return n.start + n.length >= e
    }

    /// The part of the form at t: the opening until 2:30, the second part until the middle of the
    /// first breath (4:20), then one more in the middle of each breath (every five minutes).
    func part(_ t: Double) -> Int {
        if t < 150 { return 0 }
        if t < 260 { return 1 }
        return 2 + Int((t - 260) / 300)
    }

    /// Adds the conductor, the first layer: it moves to the next chord every beatsPerChord beats,
    /// and to the first chord of the next part's progression when a new part begins.
    func conduct() {
        layers.insert(Layer(0) { [unowned self] t in
            var length = self.beat(t) * self.beatsPerChord
            let part = self.part(t)
            let section = self.form[part % self.form.count] % self.progressions.count
            let chords = self.progressions[section]
            var index = 0
            if let last = self.changes.last, last.part == part { index = (last.index + 1) % chords.count }
            var chord = chords[index]
            // Close at home: when the break's end is near, the home chord comes and rings on
            // through the end. It is the last change, and the piece rings its own bell at the end,
            // in its key: a singing bowl on the home chord's root, then its fifth.
            var last = false
            var bell: [NoteEvent] = []
            if let e = self.ending, e - t <= length * 1.5 {
                chord = self.home
                length = max(length, e - t + 6)
                last = true
                let root = chord.bass(62)
                // Clear over the held chord (the busy layers have let go): it tells you the break is
                // over, as the app's bell did (b375: at velocity 0.6 it was lost under the chord).
                // The same loudness in every theme: the music's own level does not scale it.
                let level = 1.6 / max(0.3, self.musicGain)
                bell = [NoteEvent(at: max(t, e - 0.5), voice: .bowl, freq: hz(root), velocity: 1, length: 1, pan: -0.1, gain: level, reverb: 1.2),
                        NoteEvent(at: max(t, e - 0.25), voice: .bowl, freq: hz(root + 7), velocity: 1, length: 1, pan: 0.1, gain: level * 0.8, reverb: 1.2)]
            }
            self.changes.append(Now(chord: chord, start: t, length: length, index: index, part: part, section: section))
            return (bell, last ? .infinity : t + length)
        }, at: 0)
    }

    /// What plays at t.
    func now(_ t: Double) -> Now {
        guard !changes.isEmpty else {
            return Now(chord: progressions[0][0], start: 0, length: beat(0) * beatsPerChord, index: 0, part: 0, section: 0)
        }
        var k = changes.count - 1
        while k > 0 && changes[k].start > t + 1e-6 { k -= 1 }
        return changes[k]
    }

    /// Where t falls on a grid of `per` steps in each chord, and the next step's time. Layers on a
    /// grid stay locked to the chord changes however the tempo moves.
    func grid(_ t: Double, _ per: Int) -> (now: Now, k: Int, next: Double, step: Double) {
        let n = now(t)
        let step = n.length / Double(per)
        let k = max(0, Int(((t - n.start) / step).rounded()))
        let next = k + 1 >= per ? n.start + n.length : n.start + Double(k + 1) * step
        return (n, k, next, step)
    }

    /// The chord after the one playing now (the next part's first chord when the part ends).
    func upcoming(_ n: Now) -> Chord {
        let p = part(n.start + n.length)
        if p == n.part {
            let chords = progressions[n.section]
            return chords[(n.index + 1) % chords.count]
        }
        return progressions[form[p % form.count] % progressions.count][0]
    }

    /// How long a note started at t may be held: as long as wanted, unless it would ring on into
    /// the next chord and rub against it (a semitone from one of its tones); then until the change.
    func hold(_ midi: Double, at t: Double, _ wanted: Double, _ n: Now) -> Double {
        let end = n.start + n.length
        guard t + wanted > end + 0.05, !isLast(n) else { return wanted }
        let next = upcoming(n).classes
        let pc = pitchClass(midi)
        let rub = !next.contains(pc) && (next.contains((pc + 1) % 12) || next.contains((pc + 11) % 12))
        return rub ? max(0.2, end - t + 0.05) : wanted
    }

    /// A small gesture into each new part, so the form is heard: the next chord's notes rising
    /// over the last moments before it (`down`: falling; `onBeat`: a strum on its first beat),
    /// soft, swelling a little, and softer still inside a breath. Nothing when the chord playing
    /// now does not end its part. Only notes that sit well with the chord they sound over.
    func herald(_ n: Now, voice: Voice, lo: Double, hi: Double, count: Int, gap: Double, velocity: Double,
                down: Bool = false, onBeat: Bool = false) -> [NoteEvent] {
        guard count > 0, part(n.start + n.length) != n.part, !isLast(n) else { return [] }
        let next = upcoming(n)
        let pool = consonant(next.notes(lo, hi), with: onBeat ? next : n.chord).filter { next.classes.contains(pitchClass($0)) }
        guard !pool.isEmpty else { return [] }
        let k = min(count, pool.count)
        var notes = (0..<k).map { pool[k == 1 ? 0 : Int((Double($0) * Double(pool.count - 1) / Double(k - 1)).rounded())] }
        if down { notes.reverse() }
        let end = n.start + n.length
        let first = onBeat ? end : end - gap * Double(k)
        return notes.enumerated().map { j, m in
            let at = first + gap * Double(j)
            let swell = 0.6 + 0.4 * Double(j + 1) / Double(k)
            return NoteEvent(at: at, voice: voice, freq: hz(m), velocity: velocity * swell * breath(at), length: 1.5,
                             pan: k == 1 ? 0 : -0.4 + 0.8 * Double(j) / Double(k - 1), reverb: 1.3)
        }
    }

    /// A note answering another a moment later in a second voice (a canon on a motif's head),
    /// only while the same chord still sounds, held no longer than it sits well.
    func echo(_ midi: Double, at t: Double, voice: Voice, velocity: Double, length: Double, pan: Double, _ n: Now) -> NoteEvent? {
        guard t + 0.3 < n.start + n.length else { return nil }
        return NoteEvent(at: t, voice: voice, freq: hz(midi), velocity: velocity, length: hold(midi, at: t, length, n), pan: pan, reverb: 1)
    }

    /// The notes of a pool that sit well with a chord: its own tones, and notes not a semitone
    /// from any of them (so a bell or a glint never rubs against the harmony).
    func consonant(_ pool: [Double], with chord: Chord) -> [Double] {
        let classes = chord.classes
        let ok = pool.filter {
            let pc = pitchClass($0)
            return classes.contains(pc) || !(classes.contains((pc + 1) % 12) || classes.contains((pc + 11) % 12))
        }
        return ok.isEmpty ? pool : ok
    }

    /// The chord changes so far (the tool draws them under the notes).
    var chordLog: [Now] { changes }

    /// Long notes still sounding where a piece was picked up (begin(at:)), to sound on from there.
    private var carried: [NoteEvent] = []

    /// Begins `t` seconds in (before any notes are asked for): the piece runs to `t` in silence,
    /// so it goes on exactly as it would have, every layer in its place, and the long notes still
    /// sounding at `t` sound on from there. (It used to start every layer `t` later, so after Esc
    /// a piece built itself up again: the koi's drone came back after 30 s, the flute after 60.)
    func begin(at t: Double) {
        carried = notes(until: t).compactMap { e in
            var c = e
            c.at = t
            // A note due in the last second plays now, a moment late: a fresh break starts a few
            // hundredths of a second in, and its first notes must not be lost.
            if e.at >= t - 1 { return c }
            let left = e.at + e.length - t
            guard left >= 2 else { return nil }
            c.length = left
            return c
        }
    }

    /// The layers step in time order (the earliest first; at a tie, the first layer), so the
    /// dice fall the same way however the sound is cut into pieces.
    func notes(until end: Double) -> [NoteEvent] {
        var out = carried
        carried = []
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

/// A slow build in the manner of a film-score crescendo: a pad, a soft piano figure over a
/// four-chord cycle in D-flat, low and high strings, a piano melody on a pentatonic motif. The
/// second part lifts to the fourth chord with its own motif and a cello line beneath; the
/// interlude rests on D-flat with the cello and a thinner piano. Far birds and glass chimes.
final class DuskGarden: Composer {
    /// The wind chimes (a nature layer) in D-flat pentatonic, without F: F rubs against the G-flat
    /// chords of the second part and the interlude.
    static let chimes: [Double] = [85, 87, 92, 94, 97]
    private let tune: Tune
    private let line = Line(46, 63)

    init(seed: UInt64) {
        tune = Tune(pool: scale(61, [0, 2, 4, 7, 9], 68, 84), tonic: 61, seed: seed)
        super.init(room: Room(t60: 3.4, wet: 0.34, damp: 3800, size: 1.15, predelay: 0.025), seed: seed)
        tempoFrom = 60; tempoTo = 54; beatsPerChord = 8; homeIndex = 2   // home: D-flat
        progressions = [
            [Chord(root: 46, tones: [0, 7, 12, 15, 19, 26]),   // B-flat minor, added 9th
             Chord(root: 42, tones: [0, 7, 11, 16, 19]),       // G-flat major 7th
             Chord(root: 49, tones: [0, 7, 12, 16, 19, 26]),   // D-flat, added 9th
             Chord(root: 44, tones: [0, 7, 12, 17, 19, 24])],  // A-flat, suspended 4th
            [Chord(root: 42, tones: [0, 7, 14, 16, 19]),       // G-flat, added 9th
             Chord(root: 44, tones: [0, 7, 10, 14, 17]),       // A-flat 9th, suspended 4th
             Chord(root: 46, tones: [0, 7, 10, 15, 19]),       // B-flat minor 7th
             Chord(root: 41, tones: [0, 8, 15, 20, 24])],      // D-flat over F
            [Chord(root: 49, tones: [0, 7, 14, 16, 19]),       // D-flat, added 9th
             Chord(root: 49, tones: [0, 5, 9, 12, 17])],       // G-flat over D-flat
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // the pad
            let n = self.now(t)
            let v = 0.5 * self.intensity(t)
            let events = voiced(n.chord.notes(53, 70), 4).map {
                NoteEvent(at: t, voice: .pad(bright: 1600), freq: hz($0), velocity: v, length: n.length + 1.4, gain: 0.9, reverb: 0.7)
            }
            return (events, t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // low strings, from 0:40
            let n = self.now(t)
            guard t >= 40 else { return ([], t + n.length) }
            let v = 0.5 * smooth(40, 100, t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .strings(attack: 2.5), freq: hz(n.chord.bass(34)), velocity: v, length: n.length + 0.4, reverb: 0.8)], t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the piano figure, eighth notes, from 0:20 (thinner in the interlude)
            let g = self.grid(t, 16)
            guard t >= 20 else { return ([], g.next) }
            let tones = g.now.chord.notes(61, 78)
            let shape = [0, 1, 2, 1, 3, 1, 2, 1]
            let note = tones[shape[g.k % shape.count] % tones.count]
            let density = smooth(20, 60, t) * self.breath(t) * (g.now.section == 2 ? 0.5 : 1)
            guard self.dice.unit() < 0.12 + 0.88 * density else { return ([], g.next) }
            let accent = g.k % 4 == 0 ? 0.07 : 0
            let v = (0.24 + accent + 0.05 * self.dice.unit()) * (0.6 + 0.4 * density) * self.intensity(t)
            return ([NoteEvent(at: t + self.dice.range(0, 0.012), voice: .piano, freq: hz(note), velocity: v,
                               length: self.hold(note, at: t, g.step * 2.5, g.now), pan: g.k % 2 == 0 ? -0.18 : 0.12, reverb: 0.9)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // high strings, from 1:00
            let n = self.now(t)
            guard t >= 60 else { return ([], t + n.length) }
            let v = 0.36 * smooth(60, 130, t) * self.breath(t) * self.intensity(t)
            let events = voiced(n.chord.notes(70, 84), 2, gap: 3, fromTop: true).map {
                NoteEvent(at: t, voice: .strings(attack: 3), freq: hz($0), velocity: v, length: n.length + 0.6, pan: 0.1, reverb: 1)
            }
            return (events, t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the melody, in half notes, from 1:10 (it rests in the interlude)
            let g = self.grid(t, 4)
            guard t >= 70, g.now.section != 2, let m = self.tune.next(g.now, strong: g.k % 2 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.42 * smooth(70, 100, t) * self.breath(t) * self.intensity(t)
            var events = [NoteEvent(at: t, voice: .piano, freq: hz(m.midi), velocity: v * m.lift, length: self.hold(m.midi, at: t, g.step * (Double(m.steps) + 0.8), g.now),
                                    pan: 0.22, reverb: 1)]
            // When the opening returns, the cello answers the head of each statement an octave below.
            if g.now.part >= 2, g.now.section == 0, !m.answer, m.place < 3,
               let e = self.echo(m.midi - 12, at: t + g.step * 2, voice: .cello, velocity: v * 0.85 * m.lift, length: g.step * Double(m.steps), pan: -0.28, g.now) {
                events.append(e)
            }
            return (events, g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // after the opening, a cello line through the chords
            let n = self.now(t)
            guard n.section != 0 else { return ([], t + n.length) }
            let v = 0.36 * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t + 0.2, voice: .cello, freq: hz(self.line.next(n.chord)), velocity: v, length: n.length - 0.3, pan: -0.28, reverb: 0.9)],
                    t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // a soft piano sweep into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .piano, lo: 68, hi: 86, count: 5, gap: n.length / 16, velocity: 0.3 * self.intensity(t)), t + n.length)
        })
    }
}

// MARK: - 2. Shore: "Tide"

/// Wide, slow chords in E (the major sevenths and the raised fourth over A sound open, like light
/// on water), a low swell under them, high piano notes left to ring, a far glass bell. From the
/// second part a slow piano tune; the interlude rests on E. Waves.
final class Tide: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(40, [0, 2, 4, 7, 9], 64, 81), tonic: 40, notes: 3...5, lengths: [1, 2, 2, 3], pause: 2...4, seed: seed)
        super.init(room: Room(t60: 4.5, wet: 0.4, damp: 3400, size: 1.4, predelay: 0.035), seed: seed)
        tempoFrom = 58; tempoTo = 52; beatsPerChord = 12
        progressions = [
            [Chord(root: 40, tones: [0, 7, 11, 14, 16]),   // E major 9th
             Chord(root: 37, tones: [0, 7, 10, 14, 15]),   // C-sharp minor 9th
             Chord(root: 45, tones: [0, 7, 11, 16, 18]),   // A major 7th, sharp 11th
             Chord(root: 47, tones: [0, 2, 7, 9, 14])],    // B 6/9
            [Chord(root: 45, tones: [0, 7, 11, 16, 18]),   // A major 7th, sharp 11th
             Chord(root: 44, tones: [0, 8, 15, 20]),       // E over G-sharp
             Chord(root: 42, tones: [0, 7, 10, 15, 17]),   // F-sharp minor 11th
             Chord(root: 47, tones: [0, 5, 7, 14])],       // B, suspended 4th, added 9th
            [Chord(root: 40, tones: [0, 7, 11, 14, 16]),   // E major 9th
             Chord(root: 40, tones: [0, 5, 9, 14, 17])],   // A 6/9 over E
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // the chords
            let n = self.now(t)
            let v = 0.52 * self.intensity(t)
            let events = voiced(n.chord.notes(52, 71), 5).map {
                NoteEvent(at: t, voice: .pad(bright: 1400), freq: hz($0), velocity: v, length: n.length + 2, gain: 0.85, reverb: 0.8)
            }
            return (events, t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the low swell
            let n = self.now(t)
            guard t >= 25 else { return ([], t + n.length) }
            return ([NoteEvent(at: t, voice: .sub, freq: hz(n.chord.bass(28)), velocity: 0.35 * smooth(25, 70, t), length: n.length)], t + n.length)
        })
        layers.append(Layer(9) { [unowned self] t in    // high piano notes left to ring (fewer while the tune plays)
            let n = self.now(t)
            let note = self.dice.pick(self.consonant(scale(40, [0, 2, 4, 7, 9, 11], 71, 88), with: n.chord))
            let v = (0.22 + 0.1 * self.dice.unit()) * self.breath(t) * self.intensity(t)
            let sparse = n.part >= 1 && n.section != 2 ? 1.8 : 1
            return ([NoteEvent(at: t, voice: .piano, freq: hz(note), velocity: v, length: self.hold(note, at: t, 4, n), pan: self.dice.range(-0.45, 0.45), reverb: 1.2)],
                    t + self.dice.range(3, 7) * (2 - self.breath(t)) * sparse)
        })
        layers.append(Layer(0) { [unowned self] t in    // from the second part (not in the interlude), a slow piano tune
            let g = self.grid(t, 6)
            guard g.now.part >= 1, g.now.section != 2,
                  let m = self.tune.next(g.now, strong: g.k % 3 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.36 * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .piano, freq: hz(m.midi), velocity: v * m.lift, length: self.hold(m.midi, at: t, g.step * Double(m.steps) + 1.5, g.now),
                               pan: 0.12, reverb: 1.1)], g.next)
        })
        layers.append(Layer(30) { [unowned self] t in   // a far glass bell
            let note = self.dice.pick(self.consonant(scale(40, [0, 4, 7, 11], 86, 96), with: self.now(t).chord))
            return ([NoteEvent(at: t, voice: .glass, freq: hz(note), velocity: 0.35, length: 1, pan: self.dice.range(-0.6, 0.6), reverb: 1.4)],
                    t + self.dice.range(20, 40))
        })
        layers.append(Layer(0) { [unowned self] t in    // low strings, later (not in the interlude)
            let n = self.now(t)
            guard t >= 120, n.section != 2 else { return ([], t + n.length) }
            let v = 0.3 * smooth(120, 200, t) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .strings(attack: 3.5), freq: hz(n.chord.bass(45)), velocity: v, length: n.length, reverb: 0.9)], t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // glass bells rising into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .glass, lo: 79, hi: 95, count: 3, gap: n.length / 12, velocity: 0.3), t + n.length)
        })
    }
}

// MARK: - 3. Rain: "Night rain"

/// Late-night electric piano in D: rolled ninth chords, a soft bass, a short melody between the
/// drops. The second part moves to G with its own phrase; the interlude rests on D with the
/// chords alone. Rain on the window.
final class NightRain: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(50, [0, 2, 4, 7, 9], 74, 88), tonic: 50, notes: 3...5, lengths: [1, 1, 2, 3], pause: 6...10, seed: seed)
        super.init(room: Room(t60: 1.9, wet: 0.24, damp: 4200, size: 0.9, predelay: 0.015), seed: seed)
        tempoFrom = 66; tempoTo = 60; beatsPerChord = 8
        progressions = [
            [Chord(root: 50, tones: [0, 4, 7, 11, 14]),        // D major 9th
             Chord(root: 47, tones: [0, 3, 7, 10, 14, 17]),    // B minor 11th
             Chord(root: 43, tones: [0, 4, 11, 14, 21]),       // G major 13th
             Chord(root: 45, tones: [0, 5, 10, 14, 19])],      // A 13th, suspended
            [Chord(root: 43, tones: [0, 4, 11, 14]),           // G major 9th
             Chord(root: 42, tones: [0, 3, 7, 10, 17]),        // F-sharp minor 11th
             Chord(root: 40, tones: [0, 3, 7, 10, 14]),        // E minor 9th
             Chord(root: 45, tones: [0, 5, 10, 14, 19])],      // A 13th, suspended
            [Chord(root: 50, tones: [0, 4, 7, 11, 14]),        // D major 9th
             Chord(root: 50, tones: [0, 5, 9, 16, 19])],       // G major 9th over D
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // rolled chords, a second touch halfway
            let g = self.grid(t, 2)
            let tones = voiced(g.now.chord.notes(57, 77), 4, fromTop: true)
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
            let root = g.now.chord.bass(38)
            if g.k == 0 {
                return ([NoteEvent(at: t, voice: .rhodes, freq: hz(root), velocity: 0.42 * self.intensity(t), length: g.step * 0.8, reverb: 0.4)], g.next)
            }
            guard self.dice.chance(0.45) else { return ([], g.next) }
            return ([NoteEvent(at: t, voice: .rhodes, freq: hz(root + 7), velocity: 0.3 * self.intensity(t), length: g.step * 0.6, reverb: 0.4)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // the melody, from 0:30 (it rests in the interlude)
            let g = self.grid(t, 8)
            guard t >= 30, g.now.section != 2, let m = self.tune.next(g.now, strong: g.k % 4 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.3 * smooth(30, 70, t) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .rhodes, freq: hz(m.midi), velocity: v * m.lift, length: self.hold(m.midi, at: t, g.step * (Double(m.steps) + 0.5), g.now),
                               pan: 0.3, reverb: 1)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // a faint pad, from 1:00
            let n = self.now(t)
            guard t >= 60 else { return ([], t + n.length) }
            let events = voiced(n.chord.notes(55, 67), 3).map {
                NoteEvent(at: t, voice: .pad(bright: 1200), freq: hz($0), velocity: 0.22 * smooth(60, 120, t), length: n.length + 1, gain: 0.8, reverb: 0.6)
            }
            return (events, t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // electric piano notes rising into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .rhodes, lo: 69, hi: 86, count: 4, gap: n.length / 16, velocity: 0.26 * self.intensity(t)), t + n.length)
        })
    }
}

// MARK: - 4. Aurora: "Aurora"

/// A pipe organ under the northern lights: sustained chords over a low pedal note, a hummed
/// voice above, a slow high figure, glass glints. From the second part the voice sings a slow
/// tune; the interlude holds A with the organ alone. The lake ice sings now and then.
final class Aurora: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(45, [0, 3, 5, 7, 10], 62, 77), tonic: 45, notes: 3...5, lengths: [1, 1, 2], pause: 2...3, seed: seed)
        super.init(room: Room(t60: 5.5, wet: 0.46, damp: 3000, size: 1.6, predelay: 0.04), seed: seed)
        tempoFrom = 56; tempoTo = 50; beatsPerChord = 8
        progressions = [
            [Chord(root: 45, tones: [0, 7, 12, 14, 15]),   // A minor, added 9th
             Chord(root: 41, tones: [0, 7, 11, 16, 18]),   // F major 7th, sharp 11th
             Chord(root: 48, tones: [0, 4, 7, 14]),        // C, added 9th
             Chord(root: 43, tones: [0, 7, 9, 16])],       // G 6th
            [Chord(root: 41, tones: [0, 7, 11, 14, 16]),   // F major 9th
             Chord(root: 40, tones: [0, 8, 15, 20]),       // C over E
             Chord(root: 38, tones: [0, 7, 10, 15, 17]),   // D minor 11th
             Chord(root: 43, tones: [0, 7, 9, 14, 16])],   // G 6/9
            [Chord(root: 45, tones: [0, 7, 14, 19]),       // A, suspended 2nd
             Chord(root: 45, tones: [0, 7, 10, 15, 19])],  // A minor 7th
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // organ chords
            let n = self.now(t)
            let v = 0.5 * self.intensity(t)
            let events = voiced(n.chord.notes(57, 72), 4).map {
                NoteEvent(at: t, voice: .organ, freq: hz($0), velocity: v, length: n.length + 0.3, gain: 0.9, reverb: 1.2)
            }
            return (events, t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the pedal note
            let n = self.now(t)
            return ([NoteEvent(at: t, voice: .organ, freq: hz(n.chord.bass(33)), velocity: 0.5 * self.intensity(t), length: n.length, gain: 0.8, reverb: 1)], t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the hummed voice, from 0:50, on the chord's top note (when it is not singing the tune)
            let n = self.now(t)
            guard t >= 50, !(n.part >= 1 && n.section != 2), let top = n.chord.notes(64, 76).last else { return ([], t + n.length) }
            let v = 0.55 * smooth(50, 110, t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .choir, freq: hz(top), velocity: v, length: n.length + 1, pan: 0.15, reverb: 1.3)], t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // from the second part (not in the interlude), the voice sings a slow tune
            let g = self.grid(t, 2)
            guard g.now.part >= 1, g.now.section != 2,
                  let m = self.tune.next(g.now, strong: g.k == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.5 * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .choir, freq: hz(m.midi), velocity: v * m.lift, length: self.hold(m.midi, at: t, g.step * Double(m.steps) + 0.6, g.now),
                               pan: 0.15, reverb: 1.3)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // the high figure, from 1:10 (not in the interlude)
            let g = self.grid(t, 16)
            guard t >= 70, g.now.section != 2 else { return ([], g.next) }
            let tones = g.now.chord.notes(69, 88)
            let shape = [0, 1, 2, 3, 2, 1]
            let density = smooth(70, 130, t) * self.breath(t)
            guard self.dice.unit() < density else { return ([], g.next) }
            let note = tones[shape[g.k % shape.count] % tones.count]
            return ([NoteEvent(at: t, voice: .organ, freq: hz(note), velocity: 0.2 * self.intensity(t), length: g.step * 1.4,
                               pan: g.k % 2 == 0 ? -0.3 : 0.3, gain: 0.7, reverb: 1.2)], g.next)
        })
        layers.append(Layer(15) { [unowned self] t in   // glass glints
            let note = self.dice.pick(self.consonant(scale(45, [0, 3, 5, 7, 10], 88, 100), with: self.now(t).chord))
            return ([NoteEvent(at: t, voice: .glass, freq: hz(note), velocity: 0.3, length: 1, pan: self.dice.range(-0.7, 0.7), reverb: 1.5)],
                    t + self.dice.range(12, 30))
        })
        layers.append(Layer(0) { [unowned self] t in    // glass glints rising into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .glass, lo: 81, hi: 96, count: 4, gap: n.length / 16, velocity: 0.3), t + n.length)
        })
    }
}

// MARK: - 5. Fireflies: "Summer night"

/// A harp rolling slowly through G, a breathy low recorder singing a pentatonic tune above it
/// (one unusual solo voice), a soft pad. The second part turns to C with its own tune; in the
/// interlude the recorder rests and small bells blink like fireflies. Crickets.
final class SummerNight: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(43, [0, 2, 4, 7, 9], 62, 79), tonic: 43, notes: 4...6, lengths: [1, 1, 2, 2], pause: 2...4, seed: seed)
        super.init(room: Room(t60: 2.8, wet: 0.3, damp: 4000, size: 1.05, predelay: 0.02), seed: seed)
        tempoFrom = 58; tempoTo = 52; beatsPerChord = 8
        progressions = [
            [Chord(root: 43, tones: [0, 7, 14, 16]),       // G, added 9th
             Chord(root: 40, tones: [0, 7, 10, 15]),       // E minor 7th
             Chord(root: 48, tones: [0, 4, 11, 14]),       // C major 9th
             Chord(root: 50, tones: [0, 5, 7, 12])],       // D, suspended 4th
            [Chord(root: 48, tones: [0, 4, 11, 14]),       // C major 9th
             Chord(root: 47, tones: [0, 8, 15, 20]),       // G over B
             Chord(root: 45, tones: [0, 7, 10, 15]),       // A minor 7th
             Chord(root: 50, tones: [0, 5, 7, 12])],       // D, suspended 4th
            [Chord(root: 43, tones: [0, 7, 14, 16]),       // G, added 9th
             Chord(root: 43, tones: [0, 5, 9, 12, 19])],   // C, added 9th, over G
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // the harp, rolling in eighths
            let g = self.grid(t, 16)
            let tones = g.now.chord.notes(55, 79)
            let shape = [0, 1, 2, 3, 4, 3, 2, 1, 0, 1, 2, 3, 4, 5, 4, 2]
            let density = (0.55 + 0.45 * self.breath(t)) * (g.now.section == 2 ? 0.7 : 1)
            guard self.dice.unit() < density else { return ([], g.next) }
            let note = tones[shape[g.k % shape.count] % tones.count]
            let v = (g.k % 4 == 0 ? 0.36 : 0.27) * self.intensity(t)
            return ([NoteEvent(at: t + self.dice.range(0, 0.01), voice: .harp, freq: hz(note), velocity: v, length: 1,
                               pan: -0.35 + 0.7 * Double(g.k % 8) / 7, reverb: 0.9)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // the harp's low root
            let n = self.now(t)
            return ([NoteEvent(at: t, voice: .harp, freq: hz(n.chord.bass(36)), velocity: 0.4 * self.intensity(t), length: 1, reverb: 0.7)], t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // a soft pad
            let n = self.now(t)
            let events = voiced(n.chord.notes(52, 67), 3).map {
                NoteEvent(at: t, voice: .pad(bright: 1300), freq: hz($0), velocity: 0.32 * self.intensity(t), length: n.length + 1.5, gain: 0.8, reverb: 0.6)
            }
            return (events, t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the recorder, in half notes, from 0:45 (it rests in the interlude)
            let g = self.grid(t, 4)
            guard t >= 45, g.now.section != 2, let m = self.tune.next(g.now, strong: g.k % 2 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.55 * smooth(45, 90, t) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .flute(breath: 0.75), freq: hz(m.midi), velocity: v * m.lift, length: self.hold(m.midi, at: t, g.step * Double(m.steps) * 0.95, g.now),
                               pan: 0.2, reverb: 1.1)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // in the interlude, small bells blinking like fireflies
            let n = self.now(t)
            guard n.section == 2 else { return ([], t + 2) }
            let note = self.dice.pick(self.consonant(scale(43, [0, 2, 4, 7, 9], 79, 91), with: n.chord))
            return ([NoteEvent(at: t, voice: .celesta, freq: hz(note), velocity: 0.22 * self.breath(t), length: 1, pan: self.dice.range(-0.7, 0.7), reverb: 1.3)],
                    t + self.dice.range(2.5, 7))
        })
        layers.append(Layer(0) { [unowned self] t in    // a harp glissando into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .harp, lo: 62, hi: 86, count: 7, gap: 0.11, velocity: 0.3 * self.intensity(t)), t + n.length)
        })
    }
}

// MARK: - 6. Deep: "Deep blue"

/// Slow, dark chords in B-flat minor far below the surface, a low swell, calls that slide like
/// far whales, a glass bell high above. From the second part a cello sings a slow tune deep down;
/// the interlude rests on B-flat. Bubbles and the deep's slow pressure.
final class DeepBlue: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(46, [0, 3, 5, 7, 10], 46, 63), tonic: 46, notes: 3...4, lengths: [1, 1, 2], pause: 2...3, seed: seed)
        super.init(room: Room(t60: 6.5, wet: 0.5, damp: 2200, size: 1.8, predelay: 0.05), seed: seed)
        tempoFrom = 52; tempoTo = 46; beatsPerChord = 12
        progressions = [
            [Chord(root: 46, tones: [0, 7, 10, 14, 15]),   // B-flat minor 9th
             Chord(root: 42, tones: [0, 7, 11, 16]),       // G-flat major 7th
             Chord(root: 39, tones: [0, 7, 10, 14, 15]),   // E-flat minor 9th
             Chord(root: 41, tones: [0, 5, 7, 12])],       // F, suspended 4th
            [Chord(root: 42, tones: [0, 7, 11, 16]),       // G-flat major 7th
             Chord(root: 41, tones: [0, 8, 15, 20]),       // D-flat over F
             Chord(root: 39, tones: [0, 7, 10, 14, 15]),   // E-flat minor 9th
             Chord(root: 41, tones: [0, 5, 7, 12])],       // F, suspended 4th
            [Chord(root: 46, tones: [0, 7, 10, 14, 15]),   // B-flat minor 9th
             Chord(root: 46, tones: [0, 8, 12, 15])],      // G-flat over B-flat
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // the chords
            let n = self.now(t)
            let events = voiced(n.chord.notes(50, 67), 4).map {
                NoteEvent(at: t, voice: .pad(bright: 900), freq: hz($0), velocity: 0.56 * self.intensity(t), length: n.length + 2.5, gain: 0.95, reverb: 0.9)
            }
            return (events, t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the low swell
            let n = self.now(t)
            return ([NoteEvent(at: t, voice: .sub, freq: hz(n.chord.bass(34)), velocity: 0.4 * self.intensity(t), length: n.length + 1)], t + n.length)
        })
        layers.append(Layer(20) { [unowned self] t in   // the calls
            let n = self.now(t)
            let start = self.dice.pick(n.chord.notes(46, 60))
            let to = self.dice.pick([1.335, 0.749, 1.498, 0.667, 1.26])
            return ([NoteEvent(at: t, voice: .whale(to: to), freq: hz(start), velocity: 0.55 * self.breath(t), length: self.dice.range(3, 6),
                               pan: self.dice.range(-0.7, 0.7), reverb: 1.4)], t + self.dice.range(14, 28))
        })
        layers.append(Layer(0) { [unowned self] t in    // from the second part (not in the interlude), a cello tune, a note every four beats
            let g = self.grid(t, 3)
            guard g.now.part >= 1, g.now.section != 2,
                  let m = self.tune.next(g.now, strong: g.k == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.42 * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .cello, freq: hz(m.midi), velocity: v * m.lift, length: self.hold(m.midi, at: t, g.step * Double(m.steps) - 0.3, g.now),
                               pan: -0.15, reverb: 1.2)], g.next)
        })
        layers.append(Layer(40) { [unowned self] t in   // a glass bell far above
            let note = self.dice.pick(self.consonant(self.now(t).chord.notes(82, 94), with: self.now(t).chord))
            return ([NoteEvent(at: t, voice: .glass, freq: hz(note), velocity: 0.32, length: 1, pan: self.dice.range(-0.5, 0.5), reverb: 1.5)],
                    t + self.dice.range(18, 35))
        })
        layers.append(Layer(0) { [unowned self] t in    // glass bells rising into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .glass, lo: 79, hi: 94, count: 3, gap: n.length / 12, velocity: 0.28), t + n.length)
        })
    }
}

// MARK: - 7. Dunes: "Desert stars"

/// Generative, after Eno's loops of unequal length: six short bell figures, each repeating on its
/// own period (17 to 38 seconds), so they meet in new combinations and never quite repeat. Under
/// them a drone of strings: on D, in the second part on A (the same bells now sound like A
/// major), in the interlude on B. Each part has its own figures, and they return with it, like
/// the same stars at the same hour. Desert insects.
final class DesertStars: Composer {
    private let periods = [17.3, 19.7, 23.3, 26.9, 31.1, 37.7]
    private var constellations: [Int: [(notes: [Double], voice: Voice)]] = [:]

    init(seed: UInt64) {
        super.init(room: Room(t60: 5, wet: 0.45, damp: 3000, size: 1.5, predelay: 0.04), seed: seed)
        tempoFrom = 56; tempoTo = 50; beatsPerChord = 16
        progressions = [[Chord(root: 38, tones: [0, 7, 12, 16, 19])],   // D
                        [Chord(root: 45, tones: [0, 7, 12, 16, 19])],   // A
                        [Chord(root: 47, tones: [0, 7, 12, 15, 19])]]   // B minor
        conduct()
        // Each part's figures are made now, from their own seed, so a break picked up again
        // (after Esc) hears the same figures.
        var own = Dice(seed &* 0x2545_F491_4F6C_DD1D &+ 0x5EED)
        for section in progressions.indices { constellations[section] = makeFigures(progressions[section][0], &own) }
        for k in periods.indices {
            layers.append(Layer(dice.range(2, periods[k])) { [unowned self] t in
                let loop = self.figures(for: self.now(t))[k]
                guard self.dice.chance(0.86) else { return ([], t + self.periods[k]) }   // now and then a loop is silent
                let lift = self.dice.chance(0.08) ? 12.0 : 0
                var events: [NoteEvent] = []
                for (j, n) in loop.notes.enumerated() {
                    events.append(NoteEvent(at: t + Double(j) * 0.9, voice: loop.voice, freq: hz(n + lift), velocity: 0.42 * self.intensity(t),
                                            length: 1, pan: -0.6 + 1.2 * Double(k) / 5, reverb: 1.3))
                }
                return (events, t + self.periods[k])
            })
        }
        layers.append(Layer(0) { [unowned self] t in    // the drone, overlapping swells every 32 s
            let r = self.now(t).chord.bass(48)
            let v = 0.36 * self.intensity(t) * (r > 52 ? 0.8 : 1)
            return ([NoteEvent(at: t, voice: .strings(attack: 6), freq: hz(r), velocity: v, length: 34, pan: -0.2, reverb: 0.9),
                     NoteEvent(at: t + 3, voice: .strings(attack: 6), freq: hz(r + 7), velocity: v * 0.85, length: 32, pan: 0.2, reverb: 0.9)], t + 32)
        })
        layers.append(Layer(5) { [unowned self] t in
            ([NoteEvent(at: t, voice: .sub, freq: hz(self.now(t).chord.bass(33)), velocity: 0.28 * self.intensity(t), length: 36)], t + 40)
        })
        layers.append(Layer(90) { [unowned self] t in   // a high shimmer, from 1:30
            let v = 0.18 * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .strings(attack: 8), freq: hz(81), velocity: v, length: 28, pan: -0.3, reverb: 1.2),
                     NoteEvent(at: t + 6, voice: .strings(attack: 8), freq: hz(85), velocity: v * 0.8, length: 24, pan: 0.3, reverb: 1.2)], t + 46)
        })
        layers.append(Layer(0) { [unowned self] t in    // a singing bowl on the new drone note as each part begins
            let n = self.now(t)
            return (self.herald(n, voice: .bowl, lo: 50, hi: 61, count: 1, gap: 0, velocity: 0.42, onBeat: true), t + n.length)
        })
    }

    /// The six bell figures of a part's section (made with the piece; the same when it returns).
    private func figures(for n: Now) -> [(notes: [Double], voice: Voice)] {
        if let made = constellations[n.section] { return made }
        let made = makeFigures(n.chord, &dice)
        constellations[n.section] = made
        return made
    }

    private func makeFigures(_ chord: Chord, _ d: inout Dice) -> [(notes: [Double], voice: Voice)] {
        let high = consonant(scale(38, [0, 2, 4, 6, 7, 9, 11], 74, 93), with: chord)
        let low = chord.notes(62, 74)
        var made: [(notes: [Double], voice: Voice)] = []
        for k in periods.indices {
            let voice: Voice = k % 3 == 0 ? .celesta : (k % 3 == 1 ? .glass : .bowl)
            let pool = voice.isBowl ? low : high
            var notes = [d.pick(pool)]
            if d.chance(0.5) { notes.append(d.pick(pool)) }
            made.append((notes, voice))
        }
        return made
    }
}

extension Voice {
    var isBowl: Bool { if case .bowl = self { return true }; return false }
}

// MARK: - 8. Koi: "Water garden"

/// A koto playing phrases on a motif in the yo scale (D, E, G, A, B) with rests between, a breathy
/// bamboo flute now and then, a singing bowl, a faint drone: on D, in the second part on G, in the
/// interlude on A. A small stream.
final class WaterGarden: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(50, [0, 2, 5, 7, 9], 62, 86), tonic: 50, notes: 4...7, lengths: [1, 1, 2, 2, 3], pause: 6...12, seed: seed)
        super.init(room: Room(t60: 2.6, wet: 0.3, damp: 4000, size: 1.0, predelay: 0.02), seed: seed)
        tempoFrom = 60; tempoTo = 54; beatsPerChord = 8
        progressions = [[Chord(root: 50, tones: [0, 7, 14])],    // over D
                        [Chord(root: 43, tones: [0, 7, 14])],    // over G
                        [Chord(root: 45, tones: [0, 7, 14])]]    // over A
        conduct()
        let flutes = scale(50, [0, 2, 5, 7, 9], 62, 79)
        layers.append(Layer(1) { [unowned self] t in    // the koto, on a grid of half beats; it pauses for the breaths
            let g = self.grid(t, 16)
            guard self.breath(t) > 0.5, let m = self.tune.next(g.now, strong: false, dice: &self.dice) else { return ([], g.next) }
            let v = self.dice.range(0.35, 0.5) * self.intensity(t)
            var events = [NoteEvent(at: t, voice: .koto, freq: hz(m.midi), velocity: v * m.lift, length: 1, pan: self.dice.range(-0.25, 0.25), reverb: 0.9)]
            if self.dice.chance(0.15), self.tune.pool.contains(where: { pitchClass($0) == pitchClass(m.midi - 7) }) {   // the fifth below, plucked with it
                events.append(NoteEvent(at: t + 0.02, voice: .koto, freq: hz(m.midi - 7), velocity: v * 0.7, length: 1, pan: -0.2, reverb: 0.9))
            }
            return (events, g.next)
        })
        layers.append(Layer(60) { [unowned self] t in   // the bamboo flute
            let first = self.dice.pick(flutes)
            var events = [NoteEvent(at: t, voice: .flute(breath: 1), freq: hz(first), velocity: 0.45 * self.breath(t), length: self.dice.range(2, 4),
                                    pan: 0.3, reverb: 1.2)]
            if self.dice.chance(0.5), let second = flutes.first(where: { $0 > first + 1 }) {
                events.append(NoteEvent(at: t + 4.6, voice: .flute(breath: 1), freq: hz(second), velocity: 0.4 * self.breath(t), length: 2.5, pan: 0.3, reverb: 1.2))
            }
            return (events, t + self.dice.range(16, 32))
        })
        layers.append(Layer(25) { [unowned self] t in   // a singing bowl, on the drone's note or its fifth
            let r = self.now(t).chord.bass(48)
            return ([NoteEvent(at: t, voice: .bowl, freq: hz(self.dice.pick([r, r + 7])), velocity: 0.4, length: 1, pan: self.dice.range(-0.4, 0.4), reverb: 1)],
                    t + self.dice.range(40, 80))
        })
        layers.append(Layer(8) { [unowned self] t in    // a low koto note
            let r = self.now(t).chord.bass(36)
            return ([NoteEvent(at: t, voice: .koto, freq: hz(self.dice.pick([r, r + 7])), velocity: 0.35 * self.intensity(t), length: 1, reverb: 0.7)],
                    t + self.dice.range(12, 20))
        })
        layers.append(Layer(30) { [unowned self] t in   // a faint drone on the part's note and its fifth
            let r = self.now(t).chord.bass(48)
            return ([NoteEvent(at: t, voice: .pad(bright: 1100), freq: hz(r), velocity: 0.24, length: 22, gain: 0.8, reverb: 0.6),
                     NoteEvent(at: t, voice: .pad(bright: 1100), freq: hz(r + 7), velocity: 0.2, length: 22, gain: 0.8, reverb: 0.6)], t + 24)
        })
        layers.append(Layer(0) { [unowned self] t in    // a koto glissando falling into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .koto, lo: 62, hi: 81, count: 5, gap: 0.09, velocity: 0.34 * self.intensity(t), down: true), t + n.length)
        })
    }
}

// MARK: - 9. Hearth: "Hearth"

/// A guitar fingerpicking slowly in G, a cello singing a tune over it, a warm pad under. The
/// second part turns to C with its own tune; in the interlude the guitar plays on alone. A wood
/// fire.
final class Hearth: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(43, [0, 2, 4, 5, 7, 9, 11], 45, 64), tonic: 43, notes: 4...6, lengths: [1, 1, 2, 2], pause: 2...4, seed: seed)
        super.init(room: Room(t60: 1.8, wet: 0.2, damp: 4500, size: 0.8, predelay: 0.012), seed: seed)
        tempoFrom = 58; tempoTo = 54; beatsPerChord = 8
        progressions = [
            [Chord(root: 43, tones: [0, 4, 7, 12, 16]),    // G
             Chord(root: 40, tones: [0, 7, 10, 15, 19]),   // E minor 7th
             Chord(root: 48, tones: [0, 4, 7, 14]),        // C, added 9th
             Chord(root: 50, tones: [0, 5, 7, 12])],       // D, suspended 4th
            [Chord(root: 48, tones: [0, 4, 7, 11]),        // C major 7th
             Chord(root: 47, tones: [0, 3, 7, 10]),        // B minor 7th
             Chord(root: 45, tones: [0, 3, 7, 10, 14]),    // A minor 9th
             Chord(root: 50, tones: [0, 4, 7, 14])],       // D, added 9th
            [Chord(root: 43, tones: [0, 7, 14, 16]),       // G, added 9th
             Chord(root: 43, tones: [0, 5, 9, 12, 16])],   // C major 7th over G
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // fingerpicking: a bass on every beat, the treble between
            let g = self.grid(t, 16)
            let root = g.now.chord.bass(40)
            if g.k % 2 == 0 {
                // Root, fifth, octave, fifth; over a chord without the fifth (C major 7 on G), its
                // nearest tone above instead.
                let fifth = g.now.chord.classes.contains(pitchClass(root + 7)) ? root + 7 : (g.now.chord.notes(root + 3, root + 9).first ?? root + 7)
                let note = [root, fifth, root + 12, fifth][(g.k / 2) % 4]
                return ([NoteEvent(at: t, voice: .guitar, freq: hz(note), velocity: 0.42 * self.intensity(t), length: 1, pan: -0.1, reverb: 0.6)], g.next)
            }
            let tones = g.now.chord.notes(59, 74)
            let shape = [2, 1, 3, 1, 2, 0, 3, 1]
            guard self.dice.unit() < 0.5 + 0.5 * self.breath(t) else { return ([], g.next) }
            let note = tones[shape[(g.k / 2) % shape.count] % tones.count]
            return ([NoteEvent(at: t + self.dice.range(0, 0.015), voice: .guitar, freq: hz(note), velocity: 0.32 * self.intensity(t), length: 1,
                               pan: 0.15, reverb: 0.6)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // the cello, in half notes, from 0:40 (it rests in the interlude)
            let g = self.grid(t, 4)
            guard t >= 40, g.now.section != 2, let m = self.tune.next(g.now, strong: g.k % 2 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = 0.5 * smooth(40, 90, t) * self.breath(t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .cello, freq: hz(m.midi), velocity: v * m.lift, length: self.hold(m.midi, at: t, g.step * Double(m.steps), g.now),
                               pan: 0.25, reverb: 0.9)], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // a warm pad, from 0:15
            let n = self.now(t)
            guard t >= 15 else { return ([], t + n.length) }
            let events = voiced(n.chord.notes(52, 66), 3).map {
                NoteEvent(at: t, voice: .pad(bright: 1100), freq: hz($0), velocity: 0.25 * smooth(15, 75, t), length: n.length + 1, gain: 0.8, reverb: 0.5)
            }
            return (events, t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // a slow strum on the first chord of each new part
            let n = self.now(t)
            return (self.herald(n, voice: .guitar, lo: 52, hi: 71, count: 5, gap: 0.05, velocity: 0.3 * self.intensity(t), onBeat: true), t + n.length)
        })
    }
}

// MARK: - 10. Snow: "First snow"

/// Radical minimalism: a felt piano in F Lydian, a slow tune of single notes, each with a third
/// or a sixth beneath, left to ring; a low note now and then, soft strings later, a celesta like a
/// falling flake. The second part turns to D minor; the interlude rocks between F and G over F.
/// An owl, and snow sliding off a branch.
final class FirstSnow: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(41, [0, 2, 4, 6, 7, 9, 11], 67, 84), tonic: 41, notes: 3...5, lengths: [1, 2, 2, 3], pause: 3...6, seed: seed)
        super.init(room: Room(t60: 3.6, wet: 0.36, damp: 3500, size: 1.2, predelay: 0.03), seed: seed)
        tempoFrom = 56; tempoTo = 50; beatsPerChord = 8
        progressions = [
            [Chord(root: 41, tones: [0, 7, 11, 16, 18]),   // F major 7th, sharp 11th
             Chord(root: 45, tones: [0, 7, 10, 15]),       // A minor 7th
             Chord(root: 48, tones: [0, 4, 11, 14]),       // C major 9th
             Chord(root: 43, tones: [0, 7, 9, 16])],       // G 6th
            [Chord(root: 38, tones: [0, 7, 10, 14, 15]),   // D minor 9th
             Chord(root: 43, tones: [0, 7, 9, 14, 16]),    // G 6/9
             Chord(root: 45, tones: [0, 7, 10, 15]),       // A minor 7th
             Chord(root: 41, tones: [0, 7, 11, 16, 18])],  // F major 7th, sharp 11th
            [Chord(root: 41, tones: [0, 7, 11, 16, 18]),   // F major 7th, sharp 11th
             Chord(root: 41, tones: [0, 9, 14, 18])],      // G over F
        ]
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // the tune: a note, with a third or a sixth beneath, left to ring
            let g = self.grid(t, 4)
            guard let m = self.tune.next(g.now, strong: g.k % 2 == 0, dice: &self.dice) else { return ([], g.next) }
            let v = (0.26 + 0.08 * self.dice.unit()) * self.intensity(t) * (0.5 + 0.5 * self.breath(t))
            let ring = g.step * Double(m.steps) + 2
            var events = [NoteEvent(at: t + self.dice.range(0.04, 0.08), voice: .piano, freq: hz(m.midi), velocity: v * m.lift,
                                    length: self.hold(m.midi, at: t, ring, g.now), pan: 0.1, reverb: 1)]
            if self.dice.chance(0.75), let below = g.now.chord.notes(55, 84).last(where: { m.midi - $0 >= 3 && m.midi - $0 <= 9 }) {
                events.append(NoteEvent(at: t, voice: .piano, freq: hz(below), velocity: v * 0.8 * m.lift, length: self.hold(below, at: t, ring, g.now), pan: -0.1, reverb: 1))
            }
            // When the opening returns, a celesta echoes the head of each statement an octave up.
            if g.now.part >= 2, g.now.section == 0, !m.answer, m.place < 2,
               let e = self.echo(m.midi + 12, at: t + g.step, voice: .celesta, velocity: 0.22 * m.lift, length: 1, pan: 0.35, g.now) {
                events.append(e)
            }
            return (events, g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // a low note now and then
            let n = self.now(t)
            guard self.dice.chance(0.6) else { return ([], t + n.length) }
            return ([NoteEvent(at: t + self.dice.range(0.2, 0.5), voice: .piano, freq: hz(n.chord.bass(29)), velocity: 0.3 * self.intensity(t), length: n.length - 0.5,
                               pan: -0.15, reverb: 0.9)], t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // soft strings, from 0:08 (the first half minute was near silent, b388)
            let n = self.now(t)
            guard t >= 8 else { return ([], t + n.length) }
            let v = 0.24 * smooth(8, 70, t) * self.breath(t) * self.intensity(t)
            let events = voiced(n.chord.notes(65, 79), 2, gap: 3, fromTop: true).map {
                NoteEvent(at: t, voice: .strings(attack: 4), freq: hz($0), velocity: v, length: n.length + 0.5, reverb: 1)
            }
            return (events, t + n.length)
        })
        // A celesta, like a falling flake. The first one opens the piece at 0:01.5, so a snow break
        // does not start in near silence (its first 5 s were 20 dB under the rest).
        layers.append(Layer(1.5) { [unowned self] t in
            let note = self.dice.pick(self.consonant(scale(41, [0, 2, 4, 6, 7, 9, 11], 86, 96), with: self.now(t).chord))
            return ([NoteEvent(at: t, voice: .celesta, freq: hz(note), velocity: 0.28, length: 1, pan: self.dice.range(-0.6, 0.6), reverb: 1.3)],
                    t + self.dice.range(25, 50))
        })
        layers.append(Layer(0) { [unowned self] t in    // celesta notes rising into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .celesta, lo: 84, hi: 98, count: 3, gap: n.length / 8, velocity: 0.24), t + n.length)
        })
    }
}

// MARK: - The ten pieces

enum Compositions {
    /// A theme's score and its nature, from one seed. The music's levels make the themes sound
    /// equally loud (A-weighted, the ear at a break's quiet level: tools/ambience_loudness.py);
    /// the nature sits under the music, soft but audible (docs/BREAK_THEMES.md, "Levels").
    static func make(_ theme: BreakTheme, seed: UInt64) -> (score: Score, nature: [NatureLayer]) {
        let k = UInt64((BreakTheme.allCases.firstIndex(of: theme) ?? 0) + 1)
        let s = seed &* 0x9E37_79B9_7F4A_7C15 &+ k &* 0xD1B5_4A32_D192_ED03
        let made: (score: Composer, nature: [NatureLayer], gain: Double)
        switch theme {
        case .petals:
            made = (DuskGarden(seed: s), [Birds(seed: s &+ 101, level: 2.5), Chimes(seed: s &+ 102, notes: DuskGarden.chimes, level: 2.5)], 0.63)
        case .shore: made = (Tide(seed: s), [Waves(seed: s &+ 101, level: 0.155)], 0.85)
        case .rain: made = (NightRain(seed: s), [Rain(seed: s &+ 101, level: 1.33)], 1.03)   // rain 8 dB under the music (A-weighted), was 4
        case .aurora: made = (Aurora(seed: s), [LakeIce(seed: s &+ 101, level: 4)], 0.93)
        case .fireflies: made = (SummerNight(seed: s), [Crickets(seed: s &+ 101, level: 6)], 0.72)
        case .deep: made = (DeepBlue(seed: s), [Undersea(seed: s &+ 101, level: 0.1)], 0.87)
        // The desert and the koi pond were levelled on a steady minute that lacked their late
        // layers (a pick-up restarted them), so they played 2.1 and 2.8 dB over the others: down
        // that much (b443). The desert's insects, 19 dB under its full music, come up 4 dB.
        case .dunes: made = (DesertStars(seed: s), [NightInsects(seed: s &+ 101, level: 4.2)], 1.36)
        case .koi: made = (WaterGarden(seed: s), [Brook(seed: s &+ 101, level: 1.08)], 1.14)
        case .hearth: made = (Hearth(seed: s), [Fire(seed: s &+ 101, level: 0.09)], 0.92)
        case .snow: made = (FirstSnow(seed: s), [SnowNight(seed: s &+ 101, level: 2.5)], 1.18)
        }
        made.score.musicGain = made.gain
        return (made.score, made.nature)
    }
}

// MARK: - The scores, for the tool

/// One note of a theme's score, or a chord change (voice "chord", its notes in `tones`).
public struct ScoreNote: Sendable {
    public let at: Double
    public let voice: String
    public let midi: Double
    public let velocity: Double
    public let length: Double
    public let part: Int
    public let tones: [Double]
}

extension AmbienceStream {
    /// A theme's notes and chord changes in its first `seconds`, as the stream with this seed
    /// plays them, without the sound: for the tool that draws and checks the scores.
    public static func score(theme: BreakTheme, seed: UInt64 = 1, seconds: Double) -> [ScoreNote] {
        let score = Compositions.make(theme, seed: seed).score
        var out = score.notes(until: seconds).map { e in
            ScoreNote(at: e.at, voice: String("\(e.voice)".prefix { $0 != "(" }), midi: 69 + 12 * log2(e.freq / 440),
                      velocity: e.velocity, length: e.length, part: -1, tones: [])
        }
        if let c = score as? Composer {
            out += c.chordLog.map { n in
                ScoreNote(at: n.start, voice: "chord", midi: n.chord.root, velocity: 0, length: n.length, part: n.part, tones: n.chord.notes(36, 84))
            }
        }
        return out.sorted { $0.at < $1.at }
    }
}
