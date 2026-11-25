// The nature under each break sound (docs/BREAK_THEMES.md): waves, rain, a stream, a fire,
// crickets, birds, the sea floor, desert insects, singing lake ice, an owl in the snow. Each is
// made from noise, resonances and envelopes, and runs forever without a loop. All of it is quiet:
// it sits under the music, it never covers it.

import Foundation

/// Short sounds placed at a time and mixed in as their time comes (a bird's song, an owl).
final class OneShots {
    private var queue: [(start: Int, l: [Float], r: [Float])] = []

    func schedule(_ mono: [Float], at start: Int, pan: Double, gain: Double) {
        let p = max(-1, min(1, pan))
        let a = (p + 1) * Double.pi / 4
        let gl = Float(cos(a) * 2.0.squareRoot() * gain), gr = Float(sin(a) * 2.0.squareRoot() * gain)
        queue.append((start, mono.map { $0 * gl }, mono.map { $0 * gr }))
    }

    func mix(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        guard !queue.isEmpty else { return }
        let end = start + count
        for item in queue where item.start < end && item.start + item.l.count > start {
            let from = max(start, item.start), to = min(end, item.start + item.l.count)
            for s in from..<to {
                l[s - start] += item.l[s - item.start]
                r[s - start] += item.r[s - item.start]
            }
        }
        queue.removeAll { $0.start + $0.l.count <= end }
    }
}

/// A short echo train: copies of a sound, later and quieter (a far shore, a lake).
func echoed(_ x: [Float], delays: [Double], gains: [Double]) -> [Float] {
    let extra = Int((delays.max() ?? 0) * soundRate)
    var out = x + [Float](repeating: 0, count: extra)
    for (d, g) in zip(delays, gains) {
        let off = Int(d * soundRate)
        let k = Float(g)
        for i in 0..<x.count { out[i + off] += x[i] * k }
    }
    return out
}

// MARK: - Shore

/// Waves on a beach: each one swells in (its noise gets louder and brighter), breaks, and washes
/// back with a fizz of foam. A wave every 10 seconds, the one you see: the scene's wave runs up
/// the sand in the first 4 seconds of each 10 on the wall clock (ShoreArt), so each wave breaks
/// half a second into its cycle and its foam fizzes while the water runs up and drains back.
/// (They came every 8.5 to 11.5 seconds, out of step with the picture.)
final class Waves: NatureLayer {
    private let seed: UInt64
    private var nl: Noise, nr: Noise
    private var lpL = Biquad(.lowpass, 400, q: 0.6), lpR = Biquad(.lowpass, 400, q: 0.6)
    private var fizzL = Biquad(.bandpass, 3000, q: 0.7), fizzR = Biquad(.bandpass, 3300, q: 0.7)
    private var bedL = Biquad(.lowpass, 170), bedR = Biquad(.lowpass, 180)
    private var hpL = Biquad(.highpass, 45), hpR = Biquad(.highpass, 45)
    private var brownL = 0.0, brownR = 0.0
    private var waves: [(start: Int, length: Int, size: Double)] = []
    private var env = 0.0, bright = 0.0, fizz = 0.0
    private let level: Double
    /// The scene's clock at sample 0 (seconds), the next wave's cycle (it breaks at
    /// 10 * cycle + `breaks` on that clock), its first sample, and its length and size.
    private var clock0 = 0.0
    private var cycle = 0
    private var nextWave = 0
    private var pending = (length: 0, size: 0.0)
    /// When a wave breaks in its 10-second cycle, and where in a wave it breaks (its loudest).
    static let breaks = 0.5, crest = 0.32

    init(seed: UInt64, level: Double = 1) {
        self.seed = seed
        nl = Noise(seed: seed &+ 1)
        nr = Noise(seed: seed &+ 2)
        self.level = level
        align(clock: 0)
    }

    /// Cycle k's wave: its length and size, the same however the break is picked up.
    private func wave(_ k: Int) -> (length: Int, size: Double) {
        var d = Dice(seed &+ 0x5EA &+ UInt64(bitPattern: Int64(k)) &* 0x9E37_79B9_7F4A_7C15)
        return (Int(d.range(9, 12.5) * soundRate), d.range(0.55, 1))
    }

    private func plan(_ k: Int) {
        cycle = k
        pending = wave(k)
        let breakAt = Double(k) * 10 + Self.breaks - clock0
        nextWave = Int(((breakAt - Self.crest * Double(pending.length) / soundRate) * soundRate).rounded(.down))
    }

