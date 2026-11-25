// The break themes (docs/BREAK_THEMES.md): the shuffle, and the ten sounds.
import XCTest
@testable import ArenaSound

/// A small seeded generator (SplitMix64), so each shuffle test sees the same draws.
struct TestRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

final class AmbienceTests: XCTestCase {
    let all = BreakTheme.ids

    // MARK: The shuffle

    func testTenThemes() {
        XCTAssertEqual(all.count, 10)
        XCTAssertEqual(Set(all).count, 10)
        XCTAssertEqual(all.first, "petals", "the first theme is the scene the app had before")
    }

    /// Every theme comes up once per round: each ten draws hold all ten themes.
    func testEveryThemeOncePerRound() {
        var s = ThemeShuffle()
        var g = TestRandom(state: 1)
        for _ in 0..<50 {
            let round = (0..<all.count).compactMap { _ in s.draw(from: all, using: &g) }
            XCTAssertEqual(Set(round), Set(all))
        }
    }

    /// Never the same theme twice in a row, also where one round meets the next.
    func testNoThemeTwiceInARow() {
        var s = ThemeShuffle()
        var g = TestRandom(state: 7)
        var last: String?
        for _ in 0..<3000 {
            let x = s.draw(from: all, using: &g)
            XCTAssertNotNil(x)
            XCTAssertNotEqual(x, last)
            last = x
        }
    }

    /// The order is random: different generators give different rounds.
    func testRoundsDiffer() {
        var a = ThemeShuffle(), b = ThemeShuffle()
        var ga = TestRandom(state: 11), gb = TestRandom(state: 12)
        let ra = (0..<10).compactMap { _ in a.draw(from: all, using: &ga) }
        let rb = (0..<10).compactMap { _ in b.draw(from: all, using: &gb) }
        XCTAssertNotEqual(ra, rb)
    }

    /// A theme turned off during a round is skipped; turned on again, it comes back.
    func testTurningThemesOffAndOn() {
        var s = ThemeShuffle()
        var g = TestRandom(state: 3)
        let first = s.draw(from: all, using: &g)!
        let off = all.first { $0 != first }!
        let inPlay = all.filter { $0 != off }
        var seen = [first]
        for _ in 0..<(inPlay.count - 1) { seen.append(s.draw(from: inPlay, using: &g)!) }
        XCTAssertFalse(seen.contains(off))
        XCTAssertEqual(Set(seen), Set(inPlay))
        let later = (0..<20).compactMap { _ in s.draw(from: all, using: &g) }
        XCTAssertTrue(later.contains(off))
    }

    /// One theme in play: always that one. None: nothing.
    func testOneOrNone() {
        var s = ThemeShuffle()
        var g = TestRandom(state: 5)
        for _ in 0..<5 { XCTAssertEqual(s.draw(from: ["koi"], using: &g), "koi") }
        XCTAssertNil(s.draw(from: [], using: &g))
    }

