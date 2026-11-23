// Measurements for the takes (arena-sounds prints them): level, loudness, brightness and length.
// Brightness and the share of energy above 6 kHz stand for "sharpness" (docs/SOUND.md section 1).

import Foundation

public struct SoundMeasure: Sendable {
    public let peakDB: Double        // the highest sample (dBFS)
    public let loudDB: Double        // the loudest 300 ms (dB RMS)
    public let centroid: Double      // spectral centroid (Hz): higher is brighter
    public let highShare: Double     // share of energy above 6 kHz (0 ... 1)
    public let ringSeconds: Double   // time until it falls 40 dB below its peak
    public let seconds: Double       // full length
}

public enum SoundMeter {
    /// The RMS of the loudest 300 ms window (both channels).
    public static func loudest300ms(_ b: StereoBuffer) -> Double {
        let w = Int(0.3 * soundRate), n = b.count
        guard n > 0 else { return 0 }
        var sq = [Double](repeating: 0, count: n + 1)
        for i in 0..<n {
            let l = Double(b.left[i]), r = Double(b.right[i])
            sq[i + 1] = sq[i] + (l * l + r * r) / 2
        }
        if n <= w { return (sq[n] / Double(n)).squareRoot() }
        var best = 0.0
        var i = 0
        while i + w <= n {
            best = max(best, (sq[i + w] - sq[i]) / Double(w))
            i += 240
        }
        return best.squareRoot()
    }

    public static func measure(_ b: StereoBuffer) -> SoundMeasure {
        let peak = Double(b.peak)
        let loud = loudest300ms(b)
        let (c, hi) = spectrum(b)
        // Ring: the last 10 ms window above -40 dB of the peak.
        var ring = 0.0
        let thr = Float(peak * 0.01)
        var i = b.count - 1
        while i > 0 { if abs(b.left[i]) > thr || abs(b.right[i]) > thr { ring = Double(i) / soundRate; break }; i -= 1 }
        func db(_ x: Double) -> Double { x > 0 ? 20 * log10(x) : -120 }
        return SoundMeasure(peakDB: db(peak), loudDB: db(loud), centroid: c, highShare: hi, ringSeconds: ring, seconds: b.seconds)
    }

    /// Energy-weighted spectral centroid and the energy share above 6 kHz, over 2048-sample frames.
    static func spectrum(_ b: StereoBuffer) -> (Double, Double) {
        let size = 2048, hop = 1024
        var win = [Double](repeating: 0, count: size)
        for i in 0..<size { win[i] = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(size)) }
        var num = 0.0, den = 0.0, high = 0.0
        var start = 0
        while start + size <= max(size, b.count) {
            var re = [Double](repeating: 0, count: size), im = re
            for i in 0..<size {
                let k = start + i
                re[i] = k < b.count ? Double(b.left[k] + b.right[k]) / 2 * win[i] : 0
            }
            fft(&re, &im)
            for k in 1..<(size / 2) {
                let p = re[k] * re[k] + im[k] * im[k]
                let f = Double(k) * soundRate / Double(size)
                num += f * p; den += p
                if f > 6000 { high += p }
            }
            start += hop
        }
        return den > 0 ? (num / den, high / den) : (0, 0)
    }

    /// An in-place radix-2 FFT (size must be a power of two).
    static func fft(_ re: inout [Double], _ im: inout [Double]) {
        let n = re.count
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j |= bit
            if i < j { re.swapAt(i, j); im.swapAt(i, j) }
        }
        var len = 2
        while len <= n {
            let ang = -2 * Double.pi / Double(len)
            let wr = cos(ang), wi = sin(ang)
            var i = 0
            while i < n {
                var cr = 1.0, ci = 0.0
                for k in 0..<(len / 2) {
                    let a = i + k, b = i + k + len / 2
                    let tr = re[b] * cr - im[b] * ci, ti = re[b] * ci + im[b] * cr
                    re[b] = re[a] - tr; im[b] = im[a] - ti
                    re[a] += tr; im[a] += ti
                    let ncr = cr * wr - ci * wi
                    ci = cr * wi + ci * wr; cr = ncr
                }
                i += len
            }
            len <<= 1
        }
    }
}

/// 16-bit stereo WAV bytes (for arena-sounds, the iPhone's notification sound, and the Mac's
/// sound effects).
public enum WAV {
    /// `gain` scales every sample (the Mac app writes each sound at the level it plays at).
    public static func data(_ b: StereoBuffer, gain: Float = 1) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        let frames = b.count, bytes = frames * 4
        d.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + bytes)); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(2); u32(UInt32(soundRate)); u32(UInt32(soundRate) * 4); u16(4); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(UInt32(bytes))
        var pcm = [Int16](repeating: 0, count: frames * 2)
        for i in 0..<frames {
            pcm[2 * i] = Int16(max(-32767, min(32767, (b.left[i] * gain * 32767).rounded())))
            pcm[2 * i + 1] = Int16(max(-32767, min(32767, (b.right[i] * gain * 32767).rounded())))
        }
        pcm.withUnsafeBufferPointer { d.append(Data(buffer: $0)) }
        return d
    }
}
