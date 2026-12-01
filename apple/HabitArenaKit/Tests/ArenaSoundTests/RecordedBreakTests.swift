import XCTest
@testable import ArenaSound

/// A break played from recorded music (RecordedPlan, RecordedBreakStream).
final class RecordedBreakTests: XCTestCase {
    let bodies = [153.0, 169.0, 177.5, 167.0]
    let music = RecordedBreakStream.Music(bodies: [153.0, 169.0, 177.5, 167.0], closing: 40.5, crossfade: 6, home: 65,
                                          chimes: [89, 91, 93, 96, 98])

    /// A fake piece: steady noise at a level of its own (-26 dB RMS), different for each piece.
    func reader(_ lengths: [Double]) -> (Int, Int, Int) -> ([Float], [Float]) {
        return { piece, start, count in
            let total = Int(lengths[piece] * soundRate)
            let k = max(0, min(count, total - start))
            // Each frame has one fixed value (as a file does), whatever the read starts at.
            let l = (0..<k).map { i -> Float in
                var h = UInt64(piece &* 0x9E37_79B9 &+ start + i) &* 0xD1B5_4A32_D192_ED03
                h ^= h >> 29; h = h &* 0xBF58_476D_1CE4_E5B9; h ^= h >> 32
                return Float(Double(h % 2_000_001) / 1_000_000 - 1) * 0.05 * Float(3.0.squareRoot())
            }
            return (l, l)
        }
    }

    private func rms(_ x: ArraySlice<Float>) -> Double { 20 * log10(max(1e-12, (x.reduce(0.0) { $0 + Double($1 * $1) } / Double(max(1, x.count))).squareRoot())) }

    /// The closing ends when the break ends; every body before it joins the next over 6 seconds.
    func testTheClosingEndsWithTheBreak() {
        for minutes in [5.0, 10, 15, 20] {
            let end = minutes * 60
            let s = RecordedPlan.spans(bodies: bodies, closing: 40.5, crossfade: 6, ending: end, seed: 7, until: end + 1)
            let close = s.last!
            XCTAssertEqual(close.piece, bodies.count, "\(minutes) min")
            XCTAssertEqual(close.at + close.length, end, accuracy: 1e-6, "\(minutes) min")
            XCTAssertEqual(s[0].at, 0)
            XCTAssertEqual(s[0].fadeIn, 0)
            for (a, b) in zip(s, s.dropFirst()) {
                XCTAssertEqual(a.at + a.length - a.fadeOut, b.at, accuracy: 1e-6, "\(minutes) min: the joins overlap by the crossfade")
                XCTAssertEqual(b.fadeIn, 6, accuracy: 1e-6)
            }
            XCTAssertTrue(s.dropLast().allSatisfy { $0.length <= 177.5 + 1e-6 }, "a body never plays past its own end")
        }
    }

    /// Bodies rotate: never the same twice in a row, and each once before any comes back.
    func testTheBodiesRotate() {
        let s = RecordedPlan.spans(bodies: bodies, closing: 40.5, crossfade: 6, ending: 3600, seed: 11, until: 3601).dropLast().map(\.piece)
        for (a, b) in zip(s, s.dropFirst()) { XCTAssertNotEqual(a, b) }
        for r in stride(from: 0, to: s.count - 4, by: 4) { XCTAssertEqual(Set(s[r..<r + 4]), Set(0..<4)) }
    }

    /// The same seed, the same plan; another seed, another order.
    func testTheSeedDecidesThePlan() {
        let a = RecordedPlan.spans(bodies: bodies, closing: 40.5, crossfade: 6, ending: 1200, seed: 3, until: 1201)
        XCTAssertEqual(a, RecordedPlan.spans(bodies: bodies, closing: 40.5, crossfade: 6, ending: 1200, seed: 3, until: 1201))
        let orders = Set((1...12).map { RecordedPlan.spans(bodies: bodies, closing: 40.5, crossfade: 6, ending: 1200, seed: $0, until: 1201).map(\.piece) })
        XCTAssertGreaterThan(orders.count, 4)
    }

