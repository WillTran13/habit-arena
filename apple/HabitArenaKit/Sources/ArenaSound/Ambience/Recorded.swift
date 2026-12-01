// A break theme played from recorded music (docs/SOUND_REVAMP_PLAN.md, section 5): Will's takes,
// made with Gemini (Lyria 3 Pro), cut and levelled by apple/tools/sound/build_break.py. Only the
// takes play: the coded nature (birds, chimes, the stream ...) is left out (Will, December 1, 2026),
// unless a theme's sounds.json asks for it ("nature": true).
//
// No loop: the bodies (each about 2:50) play in a shuffled order, each joined to the next with an
// equal-power crossfade, and the closing begins so that it ends when the break ends, with the
// theme's own bell on its home note. The same seed gives the same order, so a break picked up
// later (after Esc, a new output) plays what it would have played at that moment.

import Foundation

/// When each recorded piece plays in a break.
public enum RecordedPlan {
    /// One piece's turn: piece `piece` (a body's index, or the bodies' count for the closing)
    /// starts at `at` seconds into the break, from its own beginning, and plays for `length`
    /// seconds; it fades in over `fadeIn` and out over its last `fadeOut` seconds (equal power).
    public struct Span: Equatable, Sendable {
        public let piece: Int
        public let at: Double
        public let length: Double
        public let fadeIn: Double
        public let fadeOut: Double
    }

    /// The turns from the start of a break: bodies in a shuffled order (PieceDeck), each joined to
    /// the next over `crossfade` seconds; with an `ending` and a `closing`, the closing starts
    /// `closing` seconds before the end (and the body playing then fades out under it). Without
    /// an ending, bodies until `until`.
    public static func spans(bodies: [Double], closing: Double?, crossfade x: Double, ending: Double?, seed: UInt64,
                             until: Double) -> [Span] {
        guard !bodies.isEmpty else { return [] }
        var deck = PieceDeck(count: bodies.count, order: .shuffled, seed: seed)
        let closeAt = closing.flatMap { c in ending.map { max(0, $0 - c) } }
        var out: [Span] = []
        var t = 0.0
        while true {
            let k = deck.next()
            let d = max(2 * x, bodies[k])
            let fadeIn = out.isEmpty ? 0 : x
            if let c = closeAt, let close = closing, t + d - x >= c {
                // The closing comes in during this body: the body fades out under it.
                out.append(Span(piece: k, at: t, length: max(x, c + x - t), fadeIn: min(fadeIn, max(0, c - t)), fadeOut: x))
                out.append(Span(piece: bodies.count, at: c, length: close, fadeIn: c > 0 ? x : 0, fadeOut: 0))
                return out
            }
            out.append(Span(piece: k, at: t, length: d, fadeIn: fadeIn, fadeOut: x))
            t += d - x
            if closeAt == nil && t >= until { return out }
            if out.count > 10_000 { return out }
        }
    }
}

/// Mixes the spans of a plan from a reader of the pieces' samples, at `soundRate`.
final class RecordedMix {
    private struct Turn { let piece: Int; let at: Int; let length: Int; let fadeIn: Int; let fadeOut: Int }
    private let turns: [Turn]
    /// (piece, first frame, count) -> up to `count` frames of left and right.
    private let read: (Int, Int, Int) -> ([Float], [Float])

    init(_ spans: [RecordedPlan.Span], read: @escaping (Int, Int, Int) -> ([Float], [Float])) {
        func f(_ s: Double) -> Int { Int((s * soundRate).rounded()) }
        turns = spans.map { Turn(piece: $0.piece, at: f($0.at), length: f($0.length), fadeIn: f($0.fadeIn), fadeOut: f($0.fadeOut)) }
        self.read = read
    }

    /// `n` frames from frame `t0` of the break.
    func render(from t0: Int, frames n: Int) -> (left: [Float], right: [Float]) {
        var l = [Float](repeating: 0, count: n), r = l
        let t1 = t0 + n
        for s in turns where s.at < t1 && s.at + s.length > t0 {
            let a = max(t0, s.at), b = min(t1, s.at + s.length)
            let off = a - s.at
            let (pl, pr) = read(s.piece, off, b - a)
            let outFrom = s.length - s.fadeOut
            for i in 0..<min(pl.count, b - a) {
                let local = off + i
                var g = 1.0
                if s.fadeIn > 0, local < s.fadeIn { g *= sin(Double.pi / 2 * Double(local) / Double(s.fadeIn)) }
                if s.fadeOut > 0, local > outFrom { g *= cos(Double.pi / 2 * min(1, Double(local - outFrom) / Double(s.fadeOut))) }
                l[a - t0 + i] += pl[i] * Float(g)
                r[a - t0 + i] += (i < pr.count ? pr[i] : pl[i]) * Float(g)
            }
        }
        return (l, r)
    }
}

