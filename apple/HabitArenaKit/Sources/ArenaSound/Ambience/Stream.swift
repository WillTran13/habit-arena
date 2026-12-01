// One break sound, made piece by piece for as long as the break lasts (docs/BREAK_THEMES.md).
// A score decides which notes play when; each note is rendered whole and added at its time; a
// nature layer runs sample by sample beneath; a reverb gives the room. Nothing is looped, so
// there is no seam however long it runs. The same theme and seed always give the same samples.

import Foundation

// MARK: - Small helpers

/// MIDI note number to frequency (A4 = 69 = 440 Hz).
@inline(__always) func hz(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }

/// A smooth step from 0 (x <= a) to 1 (x >= b).
@inline(__always) func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
    if x <= a { return 0 }
    if x >= b { return 1 }
    let t = (x - a) / (b - a)
    return t * t * (3 - 2 * t)
}

/// A soft ceiling: unchanged below 0.6, then bends smoothly toward 0.98.
@inline(__always) func softLimit(_ x: Float) -> Float {
    let a = abs(x)
    if a <= 0.6 { return x }
    let y = 0.6 + 0.38 * tanh((a - 0.6) / 0.38)
    return x < 0 ? -y : y
}

/// A band-limited sawtooth sample (PolyBLEP) for phase `t` in 0 ..< 1 and step `dt`.
@inline(__always) func blepSaw(_ t: Double, _ dt: Double) -> Double {
    var v = 2 * t - 1
    if t < dt { let x = t / dt; v -= x + x - x * x - 1 }
    else if t > 1 - dt { let x = (t - 1) / dt; v -= x * x + x + x + 1 }
    return v
}

/// Seeded dice for scores and nature: the same seed, the same sound.
struct Dice {
    private var n: Noise
    init(_ seed: UInt64) { n = Noise(seed: seed) }
    mutating func unit() -> Double { n.unit() }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * n.unit() }
    /// A whole number in a ... b.
    mutating func int(_ a: Int, _ b: Int) -> Int { a + min(b - a, Int(n.unit() * Double(b - a + 1))) }
    mutating func chance(_ p: Double) -> Bool { n.unit() < p }
    mutating func pick<T>(_ xs: [T]) -> T { xs[min(xs.count - 1, Int(n.unit() * Double(xs.count)))] }
    mutating func white() -> Double { n.white() }
    mutating func pink() -> Double { n.pink() }
    /// A frequency spread evenly on a log scale between a and b.
    mutating func logRange(_ a: Double, _ b: Double) -> Double { a * pow(b / a, n.unit()) }
}

// MARK: - Notes, rooms and scores

/// One note of a score.
struct NoteEvent {
    var at: Double            // seconds from the start
    var voice: Voice
    var freq: Double
    var velocity: Double      // 0 ... 1
    var length: Double        // seconds the note is held (it may ring on after)
    var pan: Double = 0       // -1 left ... 1 right
    var gain: Double = 1
    var reverb: Double = 1    // how much goes to the room (0 ... 1.5)
    var damp: Double? = nil   // a freely ringing note (a plucked string, a bell), stopped this many
                              // seconds in, as a player's hand stops a string (`Composer.damp`)
}

/// The room a theme plays in: its reverb.
struct Room {
    var t60: Double           // seconds for the tail to fall 60 dB
    var wet: Double           // the tail's level
    var damp: Double          // Hz: the tail loses the highs above this
    var size: Double = 1      // scales the delay lengths
    var predelay: Double = 0.02
}

/// What a theme plays: notes at their times, and the room.
protocol Score: AnyObject {
    var room: Room { get }
    /// The music's level in the mix (the nature has its own).
    var musicGain: Double { get }
    /// The notes that start before `end` seconds, each one once.
    func notes(until end: Double) -> [NoteEvent]
    /// Begins `t` seconds in, before any notes are asked for (a break picked up again).
    func begin(at t: Double)
    /// The break ends `t` seconds into the piece: it closes there.
    func end(at t: Double)
    /// The scene's clock when the piece began (AmbienceStream's `sceneClock`), for music that
    /// answers something on the screen.
    func align(clock: Double)
}

extension Score {
    func align(clock: Double) {}
}

