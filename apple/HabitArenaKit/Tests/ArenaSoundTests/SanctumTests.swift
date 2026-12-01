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

    /// The bed is an open fifth: in every bar the organ plays two notes, seven semitones apart
    /// (no third, as in plainchant's organum), and the drone under it is always D.
    func testTheBedIsAnOpenFifthOverADrone() {
        let notes = SanctumStream.score(seed: 4, seconds: 480)
        for bar in 0..<30 {
            let t0 = Double(bar) * SanctumScore.bar, t1 = t0 + SanctumScore.bar
            let organ = notes.filter { $0.voice == "organ" && $0.at >= t0 && $0.at < t1 }.map(\.midi).sorted()
            XCTAssertEqual(organ.count, 2, "bar \(bar)")
            if organ.count == 2 { XCTAssertEqual(organ[1] - organ[0], 7, accuracy: 0.01, "bar \(bar)") }
            let drone = notes.filter { $0.voice == "sub" && $0.at >= t0 && $0.at < t1 }
            XCTAssertEqual(drone.map { Int($0.midi.rounded()) }, [38], "bar \(bar)")
        }
    }

    /// It comes home: every fourth bar rests on D, with a bowl, and no place is heard twice in a row
    /// (outside the return home).
    func testItComesHomeEveryFourthBar() {
        let notes = SanctumStream.score(seed: 6, seconds: 640)
        var roots: [Int] = []
        for bar in 0..<40 {
            let t0 = Double(bar) * SanctumScore.bar
            let organ = notes.filter { $0.voice == "organ" && $0.at >= t0 && $0.at < t0 + SanctumScore.bar }.map(\.midi).min() ?? 0
            roots.append(Int(organ.rounded()))
            let bowls = notes.filter { $0.voice == "bowl" && $0.at >= t0 && $0.at < t0 + SanctumScore.bar }.count
            XCTAssertEqual(bowls, bar % 4 == 0 ? 1 : 0, "bar \(bar)")
            if bar % 4 == 0 { XCTAssertEqual(roots[bar], 62, "bar \(bar)") }
        }
        for (a, b) in zip(roots, roots.dropFirst()) where a != 62 { XCTAssertNotEqual(a, b) }
        XCTAssertGreaterThanOrEqual(Set(roots).count, 4)
    }

    /// Both parts render clean (finite, under the ceiling, not silent) and the same each time.
    func testBothPartsRenderCleanAndRepeatably() {
        for part in [SanctumStream.Part.music, .water] {
            let a = take(SanctumStream(part, seed: 5), seconds: 24), b = take(SanctumStream(part, seed: 5), seconds: 24)
            XCTAssertTrue(a.left.allSatisfy(\.isFinite) && a.right.allSatisfy(\.isFinite), "\(part)")
            XCTAssertLessThan(a.peak, 0.9, "\(part)")
            XCTAssertGreaterThan(rms(a.left[Int(8 * soundRate)...]), 0.0005, "\(part)")
            XCTAssertEqual(a.left, b.left, "\(part)")
            XCTAssertEqual(a.right, b.right, "\(part)")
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
        for part in [SanctumStream.Part.music, .water] {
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
                          .sanctumPray, .sanctumChant, .sanctumAnswer, .sanctumRecall, .sanctumRelease, .sanctumBless]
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
        XCTAssertGreaterThan(seconds[.sanctumChant] ?? 0, 8)
        XCTAssertLessThan(seconds.values.max() ?? 99, 13)
    }

    /// Pointing at things never sounds mechanical: three notes in turn.
    func testHoverHasThreeNotes() {
        XCTAssertEqual(SoundBook.variants(.sanctumHover), 3)
        XCTAssertNotEqual(SoundBook.render(.sanctumHover, variant: 0).left, SoundBook.render(.sanctumHover, variant: 1).left)
        XCTAssertNotEqual(SoundBook.render(.sanctumHover, variant: 1).left, SoundBook.render(.sanctumHover, variant: 2).left)
    }
}