    /// Starts with the cycle before the stream's first, whose wave may still be washing back.
    func align(clock: Double) {
        clock0 = clock
        waves = []
        plan(Int((clock / 10).rounded(.down)) - 1)
        while nextWave + pending.length <= 0 { plan(cycle + 1) }
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        for i in 0..<count {
            let s = start + i
            while s >= nextWave {
                waves.append((nextWave, pending.length, pending.size))
                plan(cycle + 1)
            }
            if s % 32 == 0 {
                env = 0; bright = 0; fizz = 0
                for w in waves {
                    let x = Double(s - w.start) / Double(w.length)
                    if x >= 1 || x < 0 { continue }
                    let e = x < 0.32 ? smooth(0, 0.32, x) : pow(1 - (x - 0.32) / 0.68, 1.7)
                    env += e * w.size
                    bright = max(bright, (x < 0.32 ? smooth(0.04, 0.32, x) : 1 - smooth(0.32, 0.85, x)) * w.size)
                    if x > 0.3 { fizz += (1 - smooth(0.32, 1, x)) * smooth(0.3, 0.37, x) * w.size }
                }
                waves.removeAll { s - $0.start >= $0.length }
                let fc = 200 + 1700 * bright
                lpL.set(.lowpass, fc, q: 0.6)
                lpR.set(.lowpass, fc * 1.05, q: 0.6)
            }
            brownL = brownL * 0.996 + nl.white() * 0.04
            brownR = brownR * 0.996 + nr.white() * 0.04
            let vl = lpL.run(nl.pink()) * env * 1.1 + fizzL.run(nl.white()) * fizz * 0.05 + hpL.run(bedL.run(brownL)) * 0.35
            let vr = lpR.run(nr.pink()) * env * 1.1 + fizzR.run(nr.white()) * fizz * 0.05 + hpR.run(bedR.run(brownR)) * 0.35
            l[i] += Float(vl * level)
            r[i] += Float(vr * level)
        }
    }
}

// MARK: - Rain

/// Rain: many tiny drops (each a short, high ring), a soft sheet of falling water, and now and
/// then a heavier drop on the sill. It grows and eases slowly, like a real shower.
final class Rain: NatureLayer {
    private struct Drop { var x: Double; var y: Double; var c: Double; var s: Double; var amp: Double; var decay: Double; var gl: Double; var gr: Double }
    private var dice: Dice
    private var nl: Noise, nr: Noise
    private var drops: [Drop] = []
    private var sheetL = Biquad(.bandpass, 1300, q: 0.45), sheetR = Biquad(.bandpass, 1450, q: 0.45)
    private var lpL = Biquad(.lowpass, 5500), lpR = Biquad(.lowpass, 5500)
    /// How hard it rains now (RainShower), and the scene's clock at sample 0.
    private(set) var intensity = 0.7
    private var clock0 = 0.0
    private let level: Double

    init(seed: UInt64, level: Double = 1) {
        dice = Dice(seed)
        nl = Noise(seed: seed &+ 3)
        nr = Noise(seed: seed &+ 4)
        self.level = level
    }

    /// The shower grows and eases on the scene's clock, with the rain seen beyond the window.
    func align(clock: Double) { clock0 = clock }

    private func spawn(_ f: Double, _ tau: Double, _ amp: Double) {
        let w = 2 * Double.pi * f / soundRate
        let p = dice.range(-0.9, 0.9)
        let a = (p + 1) * Double.pi / 4
        drops.append(Drop(x: 1, y: 0, c: cos(w), s: sin(w), amp: amp, decay: exp(-1 / (tau * soundRate)),
                          gl: cos(a), gr: sin(a)))
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        for i in 0..<count {
            let s = start + i
            if s % 256 == 0 { intensity = RainShower.intensity(clock0 + Double(s) / soundRate) }
            if dice.unit() < 75 * intensity / soundRate {
                spawn(dice.logRange(1700, 5200), dice.range(0.004, 0.011), 0.004 + 0.03 * pow(dice.unit(), 2.4))
            }
            if dice.unit() < 0.9 * intensity / soundRate {
                spawn(dice.logRange(260, 520), dice.range(0.018, 0.035), 0.03)
            }
            var vl = 0.0, vr = 0.0
            var k = 0
            while k < drops.count {
                var d = drops[k]
                let v = d.y * d.amp
                vl += v * d.gl
                vr += v * d.gr
                let nx = d.x * d.c - d.y * d.s
                d.y = d.x * d.s + d.y * d.c
                d.x = nx
                d.amp *= d.decay
                if d.amp < 1e-5 {
                    drops[k] = drops[drops.count - 1]
                    drops.removeLast()
                } else {
                    drops[k] = d
                    k += 1
                }
            }
            let sheet = 0.05 * (0.5 + 0.5 * intensity)
            vl += sheetL.run(nl.pink()) * sheet
            vr += sheetR.run(nr.pink()) * sheet
            l[i] += Float(lpL.run(vl) * level)
            r[i] += Float(lpR.run(vr) * level)
        }
    }
}

