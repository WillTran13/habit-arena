// The instruments of the break sounds (docs/BREAK_THEMES.md). Each renders one whole note.
// They are soft by design: felt hammers, slow bows, breathy winds, dark filters, no hard
// attacks. Levels are set so one note at velocity 1 peaks near -12 dBFS before the mix.

import Foundation

/// A rendered note: mono (left only, the stream pans it) or stereo.
struct Rendered {
    var left: [Float]
    var right: [Float]?

    /// Stopped after `seconds`, as a hand stops a string or a bell: it falls away over a tenth of a
    /// second, then silence.
    func damped(after seconds: Double, over fade: Double = 0.1) -> Rendered {
        let a = max(0, Int(seconds * soundRate)), n = max(1, Int(fade * soundRate))
        func cut(_ x: [Float]) -> [Float] {
            guard a < x.count else { return x }
            var y = Array(x[0..<min(x.count, a + n)])
            for i in a..<y.count {
                let u = 1 - Float(i - a) / Float(n)
                y[i] *= u * u
            }
            return y
        }
        return Rendered(left: cut(left), right: right.map(cut))
    }
}

enum Voice {
    case piano                    // felt piano: soft hammers, long ring
    case rhodes                   // electric piano (FM), warm and round
    case pad(bright: Double)      // detuned saws through a slow low-pass; bright = cutoff (Hz)
    case strings(attack: Double)  // a soft string section
    case cello                    // one bowed low voice
    case organ                    // pipe organ: flue ranks, a soft chiff, a little celeste
    case harp                     // plucked string, bright and long
    case guitar                   // plucked string with a wooden body
    case koto                     // plucked silk string, near the bridge
    case celesta                  // small struck glass bar
    case glass                    // a long glass bell, far away
    case bowl                     // singing bowl
    case flute(breath: Double)    // a breathy wind voice (low recorder, shakuhachi)
    case choir                    // a hummed "oo"
    case sub                      // a low sine swell
    case whale(to: Double)        // a sliding call, to `to` times the start pitch
    case violin(slide: Double, attack: Double, mute: Bool)   // a solo violin: it slides in from `slide`
                                  // semitones away, bows in over `attack` seconds; muted, darker
    case pizz                     // a plucked violin string

    /// The bed (pads, strings, organ): it swells and settles with the scenes' breathing light,
    /// six times a minute (AmbienceStream.breath). The lines and the bells over it do not.
    var breathes: Bool {
        switch self {
        case .pad, .strings, .organ: return true
        default: return false
        }
    }

    func render(freq f: Double, velocity v: Double, hold: Double, seed: UInt64) -> Rendered {
        let v = max(0.02, min(1, v))
        switch self {
        case .piano: return Rendered(left: Voices.piano(f, v, hold, seed))
        case .rhodes: return Rendered(left: Voices.rhodes(f, v, hold, seed))
        case .pad(let bright): return Voices.pad(f, v, hold, bright, seed)
        case .strings(let attack): return Voices.strings(f, v, hold, attack, seed)
        case .cello: return Rendered(left: Voices.cello(f, v, hold, seed))
        case .organ: return Voices.organ(f, v, hold, seed)
        case .harp: return Rendered(left: Voices.pluck(f, v, t60: max(1.2, min(4, 3.6 * pow(220 / f, 0.5))), loss: 0.5, bright: 0.85, body: false, seed: seed))
        case .guitar: return Rendered(left: Voices.pluck(f, v, t60: max(1.0, min(2.6, 2.4 * pow(150 / f, 0.5))), loss: 0.52, bright: 0.55, body: true, seed: seed))
        case .koto: return Rendered(left: Voices.pluck(f, v, t60: max(0.9, min(3, 2.4 * pow(300 / f, 0.5))), loss: 0.5, bright: 0.95, body: false, seed: seed))
        case .celesta: return Rendered(left: Voices.scaled(Instrument.crystal(f, t60: 1.6, mallet: 2600 + 2400 * v, seed: seed), 0.16 * v))
        case .glass: return Rendered(left: Voices.scaled(Instrument.crystal(f, t60: 3.6, mallet: 2200, seed: seed), 0.12 * v))
        case .bowl: return Rendered(left: Voices.scaled(Instrument.bowl(f, t60: 7, mallet: 1600, seed: seed), 0.14 * v))
        case .flute(let breath): return Rendered(left: Voices.flute(f, v, hold, breath, seed))
        case .choir:
            let x = Synth.choir([f], seconds: hold + 3, attack: min(2.5, hold * 0.4 + 0.3), release: 3, vowel: .oo, voices: 3, seed: seed)
            return Rendered(left: Voices.scaled(x, 0.035 * v))
        case .sub: return Rendered(left: Voices.sub(f, v, hold))
        case .whale(let to): return Rendered(left: Voices.whale(f, v, hold, to, seed))
        case .violin(let slide, let attack, let mute):
            return Rendered(left: Voices.violin(f, v, hold, slide: slide, attack: attack, mute: mute, seed: seed))
        case .pizz: return Rendered(left: Voices.pizz(f, v, seed))
        }
    }
}

