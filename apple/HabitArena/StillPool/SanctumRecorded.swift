// The Weeping Sanctum's recorded music (docs/SANCTUM_SOUND.md): Will's takes, made with Gemini
// (Lyria 3 Pro) on November 30, 2026, cut and levelled by tools/sound/build_sanctum.py into
// apple/Sound/Sanctum (sounds.json lists them). They take the place of the coded music and prayer
// (ArenaSound's SanctumStream); the coded ones stay as the fallback if the files are missing.

import ArenaCore
import ArenaSound
import AVFoundation
import Foundation

/// What the bundle holds for each recorded part.
enum SanctumRecorded {
    struct Part: Sendable {
        let urls: [URL]
        let rate: Double
        let crossfade: Double
        let fadeIn: Double
        let order: PieceDeck.Order
    }

    /// The recorded parts found in the bundle (music, prayer). A part with no files is absent.
    static let parts: [SanctumStream.Part: Part] = load()

    private static func load() -> [SanctumStream.Part: Part] {
        guard let manifest = Bundle.main.url(forResource: "sounds", withExtension: "json", subdirectory: "Sanctum"),
              let data = try? Data(contentsOf: manifest),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let parts = json["parts"] as? [String: Any] else { return [:] }
        let dir = manifest.deletingLastPathComponent()
        var out: [SanctumStream.Part: Part] = [:]
        for (name, part) in [("music", SanctumStream.Part.music), ("prayer", .prayer)] {
            guard let p = parts[name] as? [String: Any], let pieces = p["pieces"] as? [[String: Any]] else { continue }
            let urls = pieces.compactMap { $0["file"] as? String }.map { dir.appendingPathComponent($0) }
                .filter { FileManager.default.fileExists(atPath: $0.path) }
            guard !urls.isEmpty, let rate = pieces.first?["rate"] as? Double ?? (pieces.first?["rate"] as? Int).map(Double.init) else { continue }
            out[part] = Part(urls: urls, rate: rate, crossfade: p["crossfade"] as? Double ?? 6, fadeIn: p["fade_in"] as? Double ?? 3,
                             order: PieceDeck.Order(rawValue: p["order"] as? String ?? "") ?? .shuffled)
        }
        return out
    }
}

/// A part the player can draw from, a second at a time: the coded streams and the recordings.
protocol SanctumSource: AnyObject {
    func render(seconds: Double) -> StereoBuffer
}

extension SanctumStream: SanctumSource {}

/// One recorded part, played piece after piece in its deck's order, each joined to the next with
/// an equal-power crossfade over its last `crossfade` seconds, after a short fade in. It reads the
/// files as it goes (a piece is never held whole in memory). Not thread-safe: the player's queue only.
final class FilePiece: SanctumSource {
    let rate: Double
    private let part: SanctumRecorded.Part
    private var deck: PieceDeck
    private let overlap: AVAudioFramePosition
    private let fadeIn: Int
    private var current: AVAudioFile?
    private var next: AVAudioFile?
    private var done = 0

    init?(_ part: SanctumRecorded.Part, seed: UInt64) {
        self.part = part
        rate = part.rate
        deck = PieceDeck(count: part.urls.count, order: part.order, seed: seed)
        overlap = AVAudioFramePosition(part.crossfade * part.rate)
        fadeIn = max(1, Int(part.fadeIn * part.rate))
        guard let first = open() else { return nil }
        current = first
    }

    private func open() -> AVAudioFile? {
        for _ in 0..<max(1, part.urls.count) {
            if let f = try? AVAudioFile(forReading: part.urls[deck.next()]) { return f }
        }
        return nil
    }

    /// Up to `n` frames from `file` as two channels (a mono file is copied to both).
    private func read(_ file: AVAudioFile, _ n: Int) -> ([Float], [Float]) {
        guard n > 0, let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(n)),
              (try? file.read(into: buf, frameCount: AVAudioFrameCount(n))) != nil, let ch = buf.floatChannelData else { return ([], []) }
        let k = Int(buf.frameLength)
        let l = Array(UnsafeBufferPointer(start: ch[0], count: k))
        let r = buf.format.channelCount > 1 ? Array(UnsafeBufferPointer(start: ch[1], count: k)) : l
        return (l, r)
    }

    func render(seconds: Double) -> StereoBuffer {
        let n = max(1, Int(seconds * rate))
        var l = [Float](), r = [Float]()
        l.reserveCapacity(n); r.reserveCapacity(n)
        var guardSteps = 0
        while l.count < n, let cur = current, guardSteps < 16 {
            guardSteps += 1
            let left = cur.length - cur.framePosition
            if left <= 0 {
                current = next ?? open()
                next = nil
                continue
            }
            let want = n - l.count
            if left > overlap {
                // Before the join: the current piece alone.
                let (a, b) = read(cur, min(want, Int(left - overlap)))
                if a.isEmpty { current = nil; break }
                l += a; r += b
            } else {
                // The join: the current piece fades out as the next fades in (equal power).
                if next == nil { next = open() }
                let k = min(want, Int(left))
                let (a, b) = read(cur, k)
                let (c, d) = next.map { read($0, a.count) } ?? ([], [])
                for i in 0..<a.count {
                    let x = Float(overlap - left + AVAudioFramePosition(i)) / Float(max(1, overlap))
                    let out = cos(x * .pi / 2), into = sin(x * .pi / 2)
                    l.append(a[i] * out + (i < c.count ? c[i] * into : 0))
                    r.append(b[i] * out + (i < d.count ? d[i] * into : 0))
                }
                if a.isEmpty { current = next; next = nil }
            }
        }
        // Never short: a missing file leaves silence, not a gap in the queue.
        if l.count < n { l += [Float](repeating: 0, count: n - l.count); r += [Float](repeating: 0, count: n - r.count) }
        // The fade in at the start (the pieces begin mid-phrase, at full level).
        if done < fadeIn {
            for i in 0..<min(n, fadeIn - done) {
                let x = Float(done + i) / Float(fadeIn)
                let g = x * x * (3 - 2 * x)
                l[i] *= g; r[i] *= g
            }
        }
        done += n
        return StereoBuffer(left: l, right: r)
    }
}
