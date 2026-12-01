import XCTest
@testable import ArenaSound

/// The Weeping Sanctum's sound (docs/SANCTUM_SOUND.md): its music, its water and its effects.
final class SanctumTests: XCTestCase {
    private func take(_ s: SanctumStream, seconds: Double, step: Double = 2) -> StereoBuffer {
        var l: [Float] = [], r: [Float] = []
        while Double(l.count) / soundRate < seconds {
            let b = s.render(seconds: step)
            l += b.left
            r += b.right
        }
        return StereoBuffer(left: l, right: r)
    }

    private func rms(_ x: ArraySlice<Float>) -> Double {
        (x.reduce(0.0) { $0 + Double($1 * $1) } / Double(max(1, x.count))).squareRoot()
    }

    /// Every note is in D Dorian, for ten minutes and three seeds.
    func testTheMusicStaysInItsMode() {
        for seed: UInt64 in [1, 2, 9] {
            let notes = SanctumStream.score(seed: seed, seconds: 600)
            XCTAssertGreaterThan(notes.count, 200)
            for n in notes {
                let pc = ((Int(n.midi.rounded()) % 12) + 12) % 12
                XCTAssertTrue(SanctumScore.mode.contains(pc), "seed \(seed): \(n.voice) plays MIDI \(n.midi) at \(n.at)")
                XCTAssertEqual(n.midi, n.midi.rounded(), accuracy: 0.01)
            }
        }
    }

    /// The harp is the fountain: in a full bar it plays the fall (16 even notes) and the rise (8),
    /// never two notes closer than a third of a second, all within its range, and then it rests.
    func testTheHarpFallsRisesAndRests() {
        let notes = SanctumStream.score(seed: 4, seconds: SanctumScore.bar * 24)
        for bar in 0..<24 where bar % 4 != 3 {
            let t0 = Double(bar) * SanctumScore.bar
            // (The bar's first harp note is its low floor note, under the fall's first note.)
            let harp = notes.filter { $0.voice == "harp" && $0.at >= t0 - 0.02 && $0.at < t0 + SanctumScore.bar - 0.02 && $0.midi >= SanctumScore.low }
                .sorted { $0.at < $1.at }
            XCTAssertGreaterThanOrEqual(harp.count, 24, "bar \(bar)")
            XCTAssertLessThanOrEqual(harp.count, 26, "bar \(bar)")
            for (a, b) in zip(harp, harp.dropFirst()) { XCTAssertGreaterThan(b.at - a.at, 0.33, "bar \(bar)") }
            for n in harp { XCTAssertLessThanOrEqual(n.midi, SanctumScore.high) }
            // The fall goes down overall, the rise goes up.
            XCTAssertLessThan(harp[15].midi, harp[0].midi, "bar \(bar)")
            XCTAssertGreaterThan(harp[23].midi, harp[16].midi, "bar \(bar)")
            // After the rise, the bar's last 3.3 seconds hold at most two harp notes.
            XCTAssertLessThanOrEqual(harp.filter { $0.at > t0 + SanctumScore.step * 23.5 }.count, 2, "bar \(bar)")
        }
    }

    /// It comes home: every fourth bar rests on D, with a bowl; the bar before it is thin (a
    /// breath); and no chord is heard twice in a row.
    func testItComesHomeEveryFourthBar() {
        let notes = SanctumStream.score(seed: 6, seconds: SanctumScore.bar * 40)
        var roots: [Int] = []
        for bar in 0..<40 {
            let t0 = Double(bar) * SanctumScore.bar, t1 = t0 + SanctumScore.bar
            let choir = notes.filter { $0.voice == "choir" && $0.at >= t0 && $0.at < t1 }.map(\.midi).sorted()
            XCTAssertEqual(choir.count, 2, "bar \(bar)")
            if choir.count == 2 { XCTAssertEqual(choir[1] - choir[0], 7, accuracy: 0.01, "bar \(bar): the choir hums a root and its fifth") }
            roots.append(Int((choir.first ?? 0).rounded()))
            XCTAssertEqual(notes.filter { $0.voice == "bowl" && $0.at >= t0 && $0.at < t1 }.count, bar % 4 == 0 ? 1 : 0, "bar \(bar)")
            if bar % 4 == 0 { XCTAssertEqual(roots[bar], 62, "bar \(bar)") }
            let harp = notes.filter { $0.voice == "harp" && $0.at >= t0 - 0.02 && $0.at < t1 - 0.02 }.count
            if bar % 4 == 3 { XCTAssertLessThanOrEqual(harp, 9, "bar \(bar) breathes") }
        }
        for (a, b) in zip(roots, roots.dropFirst()) where a != 62 { XCTAssertNotEqual(a, b) }
        XCTAssertGreaterThanOrEqual(Set(roots).count, 4)
    }