enum Voices {
    static func scaled(_ x: [Float], _ g: Double) -> [Float] {
        let k = Float(g)
        return x.map { $0 * k }
    }

    /// A cosine release that starts at `from` and reaches silence at the end.
    static func release(_ x: inout [Double], from: Int) {
        let n = x.count
        guard from < n - 1 else { return }
        let span = Double(n - from)
        for i in max(0, from)..<n { x[i] *= 0.5 + 0.5 * cos(Double.pi * Double(i - from) / span) }
    }

    /// Felt piano: partials a little stretched (string stiffness), two strings per note beating
    /// slowly, a fast and a slow decay, highs that the soft hammer barely excites.
    static func piano(_ f: Double, _ v: Double, _ hold: Double, _ seed: UInt64) -> [Float] {
        var rng = Noise(seed: seed)
        let ring = max(2.2, min(12, 8.5 * pow(130 / f, 0.5)))
        let len = min(ring, hold + 0.9)
        let n = max(1, Int(len * soundRate))
        var out = [Double](repeating: 0, count: n)
        let bright = 900 + 2600 * v
        out.withUnsafeMutableBufferPointer { o in
            for k in 1...14 {
                let kk = Double(k)
                let fk = f * kk * (1 + 0.00032 * kk * kk).squareRoot()
                if fk > 6500 { break }
                let amp = pow(1 / kk, 1.1) / (1 + pow(fk / bright, 2))
                if amp < 0.002 { continue }
                let tSlow = ring / (1 + 0.32 * (kk - 1)), tFast = tSlow * 0.16
                let dSlow = pow(0.001, 1 / (tSlow * soundRate)), dFast = pow(0.001, 1 / (tFast * soundRate))
                let sides: [Double] = k <= 7 ? [-1, 1] : [0]
                for side in sides {
                    let fs = fk * (1 + side * 0.00035)
                    let w = 2 * Double.pi * fs / soundRate
                    let c = cos(w), s = sin(w)
                    let ph = rng.unit() * 2 * Double.pi
                    var x = cos(ph), y = sin(ph)
                    let share = sides.count == 2 ? 0.5 : 1.0
                    var eS = amp * share * 0.55, eF = amp * share * 0.45
                    for i in 0..<n {
                        o[i] += y * (eS + eF)
                        let nx = x * c - y * s
                        y = x * s + y * c
                        x = nx
                        eS *= dSlow
                        eF *= dFast
                        if eS < 1e-7 { break }
                    }
                }
            }
        }
        // The hammer's soft felt thump.
        var lp = Biquad(.lowpass, 700 + 1400 * v)
        let hn = min(n, Int(0.014 * soundRate))
        for i in 0..<hn { out[i] += lp.run(rng.white()) * 0.03 * v * exp(-Double(i) / (0.003 * soundRate)) }
        Synth.applyAttack(&out, 0.004)
        release(&out, from: Int(hold * soundRate))
        let g = 0.2 * (0.35 + 0.65 * v)
        return out.map { Float($0 * g) }
    }

