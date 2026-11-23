import XCTest
@testable import ArenaSound

final class ArenaSoundTests: XCTestCase {
    /// Short sounds of every kind render clean: finite, never above their kind's ceiling, and short.
    func testShortSoundsRenderCleanAndWithinTheirLevel() {
        for cue in [Cue.tap, .toggleOn, .select, .error, .saved, .points, .mark2, .pause, .storyCard, .endEarly] {
            let b = SoundBook.render(cue)
            XCTAssertGreaterThan(b.count, 100, "\(cue)")
            XCTAssertTrue(b.left.allSatisfy(\.isFinite) && b.right.allSatisfy(\.isFinite), "\(cue)")
            let m = SoundMeter.measure(b)
            XCTAssertLessThanOrEqual(m.peakDB, cue.kind.ceiling + 0.01, "\(cue) peak")
            XCTAssertLessThan(m.seconds, 1.5, "\(cue) length")
        }
    }

    /// The same sound renders the same samples every time (seeded noise and phases).
    func testRenderIsDeterministic() {
        XCTAssertEqual(SoundBook.render(.tap, variant: 1).left, SoundBook.render(.tap, variant: 1).left)
        XCTAssertNotEqual(SoundBook.render(.tap, variant: 0).left, SoundBook.render(.tap, variant: 1).left)
    }

    /// Every sound has at least one take, and the chosen take exists.
    func testEveryCueHasItsChosenTake() {
        for cue in Cue.allCases {
            XCTAssertGreaterThan(SoundBook.takes(cue), 0, "\(cue)")
            XCTAssertLessThan(SoundBook.chosen[cue] ?? 0, SoundBook.takes(cue), "\(cue)")
        }
    }

    /// Calm by design: interface sounds are quieter than actions, actions than cues, cues than big moments.
    func testKindsAreOrderedByLevel() {
        let order: [SoundKind] = [.interface, .actions, .cues, .moments]
        for (a, b) in zip(order, order.dropFirst()) {
            XCTAssertLessThan(a.loudness, b.loudness)
            XCTAssertLessThan(a.ceiling, b.ceiling)
        }
    }

    /// The WAV writer makes a valid 16-bit stereo header.
    func testWAVHeader() {
        let d = WAV.data(SoundBook.render(.select))
        XCTAssertEqual(String(decoding: d.prefix(4), as: UTF8.self), "RIFF")
        XCTAssertEqual(String(decoding: d[8..<12], as: UTF8.self), "WAVE")
        XCTAssertEqual(d.count, 44 + SoundBook.render(.select).count * 4)
    }

    /// The meter: a 1 kHz sine at -6 dBFS reads about -6 dB peak, its centroid near 1 kHz.
    func testMeterOnASine() {
        let n = Int(soundRate)
        var l = [Float](repeating: 0, count: n)
        for i in 0..<n { l[i] = Float(0.5 * sin(2 * Double.pi * 1000 * Double(i) / soundRate)) }
        let m = SoundMeter.measure(StereoBuffer(left: l, right: l))
        XCTAssertEqual(m.peakDB, -6.02, accuracy: 0.1)
        XCTAssertEqual(m.centroid, 1000, accuracy: 60)
        XCTAssertLessThan(m.highShare, 0.01)
    }
}