/// A sound that runs underneath the music, sample by sample (rain, waves, crickets).
protocol NatureLayer: AnyObject {
    /// Adds `count` samples into l and r; `start` is the first sample's index from the beginning.
    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int)
    /// The scene's clock at the first sample, in seconds (the piece's time plus the break's
    /// phase: see AmbienceStream.breath), for a layer that moves with something on the screen.
    func align(clock: Double)
}

extension NatureLayer {
    func align(clock: Double) {}
}

// MARK: - The room: a feedback delay network

/// A reverb of 8 delay lines mixed through a Householder matrix (an FDN), with the highs damped
/// in the loop, so the tail is smooth and dark like a real room. It runs piece by piece.
struct FDN {
    private var buf: [Float]
    private let starts: [Int]
    private let lens: [Int]
    private var pos = [Int](repeating: 0, count: 8)
    private let gains: [Float]
    private var lp = [Float](repeating: 0, count: 8)
    private let a: Float
    private var pre: [Float]
    private var preIdx = 0
    private let preLen: Int

    init(_ room: Room) {
        let base: [Double] = [0.0297, 0.0371, 0.0411, 0.0437, 0.0533, 0.0593, 0.0679, 0.0731]
        var ls: [Int] = [], ss: [Int] = []
        var total = 0
        for b in base {
            let n = max(8, Int(b * room.size * soundRate))
            ss.append(total)
            ls.append(n)
            total += n
        }
        buf = [Float](repeating: 0, count: total)
        starts = ss
        lens = ls
        gains = ls.map { Float(pow(10, -3 * Double($0) / (max(0.2, room.t60) * soundRate))) }
        a = Float(1 - exp(-2 * Double.pi * room.damp / soundRate))
        preLen = max(1, Int(room.predelay * soundRate))
        pre = [Float](repeating: 0, count: preLen * 2)
    }

    mutating func process(_ inL: [Float], _ inR: [Float]) -> ([Float], [Float]) {
        let n = inL.count
        var outL = [Float](repeating: 0, count: n), outR = [Float](repeating: 0, count: n)
        var o = [Float](repeating: 0, count: 8)
        let signs: [Float] = [1, -1, 1, -1, -1, 1, -1, 1]
        for i in 0..<n {
            let dl = pre[preIdx * 2], dr = pre[preIdx * 2 + 1]
            pre[preIdx * 2] = inL[i]
            pre[preIdx * 2 + 1] = inR[i]
            preIdx += 1
            if preIdx == preLen { preIdx = 0 }
            var sum: Float = 0
            for k in 0..<8 {
                o[k] = buf[starts[k] + pos[k]]
                sum += o[k]
            }
            let h = sum * 0.25
            for k in 0..<8 {
                let fb = (o[k] - h) * gains[k]
                lp[k] += a * (fb - lp[k])
                let input = (k % 2 == 0 ? dl : dr) * signs[k] * 0.35
                buf[starts[k] + pos[k]] = lp[k] + input
                pos[k] += 1
                if pos[k] == lens[k] { pos[k] = 0 }
            }
            outL[i] = (o[0] - o[2] + o[4] - o[6]) * 0.5
            outR[i] = (o[1] - o[3] + o[5] - o[7]) * 0.5
        }
        return (outL, outR)
    }
}

// MARK: - The stream

/// One theme's sound, for as long as it is asked for. Not thread-safe: use it from one queue.
public final class AmbienceStream {
    /// Which parts to render (the tool renders the music and the nature apart to measure them).
    public enum Parts: Sendable { case all, music, nature }

    public let theme: BreakTheme
    private let score: Score
    private let nature: [NatureLayer]
    private let room: Room
    private let parts: Parts
    private var reverb: FDN
    private var done = 0
    private var dryL: [Float] = [], dryR: [Float] = [], sendL: [Float] = [], sendR: [Float] = []
    private let fadeInSamples: Int
    private let fadeIn: Double
    /// A break that has just begun (the app starts its music a moment after the start bowl),
    /// not one picked up later.
    private let fresh: Bool
    private var fadeOutAt: Int?
    private var fadeOutSamples = 1
    private var noteSeed: UInt64
    private let from: Double
    private let sceneClock: Double
    /// The overall level (1: as composed).
    public var gain: Float = 1

    /// How far the bed swells and settles: 1.3 dB up and 1.5 dB down, felt more than heard.
    static let breathDepth = 0.16