    /// Electric piano by FM: the bell-like bite at the start softens into a round tone.
    static func rhodes(_ f: Double, _ v: Double, _ hold: Double, _ seed: UInt64) -> [Float] {
        var rng = Noise(seed: seed)
        let ring = max(2, min(7, 5 * pow(200 / f, 0.4)))
        let len = min(ring, hold + 0.5)
        let n = max(1, Int(len * soundRate))
        var out = [Double](repeating: 0, count: n)
        var pc = rng.unit() * 2 * Double.pi, pm = 0.0
        let w = 2 * Double.pi * f / soundRate
        var index = 1.4 * v + 0.35
        let dIndex = exp(-1 / (0.25 * soundRate))
        var e1 = 0.6, e2 = 0.4
        let d1 = pow(0.001, 1 / (ring * 0.3 * soundRate)), d2 = pow(0.001, 1 / (ring * soundRate))
        // The tine's faint high bark.
        let wb = 2 * Double.pi * min(7000, f * 7.1) / soundRate
        var pb = 0.0, eb = 0.05 * v
        let db = exp(-1 / (0.06 * soundRate))
        for i in 0..<n {
            out[i] = sin(pc + (index + 0.2) * sin(pm)) * (e1 + e2) + sin(pb) * eb
            pc += w
            pm += w
            pb += wb
            if pc > 2 * Double.pi { pc -= 2 * Double.pi }
            if pm > 2 * Double.pi { pm -= 2 * Double.pi }
            if pb > 2 * Double.pi { pb -= 2 * Double.pi }
            index *= dIndex
            e1 *= d1
            e2 *= d2
            eb *= db
        }
        var lp = Biquad(.lowpass, 4200)
        for i in 0..<n { out[i] = lp.run(out[i]) }
        Synth.applyAttack(&out, 0.003)
        release(&out, from: Int(hold * soundRate))
        let g = 0.16 * (0.4 + 0.6 * v)
        return out.map { Float($0 * g) }
    }

    /// A warm pad: saws a few cents apart in each ear, a sine an octave down, a low-pass that
    /// breathes slowly; a slow swell in and a long fade out.
    static func pad(_ f: Double, _ v: Double, _ hold: Double, _ bright: Double, _ seed: UInt64) -> Rendered {
        var rng = Noise(seed: seed)
        let attack = min(3.0, max(0.8, hold * 0.35)), rel = 4.0
        let n = max(1, Int((hold + rel) * soundRate))
        var l = [Float](repeating: 0, count: n), r = [Float](repeating: 0, count: n)
        let cents: [(Double, Bool)] = [(-7, true), (4, true), (7, false), (-4, false)]
        var phases = cents.map { _ in rng.unit() }
        let dts = cents.map { f * pow(2, $0.0 / 1200) / soundRate }
        var sub = rng.unit() * 2 * Double.pi
        let wSub = 2 * Double.pi * f * 0.5 / soundRate
        var lpL = Biquad(.lowpass, bright, q: 0.6), lpR = Biquad(.lowpass, bright, q: 0.6)
        let lfoPhase = rng.unit() * 2 * Double.pi
        let a = Int(attack * soundRate), h = Int(hold * soundRate)
        let g = 0.055 * (0.5 + 0.5 * v)
        for i in 0..<n {
            if i % 64 == 0 {
                let t = Double(i) / soundRate
                let fc = bright * (1 + 0.14 * sin(2 * Double.pi * 0.06 * t + lfoPhase))
                lpL.set(.lowpass, fc, q: 0.6)
                lpR.set(.lowpass, fc * 1.03, q: 0.6)
            }
            var sl = 0.0, sr = 0.0
            for k in 0..<cents.count {
                let s = blepSaw(phases[k], dts[k])
                phases[k] += dts[k]
                if phases[k] >= 1 { phases[k] -= 1 }
                if cents[k].1 { sl += s } else { sr += s }
            }
            let s0 = sin(sub) * 0.35
            sub += wSub
            if sub > 2 * Double.pi { sub -= 2 * Double.pi }
            var env = 1.0
            if i < a { env = smooth(0, Double(a), Double(i)) }
            if i > h { env *= 0.5 + 0.5 * cos(Double.pi * Double(i - h) / Double(max(1, n - h))) }
            l[i] = Float((lpL.run(sl) + s0) * env * g)
            r[i] = Float((lpR.run(sr) + s0) * env * g)
        }
        return Rendered(left: l, right: r)
    }