// MARK: - Stream

/// A small stream between stones: bubbles (short rising rings) over a soft bed of moving water.
final class Brook: NatureLayer {
    private struct Bubble { var phase: Double; var f: Double; var rise: Double; var age: Double; var amp: Double; var decay: Double; var gl: Double; var gr: Double }
    private var dice: Dice
    private var nl: Noise, nr: Noise
    private var bubbles: [Bubble] = []
    private var bedL = Biquad(.bandpass, 850, q: 0.55), bedR = Biquad(.bandpass, 950, q: 0.55)
    private var lpL = Biquad(.lowpass, 5000), lpR = Biquad(.lowpass, 5000)
    private var flow = 0.8
    private let level: Double

    init(seed: UInt64, level: Double = 1) {
        dice = Dice(seed)
        nl = Noise(seed: seed &+ 5)
        nr = Noise(seed: seed &+ 6)
        self.level = level
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        for i in 0..<count {
            let s = start + i
            if s % 256 == 0 {
                let t = Double(s) / soundRate
                flow = 0.75 + 0.15 * sin(2 * Double.pi * t / 53) + 0.1 * sin(2 * Double.pi * t / 23 + 2)
            }
            if dice.unit() < 38 * flow / soundRate {
                let p = dice.range(-0.8, 0.8), a = (p + 1) * Double.pi / 4
                bubbles.append(Bubble(phase: 0, f: dice.logRange(420, 1600), rise: dice.range(0.15, 0.6), age: 0,
                                      amp: 0.006 + 0.03 * pow(dice.unit(), 2), decay: exp(-1 / (dice.range(0.008, 0.026) * soundRate)),
                                      gl: cos(a), gr: sin(a)))
            }
            var vl = 0.0, vr = 0.0
            var k = 0
            while k < bubbles.count {
                var b = bubbles[k]
                let f = b.f * (1 + b.rise * min(1, b.age / 0.03))
                b.phase += 2 * Double.pi * f / soundRate
                let v = sin(b.phase) * b.amp
                vl += v * b.gl
                vr += v * b.gr
                b.age += 1 / soundRate
                b.amp *= b.decay
                if b.amp < 1e-5 {
                    bubbles[k] = bubbles[bubbles.count - 1]
                    bubbles.removeLast()
                } else {
                    bubbles[k] = b
                    k += 1
                }
            }
            vl += bedL.run(nl.pink()) * 0.05 * flow
            vr += bedR.run(nr.pink()) * 0.05 * flow
            l[i] += Float(lpL.run(vl) * level)
            r[i] += Float(lpR.run(vr) * level)
        }
    }
}

// MARK: - Fire

/// A wood fire: a low flickering roar, a faint hiss, and crackles (mostly small, a few bigger
/// pops) that often come in little clusters.
final class Fire: NatureLayer {
    private struct Crackle { var left: Int; var bp: Biquad; var amp: Double; var gl: Double; var gr: Double }
    private var dice: Dice
    private var nl: Noise, nr: Noise
    private var crackles: [Crackle] = []
    private var roarL = Biquad(.lowpass, 170), roarR = Biquad(.lowpass, 190)
    private var hpL = Biquad(.highpass, 40), hpR = Biquad(.highpass, 40)
    private var hissL = Biquad(.bandpass, 2400, q: 0.8), hissR = Biquad(.bandpass, 2600, q: 0.8)
    private var lpL = Biquad(.lowpass, 6500), lpR = Biquad(.lowpass, 6500)
    private var brownL = 0.0, brownR = 0.0
    private var flicker = 1.0, flickerTarget = 1.0
    private var pending: [Int] = []
    private let level: Double
    /// The scene's clock at sample 0, the next pop (FirePops) as a sample index, and the pops
    /// fired so far, on the scene's clock (for the tests).
    private var clock0 = 0.0
    private var nextPop = Int.max
    private(set) var fired: [Double] = []
    /// The crackles over the roar. The roar is low (most of it under 100 Hz), and the ear hears
    /// little of that at a break's quiet level: at 1 the crackles sat 33 dB under the music
    /// (A-weighted), so the fire could not be heard at all. At 5 they come through, soft.
    private let crackleGain = 5.0

