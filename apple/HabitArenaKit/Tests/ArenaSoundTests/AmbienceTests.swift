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
}