    /// A soft string section: five bows, each a little out of tune with its own vibrato that
    /// starts late, through a dark low-pass; the bows swell in.
    static func strings(_ f: Double, _ v: Double, _ hold: Double, _ attack: Double, _ seed: UInt64) -> Rendered {
        var rng = Noise(seed: seed)
        let rel = 2.4
        let n = max(1, Int((hold + rel) * soundRate))
        var l = [Float](repeating: 0, count: n), r = [Float](repeating: 0, count: n)
        let count = 5
        var phase = (0..<count).map { _ in rng.unit() }
        let base = (0..<count).map { _ in f * pow(2, (rng.unit() - 0.5) * 20 / 1200) }
        let vibRate = (0..<count).map { _ in 4.6 + rng.unit() * 1.2 }
        let vibDepth = (0..<count).map { _ in 0.0016 + rng.unit() * 0.001 }
        let vibPhase = (0..<count).map { _ in rng.unit() * 2 * Double.pi }
        var lpL = Biquad(.lowpass, 3000, q: 0.7), lpR = Biquad(.lowpass, 3100, q: 0.7)
        var hpL = Biquad(.highpass, 90), hpR = Biquad(.highpass, 90)
        let a = max(1, Int(attack * soundRate)), h = Int(hold * soundRate)
        let g = 0.034 * (0.5 + 0.5 * v)
        for i in 0..<n {
            let t = Double(i) / soundRate
            let vibOn = smooth(0.5, 1.6, t)
            var sl = 0.0, sr = 0.0
            for k in 0..<count {
                let fk = base[k] * (1 + vibDepth[k] * vibOn * sin(2 * Double.pi * vibRate[k] * t + vibPhase[k]))
                let dt = fk / soundRate
                let s = blepSaw(phase[k], dt)
                phase[k] += dt
                if phase[k] >= 1 { phase[k] -= 1 }
                if k % 2 == 0 { sl += s; sr += s * 0.35 } else { sr += s; sl += s * 0.35 }
            }
            var env = smooth(0, Double(a), Double(i))
            if i > h { env *= 0.5 + 0.5 * cos(Double.pi * Double(i - h) / Double(max(1, n - h))) }
            l[i] = Float(hpL.run(lpL.run(sl)) * env * g)
            r[i] = Float(hpR.run(lpR.run(sr)) * env * g)
        }
        return Rendered(left: l, right: r)
    }

    /// One bowed low voice: the bowed string (`bowed`) with a cello's body, bowed in softly.
    static func cello(_ f: Double, _ v: Double, _ hold: Double, _ seed: UInt64) -> [Float] {
        bowed(.cello, f, v, hold, slide: 0, attack: 0.35, mute: false, seed: seed)
    }