    init(seed: UInt64, level: Double = 1) {
        dice = Dice(seed)
        nl = Noise(seed: seed &+ 7)
        nr = Noise(seed: seed &+ 8)
        self.level = level
    }

    /// The pops come on the scene's clock, with the sparks on the screen (FirePops).
    func align(clock: Double) {
        clock0 = clock
        planPop(after: clock)
    }

    private func planPop(after c: Double) {
        if let p = FirePops.pops(from: c, to: c + 120).first {
            nextPop = Int(((p.at - clock0) * soundRate).rounded(.down))
        } else {
            nextPop = Int.max
        }
    }

    private func crackle(_ big: Bool) {
        let p = dice.range(-0.6, 0.6), a = (p + 1) * Double.pi / 4
        let amp = big ? dice.range(0.08, 0.2) : 0.01 + 0.06 * pow(dice.unit(), 3)
        crackles.append(Crackle(left: Int(dice.range(0.0004, big ? 0.004 : 0.0018) * soundRate),
                                bp: Biquad(.bandpass, dice.logRange(1200, 5000), q: dice.range(0.8, 2.5)),
                                amp: amp, gl: cos(a), gr: sin(a)))
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        for i in 0..<count {
            let s = start + i
            if s >= nextPop {
                // A log pops: a big crackle and a flurry of small ones over a fifth of a second,
                // no louder than the fire's own big crackles, as the sparks fly up on the screen.
                crackle(true)
                for _ in 0..<dice.int(4, 7) { pending.append(s + Int(dice.range(0.01, 0.2) * soundRate)) }
                fired.append(clock0 + Double(s) / soundRate)
                planPop(after: clock0 + Double(s + 1) / soundRate)
            }
            if s % 512 == 0 { flickerTarget = dice.range(0.55, 1.2) }
            flicker += (flickerTarget - flicker) * 0.0004
            if dice.unit() < 9 / soundRate {
                crackle(dice.chance(0.05))
                if dice.chance(0.35) {
                    for _ in 0..<dice.int(1, 4) { pending.append(s + Int(dice.range(0.01, 0.09) * soundRate)) }
                }
            }
            if !pending.isEmpty, pending.contains(where: { $0 <= s }) {
                let due = pending.filter { $0 <= s }.count
                pending.removeAll { $0 <= s }
                for _ in 0..<due { crackle(false) }
            }
            var vl = 0.0, vr = 0.0
            var k = 0
            while k < crackles.count {
                var c = crackles[k]
                let x = c.bp.run(dice.white()) * c.amp * crackleGain
                vl += x * c.gl
                vr += x * c.gr
                c.left -= 1
                if c.left <= 0 {
                    crackles[k] = crackles[crackles.count - 1]
                    crackles.removeLast()
                } else {
                    crackles[k] = c
                    k += 1
                }
            }
            brownL = brownL * 0.997 + nl.white() * 0.04
            brownR = brownR * 0.997 + nr.white() * 0.04
            vl += hpL.run(roarL.run(brownL)) * 0.55 * flicker + hissL.run(nl.white()) * 0.004 * flicker
            vr += hpR.run(roarR.run(brownR)) * 0.55 * flicker + hissR.run(nr.white()) * 0.004 * flicker
            l[i] += Float(lpL.run(vl) * level)
            r[i] += Float(lpR.run(vr) * level)
        }
    }
}

// MARK: - Crickets

/// Crickets in a summer field: a few at different pitches and distances, each chirping in its own
/// rhythm (three short pulses), resting now and then.
final class Crickets: NatureLayer {
    private struct Cricket {
        var f: Double; var period: Double; var gain: Double; var gl: Double; var gr: Double
        var phase: Double = 0; var chirpAt: Int; var on: Bool = true; var switchAt: Int
    }
    private var dice: Dice
    private var crickets: [Cricket] = []
    private var lpL = Biquad(.lowpass, 5200), lpR = Biquad(.lowpass, 5200)
    private let level: Double
    private let pulse = Int(0.017 * soundRate), gap = Int(0.013 * soundRate)

