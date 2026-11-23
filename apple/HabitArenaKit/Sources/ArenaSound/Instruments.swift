// The palette (docs/SOUND.md section 2): stone, bronze, bowl, crystal, gong. Each is a struck
// object made of real-world mode ratios; its high partials die away first.

import Foundation

/// Notes in the key of D (Hz).
enum Note {
    static let D2 = 73.416, A2 = 110.0, D3 = 146.832, E3 = 164.814, G3 = 195.998, A3 = 220.0
    static let B3 = 246.942, D4 = 293.665, E4 = 329.628, Fs4 = 369.994, G4 = 391.995, A4 = 440.0
    static let B4 = 493.883, D5 = 587.330, E5 = 659.255, Fs5 = 739.989, A5 = 880.0, B5 = 987.767
    static let D6 = 1174.66, E6 = 1318.51, Fs6 = 1479.98, A6 = 1760.0, D7 = 2349.32
}

enum Instrument {
    /// A struck stone slab: a dry, short "tock".
    static func stone(_ f: Double, t60: Double = 0.07, mallet: Double = 4200, click: Double = 0.15,
                      seed: UInt64) -> [Float] {
        let modes = [Mode(ratio: 1, amp: 1, t60: t60), Mode(ratio: 2.32, amp: 0.45, t60: t60 * 0.6),
                     Mode(ratio: 4.25, amp: 0.2, t60: t60 * 0.4), Mode(ratio: 6.63, amp: 0.08, t60: t60 * 0.3)]
        var x = Synth.modal(f, modes, seconds: t60 * 2.2 + 0.02, attack: 0.0008, mallet: mallet, phaseSeed: seed)
        if click > 0 {
            let c = Synth.click(seconds: 0.003, center: min(5200, f * 4), q: 0.8, seed: seed &+ 7)
            for i in 0..<min(c.count, x.count) { x[i] += c[i] * Float(click) }
        }
        return x
    }

    /// A bronze bell with real bell partials (hum, prime, tierce, quint, nominal ...), named by its prime.
    static func bell(_ prime: Double, t60: Double = 2.5, mallet: Double = 4500, shimmer: Double = 1.0,
                     seed: UInt64) -> [Float] {
        let p: [(Double, Double, Double)] = [   // ratio to prime, amplitude, beat (Hz)
            (0.5, 0.32, 0.7), (1.0, 1.0, 1.1), (1.183, 0.42, 0), (1.506, 0.22, 0), (2.0, 0.55, 1.7),
            (2.514, 0.2, 0), (2.662, 0.14, 0), (3.011, 0.16, 0), (4.166, 0.08, 0), (5.43, 0.04, 0),
        ]
        let modes = p.map { r, a, b in
            Mode(ratio: r, amp: a, t60: t60 * pow(1 / r, 0.55) * (r < 0.6 ? 1.3 : 1), beat: b * shimmer)
        }
        var x = Synth.modal(prime, modes, seconds: t60 * 1.4 + 0.05, attack: 0.0012, mallet: mallet, phaseSeed: seed)
        let c = Synth.click(seconds: 0.004, center: min(6000, prime * 3), q: 1.2, seed: seed &+ 11)
        for i in 0..<min(c.count, x.count) { x[i] += c[i] * 0.12 }
        return x
    }

    /// A singing bowl: few partials, a long ring and a slow shimmer; struck with felt.
    static func bowl(_ f: Double, t60: Double = 3.0, mallet: Double = 2600, seed: UInt64) -> [Float] {
        let modes = [Mode(ratio: 1, amp: 1, t60: t60, beat: 1.3), Mode(ratio: 2.71, amp: 0.42, t60: t60 * 0.7, beat: 2.1),
                     Mode(ratio: 5.15, amp: 0.16, t60: t60 * 0.45), Mode(ratio: 8.17, amp: 0.06, t60: t60 * 0.3)]
        return Synth.modal(f, modes, seconds: t60 * 1.3 + 0.05, attack: 0.006, mallet: mallet, phaseSeed: seed)
    }

    /// A small glass bar: bright and clean, for points, marks and rewards.
    static func crystal(_ f: Double, t60: Double = 0.8, mallet: Double = 9000, seed: UInt64) -> [Float] {
        let modes = [Mode(ratio: 1, amp: 1, t60: t60), Mode(ratio: 2.756, amp: 0.28, t60: t60 * 0.5),
                     Mode(ratio: 5.404, amp: 0.1, t60: t60 * 0.3), Mode(ratio: 8.933, amp: 0.04, t60: t60 * 0.2)]
        var x = Synth.modal(f, modes, seconds: t60 * 1.5 + 0.03, attack: 0.0006, mallet: mallet, phaseSeed: seed)
        let c = Synth.click(seconds: 0.002, center: min(7000, f * 3), q: 1.5, seed: seed &+ 13)
        for i in 0..<min(c.count, x.count) { x[i] += c[i] * 0.06 }
        return x
    }

    /// A low gong: many close, inharmonic partials with a slow shimmer.
    static func gong(_ f: Double, t60: Double = 6.0, seed: UInt64) -> [Float] {
        let ratios = [1.0, 1.43, 1.85, 2.24, 2.7, 3.12, 3.55, 4.02, 4.6, 5.21, 5.9, 6.6, 7.4, 8.3]
        var rng = Noise(seed: seed)
        let modes = ratios.enumerated().map { k, r in
            Mode(ratio: r, amp: 1 / pow(Double(k + 1), 0.75), t60: t60 / pow(r, 0.5), beat: 0.3 + rng.unit() * 1.2)
        }
        return Synth.modal(f, modes, seconds: t60 * 1.1, attack: 0.012, mallet: 1300, phaseSeed: seed &+ 3)
    }
}