    /// A pipe organ: flue ranks (16', 8', 4', 2 2/3', 2', 1 1/3'), a soft chiff of air at the
    /// start, the right side's 8' a little sharp (a celeste), the wind's slow breathing.
    static func organ(_ f: Double, _ v: Double, _ hold: Double, _ seed: UInt64) -> Rendered {
        var rng = Noise(seed: seed)
        let ranks: [(Double, Double)] = [(0.5, 0.22), (1, 1.0), (2, 0.42), (3, 0.15), (4, 0.18), (6, 0.05)]
        let rel = 0.9, attack = 0.32
        let n = max(1, Int((hold + rel) * soundRate))
        var l = [Float](repeating: 0, count: n), r = [Float](repeating: 0, count: n)
        var xs: [Double] = [], ys: [Double] = [], cs: [Double] = [], ss: [Double] = [], amps: [Double] = []
        for (ratio, amp) in ranks where f * ratio < 7000 {
            let w = 2 * Double.pi * f * ratio / soundRate
            let ph = rng.unit() * 2 * Double.pi
            xs.append(cos(ph)); ys.append(sin(ph)); cs.append(cos(w)); ss.append(sin(w)); amps.append(amp)
        }
        let wc = 2 * Double.pi * (f + 0.7) / soundRate
        var xc = 1.0, yc = 0.0
        let ccos = cos(wc), csin = sin(wc)
        var chiff = Biquad(.bandpass, min(4000, f * 3), q: 1.5)
        let a = Int(attack * soundRate), h = Int(hold * soundRate)
        let breathPhase = rng.unit() * 2 * Double.pi
        let g = 0.042 * (0.6 + 0.4 * v)
        for i in 0..<n {
            let t = Double(i) / soundRate
            var sum = 0.0, eight = 0.0
            for k in 0..<xs.count {
                sum += ys[k] * amps[k]
                if k == 1 { eight = ys[k] * amps[k] }
                let nx = xs[k] * cs[k] - ys[k] * ss[k]
                ys[k] = xs[k] * ss[k] + ys[k] * cs[k]
                xs[k] = nx
            }
            let cel = yc
            let nxc = xc * ccos - yc * csin
            yc = xc * csin + yc * ccos
            xc = nxc
            let air = chiff.run(rng.white()) * 0.05 * exp(-t / 0.06)
            var env = smooth(0, Double(a), Double(i)) * (1 + 0.02 * sin(2 * Double.pi * 0.17 * t + breathPhase))
            if i > h { env *= 0.5 + 0.5 * cos(Double.pi * Double(i - h) / Double(max(1, n - h))) }
            l[i] = Float((sum + air) * env * g)
            r[i] = Float((sum - eight + cel + air) * env * g)
        }
        return Rendered(left: l, right: r)
    }

    /// A plucked string (Karplus-Strong): a burst of noise in a delay one period long, filtered
    /// a little each time round. `loss`: the loop's averaging weight (0.5 bright ... 0.6 dark).
    static func pluck(_ f: Double, _ v: Double, t60: Double, loss: Double, bright: Double, body: Bool, seed: UInt64) -> [Float] {
        var rng = Noise(seed: seed)
        let n = max(1, Int((t60 + 0.05) * soundRate))
        let period = soundRate / f
        let dTotal = period - loss
        let N = max(2, Int(dTotal))
        let frac = dTotal - Double(N)
        let c = (1 - frac) / (1 + frac)
        // The pluck: noise, darker for a soft touch.
        var buf = [Double](repeating: 0, count: N)
        var lpx = 0.0
        let k = 0.15 + 0.8 * bright * (0.5 + 0.5 * v)
        for i in 0..<N {
            lpx += k * (rng.white() - lpx)
            buf[i] = lpx
        }
        let mean = buf.reduce(0, +) / Double(N)
        for i in 0..<N { buf[i] -= mean }
        let g = pow(0.001, 1 / (t60 * f))
        var out = [Double](repeating: 0, count: n)
        var idx = 0, prev = 0.0, apX = 0.0, apY = 0.0
        for i in 0..<n {
            let cur = buf[idx]
            let avg = (1 - loss) * cur + loss * prev
            prev = cur
            let ap = c * avg + apX - c * apY
            apX = avg
            apY = ap
            buf[idx] = ap * g
            idx += 1
            if idx == N { idx = 0 }
            out[i] = cur
        }
        if body {
            var b1 = Biquad(.bandpass, 105, q: 1.4), b2 = Biquad(.bandpass, 230, q: 2), lp = Biquad(.lowpass, 3800)
            for i in 0..<n {
                let x = out[i]
                out[i] = lp.run(x + b1.run(x) * 0.9 + b2.run(x) * 0.5)
            }
        } else {
            var lp = Biquad(.lowpass, 5200)
            for i in 0..<n { out[i] = lp.run(out[i]) }
        }
        Synth.applyAttack(&out, 0.0012)
        let gain = 0.36 * (0.3 + 0.7 * v)
        return out.map { Float($0 * gain) }
    }

