// The ten break pieces (docs/BREAK_THEMES.md; the research in docs/BREAK_RESEARCH.md and
// docs/BREAK_MUSIC_RESEARCH.md; each piece's intention in docs/BREAK_SCORES.md). Original music.
// Each piece has a form, a rondo: the opening (A); at 2:30 a second progression with its own theme
// (B); then, in the middle of each breath, the next part: the opening again (A), a quiet interlude
// (C), the second part again (B), and home (A). So a five-minute break hears A, B and the return
// of A; a twenty-minute one the whole round. Each piece sings written themes (Phrase): a plan says
// which cycle of its progression begins which phrase, by which voice, with rests between them.
// A solo violin is the new voice in every piece. The busy layers enter one by one in the first
// minute and rest for each breath. The tempo starts near 60 beats a minute and slows over six
// minutes.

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

/// A written melody (docs/BREAK_SCORES.md): notes by name and octave with their lengths in beats,
/// laid out from the first beat of a cycle of the progression. "F5:3" is the F above the F above
/// middle C, held three beats; "-:2" rests two beats; "~A5:2" is a note the violin slides into
/// from the note before it (other voices play it plainly). Bars ("|") are only for the eye.
/// tools/break_themes.py checks every phrase against its chords before it goes in.
struct Phrase {
    struct Note: Equatable {
        var beat: Double      // where it starts, in beats from the phrase's first beat
        var beats: Double     // how long it is held
        var midi: Double
        var slide: Bool
    }

    let notes: [Note]
    let beats: Double
    private let lo: Double, hi: Double

    init(_ text: String) {
        var at = 0.0
        var out: [Note] = []
        for token in text.split(whereSeparator: { $0 == " " || $0 == "|" }) {
            let parts = token.split(separator: ":")
            guard parts.count == 2, let length = Double(parts[1]) else { continue }
            var name = parts[0]
            let slide = name.first == "~"
            if slide { name = name.dropFirst() }
            if let m = Phrase.midi(name) { out.append(Note(beat: at, beats: length, midi: m, slide: slide)) }
            at += length
        }
        self.init(notes: out, beats: at)
    }

    private init(notes: [Note], beats: Double) {
        self.notes = notes
        self.beats = beats
        lo = notes.map(\.midi).min() ?? 60
        hi = notes.map(\.midi).max() ?? 60
    }

    /// "C4" is middle C (60); "F#5", "Bb4". A rest ("-") is nil.
    static func midi(_ name: Substring) -> Double? {
        let letters: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        guard let first = name.first, var pc = letters[first] else { return nil }
        var rest = name.dropFirst()
        if rest.first == "#" { pc += 1; rest = rest.dropFirst() } else if rest.first == "b" { pc -= 1; rest = rest.dropFirst() }
        guard let octave = Int(rest) else { return nil }
        return Double(12 * (octave + 1) + pc)
    }

    /// The phrase's first `b` beats (a piece's motto).
    func prefix(_ b: Double) -> Phrase { Phrase(notes: notes.filter { $0.beat < b - 1e-9 }, beats: b) }

    /// The notes that start at `beat` (phrases are sung on a grid of half beats).
    func starting(at beat: Double) -> [Note] { notes.filter { abs($0.beat - beat) < 0.2 } }

    /// Whether another note begins as this one ends (legato).
    func joins(_ note: Note) -> Bool { notes.contains { abs($0.beat - (note.beat + note.beats)) < 0.01 } }

    /// The phrase's shape as a player gives it: the higher notes fuller, the last let go (about
    /// 1.5 dB either way, as Tune.Played.lift).
    func lift(_ note: Note) -> Double {
        let x = hi > lo ? (note.midi - lo) / (hi - lo) : 0.5
        return 0.88 + 0.2 * x - (note == notes.last ? 0.06 : 0)
    }
}

