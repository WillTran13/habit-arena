// Sound and touch on the phone (docs/SOUND.md): the same sounds as the Mac, made by ArenaSound.
// The ambient audio category: the silent switch mutes them and they never stop your music.

import ArenaSound
import AVFoundation
import UIKit

@MainActor
final class LiteSound {
    static let shared = LiteSound()
    var on: Bool {
        get { UserDefaults.standard.object(forKey: "lite.sound") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "lite.sound") }
    }
    var muted = false   // screenshots

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: soundRate, channels: 2)!
    private var players: [AVAudioPlayerNode] = []
    private var next = 0
    private var cache: [Cue: AVAudioPCMBuffer] = [:]
    private var ready = false
    private let queue = DispatchQueue(label: "lite.sounds", qos: .userInitiated)

    func play(_ cue: Cue) {
        guard on, !muted else { return }
        if let b = cache[cue] { schedule(b); return }
        queue.async {
            let s = SoundBook.render(cue)
            DispatchQueue.main.async { MainActor.assumeIsolated { if let b = self.store(cue, s) { self.schedule(b) } } }
        }
    }

    /// The match cues and the frequent sounds, made in the background at launch.
    func warmUp() {
        guard !muted else { return }
        let cues: [Cue] = [.questDone, .questAdded, .care, .matchStart, .pause, .resume, .error, .saved]
        queue.async {
            for c in cues {
                let s = SoundBook.render(c)
                DispatchQueue.main.async { MainActor.assumeIsolated { _ = self.store(c, s) } }
            }
        }
    }

    /// The time's-up bell as a notification sound (iOS looks in Library/Sounds), so a match that
    /// ends while the phone is locked still rings with the app's own bell.
    nonisolated static func installNotificationSound() {
        let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Sounds", isDirectory: true)
        let file = dir.appendingPathComponent("timesUp.wav")
        guard !FileManager.default.fileExists(atPath: file.path) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? WAV.data(SoundBook.render(.timesUp)).write(to: file)
    }

    private func schedule(_ b: AVAudioPCMBuffer) {
        if !ready {
            ready = true
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            for _ in 0..<4 {
                let p = AVAudioPlayerNode()
                engine.attach(p)
                engine.connect(p, to: engine.mainMixerNode, format: format)
                players.append(p)
            }
        }
        if !engine.isRunning {
            try? AVAudioSession.sharedInstance().setActive(true)
            guard (try? engine.start()) != nil else { return }
        }
        let p = players[next % players.count]
        next += 1
        p.stop()
        p.scheduleBuffer(b, at: nil, options: [], completionHandler: nil)
        p.play()
    }

    private func store(_ cue: Cue, _ s: StereoBuffer) -> AVAudioPCMBuffer? {
        if let have = cache[cue] { return have }
        // An empty sound has no samples to copy (and no address to copy them from).
        guard s.count > 0, s.left.count >= s.count, s.right.count >= s.count,
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count)),
              let ch = pcm.floatChannelData else { return nil }
        pcm.frameLength = AVAudioFrameCount(s.count)
        s.left.withUnsafeBufferPointer { ch[0].update(from: $0.baseAddress!, count: s.count) }
        s.right.withUnsafeBufferPointer { ch[1].update(from: $0.baseAddress!, count: s.count) }
        cache[cue] = pcm
        return pcm
    }
}