    /// A breathy wind voice: a round tone, air around it, a small scoop up to the pitch, a late
    /// vibrato, a slow swell within the note.
    static func flute(_ f: Double, _ v: Double, _ hold: Double, _ breath: Double, _ seed: UInt64) -> [Float] {
        var rng = Noise(seed: seed)
        let rel = 0.5, attack = 0.16
        let n = max(1, Int((hold + rel) * soundRate))
        var out = [Double](repeating: 0, count: n)
        var ph = rng.unit() * 2 * Double.pi
        let vibRate = 4.6 + rng.unit() * 0.6
        var air = Biquad(.bandpass, min(5000, f * 2), q: 1.4), lp = Biquad(.lowpass, 4000)
        let a = Int(attack * soundRate), h = Int(hold * soundRate)
        for i in 0..<n {
            let t = Double(i) / soundRate
            let scoop = pow(2, -25 * (1 - smooth(0, 0.16, t)) / 1200)
            let vib = 1 + 0.004 * smooth(0.45, 1.05, t) * sin(2 * Double.pi * vibRate * t)
            ph += 2 * Double.pi * f * scoop * vib / soundRate
            if ph > 2 * Double.pi { ph -= 2 * Double.pi }
            let tone = sin(ph) + 0.14 * sin(2 * ph) + 0.05 * sin(3 * ph)
            let wind = air.run(rng.white()) * breath * (0.07 + 0.2 * exp(-t / 0.08))
            let swell = 1 + 0.1 * sin(Double.pi * min(1, t / max(0.3, hold)))
            var env = smooth(0, Double(a), Double(i)) * swell
            if i > h { env *= 0.5 + 0.5 * cos(Double.pi * Double(i - h) / Double(max(1, n - h))) }
            out[i] = lp.run(tone + wind) * env
        }
        let g = 0.1 * (0.45 + 0.55 * v)
        return out.map { Float($0 * g) }
    }

    /// A low sine that swells in and fades out.
    static func sub(_ f: Double, _ v: Double, _ hold: Double) -> [Float] {
        let n = max(1, Int((hold + 4) * soundRate))
        var out = [Float](repeating: 0, count: n)
        let w = 2 * Double.pi * f / soundRate
        let a = Int(min(3, hold * 0.5 + 0.5) * soundRate), h = Int(hold * soundRate)
        let g = 0.11 * v
        for i in 0..<n {
            var env = smooth(0, Double(a), Double(i))
            if i > h { env *= 0.5 + 0.5 * cos(Double.pi * Double(i - h) / Double(max(1, n - h))) }
            out[i] = Float(sin(w * Double(i)) * env * g)
        }
        return out
    }

    /// A sliding call, like a far whale: a round tone gliding to `to` times its pitch, a slow
    /// wobble, a vowel-like body.
    static func whale(_ f: Double, _ v: Double, _ hold: Double, _ to: Double, _ seed: UInt64) -> [Float] {
        var rng = Noise(seed: seed)
        let len = hold + 1.6
        let n = max(1, Int(len * soundRate))
        var out = [Double](repeating: 0, count: n)
        var ph = rng.unit() * 2 * Double.pi
        var formant = Biquad(.bandpass, 650, q: 2), lp = Biquad(.lowpass, 2400)
        let a = Int(1.0 * soundRate), h = Int(hold * soundRate)
        for i in 0..<n {
            let t = Double(i) / soundRate
            let glide = pow(to, smooth(0.1, 0.85, t / len))
            let vib = 1 + 0.012 * sin(2 * Double.pi * 0.6 * t)
            ph += 2 * Double.pi * f * glide * vib / soundRate
            if ph > 2 * Double.pi { ph -= 2 * Double.pi }
            let tone = sin(ph) + 0.35 * sin(2 * ph) + 0.12 * sin(3 * ph)
            var env = smooth(0, Double(a), Double(i))
            if i > h { env *= 0.5 + 0.5 * cos(Double.pi * Double(i - h) / Double(max(1, n - h))) }
            out[i] = lp.run(tone * 0.5 + formant.run(tone) * 0.8) * env
        }
        let g = 0.08 * v
        return out.map { Float($0 * g) }
    }