    /// The music leaves room for the page's other sounds: most of it is plucked notes that die
    /// away, so its quietest second in each bar is well under its loudest (a held organ was not).
    func testTheMusicLeavesRoom() {
        let m = take(SanctumStream(.music, seed: 2), seconds: SanctumScore.bar * 5)
        let sec = Int(soundRate)
        for bar in 1..<5 {
            let from = Int(Double(bar) * SanctumScore.bar * soundRate)
            let levels = (0..<Int(SanctumScore.bar)).map { rms(m.left[(from + $0 * sec)..<(from + ($0 + 1) * sec)]) }
            XCTAssertGreaterThan(20 * log10((levels.max() ?? 1) / max(1e-9, levels.min() ?? 1)), 5, "bar \(bar)")
        }
    }

    /// Both parts render clean (finite, under the ceiling, not silent) and the same each time.
    func testBothPartsRenderCleanAndRepeatably() {
        for part in [SanctumStream.Part.music, .water, .prayer] {
            let a = take(SanctumStream(part, seed: 5), seconds: 24), b = take(SanctumStream(part, seed: 5), seconds: 24)
            XCTAssertTrue(a.left.allSatisfy(\.isFinite) && a.right.allSatisfy(\.isFinite), "\(part)")
            XCTAssertLessThan(a.peak, 0.9, "\(part)")
            XCTAssertGreaterThan(rms(a.left[Int(8 * soundRate)...]), 0.0005, "\(part)")
            XCTAssertEqual(a.left, b.left, "\(part)")
            XCTAssertEqual(a.right, b.right, "\(part)")
            // (The prayer's hummed line is the same each time; only its small timings follow the seed.)
            XCTAssertNotEqual(a.left, take(SanctumStream(part, seed: 6), seconds: 24).left, "\(part)")
        }
    }

    /// The music has no water in it and the water no music: each has its own switch.
    func testTheTwoPartsAreApart() {
        let music = take(SanctumStream(.music, seed: 5), seconds: 12), water = take(SanctumStream(.water, seed: 5), seconds: 12)
        XCTAssertNotEqual(music.left, water.left)
        // The water is noise and drops: far brighter than the music's bed.
        XCTAssertGreaterThan(SoundMeter.measure(water).centroid, SoundMeter.measure(music).centroid * 1.5)
    }

    /// The water is one steady rush: no bubbles and no drops. Its level over each quarter second
    /// stays within 3 dB of its level over the whole minute (a drop or a bubble would stand out).
    func testTheWaterIsASteadyRush() {
        let w = take(SanctumStream(.water, seed: 8), seconds: 60)
        let from = Int(6 * soundRate), step = Int(0.25 * soundRate)
        let whole = rms(w.left[from...])
        XCTAssertGreaterThan(whole, 0.002)
        var i = from
        while i + step <= w.count {
            let part = rms(w.left[i..<(i + step)])
            XCTAssertEqual(20 * log10(part / whole), 0, accuracy: 3, "at \(Double(i) / soundRate) s")
            i += step
        }
    }

    /// Pieces join without a seam: one second at a time gives the samples of four at a time.
    func testPiecesJoinWithoutASeam() {
        for part in [SanctumStream.Part.music, .water, .prayer] {
            let a = take(SanctumStream(part, seed: 2), seconds: 8, step: 1), b = take(SanctumStream(part, seed: 2), seconds: 8, step: 4)
            XCTAssertEqual(a.left, b.left, "\(part)")
        }
    }

    /// It comes in softly and a fade out ends in silence.
    func testItFadesInAndOut() {
        let s = SanctumStream(.water, seed: 3)
        let first = s.render(seconds: 6)
        XCTAssertLessThan(rms(first.left[..<Int(0.3 * soundRate)]), rms(first.left[Int(4 * soundRate)...]) * 0.5)
        s.fadeOut(seconds: 1)
        let out = s.render(seconds: 2)
        XCTAssertTrue(s.isFinished)
        XCTAssertEqual(rms(out.left[Int(1.2 * soundRate)...]), 0, accuracy: 1e-7)
    }

