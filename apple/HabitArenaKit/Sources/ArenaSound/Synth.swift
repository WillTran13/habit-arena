// ArenaSound: every sound of Habit Arena, made in code (docs/SOUND.md). This module only makes
// samples. The Mac and phone apps play them; the arena-sounds tool writes them to WAV files.
// Everything is deterministic: the same sound, take and variant always give the same samples.

import Foundation

/// The sample rate of every sound. The palette has almost no energy above 6 kHz, so 32 kHz keeps
/// all of it (up to 16 kHz) in two thirds of the memory; the audio engine converts on output.
public let soundRate: Double = 32_000

/// A stereo sound: two channels of the same length.
public struct StereoBuffer: Sendable {
    public var left: [Float]
    public var right: [Float]
    public var count: Int { left.count }
    public var seconds: Double { Double(count) / soundRate }

    public init(seconds: Double) {
        let n = max(1, Int(seconds * soundRate))
        left = [Float](repeating: 0, count: n)
        right = left
    }

    public init(left: [Float], right: [Float]) {
        precondition(left.count == right.count)
        self.left = left
        self.right = right
    }

    /// Mixes a mono signal in at `start` seconds, with gain and pan (-1 left ... 1 right; equal power).
    mutating func add(_ mono: [Float], at start: Double = 0, gain: Double = 1, pan: Double = 0) {
        let s = max(0, Int(start * soundRate))
        let need = s + mono.count
        if need > count {
            left.append(contentsOf: [Float](repeating: 0, count: need - count))
            right.append(contentsOf: [Float](repeating: 0, count: need - right.count))
        }
        let a = (max(-1, min(1, pan)) + 1) * Double.pi / 4
        let gl = Float(cos(a) * 2.0.squareRoot() * gain), gr = Float(sin(a) * 2.0.squareRoot() * gain)
        left.withUnsafeMutableBufferPointer { l in
            right.withUnsafeMutableBufferPointer { r in
                mono.withUnsafeBufferPointer { m in
                    for i in 0..<m.count { l[s + i] += m[i] * gl; r[s + i] += m[i] * gr }
                }
            }
        }
    }

    /// Mixes another stereo sound in at `start` seconds.
    mutating func add(_ other: StereoBuffer, at start: Double = 0, gain: Double = 1) {
        let s = max(0, Int(start * soundRate))
        let need = s + other.count
        if need > count {
            left.append(contentsOf: [Float](repeating: 0, count: need - count))
            right.append(contentsOf: [Float](repeating: 0, count: need - right.count))
        }
        let g = Float(gain)
        for i in 0..<other.count { left[s + i] += other.left[i] * g; right[s + i] += other.right[i] * g }
    }

    var peak: Float {
        var p: Float = 0
        for i in 0..<count { p = max(p, abs(left[i]), abs(right[i])) }
        return p
    }

    mutating func scale(_ g: Float) {
        for i in 0..<count { left[i] *= g; right[i] *= g }
    }

    /// Cuts the silent end (below -60 dB of the peak) and fades the last 15 ms, so nothing clicks.
    mutating func trimTail() {
        let p = peak
        guard p > 0 else { return }
        let floor = p * 0.001   // -60 dB
        var end = count
        while end > 1 && abs(left[end - 1]) < floor && abs(right[end - 1]) < floor { end -= 1 }
        end = min(count, end + Int(0.02 * soundRate))
        left.removeLast(count - end)
        right.removeLast(right.count - end)
        let fade = min(count, Int(0.015 * soundRate))
        for i in 0..<fade {
            let g = Float(i) / Float(fade)
            left[count - 1 - i] *= g
            right[count - 1 - i] *= g
        }
    }
}

/// Seeded noise (xorshift64*), so every take renders the same each time.
struct Noise {
    private var s: UInt64
    init(seed: UInt64) { s = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    /// White noise in -1 ... 1.
    mutating func white() -> Double {
        s ^= s >> 12; s ^= s << 25; s ^= s >> 27
        let x = s &* 0x2545_F491_4F6C_DD1D
        return Double(x >> 11) / Double(1 << 52) - 1
    }
    /// A number in 0 ... 1.
    mutating func unit() -> Double { (white() + 1) / 2 }
    /// Pink-ish noise (Paul Kellet's economy filter).
    private var b0 = 0.0, b1 = 0.0, b2 = 0.0
    mutating func pink() -> Double {
        let w = white()
        b0 = 0.99765 * b0 + w * 0.0990460
        b1 = 0.96300 * b1 + w * 0.2965164
        b2 = 0.57000 * b2 + w * 1.0526913
        return (b0 + b1 + b2 + w * 0.1848) * 0.2
    }
}

/// A biquad filter (Robert Bristow-Johnson's cookbook), transposed direct form II.
struct Biquad {
    var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    var z1 = 0.0, z2 = 0.0