/// The violin in a piece: how loud it plays, where it sits, how much room, whether it is muted,
/// the range of the long notes it holds under the lead, and what in the scene it follows (a level
/// from the scene's clock: the petals' wind, the night rain).
struct ViolinPart {
    var level: Double
    var pan: Double
    var reverb = 1.2
    var mute = false
    var line: (lo: Double, hi: Double) = (57, 69)
    var follows: ((Double) -> Double)?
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
        /// How many chords of its part came before this one (the cycle of the progression is this
        /// over the progression's length).
        var count = 0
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
    /// A soft surprise (docs/BREAK_MUSIC_RESEARCH.md, section 1: a clear pattern, then one chord
    /// that turns somewhere unexpected, and home): in each return of the opening (not its first
    /// hearing), the first cycle without a theme borrows this chord at this place in the
    /// progression, once. Most pieces borrow the minor fourth, the chord of nostalgia.
    var surprise: (index: Int, chord: Chord)?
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
            var index = 0, count = 0
            if let last = self.changes.last, last.part == part {
                index = (last.index + 1) % chords.count
                count = last.count + 1
            }
            var chord = self.isSurprise(part: part, section: section, index: index, count: count) ? (self.surprise?.chord ?? chords[index]) : chords[index]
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
            self.changes.append(Now(chord: chord, start: t, length: length, index: index, part: part, section: section, count: count))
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
            let i = (n.index + 1) % chords.count
            if isSurprise(part: p, section: n.section, index: i, count: n.count + 1), let s = surprise { return s.chord }
            return chords[i]
        }
        return progressions[form[p % form.count] % progressions.count][0]
    }

    /// Whether the chord at this place is the surprise: in a return of the opening (part 2 on),
    /// at the surprise's place in the first cycle (after the first) with nothing written to sing.
    func isSurprise(part: Int, section: Int, index: Int, count: Int) -> Bool {
        guard let s = surprise, section == 0, part >= 2, index == s.index else { return false }
        let cycle = count / max(1, progressions[0].count)
        return cycle >= 1 && cycle == (1..<64).first(where: { cues(part: part, cycle: $0).isEmpty })
    }

    /// Whether a note rung at this moment of the scene's clock sits well with the music: with the
    /// chord playing, and with the next one if it comes within two seconds (a note rings on). For
    /// a layer outside the score that rings in tune with it: the petals' wind chimes.
    func fits(_ midi: Double, clock: Double) -> Bool {
        let t = clock - sceneClock
        let n = now(t)
        guard sits(midi, with: n.chord) else { return false }
        return n.start + n.length - t > 2 || isLast(n) || sits(midi, with: upcoming(n))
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

    /// When to stop a freely ringing note (a plucked string, a bell) struck at t, as a harpist or a
    /// guitarist damps a string: at the chord change, if it would ring on (for `rings` seconds) into
    /// a chord it rubs against; otherwise nil, and it rings.
    func damp(_ midi: Double, at t: Double, _ n: Now, rings: Double = 1.5) -> Double? {
        let held = hold(midi, at: t, rings, n)
        return held < rings ? held : nil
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
        let ok = pool.filter { sits($0, with: chord) }
        return ok.isEmpty ? pool : ok
    }

    /// Whether a note sits well with a chord: one of its tones, or not a semitone from any of them.
    func sits(_ midi: Double, with chord: Chord) -> Bool {
        let classes = chord.classes, pc = pitchClass(midi)
        return classes.contains(pc) || !(classes.contains((pc + 1) % 12) || classes.contains((pc + 11) % 12))
    }

    /// The scene's clock when the piece began (AmbienceStream's sceneClock): music that answers
    /// something on the screen (the shore's waves, the petals' wind, the snow off a branch) counts
    /// from it.
    private(set) var sceneClock = 0.0
    func align(clock: Double) { sceneClock = clock }

    // MARK: The written themes (docs/BREAK_SCORES.md)

    /// The lead's phrases, section by section (A, B, C), and the violin's (where a section has none
    /// of its own, the violin plays the lead's, with their slides).
    var leadPhrases: [[Phrase]] = []
    var violinPhrases: [[Phrase]] = []
    /// What begins in each cycle of a part's progression, part by part through the round (a later
    /// round sings the returns' plans): "-" nothing; "M" the motto, the first `mottoBeats` of the
    /// lead's first phrase (in an interlude, the opening's: a memory of it); "P1" the lead's phrase
    /// 1; "V0" the violin's phrase 0; "D1" the lead's
    /// phrase 1 over long notes from the violin; "B0" the lead's and the violin's phrase 0 together
    /// (written to answer each other); "I" the lead improvises (the koi's koto); "+" joins two. A
    /// phrase longer than a cycle sings on through the next; a new part stops what was singing.
    var plan: [String] = []
    var mottoBeats = 0.0

    private struct Singing {
        var phrase: Phrase
        var violin: Bool
        var line: Bool
        var from: Double
        var memory = false   // the opening's first notes in an interlude: softer, farther off
    }
    private var singing: [Singing] = []
    private var singingPart = -1
    private var lastBow: (midi: Double, end: Double)?
    private var violinLine = Line(57, 69)

    /// What begins in cycle `c` of part `p`.
    func cues(part p: Int, cycle c: Int) -> [Substring] {
        guard !plan.isEmpty else { return [] }
        let k = p < 6 ? p : (p % 6 == 0 ? 5 : p % 6)
        let tokens = plan[min(k, plan.count - 1)].split(separator: " ")
        guard c < tokens.count, tokens[c] != "-" else { return [] }
        return tokens[c].split(separator: "+")
    }

    /// Whether anything sings in the cycle that holds `n`, the lead or the violin (or a phrase sings
    /// on into it): the accompaniment plays lighter under a theme, as an accompanist does.
    func sings(_ n: Now) -> Bool {
        let chords = max(1, progressions[n.section].count)
        if !cues(part: n.part, cycle: n.count / chords).isEmpty { return true }
        let beat = Double(n.count) * beatsPerChord
        return singingPart == n.part && singing.contains { beat >= $0.from - 1e-9 && beat < $0.from + $0.phrase.beats - 1e-9 }
    }

    /// Whether the lead sings in the cycle that holds `n` (or a phrase of its own sings on into it).
    func leadSings(_ n: Now) -> Bool {
        let chords = max(1, progressions[n.section].count)
        if cues(part: n.part, cycle: n.count / chords).contains(where: { $0.first != "V" }) { return true }
        let beat = Double(n.count) * beatsPerChord
        return singingPart == n.part && singing.contains { !$0.violin && beat >= $0.from - 1e-9 && beat < $0.from + $0.phrase.beats - 1e-9 }
    }

    /// Adds the layer that sings the written themes by the plan, on a grid of half beats locked to
    /// the chords. `lead` makes one of the lead's notes (each piece its own voice and touch): its
    /// pitch, start, seconds held (to `ring` seconds past its written length, unless it would rub
    /// against the next chord), its place in the phrase's shape, the chord. The violin is the same
    /// in every piece, set by `violin`. Nothing new begins in the last 45 seconds of a break.
    func sing(violin part: ViolinPart, ring: Double = 0,
              lead: @escaping (_ midi: Double, _ at: Double, _ length: Double, _ lift: Double, _ n: Now) -> [NoteEvent]) {
        violinLine = Line(part.line.lo, part.line.hi)
        layers.append(Layer(0) { [unowned self] t in
            let per = max(1, Int((self.beatsPerChord * 2).rounded()))
            let g = self.grid(t, per)
            let n = g.now
            if n.part != self.singingPart {
                self.singing = []
                self.singingPart = n.part
            }
            let chords = max(1, self.progressions[n.section].count)
            let beat = Double(n.count) * self.beatsPerChord + Double(g.k) * self.beatsPerChord / Double(per)
            if g.k == 0, n.count % chords == 0, self.ending.map({ $0 - t > 45 }) ?? true {
                let leads = n.section < self.leadPhrases.count ? self.leadPhrases[n.section] : []
                let own = n.section < self.violinPhrases.count ? self.violinPhrases[n.section] : []
                let bows = own.isEmpty ? leads : own
                for cue in self.cues(part: n.part, cycle: n.count / chords) {
                    let i = Int(cue.dropFirst()) ?? 0
                    switch cue.first ?? " " {
                    case "M":   // in a section with no phrases of its own (an interlude), the opening's: a memory of it
                        if let p = leads.first ?? self.leadPhrases.first?.first {
                            self.singing.append(Singing(phrase: p.prefix(self.mottoBeats), violin: false, line: false, from: beat, memory: n.section != 0))
                        }
                    case "P", "D", "B":
                        if i < leads.count { self.singing.append(Singing(phrase: leads[i], violin: false, line: cue.first == "D", from: beat)) }
                        if cue.first == "B", i < bows.count { self.singing.append(Singing(phrase: bows[i], violin: true, line: false, from: beat)) }
                    case "V":
                        if i < bows.count { self.singing.append(Singing(phrase: bows[i], violin: true, line: false, from: beat)) }
                    default: break
                    }
                }
            }
            let perBeat = n.length / self.beatsPerChord
            let clock = self.sceneClock + t
            let level = self.breath(t) * self.intensity(t) * (part.follows?(clock) ?? 1)
            var events: [NoteEvent] = []
            for s in self.singing {
                let at = beat - s.from
                for note in s.phrase.starting(at: at) {
                    // As a player breathes before a cadence, a phrase's last note comes a moment late;
                    // the lead's other notes spread by a few milliseconds, as a hand's do.
                    let last = note == s.phrase.notes.last
                    if s.violin {
                        events.append(self.bow(note, s.phrase, at: t + (last ? 0.05 : 0), wanted: note.beats * perBeat, n, part, level))
                    } else {
                        let when = t + (last ? 0.07 : 0) + self.dice.range(0, 0.012)
                        let made = lead(note.midi, when, self.hold(note.midi, at: when, note.beats * perBeat + ring, n), s.phrase.lift(note), n)
                        // A memory sounds farther off: softer (so a little darker), and more of
                        // it in the room (docs/BREAK_MUSIC_RESEARCH.md, rule 7: memory sound).
                        events += s.memory ? made.map { e in
                            var m = e
                            m.velocity *= 0.8
                            m.reverb = min(1.5, m.reverb * 1.4)
                            return m
                        } : made
                    }
                }
                // Under a "D" phrase the violin holds a chord tone through each chord, moving by
                // small steps from one to the next.
                if s.line, g.k == 0, at > -1e-9, at < s.phrase.beats - 1e-9 {
                    let m = self.violinLine.next(n.chord)
                    events.append(NoteEvent(at: t + 0.15, voice: .violin(slide: 0, attack: 0.6, mute: part.mute), freq: hz(m),
                                            velocity: part.level * 0.55 * level, length: max(0.5, n.length - 0.3), pan: part.pan, reverb: part.reverb))
                }
            }
            self.singing.removeAll { beat - $0.from >= $0.phrase.beats - 1e-9 }
            return (events, g.next)
        })
    }

    /// One of the violin's notes. It slides in when the phrase says so (from the note before it,
    /// or from a little below when it begins a phrase), bows on at once when it follows another
    /// note, and lets a note go a moment early when the next follows at once, so the two do not
    /// pile up (they used to, 3 to 6 dB, on the prototype).
    private func bow(_ note: Phrase.Note, _ phrase: Phrase, at t: Double, wanted: Double, _ n: Now, _ part: ViolinPart, _ level: Double) -> NoteEvent {
        let legato = lastBow.map { t - $0.end < 0.35 } ?? false
        var slide = 0.0
        if note.slide { slide = legato ? max(-9, min(9, (lastBow?.midi ?? note.midi) - note.midi)) : -3 }
        let length = hold(note.midi, at: t, max(0.2, wanted - (phrase.joins(note) ? 0.08 : 0)), n)
        lastBow = (note.midi, t + length)
        // A phrase's first note rises out of the texture (a slow bow from nothing: the entrance of a
        // solo voice is where research finds the strongest moments); within a phrase, a quick bow.
        let first = note == phrase.notes.first
        return NoteEvent(at: t, voice: .violin(slide: slide, attack: legato ? 0.08 : (first ? 0.6 : 0.3), mute: part.mute), freq: hz(note.midi),
                         velocity: part.level * phrase.lift(note) * level, length: length, pan: part.pan, reverb: part.reverb)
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
            // A note stopped at a chord change (`damp`) is stopped at the same moment still, or
            // left out if that moment has passed.
            if let d = e.damp {
                guard d - (t - e.at) > 0.05 else { return nil }
                c.damp = d - (t - e.at)
            }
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

/// Remembering someone who loved you (docs/BREAK_SCORES.md, page 1). D-flat major over its
/// relative minor: a pad, a soft piano figure, low and high strings. The piano is the one who
/// remembers: its theme rises a fifth and falls by steps; its answer climbs higher and leans from
/// E-flat onto D-flat. The violin is the voice remembered: it enters with the answer near 1:40,
/// and in the second part it sings a lullaby over chords that fall by fifths to home, which the
/// piano then sings back over the violin's long notes. The violin comes nearer as the wind that
/// carries the petals blows. A cello line walks beneath from the second part. When the opening
/// returns, its G-flat chord turns minor once on the way home: the ache in a happy memory. Far
/// birds and glass chimes.
final class DuskGarden: Composer {
    /// The wind chimes (a nature layer) in D-flat pentatonic, without F: F rubs against the G-flat
    /// chords of the second part and the interlude. Over the borrowed G-flat minor, A-flat and
    /// B-flat wait (`Chimes.fits`).
    static let chimes: [Double] = [85, 87, 92, 94, 97]
    private let line = Line(46, 63)

    init(seed: UInt64) {
        super.init(room: Room(t60: 3.4, wet: 0.34, damp: 3800, size: 1.15, predelay: 0.025), seed: seed)
        tempoFrom = 60; tempoTo = 54; beatsPerChord = 8; homeIndex = 2   // home: D-flat
        surprise = (1, Chord(root: 42, tones: [0, 3, 7, 9]))   // G-flat minor 6th, for the G-flat major 7th: the borrowed minor fourth (its third falls a semitone home)
        progressions = [
            [Chord(root: 46, tones: [0, 7, 12, 15, 19, 26]),   // B-flat minor, added 9th
             Chord(root: 42, tones: [0, 7, 11, 16, 19]),       // G-flat major 7th
             Chord(root: 49, tones: [0, 7, 12, 16, 19, 26]),   // D-flat, added 9th
             Chord(root: 44, tones: [0, 7, 12, 17, 19, 24])],  // A-flat, suspended 4th
            [Chord(root: 42, tones: [0, 7, 11, 14, 16]),       // G-flat major 9th
             Chord(root: 39, tones: [0, 7, 10, 14, 15]),       // E-flat minor 9th
             Chord(root: 44, tones: [0, 5, 7, 14]),            // A-flat, suspended 4th, added 9th
             Chord(root: 49, tones: [0, 7, 14, 16, 19])],      // D-flat, added 9th: by fifths to home
            [Chord(root: 49, tones: [0, 7, 14, 16, 19]),       // D-flat, added 9th
             Chord(root: 49, tones: [0, 5, 9, 12, 17])],       // G-flat over D-flat
        ]
        leadPhrases = [[Phrase("-:2 Ab4:1 Bb4:1 | ~F5:3 Eb5:1 | Db5:2 Eb5:1 F5:1 | Eb5:3 Db5:1 | F5:2 Eb5:1 Db5:1 | Bb4:2 Ab4:2 | Bb4:2 ~Db5:2 | Eb5:4"),
                        Phrase("-:2 Ab4:1 Bb4:1 | ~F5:3 Eb5:1 | ~Ab5:2 Gb5:1 F5:1 | Eb5:3 Db5:1 | Eb5:2 Db5:2 | -:1 F4:1 Ab4:1 Bb4:1 | ~Db5:6 -:2")],
                       [Phrase("Db5:3 Eb5:1 | F5:2 Eb5:2 | Db5:3 Bb4:1 | ~Db5:4 | Eb5:3 Db5:1 | Bb4:2 Ab4:2 | Bb4:3 Ab4:5"),
                        Phrase("Db5:3 Eb5:1 | F5:2 ~Ab5:2 | Gb5:3 F5:1 | Eb5:4 | Db5:3 Eb5:1 | Bb4:2 ~Db5:2 | Eb5:4 | Db5:4")],
                       []]
        violinPhrases = [[], [], [Phrase("Ab4:6 Bb4:2 | ~Db5:8"), Phrase("F5:4 Eb5:4 | Db5:6 -:2")]]
        plan = ["M P0 P1 V1 -",
                "V0 D1 -",
                "- P0 D1 - V0 P1 - - -",
                "- - - V0 - - - - V1 - - - M - - - -",
                "- V0 D1 - P0 V1 - - -",
                "- P0 V1 - D0 P1 - - -"]
        mottoBeats = 7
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
            // Lighter under a theme: fewer notes and softer, so the melody stands clear of it.
            let under = self.sings(g.now) ? 0.7 : 1
            let density = smooth(20, 60, t) * self.breath(t) * (g.now.section == 2 ? 0.5 : 1) * under
            guard self.dice.unit() < 0.12 + 0.88 * density else { return ([], g.next) }
            let accent = g.k % 4 == 0 ? 0.07 : 0
            let v = (0.24 + accent + 0.05 * self.dice.unit()) * (0.6 + 0.4 * density) * self.intensity(t) * (0.8 + 0.2 * under)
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
        // The themes: the piano, and the violin, which follows the petals' wind (PetalWind, on the
        // scene's clock, as the chimes do): a little nearer while a gust blows.
        sing(violin: ViolinPart(level: 0.38, pan: -0.18, reverb: 1.1, line: (61, 70), follows: { 0.82 + 0.3 * PetalWind.strength($0) }),
             ring: 0.8) { [unowned self] m, at, length, lift, _ in
            let v = 0.42 * self.breath(at) * self.intensity(at)
            return [NoteEvent(at: at, voice: .piano, freq: hz(m), velocity: v * lift, length: length, pan: 0.22, reverb: 1)]
        }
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

/// The last evening of a summer holiday (docs/BREAK_SCORES.md, page 2). Wide, slow chords in E (the
/// major sevenths and the raised fourth over A sound open, like light on water), a low swell, a far
/// glass bell. The piano's theme opens with a rising sixth and falls like the sun; its answer
/// reaches higher and rests on E over the dominant. The violin enters with the answer and in the
/// second part sings the long horizon line, which the piano answers over its long notes. High
/// piano notes ring like foam on the waves you see break. Waves.
final class Tide: Composer {
    init(seed: UInt64) {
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
        leadPhrases = [[Phrase("-:2 B4:2 | ~G#5:3 F#5:1 | E5:2 D#5:2 | E5:3 C#5:1 | B4:4 | -:2 G#4:1 B4:1 | C#5:3 D#5:1 | E5:2 ~G#5:2 | F#5:4 | F#5:3 E5:1 | C#5:4 | B4:2 -:2"),
                        Phrase("-:2 B4:2 | ~G#5:3 F#5:1 | E5:2 ~B5:2 | G#5:3 E5:1 | D#5:2 E5:2 | C#5:4 | -:1 E5:1 G#5:1 A5:1 | ~B5:3 A5:1 | G#5:2 E5:2 | F#5:4 | G#5:2 F#5:2 | E5:4")],
                       [Phrase("C#5:4 | E5:3 D#5:1 | C#5:2 B4:2 | G#4:4 | B4:3 ~E5:5 | ~F#5:3 E5:1 | C#5:2 A4:2 | B4:4 | C#5:4 | E5:2 ~F#5:6"),
                        Phrase("C#5:4 | E5:3 G#5:1 | ~A5:2 G#5:2 | E5:4 | B4:2 E5:2 | ~G#5:4 | A5:3 F#5:1 | E5:2 C#5:2 | B4:4 | C#5:3 B4:1 | ~F#5:4 | E5:4")],
                       []]
        violinPhrases = [[], [], [Phrase("B4:8 C#5:4 | ~E5:12"), Phrase("~G#5:6 F#5:6 | E5:8 -:4")]]
        plan = ["- P0 V1",
                "V0 D1",
                "- P0 D1 - V1 -",
                "- - V0 - - - V1 - - -",
                "- V0 D1 - P1 -",
                "- P0 V1 - D0 -"]
        surprise = (2, Chord(root: 45, tones: [0, 3, 7, 9]))       // A minor 6th, for the A major 7th: the borrowed minor fourth (no added 9th: a semitone under the minor third, it pushed the third out of the voicings)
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
        // High piano notes like foam, on the waves you see break: the scene's 10-second cycle, as
        // the waves you hear (Waves). Not on every wave, fewer while the piano sings its theme, now
        // and then a second note.
        layers.append(Layer(5) { [unowned self] t in
            var wait = (0.5 - (self.sceneClock + t)).truncatingRemainder(dividingBy: 10)
            if wait < 0 { wait += 10 }
            guard wait < 0.05 || wait > 9.95 else { return ([], t + wait) }
            let n = self.now(t)
            guard self.dice.chance(self.leadSings(n) ? 0.35 : 0.65) else { return ([], t + 10) }
            let pool = self.consonant(scale(40, [0, 2, 4, 7, 9, 11], 71, 88), with: n.chord)
            let note = self.dice.pick(pool)
            let v = (0.22 + 0.1 * self.dice.unit()) * self.breath(t) * self.intensity(t)
            let pan = self.dice.range(-0.35, 0.35)
            var events = [NoteEvent(at: t + 0.12, voice: .piano, freq: hz(note), velocity: v, length: self.hold(note, at: t, 4, n), pan: pan, reverb: 1.2)]
            if self.dice.chance(0.3), let below = pool.last(where: { $0 < note - 2 }) {
                events.append(NoteEvent(at: t + 0.55, voice: .piano, freq: hz(below), velocity: v * 0.8, length: self.hold(below, at: t, 4, n), pan: pan * 0.7, reverb: 1.2))
            }
            return (events, t + 10)
        })
        sing(violin: ViolinPart(level: 0.34, pan: -0.22, reverb: 1.25, line: (57, 68)), ring: 1.5) { [unowned self] m, at, length, lift, _ in
            let v = 0.36 * self.breath(at) * self.intensity(at)
            return [NoteEvent(at: at, voice: .piano, freq: hz(m), velocity: v * lift, length: length, pan: 0.12, reverb: 1.1)]
        }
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

/// Far from home, safe inside (docs/BREAK_SCORES.md, page 3). Late-night electric piano in D,
/// slower and in a longer, softer room than before (the "slowed + reverb" sound): rolled ninth
/// chords, a soft bass, a faint pad. The electric piano's theme is a short hook that repeats a
/// shape on the next chord; a muted violin, far off, is home: it enters near 1:40 and in the
/// second part sings over G, G minor (the borrowed minor fourth: nostalgia's chord), F-sharp minor,
/// B minor. The melodies grow softer while the shower you see and hear is heavy. Rain on the window.
final class NightRain: Composer {
    init(seed: UInt64) {
        super.init(room: Room(t60: 2.6, wet: 0.3, damp: 3600, size: 1.0, predelay: 0.02), seed: seed)
        tempoFrom = 62; tempoTo = 56; beatsPerChord = 8
        progressions = [
            [Chord(root: 50, tones: [0, 4, 7, 11, 14]),        // D major 9th
             Chord(root: 47, tones: [0, 3, 7, 10, 14, 17]),    // B minor 11th
             Chord(root: 43, tones: [0, 4, 11, 14, 21]),       // G major 13th
             Chord(root: 45, tones: [0, 5, 10, 14, 19])],      // A 13th, suspended
            [Chord(root: 43, tones: [0, 4, 11, 14]),           // G major 9th
             Chord(root: 43, tones: [0, 3, 7, 9, 14]),         // G minor 6th, added 9th: the borrowed minor fourth
             Chord(root: 42, tones: [0, 3, 7, 10, 17]),        // F-sharp minor 11th
             Chord(root: 47, tones: [0, 3, 7, 10, 14, 17])],   // B minor 11th
            [Chord(root: 50, tones: [0, 4, 7, 11, 14]),        // D major 9th
             Chord(root: 50, tones: [0, 5, 9, 16, 19])],       // G major 9th over D
        ]
        leadPhrases = [[Phrase("-:1 F#5:1 A5:1 E5:1 | -:1 C#5:1 D5:2 | -:1 F#5:1 A5:1 E5:1 | -:1 D5:1 B4:2 | -:1 F#5:1 A5:1 B5:1 | A5:2 F#5:2 | E5:3 D5:1 | -:4"),
                        Phrase("-:1 F#5:1 A5:1 E5:1 | -:1 C#5:1 D5:2 | -:1 F#5:1 A5:1 ~C#6:1 | B5:3 -:1 | -:1 A5:1 G5:1 F#5:1 | E5:2 D5:2 | E5:2 D5:1 E5:1 | D5:4")],
                       [Phrase("B4:3 D5:1 | ~F#5:2 E5:2 | D5:3 Bb4:1 | A4:4 | C#5:3 E5:1 | ~A5:2 F#5:2 | E5:3 D5:1 | B4:4"),
                        Phrase("B4:3 D5:1 | F#5:2 ~A5:2 | Bb5:3 A5:1 | G5:2 E5:2 | ~F#5:3 E5:1 | C#5:4 | C#5:2 B4:2 | D5:4")],
                       []]
        violinPhrases = [[], [], [Phrase("~F#5:6 E5:2 | D5:8"), Phrase("A4:4 B4:4 | ~A4:8")]]
        plan = ["M P0 P1 V0 -",
                "V0 P1 -",
                "- P0 D1 - V0 P1 - - -",
                "- - - V0 - - - - V1 - - - M - - - -",
                "- V0 P1 - D0 V1 - - -",
                "- P0 P1 - V0 D1 - - -"]
        mottoBeats = 4
        surprise = (2, Chord(root: 43, tones: [0, 3, 7, 9, 14]))  // G minor 6, added 9th, for the G major 13th: the borrowed minor fourth
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // rolled chords, a second touch halfway
            let g = self.grid(t, 2)
            let tones = voiced(g.now.chord.notes(57, 77), 4, fromTop: true)
            guard g.k == 0 || self.dice.chance(self.sings(g.now) ? 0.25 : 0.55) else { return ([], g.next) }   // under a theme, seldom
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
        // The themes listen to the rain (RainShower, on the scene's clock): softer while it pours.
        let shower: (Double) -> Double = { 1.12 - 0.32 * RainShower.intensity($0) }
        sing(violin: ViolinPart(level: 0.38, pan: -0.35, reverb: 1.35, mute: true, line: (57, 69), follows: shower), ring: 0.4) { [unowned self] m, at, length, lift, _ in
            let v = 0.3 * self.breath(at) * self.intensity(at) * shower(self.sceneClock + at)
            return [NoteEvent(at: at, voice: .rhodes, freq: hz(m), velocity: v * lift, length: length, pan: 0.3, reverb: 1)]
        }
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

/// Awe, and a promise kept (docs/BREAK_SCORES.md, page 4). A pipe organ under the northern lights:
/// A minor and C major laid over each other, over a low pedal note; a slow high figure, glass
/// glints. The hummed voice is the sky: it hums the theme in long notes from about 1:10, and hums
/// the chord's top note when it has no phrase. The violin is the promise: it waits until the second
/// part, then each phrase lifts with a slow slide up a sixth; its answer climbs to the high C. The
/// interlude holds A with the organ alone. The lake ice sings now and then.
final class Aurora: Composer {
    init(seed: UInt64) {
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
        leadPhrases = [[Phrase("E5:4 | C5:2 B4:2 | A4:3 C5:1 | E5:4 | G5:3 E5:1 | D5:4 | B4:3 D5:1 | E5:4"),
                        Phrase("E5:4 | C5:2 B4:2 | A4:3 C5:1 | F5:3 E5:1 | G5:4 | E5:2 D5:2 | D5:3 B4:1 | A4:4")],
                       [Phrase("C5:2 ~A5:2 | G5:3 E5:1 | G5:4 | E5:2 C5:2 | D5:3 F5:1 | ~A5:4 | G5:3 E5:1 | D5:4"),
                        Phrase("C5:2 ~A5:2 | G5:3 A5:1 | ~C6:4 | G5:2 E5:2 | F5:3 D5:1 | C5:4 | D5:2 E5:2 | A4:4")],
                       []]
        violinPhrases = [[], [], [Phrase("~E5:12 G5:4")]]
        plan = ["- - P0 P1 -",
                "V0 V1 -",
                "- P0 D1 - V0 V1 - - -",
                "- - - - V0 - - - - - - - - - -",
                "- V0 V1 - D0 P1 - - -",
                "- P0 P1 - V0 D1 - - -"]
        surprise = (3, Chord(root: 40, tones: [0, 7, 14, 16, 19]))   // E major, added 9th, for the G 6th: the dominant of A minor, the raised seventh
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
        // The themes come before the hum below, so it knows when the voice has a phrase.
        sing(violin: ViolinPart(level: 0.34, pan: -0.22, reverb: 1.4, line: (57, 69)), ring: 0.6) { [unowned self] m, at, length, lift, _ in
            let v = 0.5 * self.breath(at) * self.intensity(at)
            return [NoteEvent(at: at, voice: .choir, freq: hz(m), velocity: v * lift, length: length, pan: 0.15, reverb: 1.3)]
        }
        layers.append(Layer(0) { [unowned self] t in    // the hummed voice, from 0:50, on the chord's top note while it has no phrase
            let n = self.now(t)
            guard t >= 50, !self.leadSings(n), let top = n.chord.notes(64, 76).last else { return ([], t + n.length) }
            let v = 0.55 * smooth(50, 110, t) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .choir, freq: hz(top), velocity: v, length: n.length + 1, pan: 0.15, reverb: 1.3)], t + n.length)
        })
        layers.append(Layer(0) { [unowned self] t in    // the high figure, from 1:10 (not in the interlude)
            let g = self.grid(t, 16)
            guard t >= 70, g.now.section != 2 else { return ([], g.next) }
            let tones = g.now.chord.notes(69, 88)
            let shape = [0, 1, 2, 3, 2, 1]
            let density = smooth(70, 130, t) * self.breath(t) * (self.sings(g.now) ? 0.6 : 1)   // sparser under a theme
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

/// Wonder, and letting something lovely go (docs/BREAK_SCORES.md, page 5). A slow waltz in G, the
/// only one of the ten: a harp rolling the chords in threes, a soft pad. An ocarina (the low
/// recorder made rounder and purer) sings the theme, rising like a question; in the second part
/// the violin sings the letting-go over C, C minor (the borrowed minor fourth: one dark note,
/// E-flat), B minor and D. In the interlude the ocarina rests; small bells and plucked violin notes
/// blink like fireflies. Crickets.
final class SummerNight: Composer {
    init(seed: UInt64) {
        super.init(room: Room(t60: 2.8, wet: 0.3, damp: 4000, size: 1.05, predelay: 0.02), seed: seed)
        tempoFrom = 72; tempoTo = 66; beatsPerChord = 12   // four bars of three to a chord
        progressions = [
            [Chord(root: 43, tones: [0, 7, 14, 16]),       // G, added 9th
             Chord(root: 40, tones: [0, 7, 10, 15]),       // E minor 7th
             Chord(root: 48, tones: [0, 4, 11, 14]),       // C major 9th
             Chord(root: 50, tones: [0, 5, 7, 12])],       // D, suspended 4th
            [Chord(root: 48, tones: [0, 4, 11, 14]),       // C major 9th
             Chord(root: 48, tones: [0, 3, 7, 9, 14]),     // C minor 6th, added 9th: the borrowed minor fourth
             Chord(root: 47, tones: [0, 3, 7, 10]),        // B minor 7th
             Chord(root: 50, tones: [0, 5, 7, 10, 14])],   // D 9th, suspended 4th
            [Chord(root: 43, tones: [0, 7, 14, 16]),       // G, added 9th
             Chord(root: 43, tones: [0, 5, 9, 12, 19])],   // C, added 9th, over G
        ]
        leadPhrases = [[Phrase("D5:2 G5:1 | B5:3 | A5:2 G5:1 | D5:3 | E5:2 G5:1 | B5:3 | A5:2 G5:1 | E5:3 | E5:2 G5:1 | B5:3 | D6:2 C6:1 | B5:3 | A5:3 | G5:2 A5:1 | D5:3 | -:3"),
                        Phrase("D5:2 G5:1 | B5:3 | A5:2 G5:1 | D5:3 | E5:2 G5:1 | B5:2 D6:1 | ~E6:3 | D6:2 B5:1 | C6:3 | B5:2 A5:1 | G5:2 E5:1 | D5:3 | A5:2 B5:1 | A5:3 | G5:6")],
                       [Phrase("E5:3 | G5:2 E5:1 | D5:3 | B4:3 | C5:3 | ~Eb5:2 D5:1 | C5:3 | A4:3 | B4:3 | D5:2 F#5:1 | ~A5:3 | F#5:3 | G5:3 | E5:2 D5:1 | D5:6"),
                        Phrase("E5:3 | G5:2 B5:1 | ~D6:3 | B5:3 | C6:3 | ~Eb6:2 D6:1 | C6:2 G5:1 | A5:3 | B5:3 | A5:2 F#5:1 | D5:3 | F#5:3 | E5:3 | D5:3 | G5:6")],
                       []]
        plan = ["M P0 P1 -",
                "V0 V1 -",
                "- P0 D1 - V0 P1 - -",
                "-",
                "- V0 V1 - P0 D1 - -",
                "- P0 P1 - V0 D1 - -"]
        mottoBeats = 6
        surprise = (2, Chord(root: 48, tones: [0, 3, 7, 9]))  // C minor 6th, for the C major 9th: the borrowed minor fourth (no added 9th: it pushed the minor third out)
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // the harp: after each bar's low note, up and down the chord in eighths
            let g = self.grid(t, 24)
            let pos = g.k % 6
            guard pos != 0 else { return ([], g.next) }
            let tones = g.now.chord.notes(55, 79)
            let shape = [0, 1, 2, 4, 3, 2]
            let density = (0.6 + 0.4 * self.breath(t)) * (g.now.section == 2 ? 0.7 : 1)
            guard self.dice.unit() < density else { return ([], g.next) }
            let note = tones[shape[pos] % tones.count]
            let v = (pos == 2 || pos == 4 ? 0.32 : 0.25) * self.intensity(t)
            return ([NoteEvent(at: t + self.dice.range(0, 0.01), voice: .harp, freq: hz(note), velocity: v, length: 1,
                               pan: -0.3 + 0.12 * Double(pos), reverb: 0.9, damp: self.damp(note, at: t, g.now))], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // the harp's low note on each bar's first beat: the root, then the fifth
            let g = self.grid(t, 4)
            let root = g.now.chord.bass(36)
            let fifth = g.now.chord.classes.contains(pitchClass(root + 7)) ? root + 7 : root + 12
            let low = g.k % 2 == 0 ? root : fifth
            return ([NoteEvent(at: t, voice: .harp, freq: hz(low), velocity: (g.k == 0 ? 0.42 : 0.34) * self.intensity(t),
                               length: 1, reverb: 0.7, damp: self.damp(low, at: t, g.now, rings: 2.5))], g.next)
        })
        layers.append(Layer(0) { [unowned self] t in    // a soft pad
            let n = self.now(t)
            // From E-flat 3: a C minor chord (the second part's, the borrowed one) voices its minor third.
            let events = voiced(n.chord.notes(51, 67), 3).map {
                NoteEvent(at: t, voice: .pad(bright: 1300), freq: hz($0), velocity: 0.32 * self.intensity(t), length: n.length + 1.5, gain: 0.8, reverb: 0.6)
            }
            return (events, t + n.length)
        })
        sing(violin: ViolinPart(level: 0.34, pan: -0.22, reverb: 1.2, line: (57, 69))) { [unowned self] m, at, length, lift, _ in
            let v = 0.52 * self.breath(at) * self.intensity(at)
            return [NoteEvent(at: at, voice: .flute(breath: 0.35), freq: hz(m), velocity: v * lift, length: length * 0.95, pan: 0.2, reverb: 1.1)]
        }
        layers.append(Layer(0) { [unowned self] t in    // in the interlude, small bells blinking like fireflies
            let n = self.now(t)
            guard n.section == 2 else { return ([], t + 2) }
            let note = self.dice.pick(self.consonant(scale(43, [0, 2, 4, 7, 9], 79, 91), with: n.chord))
            return ([NoteEvent(at: t, voice: .celesta, freq: hz(note), velocity: 0.22 * self.breath(t), length: 1, pan: self.dice.range(-0.7, 0.7), reverb: 1.3,
                                damp: self.damp(note, at: t, n, rings: 1.6))],
                    t + self.dice.range(2.5, 7))
        })
        layers.append(Layer(1) { [unowned self] t in    // and plucked violin notes blinking with them
            let n = self.now(t)
            guard n.section == 2 else { return ([], t + 2) }
            // Just before a change, only a note that sits with the next chord too.
            let tones = n.chord.notes(67, 84)
            let near = tones.filter { n.start + n.length - t > 0.3 || self.sits($0, with: self.upcoming(n)) }
            let note = self.dice.pick(near.isEmpty ? tones : near)
            return ([NoteEvent(at: t, voice: .pizz, freq: hz(note), velocity: 0.32 * self.breath(t), length: 1, pan: self.dice.range(-0.6, 0.6), reverb: 1.1,
                                damp: self.damp(note, at: t, n, rings: 1))],
                    t + self.dice.range(3, 8))
        })
        layers.append(Layer(0) { [unowned self] t in    // a harp glissando into each new part
            let n = self.now(t)
            return (self.herald(n, voice: .harp, lo: 62, hi: 86, count: 7, gap: 0.11, velocity: 0.3 * self.intensity(t)), t + n.length)
        })
    }
}

// MARK: - 6. Deep: "Deep blue"

/// Being held (docs/BREAK_SCORES.md, page 6). Slow, dark chords in B-flat minor far below the
/// surface, a low swell, calls that slide like far whales, a glass bell high above. A mother and
/// her calf: the cello sings a low phrase over two chords; the violin answers over the next two,
/// high, sliding into its first note like a call; in the second part they sing together, and when
/// it returns the calf leads, higher, over the mother's slower line. The
/// interlude rests on B-flat with the violin now and then. Bubbles and the deep's slow pressure.
final class DeepBlue: Composer {
    init(seed: UInt64) {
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
        leadPhrases = [[Phrase("F3:4 | Bb3:3 Ab3:1 | F3:4 | Gb3:2 Bb3:2 | Db4:4 | Bb3:4 | -:24"),
                        Phrase("Db4:4 | C4:3 Bb3:1 | Ab3:4 | Bb3:3 Db4:1 | F4:4 | Db4:4 | -:24")],
                       [Phrase("Bb3:4 | Db4:4 | F4:2 Eb4:2 | Db4:4 | F4:3 Eb4:1 | Db4:4 | Eb4:4 | Gb4:2 F4:2 | Eb4:4 | C4:4 | Bb3:4 | C4:2 -:2"),
                        Phrase("Db4:4 | Bb3:4 | Db4:2 F4:2 | Ab3:4 | Db4:3 F4:1 | Ab4:4 | Gb4:4 | Eb4:2 Db4:2 | Bb3:4 | C4:4 | F3:6 -:2")],
                       []]
        violinPhrases = [[Phrase("-:24 | ~Bb5:4 | Gb5:3 F5:1 | Eb5:4 | F5:4 | ~C6:3 Bb5:1 | F5:4"),
                          Phrase("-:24 | ~Db6:4 | Bb5:3 Gb5:1 | F5:4 | Bb5:4 | ~C6:2 Bb5:2 | F5:4")],
                         [Phrase("Db5:4 | F5:3 Gb5:1 | Bb5:4 | Ab5:4 | F5:2 Db5:2 | ~Ab5:4 | Gb5:4 | Bb5:3 Gb5:1 | F5:4 | ~C6:4 | Bb5:4 | F5:4"),
                          Phrase("F5:4 | ~Bb5:3 Ab5:1 | Gb5:2 F5:2 | ~Ab5:4 | F5:3 Db5:1 | ~Db6:4 | Bb5:4 | Gb5:3 F5:1 | Eb5:4 | ~F5:4 | Bb5:2 C6:2 | F5:4")],
                         [Phrase("~F5:8 Ab5:4 | ~Gb5:8 -:4")]]
        plan = ["- B0 -",
                "B0 -",
                "- B0 - B1 -",
                "- - V0 - - - V0 - - -",
                "- B0 - B1 -",
                "- B0 - B1 -"]
        surprise = (3, Chord(root: 41, tones: [0, 7, 14, 16, 19]))   // F major, added 9th, for F suspended: the dominant of B-flat minor, light from above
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
        sing(violin: ViolinPart(level: 0.36, pan: 0.28, reverb: 1.45, mute: true)) { [unowned self] m, at, length, lift, _ in   // muted: far off in the water
            let v = 0.44 * self.breath(at) * self.intensity(at)
            return [NoteEvent(at: at, voice: .cello, freq: hz(m), velocity: v * lift, length: max(0.3, length - 0.2), pan: -0.15, reverb: 1.2)]
        }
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

/// The same stars (docs/BREAK_SCORES.md, page 7). Generative, after Eno's loops of unequal length:
/// six short bell figures, each repeating on its own period (17 to 38 seconds), so they meet in new
/// combinations and never quite repeat. Under them a drone of strings: on D, in the second part on
/// A (the same bells now sound like A major), in the interlude on B. Each part has its own figures,
/// and they return with it. Over them, now and then, the violin half sings a long folk song in the
/// bells' notes, with slides, about a minute at a time: the old guide naming the stars. In the
/// second part it comes back a fourth lower. A soft glint rings as each shooting star crosses the
/// sky on the screen. Desert insects.
final class DesertStars: Composer {
    private let periods = [17.3, 19.7, 23.3, 26.9, 31.1, 37.7]
    private var constellations: [Int: [(notes: [Double], voice: Voice)]] = [:]

    init(seed: UInt64) {
        super.init(room: Room(t60: 5, wet: 0.45, damp: 3000, size: 1.5, predelay: 0.04), seed: seed)
        tempoFrom = 56; tempoTo = 50; beatsPerChord = 16
        progressions = [[Chord(root: 38, tones: [0, 7, 12, 16, 19])],   // D
                        [Chord(root: 45, tones: [0, 7, 12, 16, 19])],   // A
                        [Chord(root: 47, tones: [0, 7, 12, 15, 19])]]   // B minor
        violinPhrases = [[Phrase("A4:2 ~D5:6 | E5:2 F#5:2 E5:2 D5:2 | B4:8 | -:4 A4:2 B4:2 | ~D5:4 E5:4 | ~F#5:6 A5:2 | E5:8 | -:8"),
                          Phrase("~F#5:4 A5:4 | ~B5:6 A5:2 | F#5:4 E5:4 | D5:8 | -:4 E5:2 F#5:2 | ~A5:6 F#5:2 | E5:4 D5:12")],
                         [Phrase("E4:2 ~A4:6 | B4:2 C#5:2 B4:2 A4:2 | F#4:8 | -:4 E4:2 F#4:2 | ~A4:4 B4:4 | ~C#5:6 E5:2 | B4:8 | -:8")],
                         [Phrase("F#4:4 ~B4:4 | A4:4 F#4:4 | E4:8 | -:8")]]
        plan = ["- - - V0 - - - - -",
                "- V0 - - - -",
                "- - V1 - - - - - - - V0 - - - - -",
                "- - - - V0 - - - - - - - V0 - - -",
                "- - V0 - - - - - - - - - - - - -",
                "- - V0 - - - - - - - V1 - - - - -"]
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
                    // A figure made for one drone may run past a change of part: a note that would
                    // begin over the new drone and rub is left out, and one that would ring on into
                    // it is stopped at the change.
                    let at = t + Double(j) * 0.9, c = self.now(at)
                    guard self.sits(n + lift, with: at < c.start + c.length - 0.05 ? c.chord : self.upcoming(c)) else { continue }
                    events.append(NoteEvent(at: at, voice: loop.voice, freq: hz(n + lift), velocity: 0.42 * self.intensity(t),
                                            length: 1, pan: -0.6 + 1.2 * Double(k) / 5, reverb: 1.3, damp: self.damp(n + lift, at: at, c, rings: 3)))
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
        sing(violin: ViolinPart(level: 0.17, pan: 0.15, reverb: 1.35)) { _, _, _, _, _ in [] }   // the violin alone: no lead
        // A soft glint as a shooting star crosses the sky (ShootingStars, on the scene's clock, as
        // the picture draws it): two high glass notes from its side of the sky, half a second in.
        layers.append(Layer(0) { [unowned self] t in
            let clock = self.sceneClock + t
            var events: [NoteEvent] = []
            for star in ShootingStars.stars(from: clock, to: clock + 2) {
                let at = t + (star.at - clock) + 0.5
                let n = self.now(t)
                let over = at + 1 >= n.start + n.length ? self.upcoming(n) : n.chord
                let pool = self.consonant(over.notes(84, 96), with: n.chord).filter { over.classes.contains(pitchClass($0)) }
                guard let first = pool.first else { continue }
                let second = pool.first(where: { $0 >= first + 5 }) ?? pool.last ?? first
                let pan = -0.6 + 1.2 * star.x
                events.append(NoteEvent(at: at, voice: .glass, freq: hz(first), velocity: 0.26, length: 1, pan: pan, reverb: 1.5))
                events.append(NoteEvent(at: at + 0.45, voice: .glass, freq: hz(second), velocity: 0.2, length: 1, pan: min(1, pan + 0.15), reverb: 1.5))
            }
            return (events, t + 2)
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

/// A ritual handed on (docs/BREAK_SCORES.md, page 8). The yo scale on D (D, E, G, A, B). The koto
/// plays four written phrases in turn, like handfuls of food, with rests between, and between
/// them improvises on its own motif; a breathy bamboo flute now and then, a singing bowl, a faint
/// drone (on D, in the second part on G, in the interlude on A). The violin, played like an erhu
/// with slides between long notes, hums over the koto near 1:20, and sings its own tune in the
/// second part. A small stream.
final class WaterGarden: Composer {
    private let tune: Tune

    init(seed: UInt64) {
        tune = Tune(pool: scale(50, [0, 2, 5, 7, 9], 62, 86), tonic: 50, notes: 4...7, lengths: [1, 1, 2, 2, 3], pause: 6...12, seed: seed)
        super.init(room: Room(t60: 2.6, wet: 0.3, damp: 4000, size: 1.0, predelay: 0.02), seed: seed)
        tempoFrom = 60; tempoTo = 54; beatsPerChord = 8
        progressions = [[Chord(root: 50, tones: [0, 7, 14])],    // over D
                        [Chord(root: 43, tones: [0, 7, 14])],    // over G
                        [Chord(root: 45, tones: [0, 7, 14])]]    // over A
        let koto = [Phrase("D5:1 E5:1 G5:2 A5:2 G5:1 E5:1 | D5:4 -:4"),
                    Phrase("A5:1 B5:1 D6:2 B5:1 A5:1 G5:2 | A5:4 -:4"),
                    Phrase("G5:1 A5:1 B5:1 A5:1 G5:2 E5:2 | D5:2 E5:2 -:4"),
                    Phrase("E5:1 G5:1 A5:2 G5:1 E5:1 D5:2 | B4:2 D5:6")]
        leadPhrases = [koto, koto, koto]
        violinPhrases = [[Phrase("~A4:4 B4:2 D5:2 | ~E5:6 D5:2 | B4:4 A4:4 | G4:4 ~A4:4 | -:4 D5:2 E5:2 | ~G5:4 E5:2 D5:2 | ~E5:4 D5:2 B4:2 | ~D5:8")],
                         [Phrase("~D5:4 E5:2 G5:2 | ~A5:6 G5:2 | E5:4 D5:4 | B4:8 | -:4 D5:2 E5:2 | ~G5:4 A5:2 B5:2 | ~A5:4 G5:2 E5:2 | ~G5:8")],
                         [Phrase("~E5:4 D5:2 B4:2 | ~A4:8")]]
        // The ritual: a phrase, two cycles of rest, the next phrase, ... and twice in each round of
        // eighteen cycles (one is about 8.5 seconds) the koto improvises; the violin comes in on top.
        func round(_ cycles: Int, violin: [Int]) -> String {
            let ritual = ["P0", "-", "-", "P1", "-", "-", "I", "-", "-", "P2", "-", "-", "P3", "-", "-", "I", "-", "-"]
            return (0..<cycles).map { c -> String in
                let k = ritual[c % ritual.count]
                return violin.contains(c) ? (k == "-" ? "V0" : k + "+V0") : k
            }.joined(separator: " ")
        }
        plan = [round(18, violin: [9]), round(14, violin: [4]), round(36, violin: [6, 24]), round(36, violin: [12]),
                round(36, violin: [6, 24]), round(36, violin: [6, 24])]
        conduct()
        let flutes = scale(50, [0, 2, 5, 7, 9], 62, 79)
        sing(violin: ViolinPart(level: 0.26, pan: 0.25, reverb: 1.2)) { [unowned self] m, at, _, lift, _ in   // the koto's phrases; it pauses for the breaths
            guard self.breath(at) > 0.5 else { return [] }
            let v = self.dice.range(0.36, 0.48) * self.intensity(at) * lift
            var events = [NoteEvent(at: at, voice: .koto, freq: hz(m), velocity: v, length: 1, pan: self.dice.range(-0.25, 0.25), reverb: 0.9)]
            if self.dice.chance(0.12), self.tune.pool.contains(where: { pitchClass($0) == pitchClass(m - 7) }) {   // the fifth below, plucked with it
                events.append(NoteEvent(at: at + 0.02, voice: .koto, freq: hz(m - 7), velocity: v * 0.7, length: 1, pan: -0.2, reverb: 0.9))
            }
            return events
        }
        layers.append(Layer(1) { [unowned self] t in    // where the plan says so, the koto improvises on its motif, on a grid of half beats
            let g = self.grid(t, 16)
            let chords = max(1, self.progressions[g.now.section].count)
            guard self.breath(t) > 0.5, self.cues(part: g.now.part, cycle: g.now.count / chords).contains("I"),
                  let m = self.tune.next(g.now, strong: false, dice: &self.dice) else { return ([], g.next) }
            let v = self.dice.range(0.32, 0.44) * self.intensity(t)
            return ([NoteEvent(at: t, voice: .koto, freq: hz(m.midi), velocity: v * m.lift, length: 1, pan: self.dice.range(-0.25, 0.25), reverb: 0.9)], g.next)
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
            let n = self.now(t)
            let r = n.chord.bass(48)
            let note = self.dice.pick([r, r + 7])
            return ([NoteEvent(at: t, voice: .bowl, freq: hz(note), velocity: 0.4, length: 1, pan: self.dice.range(-0.4, 0.4), reverb: 1,
                                damp: self.damp(note, at: t, n, rings: 7))],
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

/// Belonging, on a night that won't come again (docs/BREAK_SCORES.md, page 9). A guitar
/// fingerpicking slowly in G, a warm pad. The cello sings the old song everyone knows; near 1:40
/// the violin, a fiddle now, plays it two octaves higher, and in the second part it plays a slow
/// air of its own over C major 7, B minor 7, A minor 9 and D, with a small turn and slides into
/// its high notes, which the cello later sings below. In the interlude the guitar plays on alone.
/// A wood fire.
final class Hearth: Composer {
    init(seed: UInt64) {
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
        leadPhrases = [[Phrase("D3:2 G3:1 A3:1 | B3:3 A3:1 | G3:2 E3:2 | B3:4 | C4:2 E4:1 D4:1 | G3:4 | A3:3 G3:1 | D3:4"),
                        Phrase("D3:2 G3:1 A3:1 | B3:3 D4:1 | E4:3 D4:1 | B3:4 | C4:2 A3:2 | G3:2 E3:2 | A3:4 | G3:4")],
                       [Phrase("E3:3 D3:0.5 E3:0.5 | G3:2 B2:2 | D3:3 B2:1 | F#3:4 | E3:3 D3:1 | C3:2 B2:2 | A2:3 B2:1 | D3:4"),
                        Phrase("E3:3 D3:0.5 E3:0.5 | G3:2 C4:2 | B3:3 A3:1 | F#3:4 | G3:3 E3:1 | A3:2 E3:2 | F#3:3 E3:1 | D3:4")],
                       []]
        violinPhrases = [[Phrase("D5:2 G5:1 A5:1 | ~B5:3 A5:1 | G5:2 E5:2 | ~B5:4 | C6:2 E6:1 D6:1 | G5:4 | A5:3 G5:1 | D5:4")],
                         [Phrase("E5:3 D5:0.5 E5:0.5 | G5:2 B4:2 | D5:3 B4:1 | ~F#5:4 | E5:3 D5:1 | C5:2 B4:2 | A4:3 B4:1 | ~D5:4"),
                          Phrase("E5:3 D5:0.5 E5:0.5 | G5:2 ~C6:2 | B5:3 A5:1 | F#5:4 | G5:3 E5:1 | A5:2 E5:2 | F#5:3 E5:1 | D5:4")],
                         []]
        plan = ["- P0 P1 V0 -",
                "V0 V1 -",
                "- P0 D1 - V0 P1 - - -",
                "-",
                "- V0 V1 - P0 D1 - - -",
                "- P0 P1 - V0 D1 - - -"]
        surprise = (2, Chord(root: 48, tones: [0, 3, 7, 9]))       // C minor 6th, for the C added 9th: the borrowed minor fourth (no added 9th: it pushed the minor third out)
        conduct()
        layers.append(Layer(0) { [unowned self] t in    // fingerpicking: a bass on every beat, the treble between
            let g = self.grid(t, 16)
            let root = g.now.chord.bass(40)
            if g.k % 2 == 0 {
                // Root, fifth, octave, fifth; over a chord without the fifth (C major 7 on G), its
                // nearest tone above instead.
                let fifth = g.now.chord.classes.contains(pitchClass(root + 7)) ? root + 7 : (g.now.chord.notes(root + 3, root + 9).first ?? root + 7)
                let note = [root, fifth, root + 12, fifth][(g.k / 2) % 4]
                return ([NoteEvent(at: t, voice: .guitar, freq: hz(note), velocity: 0.42 * self.intensity(t), length: 1, pan: -0.1, reverb: 0.6,
                                        damp: self.damp(note, at: t, g.now, rings: 2))], g.next)
            }
            let tones = g.now.chord.notes(59, 74)
            let shape = [2, 1, 3, 1, 2, 0, 3, 1]
            guard self.dice.unit() < 0.5 + 0.5 * self.breath(t) else { return ([], g.next) }
            let note = tones[shape[(g.k / 2) % shape.count] % tones.count]
            return ([NoteEvent(at: t + self.dice.range(0, 0.015), voice: .guitar, freq: hz(note), velocity: 0.32 * self.intensity(t), length: 1,
                               pan: 0.15, reverb: 0.6, damp: self.damp(note, at: t, g.now))], g.next)
        })
        sing(violin: ViolinPart(level: 0.34, pan: -0.25, reverb: 0.95, line: (57, 69))) { [unowned self] m, at, length, lift, _ in
            let v = 0.5 * self.breath(at) * self.intensity(at)
            return [NoteEvent(at: at, voice: .cello, freq: hz(m), velocity: v * lift, length: length, pan: 0.25, reverb: 0.9)]
        }
        layers.append(Layer(0) { [unowned self] t in    // a warm pad, from 0:15
            let n = self.now(t)
            guard t >= 15 else { return ([], t + n.length) }
            // From E-flat 3: a C minor chord (the second part's, the borrowed one) voices its minor third.
            let events = voiced(n.chord.notes(51, 66), 3).map {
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

/// Homecoming (docs/BREAK_SCORES.md, page 10). Radical minimalism: a felt piano in F Lydian, a
/// slow theme of few notes, each with a third or a sixth beneath, left to ring; a low note now and
/// then, soft strings, a celesta like a falling flake. The answer leaps to the raised fourth, the
/// Lydian note. The violin is the voice from the doorway: once in each opening, very high and
/// soft, falling from the high C; in the second part it sings the answer over D minor. When snow
/// slides off a near branch on the screen, a celesta now and then answers from the same side. The
/// interlude rocks between F and G over F. An owl, and the snow sliding.
final class FirstSnow: Composer {
    init(seed: UInt64) {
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
        leadPhrases = [[Phrase("A4:2 C5:2 | E5:4 | -:2 G5:2 | E5:4 | D5:2 E5:2 | B4:4 | -:2 D5:2 | E5:4"),
                        Phrase("A4:2 C5:2 | E5:2 B5:2 | A5:4 | G5:2 E5:2 | -:2 D5:2 | C5:4 | D5:2 E5:2 | G5:4")],
                       [Phrase("F5:2 E5:2 | A4:4 | -:2 B4:2 | D5:4 | E5:2 G5:2 | C5:4 | -:2 B4:2 | A4:4"),
                        Phrase("~A5:4 | F5:2 E5:2 | B5:4 | A5:2 G5:2 | ~C6:4 | A5:2 E5:2 | ~B5:4 | A5:4")],
                       [Phrase("A4:2 C5:2 E5:4 | -:8")]]
        violinPhrases = [[Phrase("-:4 | ~C6:4 | A5:4 | G5:2 E5:2 | ~B5:4 | G5:2 D5:2 | E5:4 | D5:4")], [], []]
        plan = ["M P0 P1 V0 -",
                "P0 V1 -",
                "- P0 P1 - V0 D1 - - -",
                "- P0 - - - P0 - - - - P0 - - - - - -",
                "- P0 V1 - D0 P1 - - -",
                "- P0 P1 - V0 D1 - - -"]
        mottoBeats = 8
        surprise = (3, Chord(root: 46, tones: [0, 3, 7, 9]))        // B-flat minor 6 for the G 6th: the minor fourth, falling home to F
        conduct()
        // The theme: a note, with a third or a sixth beneath, left to ring.
        sing(violin: ViolinPart(level: 0.22, pan: -0.25, reverb: 1.35, line: (60, 72)), ring: 2) { [unowned self] m, at, length, lift, n in
            let v = (0.26 + 0.08 * self.dice.unit()) * self.intensity(at) * (0.5 + 0.5 * self.breath(at))
            var events = [NoteEvent(at: at + self.dice.range(0.04, 0.08), voice: .piano, freq: hz(m), velocity: v * lift, length: length, pan: 0.1, reverb: 1)]
            if self.dice.chance(0.75), let below = n.chord.notes(55, 84).last(where: { m - $0 >= 3 && m - $0 <= 9 }) {
                events.append(NoteEvent(at: at, voice: .piano, freq: hz(below), velocity: v * 0.8 * lift, length: self.hold(below, at: at, length, n), pan: -0.1, reverb: 1))
            }
            return events
        }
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
        // When snow slides off a near branch (BranchSnow, on the scene's clock: you hear it as you
        // see it), about half the time a celesta answers a moment later with two falling notes,
        // from the side of the screen where the branch is.
        layers.append(Layer(0) { [unowned self] t in
            let clock = self.sceneClock + t
            var events: [NoteEvent] = []
            for s in BranchSnow.slides(from: clock, to: clock + 2) where self.dice.chance(0.5) {
                let at = t + (s.at - clock) + 0.35
                // The chord the two notes will sound over (the next one, when the change comes first).
                let n = self.now(t)
                let over = at + 0.5 >= n.start + n.length ? self.upcoming(n) : n.chord
                let pool = self.consonant(over.notes(79, 93), with: n.chord).filter { over.classes.contains(pitchClass($0)) }
                guard pool.count >= 2 else { continue }
                let first = pool[self.dice.int(1, pool.count - 1)]
                let second = pool.last(where: { $0 < first - 1 }) ?? pool[0]
                let v = 0.2 * s.size * self.breath(t), pan = (s.x - 0.5) * 1.4
                events.append(NoteEvent(at: at, voice: .celesta, freq: hz(first), velocity: v, length: 1, pan: pan, reverb: 1.3))
                events.append(NoteEvent(at: at + 0.32, voice: .celesta, freq: hz(second), velocity: v * 0.8, length: 1, pan: pan, reverb: 1.3))
            }
            return (events, t + 2)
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
    /// equally loud (A-weighted, the ear at a break's quiet level: tools/ambience_loudness.py),
    /// since the written themes measured over 1:00 to 3:00 and 5:30 to 6:30 together (the
    /// opening with its violin, the second part's start, the opening's return: one minute alone
    /// now depends on which phrases fall in it); the nature sits under the music, soft but
    /// audible (docs/BREAK_THEMES.md, "Levels").
    /// `chimes`: the petals' chime notes in another key (its recorded music: RecordedBreakStream), with
    /// no check against the coded score's chords.
    static func make(_ theme: BreakTheme, seed: UInt64, chimes: [Double]? = nil) -> (score: Score, nature: [NatureLayer]) {
        let chimesOverride = chimes
        let k = UInt64((BreakTheme.allCases.firstIndex(of: theme) ?? 0) + 1)
        let s = seed &* 0x9E37_79B9_7F4A_7C15 &+ k &* 0xD1B5_4A32_D192_ED03
        let made: (score: Composer, nature: [NatureLayer], gain: Double)
        switch theme {
        case .petals:
            let garden = DuskGarden(seed: s)
            let chimes = Chimes(seed: s &+ 102, notes: chimesOverride ?? DuskGarden.chimes, level: 2.5)
            if chimesOverride == nil { chimes.fits = { [weak garden] clock, midi in garden?.fits(midi, clock: clock) ?? true } }
            made = (garden, [Birds(seed: s &+ 101, level: 2.5), chimes], 0.69)
        case .shore: made = (Tide(seed: s), [Waves(seed: s &+ 101, level: 0.155)], 0.83)
        case .rain: made = (NightRain(seed: s), [Rain(seed: s &+ 101, level: 1.33)], 1.12)   // rain 8 dB under the music (A-weighted), was 4
        case .aurora: made = (Aurora(seed: s), [LakeIce(seed: s &+ 101, level: 4)], 1.02)
        case .fireflies: made = (SummerNight(seed: s), [Crickets(seed: s &+ 101, level: 6)], 0.77)
        case .deep: made = (DeepBlue(seed: s), [Undersea(seed: s &+ 101, level: 0.1)], 0.91)
        // The desert and the koi pond were levelled on a steady minute that lacked their late
        // layers (a pick-up restarted them), so they played 2.1 and 2.8 dB over the others: down
        // that much (b443). The desert's insects, 19 dB under its full music, come up 4 dB.
        case .dunes: made = (DesertStars(seed: s), [NightInsects(seed: s &+ 101, level: 4.2)], 1.13)
        case .koi: made = (WaterGarden(seed: s), [Brook(seed: s &+ 101, level: 1.08)], 0.96)
        case .hearth: made = (Hearth(seed: s), [Fire(seed: s &+ 101, level: 0.09)], 0.92)
        case .snow: made = (FirstSnow(seed: s), [SnowNight(seed: s &+ 101, level: 2.5)], 1.32)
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
                      velocity: e.velocity, length: min(e.length, e.damp ?? e.length), part: -1, tones: [])
        }
        if let c = score as? Composer {
            out += c.chordLog.map { n in
                ScoreNote(at: n.start, voice: "chord", midi: n.chord.root, velocity: 0, length: n.length, part: n.part, tones: n.chord.notes(36, 84))
            }
        }
        return out.sorted { $0.at < $1.at }
    }
}