    /// The bed's breath, `t` seconds into the piece: a slow swell and settle every 10 seconds
    /// (6 a minute), in step with the scenes' breathing light, which follows the scene's clock
    /// (`phase`: that clock when the piece began; only its seconds past a multiple of 10 count). Music phrased
    /// at a 10-second period drew heart rate and blood pressure into step with it, and its
    /// swells and settles moved them up and down (Bernardi et al. 2009, Circulation 119: 3171).
    static func breath(_ t: Double, phase: Double) -> Double {
        1 + breathDepth * sin(2 * Double.pi * (t + phase) / 10)
    }

    /// `from`: where in the piece to begin, in seconds (a break picked up again: the music goes
    /// on in the part of the form the break has reached, after its own fade in). The same theme
    /// and seed always have the same motifs, wherever they begin. `ending`: when the break ends,
    /// in seconds into the piece, if known: the piece closes on its home chord there.
    /// `sceneClock`: the scene's clock when the piece began (seconds since the start of the UTC
    /// day at the break's start, as SceneClock counts), so the bed breathes with the scene's light
    /// (`breath`) and the nature that moves on the screen sounds with it (the shore's waves, the
    /// campfire's pops: NatureLayer.align).
    public init(theme: BreakTheme, seed: UInt64 = 1, fadeIn: Double = 4, parts: Parts = .all, from: Double = 0, ending: Double? = nil,
                sceneClock: Double = 0, chimes: [Double]? = nil) {
        self.theme = theme
        let made = Compositions.make(theme, seed: seed, chimes: chimes)
        score = made.score
        nature = made.nature
        room = made.score.room
        reverb = FDN(made.score.room)
        self.parts = parts
        fadeInSamples = max(1, Int(fadeIn * soundRate))
        self.fadeIn = max(0.001, fadeIn)
        fresh = max(0, from) < 3
        noteSeed = seed &* 0x9E37_79B9 &+ 17
        self.from = max(0, from)
        self.sceneClock = sceneClock
        for layer in nature { layer.align(clock: self.from + sceneClock) }
        score.align(clock: sceneClock)
        if let ending { score.end(at: ending) }
        if self.from > 0 { score.begin(at: self.from) }
    }

    /// A piece that is not a break theme (the Sanctum: SanctumStream), from its own score and
    /// nature. It always begins at its start, as a fresh break does. `theme` means nothing here.
    init(score: Score, nature: [NatureLayer], seed: UInt64, fadeIn: Double, parts: Parts) {
        theme = .petals
        self.score = score
        self.nature = nature
        room = score.room
        reverb = FDN(score.room)
        self.parts = parts
        fadeInSamples = max(1, Int(fadeIn * soundRate))
        self.fadeIn = max(0.001, fadeIn)
        fresh = true
        noteSeed = seed &* 0x9E37_79B9 &+ 17
        from = 0
        sceneClock = 0
    }

    /// Seconds rendered so far.
    public var seconds: Double { Double(done) / soundRate }

    /// True once a fade out has reached silence.
    public var isFinished: Bool {
        guard let at = fadeOutAt else { return false }
        return done >= at + fadeOutSamples
    }

    /// Fades to silence over `seconds`, from the next sample on.
    public func fadeOut(seconds: Double) {
        guard fadeOutAt == nil else { return }
        fadeOutAt = done
        fadeOutSamples = max(1, Int(seconds * soundRate))
    }

    public func render(seconds: Double) -> StereoBuffer { render(frames: max(1, Int(seconds * soundRate))) }