    enum Kind { case lowpass, highpass, bandpass }

    init(_ kind: Kind, _ freq: Double, q: Double = 0.707) { set(kind, freq, q: q) }

    mutating func set(_ kind: Kind, _ freq: Double, q: Double = 0.707) {
        let f = max(10, min(freq, soundRate * 0.45))
        let w = 2 * Double.pi * f / soundRate
        let alpha = sin(w) / (2 * max(0.05, q)), c = cos(w)
        let a0 = 1 + alpha
        switch kind {
        case .lowpass:
            b0 = (1 - c) / 2 / a0; b1 = (1 - c) / a0; b2 = b0
        case .highpass:
            b0 = (1 + c) / 2 / a0; b1 = -(1 + c) / a0; b2 = b0
        case .bandpass:   // 0 dB at the center
            b0 = alpha / a0; b1 = 0; b2 = -alpha / a0
        }
        a1 = -2 * c / a0
        a2 = (1 - alpha) / a0
    }

    @inline(__always) mutating func run(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

/// One mode of a struck object: a decaying sine.
struct Mode {
    var ratio: Double         // frequency, as a multiple of the base
    var amp: Double
    var t60: Double           // seconds to fall 60 dB
    var beat: Double = 0      // Hz: a near-twin partial, for a slow shimmer (0: none)
}

enum Synth {
    /// A struck object as a sum of decaying modes (modal synthesis). `mallet` is the hardness:
    /// the frequency above which a soft mallet stops exciting modes (Hz).
    static func modal(_ f0: Double, _ modes: [Mode], seconds: Double, attack: Double = 0.002,
                      mallet: Double = 6000, phaseSeed: UInt64 = 1) -> [Float] {
        let n = max(1, Int(seconds * soundRate))
        var out = [Double](repeating: 0, count: n)
        var rng = Noise(seed: phaseSeed)
        for m in modes {
            let pairs: [(Double, Double)] = m.beat > 0 ? [(-m.beat / 2, 0.5), (m.beat / 2, 0.5)] : [(0, 1)]
            for (shift, share) in pairs {
                let f = f0 * m.ratio + shift
                guard f > 20, f < soundRate * 0.45 else { continue }
                let soft = 1 / (1 + pow(f / mallet, 2))
                let a = m.amp * share * soft
                guard a > 1e-5 else { continue }
                // A damped two-pole resonator: y[n] = 2 r cos(w) y[n-1] - r^2 y[n-2].
                let r = pow(0.001, 1 / (max(0.005, m.t60) * soundRate))
                let w = 2 * Double.pi * f / soundRate
                let ph = rng.unit() * 2 * Double.pi
                let c1 = 2 * r * cos(w), c2 = r * r
                var y1 = a * sin(ph - w) / r, y2 = a * sin(ph - 2 * w) / (r * r)
                out.withUnsafeMutableBufferPointer { o in
                    for i in 0..<n {
                        let y = c1 * y1 - c2 * y2
                        o[i] += y
                        y2 = y1; y1 = y
                        if abs(y1) + abs(y2) < 1e-9 && i > 64 { break }
                    }
                }
            }
        }
        applyAttack(&out, attack)
        return out.map { Float($0) }
    }

    /// A raised-cosine fade-in (no clicks; a longer one sounds like a softer strike).
    static func applyAttack(_ x: inout [Double], _ seconds: Double) {
        let a = min(x.count, max(1, Int(seconds * soundRate)))
        for i in 0..<a { x[i] *= 0.5 - 0.5 * cos(Double.pi * Double(i) / Double(a)) }
    }

    /// A short noise burst: the contact of a strike (filtered, fast decay).
    static func click(seconds: Double = 0.004, center: Double = 3000, q: Double = 0.9, seed: UInt64) -> [Float] {
        let n = max(1, Int(seconds * soundRate))
        var rng = Noise(seed: seed)
        var bp = Biquad(.bandpass, center, q: q)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let env = exp(-5 * Double(i) / Double(n))
            out[i] = Float(bp.run(rng.white()) * env)
        }
        return out
    }

    /// Wind or breath: pink noise through a band that moves from f1 to f2.
    static func air(_ f1: Double, _ f2: Double, seconds: Double, attack: Double, release: Double,
                    q: Double = 1.1, seed: UInt64) -> [Float] {
        let n = max(1, Int(seconds * soundRate))
        var rng = Noise(seed: seed)
        var bp = Biquad(.bandpass, f1, q: q), lp = Biquad(.lowpass, 5000)
        var out = [Float](repeating: 0, count: n)
        let a = max(1, Int(attack * soundRate)), r = max(1, Int(release * soundRate))
        for i in 0..<n {
            if i % 32 == 0 {
                let t = Double(i) / Double(n)
                let f = f1 * pow(f2 / f1, t)   // a glide on a log scale
                bp.set(.bandpass, f, q: q)
            }
            var env = 1.0
            if i < a { env = 0.5 - 0.5 * cos(Double.pi * Double(i) / Double(a)) }
            if i > n - r { env *= 0.5 - 0.5 * cos(Double.pi * Double(n - i) / Double(r)) }
            out[i] = Float(lp.run(bp.run(rng.pink())) * env * 3)
        }
        return out
    }

    /// A frame drum: membrane modes with a small pitch drop and a soft skin slap.
    static func drum(_ f0: Double, seconds: Double, t60: Double, drop: Double = 0.12, slap: Double = 0.35,
                     seed: UInt64) -> [Float] {
        let ratios = [1.0, 1.594, 2.136, 2.296, 2.653, 2.918, 3.156, 3.501]
        let amps = [1.0, 0.55, 0.4, 0.3, 0.24, 0.18, 0.14, 0.1]
        let n = max(1, Int(seconds * soundRate))
        var out = [Double](repeating: 0, count: n)
        var rng = Noise(seed: seed)
        for (k, ratio) in ratios.enumerated() {
            var phase = rng.unit() * 2 * Double.pi
            let decay = t60 / pow(ratio, 1.1)
            let r = pow(0.001, 1 / (decay * soundRate))
            var env = amps[k]
            for i in 0..<n {
                let t = Double(i) / soundRate
                let f = f0 * ratio * (1 + drop * exp(-t / 0.045))
                phase += 2 * Double.pi * f / soundRate
                out[i] += sin(phase) * env
                env *= r
                if env < 1e-6 { break }
            }
        }
        // The slap: low-passed noise, 10 ms.
        var lp = Biquad(.lowpass, 900)
        let sn = min(n, Int(0.012 * soundRate))
        for i in 0..<sn { out[i] += lp.run(rng.white()) * slap * exp(-6 * Double(i) / Double(sn)) }
        applyAttack(&out, 0.0015)
        return out.map { Float($0) }
    }

    /// A soft choir "ah" (or "oo"): saw voices, a little detuned, with vibrato, through three formants.
    static func choir(_ notes: [Double], seconds: Double, attack: Double, release: Double, vowel: Vowel = .ah,
                      voices: Int = 3, seed: UInt64) -> [Float] {
        let n = max(1, Int(seconds * soundRate))
        var raw = [Double](repeating: 0, count: n)
        var rng = Noise(seed: seed)
        for f in notes {
            for _ in 0..<voices {
                let cents = (rng.unit() - 0.5) * 14
                let fv = f * pow(2, cents / 1200)
                let vibRate = 4.6 + rng.unit() * 0.8, vibPhase0 = rng.unit() * 2 * Double.pi
                var t01 = rng.unit()
                for i in 0..<n {
                    let t = Double(i) / soundRate
                    let vib = 1 + 0.0028 * min(1, t / 0.6) * sin(vibPhase0 + 2 * Double.pi * vibRate * t)
                    let dt = fv * vib / soundRate
                    t01 += dt
                    if t01 >= 1 { t01 -= 1 }
                    // A band-limited saw (PolyBLEP).
                    var v = 2 * t01 - 1
                    if t01 < dt { let x = t01 / dt; v -= x + x - x * x - 1 }
                    else if t01 > 1 - dt { let x = (t01 - 1) / dt; v -= x * x + x + x + 1 }
                    raw[i] += v
                }
            }
        }
        // Breath in the voice.
        for i in 0..<n { raw[i] += rng.white() * 0.04 * Double(notes.count) }
        let fm = vowel.formants
        var f1 = Biquad(.bandpass, fm[0].0, q: fm[0].0 / 90), f2 = Biquad(.bandpass, fm[1].0, q: fm[1].0 / 110)
        var f3 = Biquad(.bandpass, fm[2].0, q: fm[2].0 / 150), lp = Biquad(.lowpass, 3600)
        var out = [Double](repeating: 0, count: n)
        let a = max(1, Int(attack * soundRate)), r = max(1, Int(release * soundRate))
        for i in 0..<n {
            let x = raw[i]
            var y = f1.run(x) * fm[0].1 + f2.run(x) * fm[1].1 + f3.run(x) * fm[2].1
            y = lp.run(y)
            var env = 1.0
            if i < a { env = pow(Double(i) / Double(a), 1.6) }
            if i > n - r { env *= pow(Double(n - i) / Double(r), 1.3) }
            out[i] = y * env
        }
        return out.map { Float($0) }
    }

    enum Vowel {
        case ah, oo
        var formants: [(Double, Double)] {
            switch self {
            case .ah: [(700, 1.0), (1220, 0.55), (2600, 0.2)]
            case .oo: [(320, 1.0), (870, 0.45), (2250, 0.12)]
            }
        }
    }

    /// A one-pole low pass over a whole signal (darkens a sound).
    static func darken(_ x: [Float], _ freq: Double) -> [Float] {
        var lp = Biquad(.lowpass, freq)
        return x.map { Float(lp.run(Double($0))) }
    }

    /// Reverses a sound (for undo: a tap played backwards).
    static func reversed(_ x: [Float]) -> [Float] { Array(x.reversed()) }
}

/// Freeverb (Jezar at Dreampoint, public domain design): 8 damped combs and 4 all-passes a side.
struct Reverb {
    struct Space { var room: Double; var damp: Double; var wet: Double; var width: Double = 1 }
    static let temple = Space(room: 0.88, damp: 0.5, wet: 0.32)
    /// The Weeping Sanctum: a longer, darker tail than the temple's (a stone cave over water).
    static let sanctum = Space(room: 0.95, damp: 0.56, wet: 0.36)
    static let hall = Space(room: 0.8, damp: 0.45, wet: 0.24)
    static let room = Space(room: 0.55, damp: 0.55, wet: 0.14)