    /// A bowed string's make: its body's resonances (Hz, Q, gain), the high-pass under it, its
    /// low-pass (base plus span times the velocity; muted, darker), the band of its bow noise, its
    /// vibrato (speed in Hz, plus up to 0.6; depth in semitones each way), where the bow meets the
    /// string (a share of its length, plus up to 0.04), its level and its release.
    struct Bowed {
        var body: [(f: Double, q: Double, g: Double)]
        var low: Double
        var cut: (base: Double, span: Double)
        var muted: (base: Double, span: Double)
        var hiss: Double
        var rate: Double
        var depth: Double
        var bow: Double
        var gain: Double
        var release: Double

        /// The violin: the air mode near 280 Hz, the corpus modes near 470 and 540 Hz, a few higher,
        /// the bridge hill near 2.7 kHz.
        static let violin = Bowed(body: [(275, 8, 0.5), (410, 6, 0.3), (465, 10, 0.75), (545, 10, 0.65),
                                         (780, 5, 0.3), (1150, 5, 0.22), (2700, 1.4, 0.28), (4200, 2.5, 0.08)],
                                  low: 185, cut: (2600, 2600), muted: (2000, 800), hiss: 2900, rate: 5.8, depth: 0.14, bow: 0.14,
                                  gain: 0.3, release: 0.3)
        /// The cello: its air mode near 105 Hz and its body near 180 to 600 Hz kept low, so its
        /// lowest notes do not boom (they did, 7 dB over the old cello, on the prototype); a slower,
        /// wider vibrato. One note at velocity 1: -14 to -18 dBFS peak, -23 dB RMS on average (the old
        /// cello's -23.7), as even across its range.
        static let cello = Bowed(body: [(105, 6, 0.22), (180, 7, 0.35), (225, 8, 0.4), (300, 6, 0.4),
                                        (420, 5, 0.35), (600, 4, 0.28), (1400, 1.5, 0.2), (2600, 2.5, 0.06)],
                                 low: 55, cut: (1500, 1700), muted: (1200, 600), hiss: 1800, rate: 5.0, depth: 0.16, bow: 0.13,
                                 gain: 0.26, release: 0.45)
    }

    /// A solo violin, bowed over the fingerboard (sul tasto: round and soft), for the break
    /// pieces' new voice (docs/BREAK_MUSIC_RESEARCH.md, section 6). Measured on a prototype before
    /// it was ported: one note at velocity 1 peaks at -11 to -15.5 dBFS, as the cello does; its
    /// brightness centre is near 1.4 kHz at E5, 1.8 at A5 (a little darker as the bow bites).
    static func violin(_ f: Double, _ v: Double, _ hold: Double, slide: Double, attack: Double, mute: Bool, seed: UInt64) -> [Float] {
        bowed(.violin, f, v, hold, slide: slide, attack: attack, mute: mute, seed: seed)
    }

