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