    /// Returns the sound with its reverb, `tail` seconds longer.
    static func apply(_ dry: StereoBuffer, _ space: Space, tail: Double) -> StereoBuffer {
        let scale = soundRate / 44_100
        let combLens = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617].map { Int(Double($0) * scale) }
        let apLens = [556, 441, 341, 225].map { Int(Double($0) * scale) }
        let spread = Int(23 * scale)
        let n = dry.count + Int(tail * soundRate)
        var outL = [Float](repeating: 0, count: n), outR = outL
        let feedback = space.room * 0.28 + 0.7
        let damp = space.damp * 0.4
        for side in 0..<2 {
            var combs = combLens.map { [Double](repeating: 0, count: $0 + side * spread) }
            var store = [Double](repeating: 0, count: combs.count)
            var idx = [Int](repeating: 0, count: combs.count)
            var aps = apLens.map { [Double](repeating: 0, count: $0 + side * spread) }
            var apIdx = [Int](repeating: 0, count: aps.count)
            for i in 0..<n {
                let x = i < dry.count ? Double(dry.left[i] + dry.right[i]) * 0.015 : 0
                var acc = 0.0
                for c in 0..<combs.count {
                    let out = combs[c][idx[c]]
                    store[c] = out * (1 - damp) + store[c] * damp
                    combs[c][idx[c]] = x + store[c] * feedback
                    idx[c] += 1; if idx[c] == combs[c].count { idx[c] = 0 }
                    acc += out
                }
                for a in 0..<aps.count {
                    let b = aps[a][apIdx[a]]
                    let y = -acc + b
                    aps[a][apIdx[a]] = acc + b * 0.5
                    apIdx[a] += 1; if apIdx[a] == aps[a].count { apIdx[a] = 0 }
                    acc = y
                }
                if side == 0 { outL[i] = Float(acc) } else { outR[i] = Float(acc) }
            }
        }
        var out = StereoBuffer(left: [Float](repeating: 0, count: n), right: [Float](repeating: 0, count: n))
        let wet = space.wet * 3, dryG = 1.0
        let w1 = wet * (space.width / 2 + 0.5), w2 = wet * ((1 - space.width) / 2)
        for i in 0..<n {
            let dl = i < dry.count ? Double(dry.left[i]) : 0, dr = i < dry.count ? Double(dry.right[i]) : 0
            out.left[i] = Float(Double(outL[i]) * w1 + Double(outR[i]) * w2 + dl * dryG)
            out.right[i] = Float(Double(outR[i]) * w1 + Double(outL[i]) * w2 + dr * dryG)
        }
        return out
    }
}
