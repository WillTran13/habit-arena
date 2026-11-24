// AudioKit's instruments for the break music's second iteration (docs/BREAK_THEMES.md). Each is
// rendered offline into plain samples, as ArenaSound renders its own voices, so a piece can be
// measured and tested the same way. Not played by the app yet.
import AVFoundation
import AudioKit
import AudioKitEX
import CAudioKitEX
import DunneAudioKit
import STKAudioKit
import SoundpipeAudioKit

public enum ArenaVoices {
    /// The physical models from Stanford's Synthesis Toolkit (STK) that AudioKit plays.
    public enum Model: String, CaseIterable, Sendable {
        case rhodes, tubularBells, flute, clarinet, mandolin
    }

    /// One note of `model` (MIDI `note`, `velocity` 1 ... 127), `seconds` long, through a Zita
    /// reverb (`wet` 0 ... 1): mono samples and their rate. AudioKit's random numbers are seeded first.
    public static func render(_ model: Model, note: UInt8, velocity: UInt8 = 90, seconds: Double,
                              wet: Float = 0.3) -> (samples: [Float], rate: Double) {
        akSetSeed(0)
        let voice: STKBase
        switch model {
        case .rhodes: voice = RhodesPianoKey()
        case .tubularBells: voice = TubularBells()
        case .flute: voice = Flute()
        case .clarinet: voice = Clarinet()
        case .mandolin: voice = MandolinString()
        }
        voice.trigger(note: note, velocity: velocity)
        let engine = AudioEngine()
        engine.output = ZitaReverb(voice, dryWetMix: wet)
        let audio = engine.startTest(totalDuration: seconds)
        audio.append(engine.render(duration: seconds))
        engine.stop()
        return (mono(audio), audio.format.sampleRate)
    }

    /// A chord on DunneAudioKit's synth, `seconds` long: mono samples and their rate. Its own
    /// level is 1 for one note, so a chord is scaled down by the number of notes.
    public static func synthChord(_ notes: [UInt8], velocity: UInt8 = 100, seconds: Double) -> (samples: [Float], rate: Double) {
        akSetSeed(0)
        let engine = AudioEngine()
        let synth = Synth()
        synth.masterVolume = 0.5 / Float(max(1, notes.count))
        engine.output = synth
        let audio = engine.startTest(totalDuration: seconds)
        for n in notes { synth.play(noteNumber: n, velocity: velocity) }
        audio.append(engine.render(duration: seconds))
        engine.stop()
        return (mono(audio), audio.format.sampleRate)
    }

    /// The channels of `buffer`, averaged.
    static func mono(_ buffer: AVAudioPCMBuffer) -> [Float] {
        guard let data = buffer.floatChannelData else { return [] }
        let n = Int(buffer.frameLength), channels = Int(buffer.format.channelCount)
        guard channels > 0 else { return [] }
        var out = [Float](repeating: 0, count: n)
        for c in 0..<channels {
            for i in 0..<n { out[i] += data[c][i] / Float(channels) }
        }
        return out
    }
}