    init(seed: UInt64, level: Double = 1, count: Int = 4) {
        dice = Dice(seed)
        self.level = level
        for _ in 0..<count {
            let p = dice.range(-0.85, 0.85), a = (p + 1) * Double.pi / 4
            crickets.append(Cricket(f: dice.range(3900, 4700), period: dice.range(0.55, 0.95), gain: dice.range(0.004, 0.012),
                                    gl: cos(a), gr: sin(a), chirpAt: Int(dice.range(0, 1) * soundRate),
                                    switchAt: Int(dice.range(8, 25) * soundRate)))
        }
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        for i in 0..<count {
            let s = start + i
            var vl = 0.0, vr = 0.0
            for k in 0..<crickets.count {
                var c = crickets[k]
                if s >= c.switchAt {
                    c.on.toggle()
                    c.switchAt = s + Int((c.on ? dice.range(10, 30) : dice.range(3, 10)) * soundRate)
                }
                if s >= c.chirpAt + 3 * (pulse + gap) {
                    c.chirpAt += Int(c.period * dice.range(0.96, 1.04) * soundRate)
                }
                c.phase += 2 * Double.pi * c.f / soundRate
                if c.phase > 2 * Double.pi { c.phase -= 2 * Double.pi }
                let into = s - c.chirpAt
                if c.on, into >= 0, into < 3 * (pulse + gap) {
                    let within = into % (pulse + gap)
                    if within < pulse {
                        let e = sin(Double.pi * Double(within) / Double(pulse))
                        let v = sin(c.phase) * e * e * c.gain
                        vl += v * c.gl
                        vr += v * c.gr
                    }
                }
                crickets[k] = c
            }
            l[i] += Float(lpL.run(vl) * level)
            r[i] += Float(lpR.run(vr) * level)
        }
    }
}

// MARK: - Birds

/// Far birds at dusk: a short song every 7 to 18 seconds, a few gliding notes, with a faint echo.
final class Birds: NatureLayer {
    private var dice: Dice
    private let shots = OneShots()
    private var nextSong: Int
    private let level: Double

    init(seed: UInt64, level: Double = 1) {
        dice = Dice(seed)
        self.level = level
        nextSong = Int(dice.range(4, 9) * soundRate)
    }

    private func song() -> [Float] {
        let notes = dice.int(3, 6)
        var out: [Float] = []
        let base = dice.range(2600, 4200)
        let trill = dice.chance(0.4)
        for _ in 0..<notes {
            let dur = dice.range(0.06, 0.17)
            let n = Int(dur * soundRate)
            let f0 = base * dice.range(0.8, 1.25), f1 = f0 * dice.range(0.75, 1.35)
            var ph = 0.0
            for i in 0..<n {
                let x = Double(i) / Double(n)
                let f = f0 + (f1 - f0) * x
                ph += 2 * Double.pi * f / soundRate
                let e = pow(sin(Double.pi * x), 1.5) * (trill ? 0.6 + 0.4 * sin(2 * Double.pi * 32 * Double(i) / soundRate) : 1)
                out.append(Float(sin(ph) * e))
            }
            out += [Float](repeating: 0, count: Int(dice.range(0.04, 0.13) * soundRate))
        }
        var lp = Biquad(.lowpass, 5200)
        let dark = out.map { Float(lp.run(Double($0))) }
        return echoed(dark, delays: [0.09, 0.21], gains: [0.25, 0.1])
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        while start + count > nextSong {
            shots.schedule(song(), at: max(start, nextSong), pan: dice.range(-0.8, 0.8), gain: dice.range(0.008, 0.018) * level)
            nextSong += Int(dice.range(7, 18) * soundRate)
        }
        shots.mix(into: &l, &r, start: start, count: count)
    }
}

// MARK: - Under the sea