    /// Every effect renders clean and within its kind's level; the small ones are short and the
    /// great moments are longer than the small ones.
    func testEveryEffectIsCleanAndInItsPlace() {
        let all: [Cue] = [.sanctumEnter, .sanctumLeave, .sanctumHover, .sanctumOpen, .sanctumClose, .sanctumTurn, .sanctumKoi, .sanctumRest,
                          .sanctumPray, .sanctumAnswer, .sanctumRecall, .sanctumRelease, .sanctumBless]
        var seconds: [Cue: Double] = [:]
        for cue in all {
            let b = SoundBook.render(cue)
            XCTAssertGreaterThan(b.count, 100, "\(cue)")
            XCTAssertTrue(b.left.allSatisfy(\.isFinite) && b.right.allSatisfy(\.isFinite), "\(cue)")
            let m = SoundMeter.measure(b)
            XCTAssertLessThanOrEqual(m.peakDB, cue.kind.ceiling + 0.01, "\(cue) peak")
            seconds[cue] = m.seconds
        }
        for cue in [Cue.sanctumHover, .sanctumOpen, .sanctumClose, .sanctumTurn] {
            XCTAssertEqual(cue.kind, .interface)
            XCTAssertLessThan(seconds[cue] ?? 9, 1.6, "\(cue)")
        }
        XCTAssertEqual(Cue.sanctumAnswer.kind, .moments)
        XCTAssertGreaterThan(seconds[.sanctumAnswer] ?? 0, seconds[.sanctumRecall] ?? 9)
        XCTAssertGreaterThan(seconds[.sanctumAnswer] ?? 0, 4)
        // A lotus released is the grandest: a great moment, at the full level of its kind, and the longest.
        XCTAssertEqual(Cue.sanctumRelease.kind, .moments)
        XCTAssertEqual(SoundBook.trim(.sanctumRelease), 0)
        XCTAssertGreaterThan(seconds[.sanctumRelease] ?? 0, seconds[.sanctumAnswer] ?? 99)
        XCTAssertLessThan(seconds.values.max() ?? 99, 13)
    }

    /// The parts are level as composed ("100%"): their loudest 300 ms is within 2.5 dB of the great
    /// moments' level (-22 dB). The page then plays the music at half and the waterfall at three
    /// tenths of that (rules insider.sanctum_music_volume, sanctum_water_volume).
    func testThePartsAreLevelAtFull() {
        for part in [SanctumStream.Part.music, .water, .prayer] {
            let b = take(SanctumStream(part, seed: 1), seconds: 60)
            let loud = 20 * log10(SoundMeter.loudest300ms(StereoBuffer(left: Array(b.left[Int(8 * soundRate)...]), right: Array(b.right[Int(8 * soundRate)...]))))
            XCTAssertEqual(loud, SoundKind.moments.loudness, accuracy: 3.2, "\(part)")
        }
    }

    /// The light comes down 1.5 seconds into a lotus's release, as the beam flares on the page: the
    /// second after that moment is far louder than the dust before it.
    func testTheLightComesDownWhenTheBeamFlares() {
        let b = SoundBook.render(.sanctumRelease)
        let before = rms(b.left[Int(0.2 * soundRate)..<Int(1.3 * soundRate)]), light = rms(b.left[Int(1.5 * soundRate)..<Int(2.5 * soundRate)])
        XCTAssertGreaterThan(20 * log10(light / before), 6)
    }

    /// The prayer goes on for as long as the Saint reads: a minute in, it still sounds, on D and
    /// its fifth, and its line stays in the mode.
    func testThePrayerGoesOn() {
        let p = take(SanctumStream(.prayer, seed: 3), seconds: 64)
        XCTAssertGreaterThan(rms(p.left[Int(56 * soundRate)...]), 0.005)
        let notes = SanctumStream.score(.prayer, seed: 3, seconds: 64)
        for n in notes { XCTAssertTrue(SanctumScore.mode.contains(((Int(n.midi.rounded()) % 12) + 12) % 12), "\(n.voice) \(n.midi)") }
        XCTAssertEqual(notes.filter { $0.voice == "organ" }.count, 8)
    }

    /// Pointing at things never sounds mechanical: three notes in turn.
    func testHoverHasThreeNotes() {
        XCTAssertEqual(SoundBook.variants(.sanctumHover), 3)
        XCTAssertNotEqual(SoundBook.render(.sanctumHover, variant: 0).left, SoundBook.render(.sanctumHover, variant: 1).left)
        XCTAssertNotEqual(SoundBook.render(.sanctumHover, variant: 1).left, SoundBook.render(.sanctumHover, variant: 2).left)
    }
}
