// arena-sounds: renders every take of every sound to WAV, with its measurements.
//   swift run -c release arena-sounds OUT_DIR [--chosen]
// OUT_DIR/<sound>-<take>.wav and OUT_DIR/report.tsv (sound, take, kind, chosen, peak, loud,
// brightness, share above 6 kHz, ring, length, render ms).

import ArenaSound
import Foundation

let args = CommandLine.arguments
guard args.count >= 2 else { print("usage: arena-sounds OUT_DIR [--chosen]"); exit(2) }
let out = URL(fileURLWithPath: args[1], isDirectory: true)
let chosenOnly = args.contains("--chosen")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

// --ambience SECONDS [--long]: the break sounds (docs/BREAK_THEMES.md). Each theme's first SECONDS
// as OUT_DIR/ambience-<theme>.wav, measured whole, music only and nature only (ambience.tsv).
// --long also renders 20 minutes of each, not written, and reports the level minute by minute.
// Each theme's score for 20 minutes (seed 7: every note and chord change) goes to
// OUT_DIR/score-<theme>.tsv, to draw and check (tools/ambience_scores.py). And the close of a
// 5-minute break, picked up at 4:15 (the last 45 seconds and the ring after), as
// OUT_DIR/ending-<theme>.wav, measured every 5 seconds in ambience.tsv.
if let k = args.firstIndex(of: "--ambience") {
    let seconds = k + 1 < args.count ? (Double(args[k + 1]) ?? 60) : 60
    func rmsDB(_ l: ArraySlice<Float>, _ r: ArraySlice<Float>) -> Double {
        var sq = 0.0
        for (a, b) in zip(l, r) { sq += Double(a * a + b * b) / 2 }
        return 20 * log10(max(1e-9, (sq / Double(max(1, l.count))).squareRoot()))
    }
    var rep = "theme\tparts\tpeak_db\tloud_db\trms_db\tcentroid_hz\thigh_share\tspeed_x\n"
    for theme in BreakTheme.allCases {
        for parts in [AmbienceStream.Parts.all, .music, .nature] {
            let s = AmbienceStream(theme: theme, seed: 1, parts: parts)
            let t0 = Date()
            var l: [Float] = [], r: [Float] = []
            let want = Int(seconds * soundRate)
            while l.count < want {
                let b = s.render(seconds: 2)
                l += b.left
                r += b.right
            }
            let dt = Date().timeIntervalSince(t0)
            let buf = StereoBuffer(left: l, right: r)
            let m = SoundMeter.measure(buf)
            if parts == .all { try WAV.data(buf).write(to: out.appendingPathComponent("ambience-\(theme.rawValue).wav")) }
            rep += String(format: "%@\t%@\t%.1f\t%.1f\t%.1f\t%.0f\t%.3f\t%.0f\n", theme.rawValue, "\(parts)", m.peakDB, m.loudDB,
                          rmsDB(l[...], r[...]), m.centroid, m.highShare, seconds / max(dt, 1e-6))
        }
    }
    if args.contains("--long") {
        rep += "\ntheme\tpeak_db\tspeed_x\trms_db per minute (20 minutes)\n"
        for theme in BreakTheme.allCases {
            let s = AmbienceStream(theme: theme, seed: 7)
            let t0 = Date()
            var peak: Float = 0
            var minutes: [String] = []
            for _ in 0..<20 {
                var l: [Float] = [], r: [Float] = []
                for _ in 0..<15 {
                    let b = s.render(seconds: 4)
                    l += b.left
                    r += b.right
                }
                for i in 0..<l.count { peak = max(peak, abs(l[i]), abs(r[i])) }
                minutes.append(String(format: "%.1f", rmsDB(l[...], r[...])))
            }
            let dt = Date().timeIntervalSince(t0)
            rep += String(format: "%@\t%.1f\t%.0f\t", theme.rawValue, 20 * log10(max(1e-9, Double(peak))), 1200 / max(dt, 1e-6)) + minutes.joined(separator: " ") + "\n"
        }
    }
    // A steady minute of each (5:30 to 6:30: the opening's return, after the first breath), as
    // OUT_DIR/steady-<theme>.wav, to compare how loud the themes sound (tools/ambience_loudness.py);
    // and the same minute's music and nature apart (steady-music-, steady-nature-), to weigh the
    // nature against the music as the ear does.
    for theme in BreakTheme.allCases {
        for (parts, name) in [(AmbienceStream.Parts.all, "steady"), (.music, "steady-music"), (.nature, "steady-nature")] {
            let s = AmbienceStream(theme: theme, seed: 7, fadeIn: 0.05, parts: parts, from: 330)
            var l: [Float] = [], r: [Float] = []
            for _ in 0..<12 {
                let b = s.render(seconds: 5)
                l += b.left
                r += b.right
            }
            try WAV.data(StereoBuffer(left: l, right: r)).write(to: out.appendingPathComponent("\(name)-\(theme.rawValue).wav"))
        }
    }
    rep += "\ntheme\trms_db every 5 s, a 5-minute break from 4:15 (the close; the bell at 4:59.5)\n"
    for theme in BreakTheme.allCases {
        let s = AmbienceStream(theme: theme, seed: 7, from: 255, ending: 300)
        var l: [Float] = [], r: [Float] = []
        var levels: [String] = []
        for k in 0..<11 {
            if k == 9 { s.fadeOut(seconds: 6) }   // at the end, as the app does (BreakAmbience)
            let b = s.render(seconds: 5)
            levels.append(String(format: "%.1f", rmsDB(b.left[...], b.right[...])))
            l += b.left
            r += b.right
        }
        try WAV.data(StereoBuffer(left: l, right: r)).write(to: out.appendingPathComponent("ending-\(theme.rawValue).wav"))
        rep += theme.rawValue + "\t" + levels.joined(separator: " ") + "\n"
    }
    for theme in BreakTheme.allCases {
        var tsv = "at\tvoice\tmidi\tvelocity\tlength\tpart\ttones\n"
        for n in AmbienceStream.score(theme: theme, seed: 7, seconds: 1200) {
            tsv += String(format: "%.3f\t%@\t%.2f\t%.3f\t%.3f\t%d\t", n.at, n.voice, n.midi, n.velocity, n.length, n.part)
                + n.tones.map { String(Int($0)) }.joined(separator: " ") + "\n"
        }
        try tsv.write(to: out.appendingPathComponent("score-\(theme.rawValue).tsv"), atomically: true, encoding: .utf8)
    }
    try rep.write(to: out.appendingPathComponent("ambience.tsv"), atomically: true, encoding: .utf8)
    print(rep)
    exit(0)
}
// --sanctum SECONDS: the Weeping Sanctum's sound (docs/SANCTUM_SOUND.md). Its music and its water,
// SECONDS of each, as OUT_DIR/sanctum-music.wav and sanctum-water.wav; each of its effects as
// OUT_DIR/<sound>.wav; and sanctum.tsv with their levels, beside one break theme's music for scale.
if let k = args.firstIndex(of: "--sanctum") {
    let seconds = k + 1 < args.count ? (Double(args[k + 1]) ?? 90) : 90
    func rmsDB(_ b: StereoBuffer, from: Double = 0) -> Double {
        let a = min(b.count, Int(from * soundRate))
        var sq = 0.0
        for i in a..<b.count { sq += Double(b.left[i] * b.left[i] + b.right[i] * b.right[i]) / 2 }
        return 20 * log10(max(1e-9, (sq / Double(max(1, b.count - a))).squareRoot()))
    }
    func long(_ render: (Double) -> StereoBuffer) -> (StereoBuffer, Double) {
        let t0 = Date()
        var l: [Float] = [], r: [Float] = []
        while Double(l.count) / soundRate < seconds {
            let b = render(2)
            l += b.left
            r += b.right
        }
        return (StereoBuffer(left: l, right: r), seconds / max(1e-6, Date().timeIntervalSince(t0)))
    }
    var rep = "sound\tkind\tpeak_db\tloud_db\trms_db\tcentroid_hz\thigh_share\tlength_s\tspeed_x_or_ms\n"
    let music = SanctumStream(.music, seed: 1), water = SanctumStream(.water, seed: 1), prayer = SanctumStream(.prayer, seed: 1)
    let ref = AmbienceStream(theme: .petals, seed: 1, parts: .music)
    for (name, render) in [("sanctum-music", { music.render(seconds: $0) }), ("sanctum-water", { water.render(seconds: $0) }), ("sanctum-prayer", { prayer.render(seconds: $0) }),
                           ("break-petals-music", { ref.render(seconds: $0) })] as [(String, (Double) -> StereoBuffer)] {
        let (b, speed) = long(render)
        let m = SoundMeter.measure(b)
        if name.hasPrefix("sanctum") { try WAV.data(b).write(to: out.appendingPathComponent("\(name).wav")) }
        rep += String(format: "%@\t-\t%.1f\t%.1f\t%.1f\t%.0f\t%.3f\t%.1f\t%.0f\n", name, m.peakDB, m.loudDB, rmsDB(b, from: 8), m.centroid, m.highShare, m.seconds, speed)
    }
    for cue in Cue.allCases where cue.rawValue.hasPrefix("sanctum") {
        for v in 0..<SoundBook.variants(cue) {
            let t0 = Date()
            let b = SoundBook.render(cue, variant: v)
            let ms = Date().timeIntervalSince(t0) * 1000
            let m = SoundMeter.measure(b)
            let name = SoundBook.variants(cue) > 1 ? "\(cue.rawValue)-\(v + 1)" : cue.rawValue
            try WAV.data(b).write(to: out.appendingPathComponent("\(name).wav"))
            rep += String(format: "%@\t%@\t%.1f\t%.1f\t%.1f\t%.0f\t%.3f\t%.2f\t%.0f\n", name, cue.kind.rawValue, m.peakDB, m.loudDB, rmsDB(b), m.centroid, m.highShare, m.seconds, ms)
        }
    }
    var tsv = "at\tvoice\tmidi\n"
    for n in SanctumStream.score(seed: 1, seconds: 600) { tsv += String(format: "%.3f\t%@\t%.0f\n", n.at, n.voice, n.midi) }
    try tsv.write(to: out.appendingPathComponent("sanctum-score.tsv"), atomically: true, encoding: .utf8)
    try rep.write(to: out.appendingPathComponent("sanctum.tsv"), atomically: true, encoding: .utf8)
    print(rep)
    exit(0)
}
var report = "sound\ttake\tkind\tchosen\tpeak_db\tloud_db\tcentroid_hz\thigh_share\tring_s\tlength_s\trender_ms\n"
var total = 0.0
for cue in Cue.allCases {
    let chosen = SoundBook.chosen[cue] ?? 0
    for take in 0..<SoundBook.takes(cue) where !chosenOnly || take == chosen {
        let t0 = Date()
        let b = SoundBook.render(cue, take: take)
        let ms = Date().timeIntervalSince(t0) * 1000
        total += ms
        let m = SoundMeter.measure(b)
        try WAV.data(b).write(to: out.appendingPathComponent("\(cue.rawValue)-\(take + 1).wav"))
        report += String(format: "%@\t%d\t%@\t%@\t%.1f\t%.1f\t%.0f\t%.3f\t%.2f\t%.2f\t%.0f\n", cue.rawValue, take + 1,
                         cue.kind.rawValue, take == chosen ? "yes" : "", m.peakDB, m.loudDB, m.centroid, m.highShare,
                         m.ringSeconds, m.seconds, ms)
    }
}
try report.write(to: out.appendingPathComponent("report.tsv"), atomically: true, encoding: .utf8)
print(report)
print(String(format: "rendered in %.0f ms", total))