/// Under water: a deep, slow swell and, now and then, a cluster of bubbles rising.
final class Undersea: NatureLayer {
    private var dice: Dice
    private var nl: Noise, nr: Noise
    private let shots = OneShots()
    private var lpL = Biquad(.lowpass, 230, q: 0.6), lpR = Biquad(.lowpass, 250, q: 0.6)
    private var hpL = Biquad(.highpass, 40), hpR = Biquad(.highpass, 40)
    private var brownL = 0.0, brownR = 0.0
    private let level: Double
    /// The bubbles rise on the scene's clock (DeepBubbles), from the vent you see them leave: the
    /// clock at sample 0, the next cluster's first sample, its vent and size, and the clusters
    /// heard so far on that clock (for the tests).
    private var clock0 = 0.0
    private var nextBubbles = Int.max
    private var vent = 0, size = 8
    private(set) var heard: [Double] = []

    init(seed: UInt64, level: Double = 1) {
        dice = Dice(seed)
        nl = Noise(seed: seed &+ 9)
        nr = Noise(seed: seed &+ 10)
        self.level = level
    }

    func align(clock: Double) {
        clock0 = clock
        planBubbles(after: clock)
    }

    private func planBubbles(after c: Double) {
        if let b = DeepBubbles.clusters(from: c, to: c + 120).first {
            nextBubbles = Int(((b.at - clock0) * soundRate).rounded(.down))
            vent = b.vent
            size = b.count
        } else {
            nextBubbles = Int.max
        }
    }

    private func bubbles(_ count: Int) -> [Float] {
        let total = Int(1.8 * soundRate)
        var out = [Float](repeating: 0, count: total + Int(0.1 * soundRate))
        for _ in 0..<count {
            let at = Int(dice.range(0, 1.5) * soundRate)
            let f0 = dice.logRange(300, 1100), tau = dice.range(0.02, 0.06), amp = dice.range(0.2, 1)
            var ph = 0.0
            let n = Int(tau * 6 * soundRate)
            for i in 0..<n where at + i < out.count {
                let t = Double(i) / soundRate
                ph += 2 * Double.pi * f0 * (1 + 0.5 * min(1, t / 0.04)) / soundRate
                out[at + i] += Float(sin(ph) * amp * exp(-t / tau))
            }
        }
        var lp = Biquad(.lowpass, 2200)
        return out.map { Float(lp.run(Double($0))) }
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        while start + count > nextBubbles {
            // The bubbles carry the deep's nature: its swell is mostly under 100 Hz, which the ear
            // barely hears at a quiet level (at 0.02 the layer sat 31 dB under the music, A-weighted).
            // From the side of the vent they rise from.
            shots.schedule(bubbles(size), at: max(start, nextBubbles), pan: vent == 0 ? -0.4 : 0.5, gain: 0.14 * level)
            heard.append(clock0 + Double(nextBubbles) / soundRate)
            planBubbles(after: clock0 + Double(nextBubbles + 1) / soundRate)
        }
        for i in 0..<count {
            let t = Double(start + i) / soundRate
            let swell = 0.7 + 0.3 * sin(2 * Double.pi * t / 14.3) * sin(2 * Double.pi * t / 37 + 1)
            brownL = brownL * 0.997 + nl.white() * 0.04
            brownR = brownR * 0.997 + nr.white() * 0.04
            l[i] += Float(hpL.run(lpL.run(brownL)) * 0.7 * swell * level)
            r[i] += Float(hpR.run(lpR.run(brownR)) * 0.7 * swell * level)
        }
        shots.mix(into: &l, &r, start: start, count: count)
    }
}

// MARK: - Desert night

/// Desert insects at night: one or two soft, high trills that come and go.
final class NightInsects: NatureLayer {
    private struct Trill { var f: Double; var am: Double; var gain: Double; var gl: Double; var gr: Double; var phase = 0.0; var on = false; var level = 0.0; var switchAt: Int }
    private var dice: Dice
    private var trills: [Trill] = []
    private var lpL = Biquad(.lowpass, 4800), lpR = Biquad(.lowpass, 4800)
    private let level: Double