    /// The next `n` samples.
    public func render(frames n: Int) -> StereoBuffer {
        let end = Double(done + n) / soundRate + from
        let events = score.notes(until: end)
        if parts != .nature { for e in events { place(e) } }
        grow(n)
        var l = Array(dryL[0..<n]), r = Array(dryR[0..<n])
        let sl = Array(sendL[0..<n]), sr = Array(sendR[0..<n])
        dryL.removeFirst(n)
        dryR.removeFirst(n)
        sendL.removeFirst(n)
        sendR.removeFirst(n)
        let (rl, rr) = reverb.process(sl, sr)
        let w = Float(room.wet), mg = Float(score.musicGain)
        for i in 0..<n {
            l[i] = (l[i] + rl[i] * w) * mg
            r[i] = (r[i] + rr[i] * w) * mg
        }
        if parts != .music {
            let t0 = Double(done) / soundRate
            if !fresh || t0 >= fadeIn {
                for layer in nature { layer.add(into: &l, &r, start: done, count: n) }
            } else {
                var nl = [Float](repeating: 0, count: n), nr = nl
                for layer in nature { layer.add(into: &nl, &nr, start: done, count: n) }
                for i in 0..<n {
                    let g = entrance(t0 + Double(i) / soundRate, bed: true)
                    l[i] += nl[i] * g
                    r[i] += nr[i] * g
                }
            }
        }
        for i in 0..<n {
            let s = done + i
            var g = gain
            if !fresh && s < fadeInSamples {
                let x = Float(s) / Float(fadeInSamples)
                g *= x * x * (3 - 2 * x)
            }
            if let at = fadeOutAt, s >= at {
                let x = Float(s - at) / Float(fadeOutSamples)
                g *= x >= 1 ? 0 : 1 - x * x * (3 - 2 * x)
            }
            l[i] = softLimit(l[i] * g)
            r[i] = softLimit(r[i] * g)
        }
        done += n
        return StereoBuffer(left: l, right: r)
    }

    private func grow(_ n: Int) {
        if dryL.count < n {
            let k = n - dryL.count
            dryL.append(contentsOf: repeatElement(0, count: k))
            dryR.append(contentsOf: repeatElement(0, count: k))
            sendL.append(contentsOf: repeatElement(0, count: k))
            sendR.append(contentsOf: repeatElement(0, count: k))
        }
    }

    /// How a fresh break comes in, t seconds after its sound began (a moment after the break did,
    /// as the app starts it): the bed (pads, strings, organ) and the nature
    /// over the fade in (4 seconds), the lines (melodies, plucks, bells) over its first 1.2 while
    /// the app's start bowl rings, so a piece's first notes are heard, soft but clear, not drawn
    /// slowly out of nothing (docs/BREAK_MUSIC_RESEARCH.md, rule 9). A break picked up later fades
    /// in as a whole instead (1 here).
    func entrance(_ t: Double, bed: Bool) -> Float {
        guard fresh else { return 1 }
        let x = Float(max(0, min(1, t / (bed ? fadeIn : min(Self.linesIn, fadeIn)))))
        return x * x * (3 - 2 * x)
    }

    /// Seconds the lines take to come in at a fresh break (`entrance`).
    static let linesIn = 1.2

    /// Renders one note and adds it at its time (a late note starts now).
    private func place(_ e: NoteEvent) {
        noteSeed = noteSeed &+ 0x9E37_79B9_7F4A_7C15
        var sound = e.voice.render(freq: e.freq, velocity: e.velocity, hold: e.length, seed: noteSeed)
        if let d = e.damp { sound = sound.damped(after: d) }
        let offset = max(0, Int((e.at - from) * soundRate) - done)
        let len = sound.left.count
        grow(offset + len)
        let p = max(-1, min(1, e.pan))
        let send = Float(e.reverb)
        // The bed breathes with the scene's light (`breath`); the rest plays as written.
        let breathes = e.voice.breathes
        let begun = Double(done + offset) / soundRate   // seconds since the stream began
        let start = begun + from
        let enters = fresh && begun < fadeIn   // it begins while a fresh break comes in
        func breathAt(_ i: Int) -> Float {
            let b: Float = breathes ? Float(Self.breath(start + Double(i) / soundRate, phase: sceneClock)) : 1
            return enters ? b * entrance(begun + Double(i) / soundRate, bed: breathes) : b
        }
        if let right = sound.right {
            // A stereo voice: pan is a balance.
            let gl = Float(e.gain * min(1, 1 - p)), gr = Float(e.gain * min(1, 1 + p))
            for i in 0..<len {
                let b = breathAt(i)
                let vl = sound.left[i] * gl * b, vr = right[i] * gr * b
                dryL[offset + i] += vl
                dryR[offset + i] += vr
                sendL[offset + i] += vl * send
                sendR[offset + i] += vr * send
            }
        } else {
            let a = (p + 1) * Double.pi / 4
            let gl = Float(cos(a) * 2.0.squareRoot() * e.gain), gr = Float(sin(a) * 2.0.squareRoot() * e.gain)
            for i in 0..<len {
                let v = sound.left[i] * breathAt(i)
                dryL[offset + i] += v * gl
                dryR[offset + i] += v * gr
                sendL[offset + i] += v * gl * send
                sendR[offset + i] += v * gr * send
            }
        }
    }
}