    /// The shuffle is saved in the app's settings: it survives a save and a load.
    func testShuffleSurvivesASave() throws {
        var s = ThemeShuffle()
        var g = TestRandom(state: 9)
        _ = s.draw(from: all, using: &g)
        _ = s.draw(from: all, using: &g)
        let back = try JSONDecoder().decode(ThemeShuffle.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        var g1 = TestRandom(state: 99), g2 = TestRandom(state: 99)
        var s1 = s, s2 = back
        XCTAssertEqual(s1.draw(from: all, using: &g1), s2.draw(from: all, using: &g2))
    }

    /// The scenes move by a clock that keeps counting past midnight UTC (4 PM in California in
    /// winter). It used to be the time of day, which went back to 0 there, and every scene on a
    /// break screen jumped at once.
    func testTheSceneClockNeverJumps() {
        let midnight = Date(timeIntervalSinceReferenceDate: 9_445 * 86_400)   // a midnight UTC
        let clock = SceneClock(midnight.addingTimeInterval(-60))               // the screen came up a minute before
        let before = clock.time(midnight.addingTimeInterval(-0.5)), after = clock.time(midnight.addingTimeInterval(0.5))
        XCTAssertEqual(after - before, 1, accuracy: 1e-6)
        // Before midnight it is the time of day, as it was: the same scenes, only no jump.
        XCTAssertEqual(before, 86_399.5, accuracy: 1e-6)
        XCTAssertEqual(SceneClock(midnight.addingTimeInterval(3_600)).time(midnight.addingTimeInterval(3_600)), 3_600, accuracy: 1e-6)
    }

    // MARK: The sounds

    /// Every theme's sound renders: finite, not silent, under the ceiling, the same samples for
    /// the same seed, other samples for another seed. Two seconds each, after ten.
    func testEveryThemeRendersCleanAndRepeatably() {
        for theme in BreakTheme.allCases {
            let a = AmbienceStream(theme: theme, seed: 42), b = AmbienceStream(theme: theme, seed: 42), c = AmbienceStream(theme: theme, seed: 43)
            _ = a.render(seconds: 10)
            _ = b.render(seconds: 10)
            _ = c.render(seconds: 10)
            let x = a.render(seconds: 2), y = b.render(seconds: 2), z = c.render(seconds: 2)
            XCTAssertEqual(x.left, y.left, "\(theme): same seed, same samples")
            XCTAssertNotEqual(x.left, z.left, "\(theme): another seed, another sound")
            XCTAssertTrue(x.left.allSatisfy(\.isFinite) && x.right.allSatisfy(\.isFinite), "\(theme)")
            let m = SoundMeter.measure(x)
            XCTAssertLessThan(m.peakDB, -0.3, "\(theme) peak")
            XCTAssertGreaterThan(m.loudDB, -60, "\(theme) is not silent")
        }
    }

    /// Pieces join with no seam: three seconds at once are the same samples as three pieces of one.
    func testPiecesJoinWithoutASeam() {
        for theme in [BreakTheme.rain, .petals, .dunes] {
            let whole = AmbienceStream(theme: theme, seed: 3).render(seconds: 30)
            let parts = AmbienceStream(theme: theme, seed: 3)
            var l: [Float] = []
            for _ in 0..<15 { l += parts.render(seconds: 2).left }
            XCTAssertEqual(l.count, whole.left.count, "\(theme)")
            var worst: Float = 0
            for i in 0..<min(l.count, whole.left.count) { worst = max(worst, abs(l[i] - whole.left[i])) }
            XCTAssertLessThan(worst, 1e-6, "\(theme)")
        }
    }

    /// The fade out reaches silence and says so.
    func testFadeOutEndsInSilence() {
        let s = AmbienceStream(theme: .shore, seed: 1)
        _ = s.render(seconds: 6)
        XCTAssertFalse(s.isFinished)
        s.fadeOut(seconds: 2)
        _ = s.render(seconds: 2.2)
        XCTAssertTrue(s.isFinished)
        let after = s.render(seconds: 0.5)
        XCTAssertEqual(after.left.map(abs).max() ?? 1, 0, accuracy: 1e-7)
    }

    /// It fades in: the first tenth of a second is near silence.
    func testFadesIn() {
        let first = AmbienceStream(theme: .hearth, seed: 1).render(seconds: 0.1)
        XCTAssertLessThan(first.left.map(abs).max() ?? 1, 0.01)
    }

    /// A fresh break's lines come in over its first 1.2 seconds, while the app's start bowl rings,
    /// and the bed and the nature over 4: the petals' first notes (2 and 3 seconds in) are heard at
    /// their own level. A break picked up later fades in as a whole.
    func testAFreshBreaksFirstNotesAreHeard() {
        let s = AmbienceStream(theme: .petals, seed: 1)
        XCTAssertEqual(s.entrance(0, bed: false), 0)
        XCTAssertEqual(s.entrance(0.6, bed: false), 0.5, accuracy: 1e-6)
        XCTAssertEqual(s.entrance(1.2, bed: false), 1)
        XCTAssertEqual(s.entrance(2, bed: true), 0.5, accuracy: 1e-6)
        XCTAssertEqual(s.entrance(4, bed: true), 1)
        XCTAssertEqual(AmbienceStream(theme: .petals, seed: 1, from: 0.4).entrance(2, bed: false), 1)
        XCTAssertEqual(AmbienceStream(theme: .petals, seed: 1, from: 300).entrance(0, bed: false), 1, "a pick-up fades as a whole")
        // Its sound may start a moment after the break did: it still comes in from silence.
        let late = AmbienceStream(theme: .rain, seed: 1, from: 2.5).render(seconds: 0.1)
        XCTAssertLessThan(late.left.map(abs).max() ?? 1, 0.01, "a late start comes in from silence")
        // The petals' first note comes 2 seconds in, after the lines have come in.
        guard let c = Compositions.make(.petals, seed: 1).score as? Composer else { return XCTFail("petals") }
        let first = c.notes(until: 6).filter { !$0.voice.breathes }.map(\.at).min() ?? 0
        XCTAssertGreaterThanOrEqual(first, AmbienceStream.linesIn)
        let all = AmbienceStream(theme: .petals, seed: 1).render(seconds: 6)
        XCTAssertTrue(all.left.allSatisfy(\.isFinite) && all.right.allSatisfy(\.isFinite))
        XCTAssertLessThan(SoundMeter.measure(all).peakDB, -0.3)
    }

    // MARK: The music's form and tunes

    /// Every piece moves to its next part at 2:30 and in the middle of each breath, starts that
    /// part's progression on its first chord, and plays all three sections of its form.
    func testTheFormMovesOn() {
        for theme in BreakTheme.allCases {
            guard let score = Compositions.make(theme, seed: 3).score as? Composer else { XCTFail("\(theme)"); continue }
            _ = score.notes(until: 1210)
            let log = score.chordLog
            for (part, boundary) in [(1, 150.0), (2, 260.0), (3, 560.0), (4, 860.0), (5, 1160.0)] {
                guard let first = log.first(where: { $0.part == part }) else { XCTFail("\(theme): no part \(part)"); continue }
                XCTAssertGreaterThanOrEqual(first.start, boundary - 1e-6, "\(theme) part \(part)")
                XCTAssertLessThan(first.start, boundary + 20, "\(theme) part \(part)")
                XCTAssertEqual(first.index, 0, "\(theme) part \(part)")
                XCTAssertEqual(first.section, score.form[part % score.form.count], "\(theme) part \(part)")
            }
            XCTAssertEqual(Set(log.map(\.section)), [0, 1, 2], "\(theme): every section plays")
        }
    }

    /// A tune states its motif and answers it on the key note; each section has its own motif, and
    /// when a section returns, its motif returns at the same pitch.
    func testATuneBringsItsMotifBack() {
        let pool = scale(60, [0, 2, 4, 7, 9], 60, 84)
        let all = Chord(root: 60, tones: [0, 2, 4, 7, 9])   // every note of the pool is in it: none is moved
        let tune = Tune(pool: pool, tonic: 60)
        var dice = Dice(11)
        func play(part: Int, section: Int) -> [Double] {
            let now = Composer.Now(chord: all, start: 0, length: 8, index: 0, part: part, section: section)
            var out: [Double] = []
            for _ in 0..<60 {
                if let m = tune.next(now, strong: true, dice: &dice) { out.append(m.midi) }
            }
            return out
        }
        let first = play(part: 0, section: 0)
        let other = play(part: 1, section: 1)
        let again = play(part: 2, section: 0)
        guard let n = tune.motifs[0]?.count, first.count >= 2 * n else { return XCTFail("too few notes") }
        XCTAssertEqual(Array(again.prefix(n)), Array(first.prefix(n)), "the motif returns with its section")
        XCTAssertEqual(pitchClass(first[2 * n - 1]), 0, "the answer ends on the key note")
        XCTAssertNotEqual(tune.motifs[0], tune.motifs[1], "each section has its own motif")
        XCTAssertFalse(other.isEmpty)
        XCTAssertTrue((first + other + again).allSatisfy { pool.contains($0) }, "the tune stays in its pool")
    }

    /// A slow inner line moves by small steps through the chords, keeps to its range, and walks
    /// (it does not rock between two notes, even over two chords).
    func testALineMovesSmoothly() {
        let four = [Chord(root: 46, tones: [0, 7, 12, 15, 19]), Chord(root: 42, tones: [0, 7, 11, 16]),
                    Chord(root: 49, tones: [0, 7, 12, 16]), Chord(root: 44, tones: [0, 7, 12, 17])]
        let two = [Chord(root: 49, tones: [0, 7, 14, 16, 19]), Chord(root: 49, tones: [0, 5, 9, 12, 17])]
        for chords in [four, two] {
            let line = Line(46, 63)
            var last: Double?
            var heard = Set<Double>()
            for k in 0..<40 {
                let n = line.next(chords[k % chords.count])
                XCTAssertTrue((46...63).contains(n))
                XCTAssertTrue(chords[k % chords.count].classes.contains(pitchClass(n)))
                if let p = last { XCTAssertLessThanOrEqual(abs(n - p), 5, "step \(k)") }
                last = n
                heard.insert(n)
            }
            XCTAssertGreaterThanOrEqual(heard.count, 4, "it walks")
        }
    }

    // MARK: The written themes and the violin (docs/BREAK_SCORES.md)

    /// A phrase reads its notes: names and octaves, lengths in beats, rests, slides.
    func testAPhraseReadsItsNotes() {
        XCTAssertEqual(Phrase.midi("C4"), 60)
        XCTAssertEqual(Phrase.midi("F#5"), 78)
        XCTAssertEqual(Phrase.midi("Bb4"), 70)
        XCTAssertNil(Phrase.midi("-"))
        let p = Phrase("-:2 Ab4:1 | ~F5:3 D5:0.5")
        XCTAssertEqual(p.beats, 6.5)
        XCTAssertEqual(p.notes, [Phrase.Note(beat: 2, beats: 1, midi: 68, slide: false), Phrase.Note(beat: 3, beats: 3, midi: 77, slide: true),
                                 Phrase.Note(beat: 6, beats: 0.5, midi: 74, slide: false)])
        XCTAssertEqual(p.starting(at: 3).map(\.midi), [77])
        XCTAssertTrue(p.joins(p.notes[0]))
        XCTAssertEqual(p.prefix(4).notes.count, 2)
        XCTAssertEqual(p.prefix(4).beats, 4)
        XCTAssertGreaterThan(p.lift(p.notes[1]), p.lift(p.notes[0]), "the high note fullest")
    }

    /// Every theme of every piece fills whole cycles of its progression, on the grid of half beats,
    /// and no note held a beat or more rubs against a chord it sounds over (tools/break_themes.py
    /// checks the same in the source); every plan names phrases its sections have.
    func testEveryThemeSitsOnItsChords() {
        for theme in BreakTheme.allCases {
            guard let c = Compositions.make(theme, seed: 1).score as? Composer else { XCTFail("\(theme)"); continue }
            var phrases = 0
            for (table, role) in [(c.leadPhrases, "lead"), (c.violinPhrases, "violin")] {
                for (section, list) in table.enumerated() {
                    let chords = c.progressions[section]
                    let cycle = c.beatsPerChord * Double(chords.count)
                    for (k, phrase) in list.enumerated() {
                        phrases += 1
                        let cycles = phrase.beats / cycle
                        XCTAssertEqual(cycles, cycles.rounded(), accuracy: 1e-9, "\(theme) \(role) \(section) \(k): whole cycles")
                        for note in phrase.notes {
                            XCTAssertEqual(note.beat * 2, (note.beat * 2).rounded(), accuracy: 1e-9, "\(theme) \(role) \(section) \(k): on the grid")
                            guard note.beats >= 1 else { continue }
                            var b = note.beat
                            while b < note.beat + note.beats - 1e-9 {
                                let chord = chords[Int(b / c.beatsPerChord) % chords.count]
                                let pc = pitchClass(note.midi), tones = chord.classes
                                XCTAssertFalse(!tones.contains(pc) && (tones.contains((pc + 1) % 12) || tones.contains((pc + 11) % 12)),
                                               "\(theme) \(role) \(section) \(k): \(note.midi) at beat \(note.beat) rubs")
                                b = (Double(Int(b / c.beatsPerChord)) + 1) * c.beatsPerChord
                            }
                        }
                    }
                }
            }
            XCTAssertGreaterThan(phrases, 0, "\(theme) has written themes")
            for part in 0..<6 {
                let section = c.form[part]
                let leads = section < c.leadPhrases.count ? c.leadPhrases[section] : []
                let own = section < c.violinPhrases.count ? c.violinPhrases[section] : []
                let bows = own.isEmpty ? leads : own
                for cycle in 0..<40 {
                    for cue in c.cues(part: part, cycle: cycle) {
                        let i = Int(cue.dropFirst()) ?? 0
                        switch cue.first ?? " " {
                        case "M": XCTAssertFalse(leads.isEmpty && (c.leadPhrases.first ?? []).isEmpty, "\(theme) part \(part): \(cue)")
                        case "I": XCTAssertFalse(leads.isEmpty, "\(theme) part \(part): \(cue)")
                        case "P", "D": XCTAssertLessThan(i, leads.count, "\(theme) part \(part): \(cue)")
                        case "B": XCTAssertTrue(i < leads.count && i < bows.count, "\(theme) part \(part): \(cue)")
                        case "V": XCTAssertLessThan(i, bows.count, "\(theme) part \(part): \(cue)")
                        default: XCTFail("\(theme) part \(part): \(cue)")
                        }
                    }
                }
            }
        }
    }

    /// The violin is the new voice in every piece: it comes in before the first five minutes are
    /// over (in the opening or the second part), and in a ten-minute break more than once.
    func testTheViolinSingsInEveryPiece() {
        for theme in BreakTheme.allCases {
            guard let c = Compositions.make(theme, seed: 2).score as? Composer else { XCTFail("\(theme)"); continue }
            let bows = c.notes(until: 600).filter { if case .violin = $0.voice { return true } else { return false } }
            guard let first = bows.first?.at else { XCTFail("\(theme): no violin"); continue }
            XCTAssertLessThan(first, 300, "\(theme): the violin by 5:00")
            XCTAssertGreaterThan(Set(bows.map { Int($0.at / 60) }).count, 1, "\(theme): the violin comes back")
        }
    }

    /// The violin renders clean, as soft as the other voices (one note at velocity 1 peaks near
    /// -12 dBFS), muted or not, slid into or not, and it lets go after its release.
    func testTheViolinRendersCleanAndSoft() {
        for (midi, slide, mute) in [(55.0, 0.0, false), (69, -3, false), (76, 0, true), (84, 5, false), (93, -9, false)] {
            let r = Voice.violin(slide: slide, attack: 0.3, mute: mute).render(freq: hz(midi), velocity: 1, hold: 2, seed: 7)
            XCTAssertTrue(r.left.allSatisfy(\.isFinite), "\(midi)")
            let peak = 20 * log10(Double(r.left.map(abs).max() ?? 0))
            XCTAssertTrue(peak > -20 && peak < -8, "\(midi): peak \(peak) dBFS")
            XCTAssertEqual(Double(r.left.count) / soundRate, 2.3, accuracy: 0.01)
            XCTAssertLessThan(abs(r.left.last ?? 1), 1e-3, "\(midi): it ends in silence")
        }
        let soft = Voice.violin(slide: 0, attack: 0.3, mute: false).render(freq: hz(76), velocity: 0.3, hold: 2, seed: 7)
        let loud = Voice.violin(slide: 0, attack: 0.3, mute: false).render(freq: hz(76), velocity: 1, hold: 2, seed: 7)
        XCTAssertLessThan(soft.left.map(abs).max() ?? 1, (loud.left.map(abs).max() ?? 0) * 0.7)
        // The cello bows the same way, with its own body: as soft as the violin, and even across its range.
        for midi in [45.0, 50, 55, 60, 64] {
            let r = Voice.cello.render(freq: hz(midi), velocity: 1, hold: 2, seed: 5)
            let peak = 20 * log10(Double(r.left.map(abs).max() ?? 0))
            XCTAssertTrue(r.left.allSatisfy(\.isFinite) && peak > -21 && peak < -10, "cello \(midi): peak \(peak) dBFS")
        }
        let pizz = Voice.pizz.render(freq: hz(79), velocity: 0.5, hold: 1, seed: 3)
        let pizzPeak = pizz.left.map(abs).max() ?? 1
        XCTAssertTrue(pizz.left.allSatisfy(\.isFinite) && pizzPeak > 0.01 && pizzPeak < 0.9, "pizzicato peak \(pizzPeak)")
    }

    /// The shore's high piano notes ring like foam on the waves you see: each lands just after a
    /// wave breaks on the scene's clock (half a second into each 10 seconds), however the scene's
    /// clock stood when the break began.
    func testTheFoamRingsOnTheWaves() {
        for phase in [0.0, 3.3, 86_395.0] {
            guard let c = Compositions.make(.shore, seed: 5).score as? Composer else { return XCTFail("shore") }
            c.align(clock: phase)
            let foam = c.notes(until: 400).filter { if case .piano = $0.voice { return $0.reverb == 1.2 } else { return false } }
            XCTAssertGreaterThan(foam.count, 10, "phase \(phase)")
            for e in foam {
                var since = (phase + e.at - 0.5).truncatingRemainder(dividingBy: 10)
                if since < 0 { since += 10 }
                XCTAssertTrue(abs(since - 0.12) < 0.06 || abs(since - 0.55) < 0.06, "phase \(phase): a note \(since) s after its wave")
            }
        }
    }

    /// When snow slides off a near branch (BranchSnow), a celesta now and then answers it with two
    /// falling notes, a moment after it, from the branch's side of the screen.
    func testTheCelestaAnswersTheSnow() {
        let clock = 1_000.0
        guard let c = Compositions.make(.snow, seed: 3).score as? Composer else { return XCTFail("snow") }
        c.align(clock: clock)
        let bells = c.notes(until: 900).filter { if case .celesta = $0.voice { return true } else { return false } }
        let slides = BranchSnow.slides(from: clock, to: clock + 898)
        var answered = 0
        for s in slides {
            let at = s.at - clock + 0.35
            guard let first = bells.first(where: { abs($0.at - at) < 1e-6 }) else { continue }
            answered += 1
            guard let second = bells.first(where: { abs($0.at - at - 0.32) < 1e-6 }) else { XCTFail("no second note at \(at)"); continue }
            XCTAssertLessThan(second.freq, first.freq, "falling")
            XCTAssertEqual(first.pan, (s.x - 0.5) * 1.4, accuracy: 1e-9, "from the branch's side")
        }
        XCTAssertGreaterThan(answered, slides.count / 4)
        XCTAssertLessThan(answered, slides.count)
    }

    /// The desert's shooting stars come on the scene's clock (ShootingStars), the same each day,
    /// and the music rings its glint half a second after each one starts across the sky, however
    /// the break began: two high glass notes from the star's side.
    func testTheGlintRingsAsTheStarCrosses() {
        let hour = ShootingStars.stars(from: 0, to: 3600)
        XCTAssertTrue(hour.count > 20 && hour.count < 60, "\(hour.count) stars in an hour")
        XCTAssertTrue(hour.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) && (0...1).contains($0.length) })
        XCTAssertTrue(zip(hour, hour.dropFirst()).allSatisfy { $1.at - $0.at > ShootingStars.seconds }, "one at a time")
        let nextDay = ShootingStars.stars(from: 86_400, to: 90_000)
        XCTAssertTrue(nextDay.count == hour.count && zip(nextDay, hour).allSatisfy { abs($0.at - 86_400 - $1.at) < 1e-6 && $0.x == $1.x })
        for clock in [0.0, 4_321.5] {
            guard let c = Compositions.make(.dunes, seed: 3).score as? Composer else { return XCTFail("dunes") }
            c.align(clock: clock)
            let glints = c.notes(until: 600).filter { if case .glass = $0.voice { return $0.reverb == 1.5 } else { return false } }
            let stars = ShootingStars.stars(from: clock, to: clock + 600)
            XCTAssertFalse(stars.isEmpty)
            XCTAssertEqual(glints.count, 2 * stars.count, "from \(clock)")
            for star in stars {
                let at = star.at - clock + 0.5
                XCTAssertTrue(glints.contains { abs($0.at - at) < 1e-6 && abs($0.pan - (-0.6 + 1.2 * star.x)) < 1e-9 }, "a glint at \(at)")
            }
        }
    }

    /// The soft surprise: in each return of the opening (never its first hearing, never the other
    /// parts) one chord of the first cycle without a theme is borrowed, once, at its place; nothing
    /// written sings over it, and a note before it knows it is coming (it stops before it rubs).
    func testASurpriseComesOnceInEachReturn() {
        var pieces = 0
        for theme in BreakTheme.allCases {
            guard let c = Compositions.make(theme, seed: 6).score as? Composer else { XCTFail("\(theme)"); continue }
            guard let s = c.surprise else { continue }
            pieces += 1
            _ = c.notes(until: 1210)
            let log = c.chordLog
            let found = log.enumerated().filter { $0.element.chord.root == s.chord.root && $0.element.chord.tones == s.chord.tones && $0.element.section == 0 }
            XCTAssertFalse(found.isEmpty, "\(theme): a surprise")
            var parts = Set<Int>()
            for (k, n) in found {
                XCTAssertGreaterThanOrEqual(n.part, 2, "\(theme): only in a return")
                XCTAssertEqual(n.index, s.index, "\(theme)")
                XCTAssertTrue(parts.insert(n.part).inserted, "\(theme): once a part")
                XCTAssertTrue(c.cues(part: n.part, cycle: n.count / c.progressions[0].count).isEmpty, "\(theme): nothing written sings over it")
                if k > 0 {
                    let before = c.upcoming(log[k - 1])
                    XCTAssertTrue(before.root == s.chord.root && before.tones == s.chord.tones, "\(theme): the chord before knows it is coming")
                }
            }
            XCTAssertTrue(parts.contains(2), "\(theme): in the first return")
        }
        XCTAssertGreaterThanOrEqual(pieces, 5)
    }

    /// A voicing never puts two neighbours closer than its gap.
    func testVoicingsDoNotRub() {
        let low = voiced(Chord(root: 39, tones: [0, 7, 10, 14, 15]).notes(50, 67), 4)   // E-flat minor 9th: F and G-flat close
        XCTAssertEqual(low.count, 4)
        for (a, b) in zip(low, low.dropFirst()) { XCTAssertGreaterThanOrEqual(b - a, 2) }
        let top = voiced(Chord(root: 41, tones: [0, 7, 11, 16, 18]).notes(65, 79), 2, gap: 3, fromTop: true)   // E and F at the top
        XCTAssertEqual(top, [72, 77])
    }

    /// A break picked up again goes on where it is: the score begins in the part of the form that
    /// time belongs to, on its first chord; the motifs do not depend on when a tune first plays;
    /// the stream starts with its fade in and is clean.
    func testABreakPicksUpWhereItIs() {
        guard let late = Compositions.make(.petals, seed: 9).score as? Composer,
              let whole = Compositions.make(.petals, seed: 9).score as? Composer else { return XCTFail("petals") }
        late.begin(at: 300)
        let notes = late.notes(until: 320)
        XCTAssertFalse(notes.isEmpty)
        XCTAssertTrue(notes.allSatisfy { $0.at >= 300 - 1e-9 })
        XCTAssertEqual(late.now(300).part, late.part(300))
        // It goes on exactly as the piece would have, had it never stopped...
        let after = notes.filter { $0.at > 300 + 1e-6 }.map { "\($0.at) \($0.freq) \($0.velocity)" }
        let unbroken = whole.notes(until: 320).filter { $0.at > 300 + 1e-6 }.map { "\($0.at) \($0.freq) \($0.velocity)" }
        XCTAssertEqual(after, unbroken)
        XCTAssertFalse(after.isEmpty)
        // ...and the long notes still sounding (the pad, the strings) sound on from there.
        XCTAssertTrue(notes.contains { abs($0.at - 300) < 1e-9 && $0.length >= 2 })
        // The late layers are already in: the koi's drone (it enters at 0:30) sounds at a pick-up
        // at 4:15, not 30 seconds later.
        guard let koi = Compositions.make(.koi, seed: 9).score as? Composer else { return XCTFail("koi") }
        koi.begin(at: 255)
        let start = koi.notes(until: 262)
        XCTAssertTrue(start.contains { $0.length >= 10 }, "the drone sounds from the pick-up")
        // A fresh break starts a few hundredths of a second in: its first notes still play.
        guard let fresh = Compositions.make(.hearth, seed: 9).score as? Composer,
              let first = Compositions.make(.hearth, seed: 9).score as? Composer else { return XCTFail("hearth") }
        fresh.begin(at: 0.05)
        let opening = first.notes(until: 0.6).map(\.freq).sorted(), kept = fresh.notes(until: 0.6).map(\.freq).sorted()
        XCTAssertFalse(opening.isEmpty)
        XCTAssertEqual(kept, opening)
        // Running to the pick-up is quick, even near the end of a 20-minute break (it happens as
        // the break screen comes up).
        for theme in BreakTheme.allCases {
            let t0 = Date()
            _ = AmbienceStream(theme: theme, seed: 3, from: 1190, ending: 1200)
            XCTAssertLessThan(Date().timeIntervalSince(t0), 0.25, "\(theme.rawValue)")
        }
        let pool = scale(61, [0, 2, 4, 7, 9], 68, 84)
        let a = Tune(pool: pool, tonic: 61, seed: 9), b = Tune(pool: pool, tonic: 61, seed: 9)
        var dice = Dice(1)
        let now = Composer.Now(chord: Chord(root: 61, tones: [0, 2, 4, 7, 9]), start: 0, length: 8, index: 0, part: 1, section: 1)
        for _ in 0..<30 { _ = a.next(now, strong: false, dice: &dice) }   // a plays a while; b has not
        for section in 0...2 { XCTAssertEqual(a.motifs[section], b.motifs[section], "section \(section)") }
        let s = AmbienceStream(theme: .petals, seed: 9, from: 300)
        XCTAssertLessThan(s.render(seconds: 0.1).left.map(abs).max() ?? 1, 0.01, "it fades in")
        let later = s.render(seconds: 8)
        XCTAssertTrue(later.left.allSatisfy(\.isFinite) && later.right.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(SoundMeter.measure(later).loudDB, -60)
        XCTAssertLessThan(SoundMeter.measure(later).peakDB, -0.3)
    }

    /// A break of known length closes on its piece's home chord: it comes before the end and rings
    /// through it, the busy layers let go over the last half minute, and no gesture leads into a
    /// part that will not come.
    /// The bed (pads, strings, organ) swells and settles every 10 seconds with the scenes'
    /// breathing light, on the wall clock: the same piece begun half a cycle later breathes the
    /// other way round, and the rest of it plays the same.
    func testTheBedBreathesWithTheLight() {
        let d = AmbienceStream.breathDepth
        XCTAssertEqual(AmbienceStream.breath(2.5, phase: 0), 1 + d, accuracy: 1e-9)    // the light at its brightest
        XCTAssertEqual(AmbienceStream.breath(7.5, phase: 0), 1 - d, accuracy: 1e-9)
        XCTAssertEqual(AmbienceStream.breath(2.5, phase: 5), 1 - d, accuracy: 1e-9)
        XCTAssertEqual(AmbienceStream.breath(12.5, phase: 0), AmbienceStream.breath(2.5, phase: 0), accuracy: 1e-9)
        XCTAssertTrue(Voice.pad(bright: 900).breathes && Voice.strings(attack: 1).breathes && Voice.organ.breathes)
        XCTAssertFalse(Voice.piano.breathes || Voice.celesta.breathes || Voice.flute(breath: 0.3).breathes || Voice.choir.breathes)
        // The petals' music begun at 1:00 with the cycle half a turn apart.
        let a = AmbienceStream(theme: .petals, seed: 4, parts: .music, from: 60, sceneClock: 0).render(seconds: 40)
        let b = AmbienceStream(theme: .petals, seed: 4, parts: .music, from: 60, sceneClock: 5).render(seconds: 40)
        func energy(_ s: StereoBuffer, at centers: [Double]) -> Double {
            var e = 0.0
            for c in centers {
                let lo = Int((c - 1) * soundRate), hi = Int((c + 1) * soundRate)
                for i in lo..<hi { e += Double(s.left[i] * s.left[i] + s.right[i] * s.right[i]) }
            }
            return e
        }
        let lightUp = [12.5, 22.5, 32.5], lightDown = [17.5, 27.5, 37.5]   // for a (60 is a multiple of 10)
        XCTAssertGreaterThan(energy(a, at: lightUp), energy(b, at: lightUp) * 1.15)
        XCTAssertLessThan(energy(a, at: lightDown) * 1.15, energy(b, at: lightDown))
    }

    /// The shore's waves are the ones on the screen: each breaks half a second into the scene's
    /// 10-second cycle (the wall clock), however the break began or was picked up.
    func testTheWavesYouHearAreTheWavesYouSee() {
        func loudestInCycle(phase: Double, from: Double) -> Double {
            let s = AmbienceStream(theme: .shore, seed: 3, parts: .nature, from: from, sceneClock: phase).render(seconds: 70)
            // The level in tenths of a second, folded onto the scene's clock (skip the fade in).
            var folded = [Double](repeating: 0, count: 100)
            let hop = Int(soundRate / 10)
            for k in 100..<(s.count / hop) {
                var e = 0.0
                for i in (k * hop)..<((k + 1) * hop) { e += Double(s.left[i] * s.left[i] + s.right[i] * s.right[i]) }
                let clock = Double(k) / 10 + from + phase
                folded[Int((clock.truncatingRemainder(dividingBy: 10) * 10).rounded(.down)) % 100] += e
            }
            return Double(folded.indices.max { folded[$0] < folded[$1] }!) / 10
        }
        for (phase, from) in [(0.0, 0.0), (3.0, 0.0), (7.4, 333.0)] {
            let at = loudestInCycle(phase: phase, from: from)
            XCTAssertTrue(at >= 0 && at <= 2.5, "phase \(phase), from \(from): loudest at \(at) s into the cycle")
        }
    }

    /// The campfire pops on the scene's clock (FirePops), and its sound fires each pop at that
    /// moment however the break began, so the sparks on the screen fly with the sound.
    func testTheFirePopsWithItsSparks() {
        let day = FirePops.pops(from: 0, to: 600)   // 60 stretches of 10 seconds, about 6 in 10 with a pop
        XCTAssertTrue(day.count > 25 && day.count < 50, "\(day.count) pops in 10 minutes")
        XCTAssertTrue(day.allSatisfy { $0.size >= 0.5 && $0.size <= 1 })
        XCTAssertTrue(zip(day, day.dropFirst()).allSatisfy { $1.at - $0.at > 1 })
        func same(_ a: [(at: Double, size: Double)], _ b: [(at: Double, size: Double)], shift: Double) -> Bool {
            a.count == b.count && zip(a, b).allSatisfy { abs($0.at - $1.at - shift) < 1e-6 && $0.size == $1.size }
        }
        XCTAssertTrue(same(FirePops.pops(from: 86_400, to: 87_000), day, shift: 86_400))   // the next day: the same pops
        XCTAssertTrue(same(FirePops.pops(from: 86_395, to: 86_405), FirePops.pops(from: -5, to: 5), shift: 86_400))
        for clock in [0.0, 1234.5, 86_390.0] {
            guard let fire = Compositions.make(.hearth, seed: 5).nature.compactMap({ $0 as? Fire }).first else { return XCTFail("no fire") }
            fire.align(clock: clock)
            var l = [Float](repeating: 0, count: Int(soundRate) * 40), r = l
            fire.add(into: &l, &r, start: 0, count: l.count)
            let want = FirePops.pops(from: clock, to: clock + 40).map(\.at)
            XCTAssertEqual(fire.fired.count, want.count, "from \(clock)")
            for (a, b) in zip(fire.fired, want) { XCTAssertEqual(a, b, accuracy: 2 / soundRate) }
            XCTAssertTrue(l.allSatisfy(\.isFinite) && r.allSatisfy(\.isFinite))
        }
    }

    /// The night rain grows and eases on the scene's clock (RainShower): the rain heard on the
    /// window follows the same curve as the rain the scene shows falling beyond it.
    func testTheRainYouHearFallsAsHardAsTheRainYouSee() {
        let curve = stride(from: 0.0, to: 600, by: 0.5).map(RainShower.intensity)
        XCTAssertGreaterThanOrEqual(curve.min()!, 0.24 - 1e-9)
        XCTAssertLessThanOrEqual(curve.max()!, 1 + 1e-9)
        XCTAssertGreaterThan(curve.max()! - curve.min()!, 0.5)   // from a light rain to a heavy one over minutes
        for clock in [0.0, 4321.0] {
            guard let rain = Compositions.make(.rain, seed: 2).nature.compactMap({ $0 as? Rain }).first else { return XCTFail("no rain") }
            rain.align(clock: clock)
            let n = 256 * 400                                      // 3.2 seconds
            var l = [Float](repeating: 0, count: n + 1), r = l
            rain.add(into: &l, &r, start: 0, count: n + 1)
            XCTAssertEqual(rain.intensity, RainShower.intensity(clock + Double(n) / soundRate), accuracy: 1e-12)
        }
    }

    /// The first snow's slides come on the scene's clock (BranchSnow): the sound of snow sliding
    /// off a branch plays at each slide, however the break began, so it falls as you hear it.
    func testSnowSlidesOffABranchAsYouHearIt() {
        let hour = BranchSnow.slides(from: 0, to: 3600)         // 360 stretches, about 3 in 10 with a slide
        XCTAssertTrue(hour.count > 70 && hour.count < 150, "\(hour.count) slides in an hour")
        XCTAssertTrue(hour.allSatisfy { $0.x >= 0.08 && $0.x <= 0.92 && $0.size >= 0.5 && $0.size <= 1 })
        let nextDay = BranchSnow.slides(from: 86_400, to: 90_000)
        XCTAssertEqual(nextDay.count, hour.count)
        XCTAssertTrue(zip(nextDay, hour).allSatisfy { abs($0.at - 86_400 - $1.at) < 1e-6 && $0.x == $1.x })
        for clock in [0.0, 777.7] {
            guard let snow = Compositions.make(.snow, seed: 6).nature.compactMap({ $0 as? SnowNight }).first else { return XCTFail("no snow") }
            snow.align(clock: clock)
            let n = Int(soundRate) * 120                          // two minutes, a second at a time
            var at = 0
            while at < n {
                let k = min(Int(soundRate), n - at)
                var l = [Float](repeating: 0, count: k), r = l
                snow.add(into: &l, &r, start: at, count: k)
                XCTAssertTrue(l.allSatisfy(\.isFinite) && r.allSatisfy(\.isFinite))
                at += k
            }
            let want = BranchSnow.slides(from: clock, to: clock + 120).map(\.at)
            XCTAssertEqual(snow.slid.count, want.count, "from \(clock)")
            for (a, b) in zip(snow.slid, want) { XCTAssertEqual(a, b, accuracy: 2 / soundRate) }
        }
    }

    /// The petals' wind chimes ring more while the petals' wind blows (PetalWind, on the scene's
    /// clock) and less in the calm between gusts.
    func testTheChimesRingWithThePetalsWind() {
        let strengths = stride(from: 0.0, to: 3000, by: 1).map(PetalWind.strength)
        XCTAssertGreaterThanOrEqual(strengths.min()!, -1e-9)
        XCTAssertLessThanOrEqual(strengths.max()!, 1 + 1e-9)
        // The petals move as they did before the wind was shared: the sways' speeds within 0.1%.
        XCTAssertEqual(PetalWind.slow, 0.045, accuracy: 0.045e-3)
        XCTAssertEqual(PetalWind.quick, 0.11, accuracy: 0.11e-3)
        XCTAssertEqual(PetalWind.gust(12.3, depth: 2), 0.05 * sin(12.3 * PetalWind.slow + 2) + 0.02 * sin(12.3 * PetalWind.quick), accuracy: 1e-12)
        guard let chimes = Compositions.make(.petals, seed: 8).nature.compactMap({ $0 as? Chimes }).first else { return XCTFail("no chimes") }
        chimes.align(clock: 500)
        let n = Int(soundRate) * 900                           // 15 minutes, a second at a time
        var at = 0
        while at < n {
            let k = min(Int(soundRate), n - at)
            var l = [Float](repeating: 0, count: k), r = l
            chimes.add(into: &l, &r, start: at, count: k)
            at += k
        }
        let atChimes = chimes.rung.map(PetalWind.strength).reduce(0, +) / Double(chimes.rung.count)
        let overall = stride(from: 500.0, to: 1400, by: 1).map(PetalWind.strength).reduce(0, +) / 900
        XCTAssertGreaterThan(chimes.rung.count, 50)
        XCTAssertGreaterThan(atChimes, overall + 0.04, "wind at the chimes \(atChimes), overall \(overall)")
    }

    /// The rain's shower and the petals' wind are the same each day, as the pops, slides and bubbles
    /// are. A break picked up past midnight UTC (4 PM in California) counts its sound from the day
    /// it began and its new screen from today, a day apart; the rain heard and seen, and the wind
    /// the chimes ring with, must still agree.
    func testTheRainAndTheWindAreTheSameEachDay() {
        for clock in [0.0, 37.5, 1234.5, 50_000.25, 86_390.0] {
            XCTAssertEqual(RainShower.intensity(clock + 86_400), RainShower.intensity(clock), accuracy: 1e-9, "rain at \(clock)")
            XCTAssertEqual(PetalWind.strength(clock + 86_400), PetalWind.strength(clock), accuracy: 1e-9, "wind at \(clock)")
            for depth in [0.0, 1, 2] {
                XCTAssertEqual(PetalWind.gust(clock + 86_400, depth: depth), PetalWind.gust(clock, depth: depth), accuracy: 1e-9,
                               "gust at \(clock), depth \(depth)")
            }
        }
    }

    /// The deep's bubbles rise on the scene's clock (DeepBubbles): each cluster is heard when it
    /// leaves its vent on the screen, however the break began.
    func testTheBubblesYouHearAreTheBubblesYouSee() {
        let hour = DeepBubbles.clusters(from: 0, to: 3600)
        XCTAssertTrue(hour.count > 250 && hour.count < 350, "\(hour.count) clusters in an hour")
        XCTAssertTrue(hour.allSatisfy { ($0.vent == 0 || $0.vent == 1) && $0.count >= 5 && $0.count <= 14 })
        XCTAssertTrue(Set(hour.map(\.vent)).count == 2)
        for clock in [0.0, 5555.5] {
            guard let sea = Compositions.make(.deep, seed: 4).nature.compactMap({ $0 as? Undersea }).first else { return XCTFail("no sea") }
            sea.align(clock: clock)
            let n = Int(soundRate) * 60
            var at = 0
            while at < n {
                let k = min(Int(soundRate), n - at)
                var l = [Float](repeating: 0, count: k), r = l
                sea.add(into: &l, &r, start: at, count: k)
                XCTAssertTrue(l.allSatisfy(\.isFinite) && r.allSatisfy(\.isFinite))
                at += k
            }
            let want = DeepBubbles.clusters(from: clock, to: clock + 60).map(\.at)
            XCTAssertEqual(sea.heard.count, want.count, "from \(clock)")
            for (a, b) in zip(sea.heard, want) { XCTAssertEqual(a, b, accuracy: 2 / soundRate) }
        }
    }

    func testThePieceClosesAtHome() {
        for theme in BreakTheme.allCases {
            guard let c = Compositions.make(theme, seed: 4).score as? Composer else { XCTFail("\(theme)"); continue }
            c.end(at: 300)
            let notes = c.notes(until: 330)
            guard let last = c.chordLog.last else { XCTFail("\(theme): no chords"); continue }
            XCTAssertEqual(last.chord.root, c.home.root, "\(theme)")
            XCTAssertEqual(last.chord.tones, c.home.tones, "\(theme)")
            XCTAssertLessThan(last.start, 297, "\(theme): it comes before the end")
            XCTAssertGreaterThanOrEqual(last.start + last.length, 300, "\(theme): it rings through the end")
            XCTAssertLessThan(c.breath(298), 0.2, "\(theme)")
            // Its own bell at the end, in its key (the app's A and E rubbed against some home
            // chords): a singing bowl on the home chord's root, then its fifth.
            let bell = notes.filter { if case .bowl = $0.voice { return $0.at >= 299 && $0.at <= 300 } else { return false } }
            let root = pitchClass(c.home.root)
            XCTAssertEqual(bell.map { pitchClass(69 + 12 * log2($0.freq / 440)) }, [root, (root + 7) % 12], "\(theme)")
            XCTAssertTrue(c.herald(last, voice: .harp, lo: 60, hi: 90, count: 3, gap: 0.1, velocity: 0.3).isEmpty, "\(theme)")
        }
        guard let petals = Compositions.make(.petals, seed: 4).score as? Composer else { return XCTFail("petals") }
        XCTAssertEqual(petals.home.root, 49, "the petals close on D-flat")
    }

    /// The petals' wind chimes are tuned to the piece: no chime rubs (a semitone from a chord tone,
    /// not one itself) against any chord of any part. (F did, over the G-flat chords of B and C.)
    /// Over the one borrowed chord (G-flat minor, in the opening's returns) the chimes ring only
    /// the notes that sit well with it (`Composer.fits`, through `Chimes.fits`), and only there
    /// do they leave any out.
    func testTheChimesSitWellWithEveryChord() {
        let made = Compositions.make(.petals, seed: 1)
        guard let c = made.score as? Composer, let s = c.surprise,
              let chimes = made.nature.compactMap({ $0 as? Chimes }).first, let fits = chimes.fits else { return XCTFail("petals") }
        func rubs(_ note: Double, _ chord: Chord) -> Bool {
            let tones = chord.classes, pc = pitchClass(note)
            return !tones.contains(pc) && (tones.contains((pc + 1) % 12) || tones.contains((pc + 11) % 12))
        }
        for chords in c.progressions {
            for chord in chords {
                for note in DuskGarden.chimes { XCTAssertFalse(rubs(note, chord), "chime \(note) over the chord on \(chord.root)") }
            }
        }
        _ = c.notes(until: 1210)
        var borrowed = 0
        for n in c.chordLog {
            let mid = n.start + n.length / 2
            let ok = DuskGarden.chimes.filter { fits(mid, $0) }
            if n.chord.root == s.chord.root && n.chord.tones == s.chord.tones {
                borrowed += 1
                XCTAssertGreaterThanOrEqual(ok.count, 3, "enough chimes left")
                XCTAssertLessThan(ok.count, DuskGarden.chimes.count, "A-flat and B-flat wait")
                for note in ok { XCTAssertFalse(rubs(note, n.chord), "chime \(note) over the borrowed chord") }
            } else {
                XCTAssertEqual(ok.count, DuskGarden.chimes.count, "every chime fits the chord on \(n.chord.root) at \(Int(mid))")
            }
        }
        XCTAssertGreaterThan(borrowed, 0, "the borrowed chord comes")
    }

    /// A freely ringing note (a plucked string, a bell) that would ring on into a chord it rubs
    /// against is stopped at the change, as a harpist or a guitarist damps a string; damping ends
    /// the sound a tenth of a second later.
    func testPluckedNotesAreDampedBeforeTheyRub() {
        let r = Rendered(left: [Float](repeating: 1, count: Int(soundRate)), right: nil).damped(after: 0.5)
        XCTAssertEqual(r.left.count, Int(0.5 * soundRate) + Int(0.1 * soundRate))
        XCTAssertEqual(r.left[100], 1)
        XCTAssertLessThan(r.left[r.left.count - 1], 0.01)
        for theme in [BreakTheme.fireflies, .hearth] {
            guard let c = Compositions.make(theme, seed: 3).score as? Composer else { XCTFail("\(theme)"); continue }
            let notes = c.notes(until: 600)
            let log = c.chordLog
            var damped = 0
            for e in notes {
                switch e.voice {
                case .harp, .guitar, .pizz: break
                default: continue
                }
                let pc = pitchClass(69 + 12 * log2(e.freq / 440))
                guard let next = log.first(where: { $0.start > e.at + 0.05 && $0.start < e.at + 1 }) else { continue }
                let tones = next.chord.classes
                guard !tones.contains(pc) && (tones.contains((pc + 1) % 12) || tones.contains((pc + 11) % 12)) else { continue }
                guard let d = e.damp else { XCTFail("\(theme): the note at \(e.at) rings on into a chord it rubs against"); continue }
                XCTAssertLessThanOrEqual(e.at + d, next.start + 0.21, "\(theme): stopped at the change")
                damped += 1
            }
            XCTAssertGreaterThan(damped, 0, "\(theme): some notes are damped")
        }
    }

    /// A gesture leads into each new part (and only there): the next chord's notes, rising, the
    /// last one a step before the change; a strum lands on the change itself.
    func testAHeraldLeadsIntoEachNewPart() {
        guard let c = Compositions.make(.fireflies, seed: 2).score as? Composer else { return XCTFail("fireflies") }
        _ = c.notes(until: 400)
        let log = c.chordLog
        guard let last = log.last(where: { $0.part == 0 }), let first = log.first else { return XCTFail("no chords") }
        XCTAssertTrue(c.herald(first, voice: .harp, lo: 62, hi: 86, count: 7, gap: 0.11, velocity: 0.3).isEmpty, "not inside a part")
        let h = c.herald(last, voice: .harp, lo: 62, hi: 86, count: 7, gap: 0.11, velocity: 0.3)
        XCTAssertGreaterThanOrEqual(h.count, 3)
        let end = last.start + last.length
        XCTAssertEqual((h.last?.at ?? 0) + 0.11, end, accuracy: 1e-9)
        let next = c.upcoming(last).classes
        XCTAssertTrue(h.allSatisfy { next.contains(pitchClass(69 + 12 * log2($0.freq / 440))) }, "the next chord's notes")
        XCTAssertEqual(h.map(\.freq), h.map(\.freq).sorted(), "rising")
        let strum = c.herald(last, voice: .guitar, lo: 52, hi: 71, count: 5, gap: 0.05, velocity: 0.3, onBeat: true)
        XCTAssertEqual(strum.first?.at ?? 0, end, accuracy: 1e-9)
    }

    /// A note that would ring on into the next chord and rub against it stops at the change; one
    /// that sits well in the next chord rings on.
    func testNotesStopBeforeTheyRub() {
        guard let c = Compositions.make(.petals, seed: 1).score as? Composer else { return XCTFail("petals") }
        _ = c.notes(until: 1)
        let n = c.now(0.5)   // B-flat minor with C; next, G-flat major 7th (D-flat, F)
        let t = n.start + n.length - 1
        XCTAssertEqual(c.hold(72, at: t, 4, n), 1.05, accuracy: 1e-9)   // C rubs against D-flat
        XCTAssertEqual(c.hold(65, at: t, 4, n), 4)                      // F is in the next chord
        XCTAssertEqual(c.hold(72, at: n.start, 2, n), 2)                // it ends inside its own chord
    }
}