    init(seed: UInt64, level: Double = 1) {
        dice = Dice(seed)
        self.level = level
        for _ in 0..<2 {
            let p = dice.range(-0.7, 0.7), a = (p + 1) * Double.pi / 4
            trills.append(Trill(f: dice.range(3100, 3800), am: dice.range(34, 46), gain: dice.range(0.002, 0.005),
                                gl: cos(a), gr: sin(a), switchAt: Int(dice.range(2, 12) * soundRate)))
        }
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        for i in 0..<count {
            let s = start + i
            let t = Double(s) / soundRate
            var vl = 0.0, vr = 0.0
            for k in 0..<trills.count {
                var x = trills[k]
                if s >= x.switchAt {
                    x.on.toggle()
                    x.switchAt = s + Int((x.on ? dice.range(8, 22) : dice.range(4, 14)) * soundRate)
                }
                x.level += ((x.on ? 1 : 0) - x.level) * 0.00004
                x.phase += 2 * Double.pi * x.f / soundRate
                if x.phase > 2 * Double.pi { x.phase -= 2 * Double.pi }
                let am = 0.5 + 0.5 * sin(2 * Double.pi * x.am * t)
                let v = sin(x.phase) * am * am * x.level * x.gain
                vl += v * x.gl
                vr += v * x.gr
                trills[k] = x
            }
            l[i] += Float(lpL.run(vl) * level)
            r[i] += Float(lpR.run(vr) * level)
        }
    }
}

// MARK: - Lake ice

/// A frozen lake: now and then the ice sings, a falling "pew" that echoes across the lake,
/// with a soft low boom under it.
final class LakeIce: NatureLayer {
    private var dice: Dice
    private let shots = OneShots()
    private var nextSong: Int
    private let level: Double

    init(seed: UInt64, level: Double = 1) {
        dice = Dice(seed)
        self.level = level
        nextSong = Int(dice.range(12, 30) * soundRate)
    }

    private func ping() -> [Float] {
        let n = Int(1.2 * soundRate)
        var out = [Float](repeating: 0, count: n)
        let f0 = dice.range(1200, 1900), f1 = dice.range(180, 320)
        var ph = 0.0, pb = 0.0
        let fb = dice.range(55, 80)
        for i in 0..<n {
            let t = Double(i) / soundRate
            let f = f1 + (f0 - f1) * exp(-t / 0.09)
            ph += 2 * Double.pi * f / soundRate
            pb += 2 * Double.pi * fb / soundRate
            out[i] = Float(sin(ph) * exp(-t / 0.14) * 0.8 + sin(pb) * exp(-t / 0.35) * 0.5 * min(1, t / 0.02))
        }
        var lp = Biquad(.lowpass, 2500)
        let dark = out.map { Float(lp.run(Double($0))) }
        return echoed(dark, delays: [0.11, 0.22, 0.33, 0.44, 0.55], gains: [0.5, 0.28, 0.15, 0.08, 0.04])
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        while start + count > nextSong {
            shots.schedule(ping(), at: max(start, nextSong), pan: dice.range(-0.7, 0.7), gain: dice.range(0.012, 0.025) * level)
            nextSong += Int(dice.range(25, 70) * soundRate)
        }
        shots.mix(into: &l, &r, start: start, count: count)
    }
}

// MARK: - Snow

/// A snowy night: far owl calls now and then, and the soft fall of snow from a branch.
final class SnowNight: NatureLayer {
    private var dice: Dice
    private var puffDice: Dice
    private let shots = OneShots()
    private var nextOwl: Int
    private let level: Double
    /// Snow sliding off a branch comes on the scene's clock (BranchSnow), when and where the
    /// scene shows it fall: the scene's clock at sample 0, the next slide's first sample, where
    /// and how big it is, and the slides heard so far, on that clock (for the tests).
    private var clock0 = 0.0
    private var nextSlide = Int.max
    private var slideX = 0.5, slideSize = 0.75
    private(set) var slid: [Double] = []

    init(seed: UInt64, level: Double = 1) {
        dice = Dice(seed)
        puffDice = Dice(seed &+ 77)
        self.level = level
        nextOwl = Int(dice.range(18, 40) * soundRate)
    }

    func align(clock: Double) {
        clock0 = clock
        planSlide(after: clock)
    }

    private func planSlide(after c: Double) {
        if let s = BranchSnow.slides(from: c, to: c + 300).first {
            nextSlide = Int(((s.at - clock0) * soundRate).rounded(.down))
            slideX = s.x
            slideSize = s.size
        } else {
            nextSlide = Int.max
        }
    }