/// A break's sound from recorded music and coded nature, piece by piece, for as long as the break
/// lasts (the recorded counterpart of AmbienceStream). Not thread-safe: use it from one queue.
public final class RecordedBreakStream {
    /// A break theme's recorded music, as built (apple/Sound/Breaks/<theme>/sounds.json).
    public struct Music: Sendable {
        public var bodies: [Double]       // seconds of each body
        public var closing: Double?       // seconds of the closing
        public var crossfade: Double
        public var home: Double           // MIDI: the closing's home note (the end bell rings on it, then its fifth)
        public var chimes: [Double]?      // MIDI: the chimes' notes in the music's key (the petals), if its nature plays
        public var nature: Bool           // the coded nature plays under the takes (off by default)
        public init(bodies: [Double], closing: Double?, crossfade: Double, home: Double, chimes: [Double]?, nature: Bool = false) {
            self.bodies = bodies; self.closing = closing; self.crossfade = crossfade; self.home = home; self.chimes = chimes
            self.nature = nature
        }
    }

    public let theme: BreakTheme
    private let nature: AmbienceStream?
    private let mix: RecordedMix
    private let from: Int
    private let fresh: Bool
    private let fadeIn: Int
    private let ending: Int?
    private let bell: StereoBuffer?
    private var done = 0
    private var fadeOutAt: Int?
    private var fadeOutSamples = 1

    /// The music's turns, for the tests and the tool.
    public let spans: [RecordedPlan.Span]

    /// As AmbienceStream: `from` seconds into the break, `ending` when it ends, `sceneClock` the
    /// scene's clock at its start. `read(piece, frame, count)` gives a piece's samples at
    /// `soundRate` (piece = a body's index, or the bodies' count for the closing).
    public init(theme: BreakTheme, music: Music, seed: UInt64 = 1, from: Double = 0, ending: Double? = nil, sceneClock: Double = 0,
                read: @escaping (Int, Int, Int) -> ([Float], [Float])) {
        self.theme = theme
        nature = music.nature ? AmbienceStream(theme: theme, seed: seed, parts: .nature, from: from, ending: ending, sceneClock: sceneClock, chimes: music.chimes) : nil
        let until = (ending ?? (max(0, from) + 4 * 3600)) + 1
        spans = RecordedPlan.spans(bodies: music.bodies, closing: music.closing, crossfade: music.crossfade, ending: ending,
                                   seed: seed, until: until)
        mix = RecordedMix(spans, read: read)
        self.from = Int((max(0, from) * soundRate).rounded())
        fresh = max(0, from) < 3
        // A fresh break: the music comes in over 3 seconds (the pieces begin mid-phrase); a break
        // picked up: over 1.5.
        fadeIn = Int((fresh ? 3.0 : 1.5) * soundRate)
        self.ending = ending.map { Int(($0 * soundRate).rounded()) }
        if ending != nil {
            // The theme's own bell at the end, in its key, as the coded pieces ring it: a singing
            // bowl on the home note half a second before the end, then its fifth.
            var b = StereoBuffer(seconds: 0.001)
            b.add(Instrument.bowl(hz(music.home), t60: 7, mallet: 1600, seed: seed), at: 0, gain: 0.22, pan: -0.1)
            b.add(Instrument.bowl(hz(music.home + 7), t60: 7, mallet: 1600, seed: seed &+ 1), at: 0.25, gain: 0.18, pan: 0.1)
            bell = Reverb.apply(b, Reverb.temple, tail: 2)
        } else {
            bell = nil
        }
    }

    /// Seconds rendered so far.
    public var seconds: Double { Double(done) / soundRate }

    public var isFinished: Bool {
        guard let at = fadeOutAt else { return false }
        return done >= at + fadeOutSamples
    }

    public func fadeOut(seconds: Double) {
        guard fadeOutAt == nil else { return }
        fadeOutAt = done
        fadeOutSamples = max(1, Int(seconds * soundRate))
    }

    public func render(seconds: Double) -> StereoBuffer { render(frames: max(1, Int(seconds * soundRate))) }

    public func render(frames n: Int) -> StereoBuffer {
        let t0 = from + done
        var (l, r) = mix.render(from: t0, frames: n)
        // The music's entrance.
        if done < fadeIn {
            for i in 0..<min(n, fadeIn - done) {
                let x = Float(done + i) / Float(fadeIn)
                let g = x * x * (3 - 2 * x)
                l[i] *= g; r[i] *= g
            }
        }
        // The end bell, where it falls in this piece.
        if let e = ending, let bell {
            let b0 = e - Int(0.5 * soundRate)
            for i in 0..<n {
                let k = t0 + i - b0
                guard k >= 0 else { continue }
                if k >= bell.count { break }
                l[i] += bell.left[k]; r[i] += bell.right[k]
            }
        }
        let nat = nature?.render(frames: n)
        for i in 0..<n {
            let s = done + i
            var g: Float = 1
            if let at = fadeOutAt, s >= at {
                let x = Float(s - at) / Float(fadeOutSamples)
                g = x >= 1 ? 0 : 1 - x * x * (3 - 2 * x)
            }
            l[i] = softLimit((l[i] + (nat?.left[i] ?? 0)) * g)
            r[i] = softLimit((r[i] + (nat?.right[i] ?? 0)) * g)
        }
        done += n
        return StereoBuffer(left: l, right: r)
    }
}