    /// Across a join the level holds (equal power): no second dips or swells by more than 2 dB.
    func testTheJoinsHoldTheLevel() {
        let s = RecordedBreakStream(theme: .petals, music: music, seed: 5, from: 0, ending: 600, read: reader(bodies + [40.5]))
        let mixOnly = RecordedMix(s.spans, read: reader(bodies + [40.5]))
        let (l, _) = mixOnly.render(from: 0, frames: Int(590 * soundRate))
        let sec = Int(soundRate)
        for t in 4..<585 {
            XCTAssertEqual(rms(l[(t * sec)..<((t + 1) * sec)]), -26, accuracy: 2, "second \(t)")
        }
    }

    /// A break picked up later plays the same music it would have played at that moment.
    func testAPickedUpBreakPlaysWhatItWouldHave() {
        let read = reader(bodies + [40.5])
        let whole = RecordedMix(RecordedPlan.spans(bodies: bodies, closing: 40.5, crossfade: 6, ending: 900, seed: 9, until: 901), read: read)
        let (a, _) = whole.render(from: 0, frames: Int(400 * soundRate))
        let (b, _) = whole.render(from: Int(300 * soundRate), frames: Int(100 * soundRate))
        XCTAssertTrue(Array(a[Int(300 * soundRate)...]) == b, "the picked-up music differs")
    }

    /// The whole stream: clean, the nature under the music, the bell at the end, and silence after a fade out.
    func testTheStreamRendersCleanWithItsBell() {
        let s = RecordedBreakStream(theme: .petals, music: music, seed: 2, from: 280, ending: 300, read: reader(bodies + [40.5]))
        var l: [Float] = []
        while l.count < Int(23 * soundRate) { l += s.render(seconds: 1).left }
        XCTAssertTrue(l.allSatisfy(\.isFinite))
        XCTAssertLessThan(l.map(abs).max() ?? 1, 0.99)
        // The bell rings half a second before the end (20 s in): the half second after it is louder than the one before.
        let at = Int(19.5 * soundRate), h = Int(0.4 * soundRate)
        XCTAssertGreaterThan(rms(l[at..<(at + h)]), rms(l[(at - h)..<at]) + 1)
        s.fadeOut(seconds: 0.5)
        _ = s.render(seconds: 1)
        XCTAssertTrue(s.isFinished)
    }

    /// Only the takes play (Will, December 1, 2026): with silent takes, the stream is silent but for
    /// the end bell; the coded nature (the petals' birds and chimes) comes back only when asked for.
    func testOnlyTheTakesPlay() {
        let silent: (Int, Int, Int) -> ([Float], [Float]) = { _, _, c in ([Float](repeating: 0, count: c), [Float](repeating: 0, count: c)) }
        func peak(_ m: RecordedBreakStream.Music) -> Float {
            let s = RecordedBreakStream(theme: .petals, music: m, seed: 3, from: 0, ending: 600, read: silent)
            var l: [Float] = []
            while l.count < Int(60 * soundRate) { l += s.render(seconds: 2).left }
            return l.map(abs).max() ?? 0
        }
        XCTAssertEqual(peak(music), 0)
        var withNature = music
        withNature.nature = true
        XCTAssertGreaterThan(peak(withNature), 1e-4)
    }

    /// The petals' chimes in the recorded music's key: the nature renders clean with them.
    func testThePetalsChimesCanBeRetuned() {
        let n = AmbienceStream(theme: .petals, seed: 4, parts: .nature, chimes: [89, 91, 93, 96, 98])
        var l: [Float] = []
        while l.count < Int(60 * soundRate) { l += n.render(seconds: 2).left }
        XCTAssertTrue(l.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(rms(l[Int(10 * soundRate)...]), -70)
    }
}