    private func hoot(_ f: Double, _ dur: Double) -> [Float] {
        let n = Int(dur * soundRate)
        var out = [Float](repeating: 0, count: n)
        var ph = 0.0
        var breath = Biquad(.bandpass, f * 2, q: 3)
        var noise = Noise(seed: UInt64(f * 1000))
        for i in 0..<n {
            let x = Double(i) / Double(n)
            ph += 2 * Double.pi * f * (1 - 0.05 * x) / soundRate
            let e = pow(sin(Double.pi * x), 0.8)
            out[i] = Float((sin(ph) + 0.15 * sin(2 * ph) + breath.run(noise.white()) * 0.3) * e)
        }
        return out
    }

    private func owl() -> [Float] {
        let f = dice.range(330, 410)
        var out: [Float] = []
        let pattern: [(Double, Double)] = [(0.45, 0.35), (0.22, 0.12), (0.3, 0.45), (0.4, 0.0)]
        for (dur, rest) in pattern {
            out += hoot(f, dur)
            out += [Float](repeating: 0, count: Int(rest * soundRate))
        }
        var lp = Biquad(.lowpass, 1300)
        let dark = out.map { Float(lp.run(Double($0))) }
        return echoed(dark, delays: [0.16, 0.34], gains: [0.3, 0.12])
    }

    private func puff() -> [Float] {
        let n = Int(puffDice.range(0.5, 0.9) * soundRate)
        var out = [Float](repeating: 0, count: n)
        var lp = Biquad(.lowpass, 750, q: 0.6)
        for i in 0..<n {
            let x = Double(i) / Double(n)
            out[i] = Float(lp.run(puffDice.white()) * pow(sin(Double.pi * x), 2))
        }
        return out
    }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        while start + count > nextOwl {
            shots.schedule(owl(), at: max(start, nextOwl), pan: dice.range(-0.8, 0.8), gain: dice.range(0.012, 0.022) * level)
            nextOwl += Int(dice.range(35, 90) * soundRate)
        }
        while start + count > nextSlide {
            // From the side of the screen it falls on, as loud as it is big.
            shots.schedule(puff(), at: max(start, nextSlide), pan: (slideX - 0.5) * 1.4, gain: 0.06 * slideSize * level)
            slid.append(clock0 + Double(nextSlide) / soundRate)
            planSlide(after: clock0 + Double(nextSlide + 1) / soundRate)
        }
        shots.mix(into: &l, &r, start: start, count: count)
    }
}

// MARK: - Wind chimes

/// Glass wind chimes far off in a garden: one to three notes from a pentatonic set, now and then.
final class Chimes: NatureLayer {
    private var dice: Dice
    private let shots = OneShots()
    private var next: Int
    private let notes: [Double]
    private let level: Double

    /// Whether a note sits well with the music at a moment of the scene's clock (the piece's
    /// `Composer.fits`). A chime rings only such notes, so it keeps out of the way of a borrowed
    /// chord; with nothing set, any note of the set.
    var fits: ((_ clock: Double, _ midi: Double) -> Bool)?

    /// The scene's clock at sample 0, and the clusters rung so far on it (for the tests).
    private var clock0 = 0.0
    private(set) var rung: [Double] = []

    init(seed: UInt64, notes: [Double], level: Double = 1) {
        dice = Dice(seed)
        self.notes = notes
        self.level = level
        next = Int(dice.range(5, 12) * soundRate)
    }

    /// The chimes ring with the petals' wind (PetalWind), on the scene's clock.
    func align(clock: Double) { clock0 = clock }

    func add(into l: inout [Float], _ r: inout [Float], start: Int, count: Int) {
        while start + count > next {
            var at = max(start, next)
            rung.append(clock0 + Double(at) / soundRate)
            for _ in 0..<dice.int(1, 3) {
                let clock = clock0 + Double(at) / soundRate
                let pool = fits.map { fits in notes.filter { fits(clock, $0) } } ?? notes
                let x = Instrument.crystal(hz(dice.pick(pool.isEmpty ? notes : pool)), t60: 2.8, mallet: 2400, seed: UInt64(at))
                shots.schedule(x, at: at, pan: dice.range(-0.6, 0.6), gain: dice.range(0.025, 0.05) * level)
                at += Int(dice.range(0.15, 0.6) * soundRate)
            }
            // Every 6 to 16 seconds on average, sooner while the wind blows the petals hard, later
            // in the calm between gusts (4 to 29 seconds).
            let wind = PetalWind.strength(clock0 + Double(next) / soundRate)
            next += Int(dice.range(6, 16) / (0.55 + 0.9 * wind) * soundRate)
        }
        shots.mix(into: &l, &r, start: start, count: count)
    }
}
