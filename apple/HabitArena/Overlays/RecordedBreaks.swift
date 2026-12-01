// The break themes that play recorded music (docs/SOUND_REVAMP_PLAN.md): Will's takes, built by
// apple/tools/sound/build_break.py into apple/Sound/Breaks/<theme> (sounds.json lists them). A
// theme with no folder plays its coded music, as before (ArenaSound's AmbienceStream).

import ArenaSound
import AVFoundation
import Foundation

/// What a break's sound is drawn from, a second at a time: a coded theme, or a recorded one.
protocol BreakSoundSource: AnyObject {
    func render(seconds: Double) -> StereoBuffer
    var isFinished: Bool { get }
    var seconds: Double { get }
}

extension AmbienceStream: BreakSoundSource {}
extension RecordedBreakStream: BreakSoundSource {}

enum RecordedBreaks {
    struct Theme: Sendable {
        let music: RecordedBreakStream.Music
        let urls: [URL]      // the bodies, then the closing (if any)
    }

    /// The recorded themes found in the bundle.
    static let themes: [BreakTheme: Theme] = {
        var out: [BreakTheme: Theme] = [:]
        for theme in BreakTheme.allCases {
            guard let manifest = Bundle.main.url(forResource: "sounds", withExtension: "json", subdirectory: "Breaks/\(theme.rawValue)"),
                  let data = try? Data(contentsOf: manifest),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let bodies = json["bodies"] as? [[String: Any]], !bodies.isEmpty else { continue }
            let dir = manifest.deletingLastPathComponent()
            let closing = json["closing"] as? [String: Any]
            let pieces = bodies + (closing.map { [$0] } ?? [])
            let urls = pieces.compactMap { $0["file"] as? String }.map { dir.appendingPathComponent($0) }
            guard urls.count == pieces.count, urls.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) else { continue }
            func num(_ v: Any?) -> Double? { (v as? Double) ?? (v as? Int).map(Double.init) }
            let music = RecordedBreakStream.Music(bodies: bodies.compactMap { num($0["seconds"]) }, closing: num(closing?["seconds"]),
                                                  crossfade: num(json["crossfade"]) ?? 6, home: num(json["home"]) ?? 62,
                                                  chimes: (json["chimes"] as? [Any])?.compactMap(num), nature: json["nature"] as? Bool ?? false)
            guard music.bodies.count == bodies.count else { continue }
            out[theme] = Theme(music: music, urls: urls)
        }
        return out
    }()

    /// A theme's sound: recorded if the bundle has it, else coded. The arguments are AmbienceStream's.
    static func source(theme: BreakTheme, seed: UInt64, from: Double, ending: Double?, sceneClock: Double) -> BreakSoundSource {
        guard let t = themes[theme] else {
            return AmbienceStream(theme: theme, seed: seed, from: from, ending: ending, sceneClock: sceneClock)
        }
        let files = Reader(t.urls)
        return RecordedBreakStream(theme: theme, music: t.music, seed: seed, from: from, ending: ending, sceneClock: sceneClock,
                                   read: { piece, frame, count in files.read(piece, frame, count) })
    }

    /// Reads the pieces' samples (files built at the break sound's own rate). One queue only.
    final class Reader {
        private let urls: [URL]
        private var open: [Int: AVAudioFile] = [:]
        init(_ urls: [URL]) { self.urls = urls }

        func read(_ piece: Int, _ frame: Int, _ count: Int) -> ([Float], [Float]) {
            guard count > 0, piece >= 0, piece < urls.count else { return ([], []) }
            if open[piece] == nil { open[piece] = try? AVAudioFile(forReading: urls[piece]) }
            guard let f = open[piece], AVAudioFramePosition(frame) < f.length,
                  let buf = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(count)) else { return ([], []) }
            f.framePosition = AVAudioFramePosition(frame)
            guard (try? f.read(into: buf, frameCount: AVAudioFrameCount(count))) != nil, let ch = buf.floatChannelData else { return ([], []) }
            let k = Int(buf.frameLength)
            let l = Array(UnsafeBufferPointer(start: ch[0], count: k))
            let r = buf.format.channelCount > 1 ? Array(UnsafeBufferPointer(start: ch[1], count: k)) : l
            return (l, r)
        }
    }
}