    /// A bowed string. The string: a sawtooth with the notches of the bow's place on it, and small
    /// irregularities of pitch and level; then the body's resonances and a little bow noise. A
    /// vibrato that grows into the long notes (the violin's about 6 times a second and a seventh of
    /// a semitone each way, as players measure), its speed wandering a little; a slide in from
    /// `slide` semitones away when asked, as an erhu slides, with the bow a little lighter as it
    /// moves; a slow bow (`attack`, seconds) to begin a phrase and a quick one within it; a small
    /// swell on long notes. The tone follows the bow: darker as it bites, opening as the note
    /// swells, darker again as it lifts (a real string brightens with the bow's weight). `mute`: a
    /// mute on the bridge, darker and farther.
    static func bowed(_ kind: Bowed, _ f: Double, _ v: Double, _ hold: Double, slide: Double, attack: Double, mute: Bool, seed: UInt64) -> [Float] {
        var rng = Noise(seed: seed)
        let rel = kind.release
        let n = max(1, Int((hold + rel) * soundRate))
        var out = [Double](repeating: 0, count: n)
        let glide = slide == 0 ? 0 : 0.1 + 0.035 * min(9, abs(slide))
        let rate = kind.rate + 0.6 * rng.unit()
        let depth = kind.depth * (0.7 + 0.3 * smooth(0.8, 2.5, hold))
        let vibOn = glide + 0.3, vibFull = glide + 1.0
        var phase = rng.unit(), vph = rng.unit() * 2 * Double.pi
        let beta = kind.bow + 0.04 * rng.unit()
        var jitter = 0.0, drift = 0.0, shimmer = 0.0
        let ja = 1 - exp(-2 * Double.pi * 40 / soundRate), da = 1 - exp(-2 * Double.pi * 1.2 / soundRate)
        let sa = 1 - exp(-2 * Double.pi * 9 / soundRate)
        var body = kind.body.map { (filter: Biquad(.bandpass, $0.f, q: $0.q), gain: mute && $0.f > 2000 ? $0.g * 0.35 : $0.g) }
        let cut = mute ? kind.muted.base + kind.muted.span * v : kind.cut.base + kind.cut.span * v
        var hp = Biquad(.highpass, kind.low, q: 0.7), lp = Biquad(.lowpass, cut * 0.7, q: 0.7)
        var hiss = Biquad(.bandpass, kind.hiss, q: 0.8)
        let a = max(0.02, attack) * (1.25 - 0.5 * v)
        let swell = hold > 1.2 ? 0.1 : 0
        let w = 2 * Double.pi * rate / soundRate
        for i in 0..<n {
            let t = Double(i) / soundRate
            var semis = depth * smooth(vibOn, vibFull, t) * sin(vph)
            if glide > 0 { semis += slide * (1 - smooth(0, glide, t)) }
            vph += w * (1 + 0.5 * drift)
            jitter += ja * (rng.white() - jitter)
            drift += da * (rng.white() - drift)
            shimmer += sa * (rng.white() - shimmer)
            let dt = f * pow(2, semis / 12) * (1 + 0.0035 * jitter + 0.012 * drift) / soundRate
            var p2 = phase + beta
            if p2 >= 1 { p2 -= 1 }
            let x = blepSaw(phase, dt) - 0.5 * blepSaw(p2, dt)
            phase += dt
            if phase >= 1 { phase -= 1 }
            // Bow noise, most as the string slips (once a period), more as the bow bites.
            let bow = hiss.run(rng.white()) * (0.6 + 0.4 * cos(2 * Double.pi * phase)) * (0.035 + 0.06 * exp(-t / 0.12))
            let s = x * (1 + 0.04 * shimmer) + bow
            var y = 0.18 * s
            for k in 0..<body.count { y += body[k].filter.run(s) * body[k].gain }
            var env = smooth(0, a, t)
            if glide > 0 && t < glide { env *= 1 - 0.1 * sin(Double.pi * t / glide) }
            if swell > 0 { env *= 1 + swell * sin(Double.pi * min(1, t / max(0.3, hold))) }
            if t > hold { env *= 0.5 + 0.5 * cos(Double.pi * (t - hold) / rel) }
            if i % 64 == 0 { lp.set(.lowpass, cut * (0.7 + 0.35 * min(1.1, env)), q: 0.7) }
            y = lp.run(hp.run(y))
            out[i] = y * env
        }
        let g = kind.gain * (0.45 + 0.55 * v)
        return out.map { Float($0 * g) }
    }

    /// A plucked violin string (pizzicato): a short pluck through the violin's body.
    static func pizz(_ f: Double, _ v: Double, _ seed: UInt64) -> [Float] {
        let x = pluck(f, v, t60: max(0.4, min(1.2, 0.9 * pow(440 / f, 0.4))), loss: 0.55, bright: 0.45, body: false, seed: seed)
        var body = Bowed.violin.body.prefix(6).map { (filter: Biquad(.bandpass, $0.f, q: $0.q), gain: $0.g) }
        var out = [Float](repeating: 0, count: x.count)
        for i in 0..<x.count {
            let s = Double(x[i])
            var y = 0.5 * s
            for k in 0..<body.count { y += body[k].filter.run(s) * body[k].gain }
            out[i] = Float(y * 0.8)
        }
        return out
    }
}
