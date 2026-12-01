// Every sound in the app (docs/SOUND.md section 3), with its takes. A take is one design of the
// sound; `SoundBook.chosen` names the one the apps play. Each render is normalized to its kind.

import Foundation

/// The five kinds, each with its own switch in Settings and one level target.
public enum SoundKind: String, CaseIterable, Sendable {
    case interface, actions, cues, moments, rest

    /// The loudest 300 ms of a sound lands here (dB, full scale = 0).
    var loudness: Double {
        switch self { case .interface: -38; case .actions: -30; case .cues: -25; case .moments: -22; case .rest: -30 }
    }

    /// No sample goes above this (dBFS).
    var ceiling: Double {
        switch self { case .interface: -26; case .actions: -16; case .cues: -10; case .moments: -6; case .rest: -14 }
    }
}

public enum Cue: String, CaseIterable, Sendable {
    // Interface
    case tap, toggleOn, toggleOff, select, page, sheetOpen, sheetClose, undo, error
    // Actions
    case questAdded, questDone, mainQuest, care, mood1, mood2, mood3, mood4, mood5, saved, deadlineAdded,
         steps, restDay, shutdown, checkup, fund, unlock
    // Match cues
    case matchFound, matchStart, lastMinute, timesUp, pause, resume, endEarly
    // A match that counted but earned 0 LP (a daily limit, bedtime): calm, never a fanfare.
    case noPoints
    // Big moments
    case win, points, mark1, mark2, mark3, mark4, rankUp, rankDown, streak, shield, deadlineDone, clash,
         storyCard, storyStat, season, claim
    // Break
    case breakReady, breakStart, breakEnd
    // The Weeping Sanctum (docs/SANCTUM_SOUND.md): the page's own sounds
    case sanctumEnter, sanctumLeave, sanctumHover, sanctumOpen, sanctumClose, sanctumTurn, sanctumKoi, sanctumRest,
         sanctumPray, sanctumAnswer, sanctumRecall, sanctumRelease, sanctumBless

    public var kind: SoundKind {
        switch self {
        case .tap, .toggleOn, .toggleOff, .select, .page, .sheetOpen, .sheetClose, .undo, .error,
             .sanctumHover, .sanctumOpen, .sanctumClose, .sanctumTurn: .interface
        case .questAdded, .questDone, .mainQuest, .care, .mood1, .mood2, .mood3, .mood4, .mood5, .saved,
             .deadlineAdded, .steps, .restDay, .shutdown, .checkup, .fund, .unlock, .pause, .resume, .endEarly,
             .noPoints, .sanctumLeave, .sanctumKoi, .sanctumRest, .sanctumPray, .sanctumRecall, .sanctumBless: .actions
        case .matchFound, .matchStart, .lastMinute, .timesUp: .cues
        case .win, .points, .mark1, .mark2, .mark3, .mark4, .rankUp, .rankDown, .streak, .shield, .deadlineDone,
             .clash, .storyCard, .storyStat, .season, .claim, .sanctumEnter, .sanctumAnswer, .sanctumRelease: .moments
        case .breakReady, .breakStart, .breakEnd: .rest
        }
    }

    /// The long, layered moments: a new one fades out the one before it. Small moment sounds
    /// (points, marks, story) play over them.
    public var isBig: Bool { [.win, .rankUp, .rankDown, .season, .deadlineDone, .clash, .claim].contains(self) }

    /// The mood face (1 to 5) as its sound.
    public static func mood(_ v: Int) -> Cue { [.mood1, .mood2, .mood3, .mood4, .mood5][max(1, min(5, v)) - 1] }

    /// The n-th mark of a division (1 to 4) as its sound.
    public static func mark(_ i: Int) -> Cue { [.mark1, .mark2, .mark3, .mark4][max(1, min(4, i)) - 1] }
}

public enum SoundBook {
    /// The take each sound plays (0 is the first). Chosen by listening tests on the measured takes
    /// (arena-sounds); see docs/SOUND.md section 5.
    public static let chosen: [Cue: Int] = [
        .matchFound: 1,   // the bright bell: clearly not the low start bell that follows it
        // Will's picks in the Sound lab (November 23, 2026): take 2 of each.
        .questDone: 1, .care: 1, .mood1: 1, .mood2: 1, .mood3: 1, .mood5: 1, .timesUp: 1,
    ]

    /// How many takes a sound has.
    public static func takes(_ cue: Cue) -> Int { recipes(cue).count }

    /// Sounds heard often have a few small variants, played in turn so they never sound mechanical.
    public static func variants(_ cue: Cue) -> Int { [.tap, .points, .select, .sanctumHover].contains(cue) ? 3 : 1 }

    /// The finished sound: rendered, trimmed and set to its kind's level.
    public static func render(_ cue: Cue, take: Int? = nil, variant: Int = 0) -> StereoBuffer {
        let list = recipes(cue)
        let t = max(0, min(list.count - 1, take ?? chosen[cue] ?? 0))
        var b = list[t](variant)
        finish(&b, cue)
        return b
    }

    // MARK: Level

    /// The mix (dB under the kind's level). Short sounds measure quiet over 300 ms and would be
    /// pushed to the ceiling; these keep them where they belong in the mix (iteration 2, from the
    /// measurements: the LP pips peaked at -6 dBFS over the Victory swell).
    static func trim(_ cue: Cue) -> Double {
        switch cue {
        case .points: -16
        case .sanctumEnter: -3
        case .sanctumHover, .sanctumTurn: -2
        case .storyStat, .storyCard: -8
        case .mark1, .mark2, .mark3, .mark4: -6
        case .lastMinute: -4
        case .questAdded, .select: -3
        case .saved, .error, .pause, .resume, .endEarly, .noPoints: -2
        default: 0
        }
    }

    static func finish(_ b: inout StereoBuffer, _ cue: Cue) {
        finish(&b, cue.kind)
        let t = trim(cue)
        if t != 0 { b.scale(Float(pow(10, t / 20))) }
    }

    static func finish(_ b: inout StereoBuffer, _ kind: SoundKind) {
        for i in 0..<b.count where !b.left[i].isFinite || !b.right[i].isFinite { b.left[i] = 0; b.right[i] = 0 }
        b.trimTail()
        let loud = SoundMeter.loudest300ms(b)
        guard loud > 1e-9 else { return }
        var g = pow(10, kind.loudness / 20) / loud
        let peak = Double(b.peak) * g
        let ceil = pow(10, kind.ceiling / 20)
        if peak > ceil { g *= ceil / peak }
        b.scale(Float(g))
    }

    // MARK: The takes

    typealias Recipe = (Int) -> StereoBuffer

    static func mono(_ x: [Float], pan: Double = 0) -> StereoBuffer {
        var b = StereoBuffer(seconds: 0.001)
        b.add(x, pan: pan)
        return b
    }

    static func recipes(_ cue: Cue) -> [Recipe] {
        let seed = UInt64(abs(cue.rawValue.hashValueStable)) | 1
        switch cue {
        // Interface: stone, dry.
        case .tap:
            return [
                { v in mono(Instrument.stone(720 * [1, 1.035, 0.97][v % 3], t60: 0.065, mallet: 3800, click: 0.16, seed: seed &+ UInt64(v))) },
                { v in mono(Synth.darken(Instrument.stone(540 * [1, 1.03, 0.97][v % 3], t60: 0.05, mallet: 2600, click: 0.1, seed: seed &+ UInt64(v)), 3000)) },
                { v in mono(Instrument.crystal(1480 * [1, 1.04, 0.96][v % 3], t60: 0.045, mallet: 5000, seed: seed &+ UInt64(v))) },
            ]
        case .toggleOn, .toggleOff:
            let up = cue == .toggleOn
            return [{ _ in
                var b = StereoBuffer(seconds: 0.2)
                b.add(Instrument.stone(up ? 640 : 860, t60: 0.05, mallet: 3600, click: 0.12, seed: seed))
                b.add(Instrument.stone(up ? 860 : 640, t60: 0.055, mallet: 3600, click: 0.12, seed: seed &+ 1), at: 0.05, gain: 0.85)
                return b
            }]
        case .select:
            return [{ v in mono(Instrument.stone(1100 * [1, 1.05, 0.95][v % 3], t60: 0.035, mallet: 4200, click: 0.1, seed: seed &+ UInt64(v))) }]
        case .page:
            return [
                { _ in
                    var b = StereoBuffer(seconds: 0.2)
                    b.add(Instrument.stone(420, t60: 0.08, mallet: 2400, click: 0.08, seed: seed))
                    b.add(Synth.air(900, 380, seconds: 0.14, attack: 0.02, release: 0.1, q: 1.4, seed: seed &+ 2), gain: 0.35)
                    return b
                },
                { _ in mono(Synth.air(1000, 420, seconds: 0.16, attack: 0.03, release: 0.11, q: 1.3, seed: seed)) },
            ]
        case .sheetOpen, .sheetClose:
            let open = cue == .sheetOpen
            return [{ _ in mono(Synth.air(open ? 360 : 1100, open ? 1100 : 360, seconds: 0.24, attack: open ? 0.15 : 0.04,
                                          release: open ? 0.07 : 0.17, q: 1.2, seed: seed)) }]
        case .undo:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.2)
                b.add(Synth.reversed(Instrument.stone(600, t60: 0.11, mallet: 3000, click: 0.05, seed: seed)))
                b.add(Synth.reversed(Synth.air(500, 900, seconds: 0.12, attack: 0.01, release: 0.1, seed: seed &+ 4)), at: 0.04, gain: 0.25)
                return b
            }]
        case .error:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.25)
                b.add(Instrument.stone(300, t60: 0.08, mallet: 1500, click: 0.06, seed: seed))
                b.add(Instrument.stone(238, t60: 0.1, mallet: 1300, click: 0.05, seed: seed &+ 1), at: 0.095, gain: 0.9)
                return b
            }]

        // Actions: bronze, bowl, crystal, in a small room.
        case .questAdded:
            return [
                { _ in Reverb.apply(mono(Instrument.bell(Note.B5, t60: 0.6, mallet: 5000, seed: seed)), Reverb.room, tail: 0.4) },
                { _ in Reverb.apply(mono(Instrument.crystal(Note.B5, t60: 0.5, seed: seed)), Reverb.room, tail: 0.4) },
            ]
        case .questDone:
            return [
                { _ in
                    var b = StereoBuffer(seconds: 0.9)
                    b.add(Instrument.stone(Note.D5, t60: 0.06, mallet: 3600, click: 0.12, seed: seed))
                    b.add(Instrument.bell(Note.D6, t60: 0.85, mallet: 5200, seed: seed &+ 1), at: 0.012, gain: 0.8, pan: -0.15)
                    b.add(Instrument.bell(Note.A5, t60: 0.95, mallet: 4800, seed: seed &+ 2), at: 0.05, gain: 0.55, pan: 0.15)
                    return Reverb.apply(b, Reverb.room, tail: 0.5)
                },
                { _ in
                    var b = StereoBuffer(seconds: 1)
                    b.add(Instrument.bowl(Note.D5, t60: 1.4, mallet: 3200, seed: seed))
                    b.add(Instrument.crystal(Note.A6, t60: 0.4, seed: seed &+ 1), at: 0.03, gain: 0.35)
                    return Reverb.apply(b, Reverb.room, tail: 0.5)
                },
                { _ in Reverb.apply(mono(Instrument.bell(Note.D6, t60: 1.0, mallet: 5200, seed: seed)), Reverb.room, tail: 0.5) },
            ]
        case .mainQuest:
            return [
                { _ in Reverb.apply(mono(Instrument.bowl(Note.D4, t60: 2.6, seed: seed)), Reverb.hall, tail: 1.0) },
                { _ in Reverb.apply(mono(Instrument.bell(Note.D4, t60: 2.2, mallet: 3000, seed: seed)), Reverb.hall, tail: 1.0) },
            ]
        case .care:
            return [
                { _ in
                    var b = StereoBuffer(seconds: 1.2)
                    b.add(Instrument.bowl(Note.A4, t60: 2.0, mallet: 2200, seed: seed))
                    b.add(Synth.air(420, 240, seconds: 0.7, attack: 0.12, release: 0.5, q: 0.9, seed: seed &+ 1), gain: 0.18)
                    return Reverb.apply(b, Reverb.room, tail: 0.7)
                },
                { _ in Reverb.apply(mono(Instrument.bowl(Note.A4, t60: 1.8, mallet: 2600, seed: seed)), Reverb.room, tail: 0.7) },
            ]
        case .mood1, .mood2, .mood3, .mood4, .mood5:
            let f = [Note.D4, Note.E4, Note.Fs4, Note.A4, Note.B4][[Cue.mood1, .mood2, .mood3, .mood4, .mood5].firstIndex(of: cue)!]
            return [
                { _ in Reverb.apply(mono(Instrument.bowl(f, t60: 1.8, mallet: 2200, seed: seed)), Reverb.room, tail: 0.7) },
                { _ in Reverb.apply(mono(Instrument.bell(f * 2, t60: 1.2, mallet: 3600, seed: seed)), Reverb.room, tail: 0.6) },
            ]
        case .saved:
            return [
                { _ in
                    var b = StereoBuffer(seconds: 0.3)
                    b.add(Instrument.stone(Note.D5, t60: 0.05, mallet: 4000, click: 0.12, seed: seed))
                    b.add(Instrument.crystal(Note.A5, t60: 0.18, seed: seed &+ 1), at: 0.07, gain: 0.5)
                    return Reverb.apply(b, Reverb.room, tail: 0.25)
                },
                { _ in Reverb.apply(mono(Instrument.crystal(Note.A5, t60: 0.22, seed: seed)), Reverb.room, tail: 0.25) },
            ]
        case .deadlineAdded:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.8)
                b.add(Instrument.stone(360, t60: 0.09, mallet: 2400, click: 0.1, seed: seed))
                b.add(Instrument.bell(Note.A4, t60: 1.0, mallet: 3600, seed: seed &+ 1), at: 0.04, gain: 0.7)
                return Reverb.apply(b, Reverb.room, tail: 0.5)
            }]
        case .steps:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.5)
                for (i, f) in [Note.D5, Note.E5, Note.A5].enumerated() {
                    b.add(Instrument.stone(f, t60: 0.06, mallet: 4200, click: 0.1, seed: seed &+ UInt64(i)), at: Double(i) * 0.065,
                          gain: 0.75 + 0.1 * Double(i), pan: -0.2 + 0.2 * Double(i))
                }
                return Reverb.apply(b, Reverb.room, tail: 0.3)
            }]
        case .restDay:
            return [{ _ in
                var b = StereoBuffer(seconds: 2)
                b.add(Instrument.bowl(Note.G3, t60: 3.2, mallet: 1800, seed: seed))
                b.add(Synth.air(260, 520, seconds: 1.6, attack: 0.6, release: 0.9, q: 0.8, seed: seed &+ 1), gain: 0.22)
                return Reverb.apply(b, Reverb.hall, tail: 1.2)
            }]
        case .shutdown:
            return [
                { _ in Reverb.apply(mono(Instrument.bell(Note.D3, t60: 4.0, mallet: 1500, shimmer: 0.7, seed: seed)), Reverb.temple, tail: 2.0) },
                { _ in Reverb.apply(mono(Instrument.bowl(Note.D3, t60: 3.6, mallet: 1600, seed: seed)), Reverb.temple, tail: 2.0) },
            ]
        case .checkup:
            return [{ _ in
                var b = StereoBuffer(seconds: 1.8)
                b.add(Synth.drum(Note.D2, seconds: 1.0, t60: 0.7, drop: 0.08, slap: 0.2, seed: seed), gain: 0.6)
                b.add(Instrument.bowl(Note.D4, t60: 2.4, seed: seed &+ 1), at: 0.02)
                return Reverb.apply(b, Reverb.hall, tail: 1.2)
            }]
        // Funding a world project (before it is built): the small crystal cascade, rising. It was
        // the claim's sound until November 30, 2026.
        case .fund:
            return [{ _ in
                var b = StereoBuffer(seconds: 1.3)
                for (i, f) in [Note.D6, Note.E6, Note.Fs6, Note.A6, Note.D7].enumerated() {
                    b.add(Instrument.crystal(f, t60: 0.7, seed: seed &+ UInt64(i)), at: Double(i) * 0.07, gain: 0.7, pan: -0.4 + 0.2 * Double(i))
                }
                b.add(Instrument.bell(Note.D5, t60: 1.2, mallet: 4200, seed: seed &+ 9), at: 0.3, gain: 0.5)
                return Reverb.apply(b, Reverb.hall, tail: 1.0)
            }]
        case .unlock:
            return [{ _ in
                var b = StereoBuffer(seconds: 1.6)
                b.add(Synth.air(300, 1400, seconds: 0.5, attack: 0.4, release: 0.1, q: 1.0, seed: seed), gain: 0.25)
                b.add(Instrument.bowl(Note.D4, t60: 2.2, seed: seed &+ 1), at: 0.45)
                b.add(Instrument.crystal(Note.A5, t60: 0.9, seed: seed &+ 2), at: 0.47, gain: 0.6)
                return Reverb.apply(b, Reverb.hall, tail: 1.2)
            }]

        // Match cues: bronze and drum in a temple.
        case .matchFound:
            return [
                { _ in
                    var b = StereoBuffer(seconds: 1.6)
                    b.add(Synth.air(250, 900, seconds: 0.72, attack: 0.62, release: 0.08, q: 1.0, seed: seed), gain: 0.4)
                    b.add(Synth.drum(Note.D2, seconds: 1.0, t60: 0.8, drop: 0.1, slap: 0.25, seed: seed &+ 1), at: 0.66, gain: 0.7)
                    b.add(Instrument.bowl(Note.D4, t60: 2.0, seed: seed &+ 2), at: 0.67, gain: 0.8)
                    return Reverb.apply(b, Reverb.hall, tail: 1.2)
                },
                { _ in
                    var b = StereoBuffer(seconds: 1.6)
                    b.add(Synth.air(250, 900, seconds: 0.72, attack: 0.62, release: 0.08, q: 1.0, seed: seed), gain: 0.4)
                    b.add(Synth.drum(Note.D2, seconds: 1.0, t60: 0.8, drop: 0.1, slap: 0.25, seed: seed &+ 1), at: 0.66, gain: 0.7)
                    b.add(Instrument.bell(Note.D5, t60: 1.6, mallet: 4200, seed: seed &+ 2), at: 0.67, gain: 0.7)
                    return Reverb.apply(b, Reverb.hall, tail: 1.2)
                },
            ]
        case .matchStart:
            return [
                { _ in
                    var b = StereoBuffer(seconds: 3)
                    b.add(Instrument.bell(Note.D3, t60: 4.2, mallet: 2600, seed: seed))
                    b.add(Synth.drum(Note.D2, seconds: 1.2, t60: 0.9, drop: 0.1, slap: 0.2, seed: seed &+ 1), gain: 0.55)
                    return Reverb.apply(b, Reverb.temple, tail: 2.0)
                },
                { _ in
                    var b = StereoBuffer(seconds: 3)
                    b.add(Instrument.bowl(Note.D3, t60: 4.0, mallet: 2000, seed: seed))
                    b.add(Synth.drum(Note.D2, seconds: 1.2, t60: 0.9, drop: 0.1, slap: 0.2, seed: seed &+ 1), gain: 0.55)
                    return Reverb.apply(b, Reverb.temple, tail: 2.0)
                },
            ]
        case .lastMinute:
            return [{ _ in Reverb.apply(mono(Instrument.bell(Note.A5, t60: 1.4, mallet: 3400, seed: seed)), Reverb.hall, tail: 1.0) }]
        case .timesUp:
            return [
                { _ in
                    var b = StereoBuffer(seconds: 2.5)
                    b.add(Instrument.bell(Note.D4, t60: 2.4, mallet: 3800, seed: seed), pan: -0.1)
                    b.add(Instrument.bell(Note.A4, t60: 2.6, mallet: 3800, seed: seed &+ 1), at: 0.38, pan: 0.1)
                    return Reverb.apply(b, Reverb.temple, tail: 1.8)
                },
                { _ in
                    var b = StereoBuffer(seconds: 2.5)
                    b.add(Instrument.bowl(Note.D4, t60: 2.4, seed: seed), pan: -0.1)
                    b.add(Instrument.bowl(Note.A4, t60: 2.6, seed: seed &+ 1), at: 0.38, pan: 0.1)
                    return Reverb.apply(b, Reverb.temple, tail: 1.8)
                },
            ]
        case .pause:
            return [{ _ in Reverb.apply(mono(Instrument.bell(Note.D4, t60: 0.32, mallet: 1800, seed: seed)), Reverb.room, tail: 0.4) }]
        case .resume:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.9)
                b.add(Synth.air(300, 700, seconds: 0.22, attack: 0.18, release: 0.04, q: 1.1, seed: seed), gain: 0.3)
                b.add(Instrument.bowl(Note.D4, t60: 1.2, seed: seed &+ 1), at: 0.2)
                return Reverb.apply(b, Reverb.room, tail: 0.6)
            }]
        case .endEarly:
            return [{ _ in mono(Synth.air(820, 240, seconds: 0.42, attack: 0.05, release: 0.3, q: 1.0, seed: seed)) }]
        case .noPoints:
            // 0 LP: two soft, low bowl taps that fall a fourth, with no shine and no swell. It says
            // "counted, no points this time", never "you lost" (November 25, 2026).
            return [{ _ in
                var b = StereoBuffer(seconds: 1.3)
                b.add(Instrument.bowl(Note.A3, t60: 0.6, mallet: 1300, seed: seed), gain: 0.55)
                b.add(Instrument.bowl(Note.E3, t60: 0.8, mallet: 1100, seed: seed &+ 1), at: 0.22, gain: 0.5)
                return Reverb.apply(b, Reverb.room, tail: 0.5)
            }]

        // Big moments: drums, choir and bells in a temple.
        case .win:
            return [
                { _ in
                    var b = StereoBuffer(seconds: 3)
                    b.add(Synth.drum(Note.D2, seconds: 1.4, t60: 1.1, drop: 0.12, slap: 0.3, seed: seed), gain: 0.8)
                    var ch = StereoBuffer(seconds: 0.01)
                    ch.add(Synth.choir([Note.D3, Note.A3, Note.D4, Note.Fs4], seconds: 2.6, attack: 0.35, release: 1.3, voices: 3, seed: seed &+ 1), pan: -0.2)
                    ch.add(Synth.choir([Note.A3, Note.Fs4], seconds: 2.6, attack: 0.4, release: 1.3, voices: 2, seed: seed &+ 2), pan: 0.25)
                    b.add(ch, at: 0.02, gain: 0.5)
                    b.add(Instrument.bell(Note.D5, t60: 2.0, mallet: 4200, seed: seed &+ 3), at: 0.15, gain: 0.55)
                    b.add(Instrument.crystal(Note.A6, t60: 0.9, seed: seed &+ 4), at: 0.3, gain: 0.25, pan: 0.3)
                    return Reverb.apply(b, Reverb.temple, tail: 2.0)
                },
                { _ in
                    var b = StereoBuffer(seconds: 2.5)
                    b.add(Synth.drum(Note.D2, seconds: 1.4, t60: 1.1, drop: 0.12, slap: 0.3, seed: seed), gain: 0.8)
                    for (i, f) in [Note.D5, Note.Fs5, Note.A5, Note.D6].enumerated() {
                        b.add(Instrument.bell(f, t60: 1.8, mallet: 4600, seed: seed &+ UInt64(i + 1)), at: 0.05 + Double(i) * 0.09, gain: 0.55, pan: -0.3 + 0.2 * Double(i))
                    }
                    return Reverb.apply(b, Reverb.temple, tail: 2.0)
                },
                { _ in
                    var b = StereoBuffer(seconds: 3)
                    b.add(Synth.drum(Note.D2, seconds: 1.4, t60: 1.1, drop: 0.12, slap: 0.3, seed: seed), gain: 0.7)
                    b.add(Synth.choir([Note.D3, Note.A3, Note.D4, Note.Fs4], seconds: 2.6, attack: 0.4, release: 1.3, vowel: .oo, voices: 3, seed: seed &+ 1), gain: 0.6)
                    b.add(Instrument.bell(Note.D5, t60: 2.0, mallet: 4200, seed: seed &+ 3), at: 0.15, gain: 0.5)
                    return Reverb.apply(b, Reverb.temple, tail: 2.0)
                },
            ]
        case .points:
            return [{ v in mono(Instrument.crystal(Note.A6 * [1, 1.0595, 1.1225][v % 3], t60: 0.05, seed: seed &+ UInt64(v))) }]
        case .mark1, .mark2, .mark3, .mark4:
            let f = [Note.D6, Note.E6, Note.Fs6, Note.A6][[Cue.mark1, .mark2, .mark3, .mark4].firstIndex(of: cue)!]
            return [{ _ in Reverb.apply(mono(Instrument.crystal(f, t60: 0.55, seed: seed)), Reverb.room, tail: 0.5) }]
        case .rankUp:
            return [{ _ in
                var b = StereoBuffer(seconds: 4.2)
                for (i, t) in [0.0, 0.3, 0.52, 0.68].enumerated() {
                    b.add(Synth.drum(Note.A2, seconds: 0.8, t60: 0.5, drop: 0.14, slap: 0.3, seed: seed &+ UInt64(i)), at: t,
                          gain: 0.35 + 0.1 * Double(i), pan: i % 2 == 0 ? -0.2 : 0.2)
                }
                b.add(Synth.drum(Note.D2, seconds: 1.6, t60: 1.3, drop: 0.14, slap: 0.35, seed: seed &+ 9), at: 0.85, gain: 0.9)
                var ch = StereoBuffer(seconds: 0.01)
                ch.add(Synth.choir([Note.D3, Note.A3, Note.D4, Note.Fs4, Note.A4], seconds: 3.2, attack: 0.45, release: 1.6, voices: 3, seed: seed &+ 10), pan: -0.25)
                ch.add(Synth.choir([Note.D3, Note.Fs4, Note.D5], seconds: 3.2, attack: 0.5, release: 1.6, voices: 2, seed: seed &+ 11), pan: 0.25)
                b.add(ch, at: 0.85, gain: 0.5)
                for (i, f) in [Note.D5, Note.Fs5, Note.A5, Note.D6].enumerated() {
                    b.add(Instrument.bell(f, t60: 2.2, mallet: 4800, seed: seed &+ UInt64(20 + i)), at: 0.9 + Double(i) * 0.11, gain: 0.45, pan: -0.3 + 0.2 * Double(i))
                }
                b.add(Synth.air(2600, 5200, seconds: 1.8, attack: 0.6, release: 1.1, q: 2.0, seed: seed &+ 30), at: 1.0, gain: 0.08)
                return Reverb.apply(b, Reverb.temple, tail: 2.4)
            }]
        case .rankDown:
            return [{ _ in
                var b = StereoBuffer(seconds: 2)
                b.add(Instrument.bowl(Note.A3, t60: 2.2, mallet: 1800, seed: seed))
                b.add(Instrument.bowl(Note.D3, t60: 2.8, mallet: 1600, seed: seed &+ 1), at: 0.5, gain: 0.9)
                return Reverb.apply(b, Reverb.temple, tail: 1.6)
            }]
        case .streak:
            return [{ _ in
                var b = StereoBuffer(seconds: 1.2)
                b.add(Synth.air(300, 2200, seconds: 0.5, attack: 0.32, release: 0.16, q: 0.9, seed: seed), gain: 0.5)
                b.add(Instrument.bell(Note.E6, t60: 1.0, mallet: 5200, seed: seed &+ 1), at: 0.38, gain: 0.6)
                return Reverb.apply(b, Reverb.hall, tail: 1.0)
            }]
        case .shield:
            return [{ _ in Reverb.apply(mono(Instrument.bell(Note.A4, t60: 1.0, mallet: 7000, shimmer: 2, seed: seed)), Reverb.room, tail: 0.7) }]
        case .deadlineDone:
            return [{ _ in
                var b = StereoBuffer(seconds: 2)
                b.add(Synth.drum(Note.D2, seconds: 1.0, t60: 0.8, drop: 0.1, slap: 0.2, seed: seed), gain: 0.5)
                for (i, f) in [Note.D5, Note.Fs5, Note.A5, Note.D6].enumerated() {
                    b.add(Instrument.bell(f, t60: 1.6, mallet: 4600, seed: seed &+ UInt64(i + 1)), at: Double(i) * 0.1, gain: 0.55, pan: -0.3 + 0.2 * Double(i))
                }
                return Reverb.apply(b, Reverb.hall, tail: 1.4)
            }]
        case .clash:
            return [{ _ in
                var b = StereoBuffer(seconds: 1.4)
                b.add(Synth.drum(Note.A2, seconds: 1.0, t60: 0.7, drop: 0.18, slap: 0.4, seed: seed), pan: -0.15)
                b.add(Synth.drum(Note.A2 * 0.94, seconds: 1.0, t60: 0.8, drop: 0.18, slap: 0.4, seed: seed &+ 1), at: 0.28, pan: 0.15)
                b.add(Synth.air(120, 260, seconds: 1.0, attack: 0.1, release: 0.8, q: 0.7, seed: seed &+ 2), gain: 0.2)
                return Reverb.apply(b, Reverb.hall, tail: 1.2)
            }]
        case .storyCard:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.3)
                b.add(Synth.air(500, 950, seconds: 0.2, attack: 0.08, release: 0.11, q: 1.3, seed: seed), gain: 0.6)
                b.add(Instrument.stone(880, t60: 0.04, mallet: 3600, click: 0.06, seed: seed &+ 1), at: 0.16, gain: 0.4)
                return b
            }]
        case .storyStat:
            return [{ _ in Reverb.apply(mono(Instrument.crystal(Note.D6, t60: 0.3, seed: seed)), Reverb.room, tail: 0.3) }]
        case .season:
            return [{ _ in
                var b = StereoBuffer(seconds: 6)
                b.add(Instrument.gong(Note.D2, t60: 6.0, seed: seed), gain: 0.8)
                b.add(Synth.drum(Note.D2, seconds: 1.6, t60: 1.3, drop: 0.12, slap: 0.3, seed: seed &+ 1), gain: 0.7)
                b.add(Synth.drum(Note.D2, seconds: 1.6, t60: 1.3, drop: 0.12, slap: 0.3, seed: seed &+ 2), at: 1.25, gain: 0.55)
                var ch = StereoBuffer(seconds: 0.01)
                ch.add(Synth.choir([Note.D2 * 2, Note.A2 * 2, Note.D4], seconds: 4.6, attack: 1.2, release: 2.2, vowel: .oo, voices: 3, seed: seed &+ 3), pan: -0.25)
                ch.add(Synth.choir([Note.A3, Note.D4, Note.A4], seconds: 4.6, attack: 1.4, release: 2.2, voices: 2, seed: seed &+ 4), pan: 0.25)
                b.add(ch, at: 0.2, gain: 0.45)
                b.add(Instrument.bell(Note.D4, t60: 3.0, mallet: 3200, seed: seed &+ 5), at: 1.6, gain: 0.5)
                return Reverb.apply(b, Reverb.temple, tail: 2.6)
            }]
        // An Ember reward claimed (November 30, 2026; it was the small cascade, now .fund): the
        // embers flare (rising air and a quick crystal run up the D chord), two drum pick-ups land
        // on a full D major chord (deep drum, choir, bells D5 and A5 together, a high crystal),
        // then sparks: tiny crystal notes scattered high, thinning out. Grander than a win's
        // swell, shorter than a promotion.
        case .claim:
            return [{ _ in
                var b = StereoBuffer(seconds: 3.4)
                b.add(Synth.air(320, 2800, seconds: 0.6, attack: 0.5, release: 0.1, q: 1.1, seed: seed), gain: 0.3)
                for (i, f) in [Note.D6, Note.Fs6, Note.A6, Note.D7].enumerated() {
                    b.add(Instrument.crystal(f, t60: 0.5, seed: seed &+ UInt64(1 + i)), at: 0.05 + Double(i) * 0.08,
                          gain: 0.4, pan: -0.45 + 0.3 * Double(i))
                }
                b.add(Synth.drum(Note.A2, seconds: 0.6, t60: 0.35, drop: 0.12, slap: 0.3, seed: seed &+ 10), at: 0.26, gain: 0.4, pan: -0.15)
                b.add(Synth.drum(Note.A2, seconds: 0.6, t60: 0.35, drop: 0.12, slap: 0.3, seed: seed &+ 11), at: 0.42, gain: 0.5, pan: 0.15)
                let hit = 0.58
                b.add(Synth.drum(Note.D2, seconds: 1.6, t60: 1.2, drop: 0.12, slap: 0.35, seed: seed &+ 12), at: hit, gain: 0.95)
                var ch = StereoBuffer(seconds: 0.01)
                ch.add(Synth.choir([Note.D3, Note.A3, Note.D4, Note.Fs4, Note.A4], seconds: 2.4, attack: 0.12, release: 1.2,
                                   voices: 3, seed: seed &+ 13), pan: -0.25)
                ch.add(Synth.choir([Note.A3, Note.D4, Note.Fs4, Note.D5], seconds: 2.4, attack: 0.15, release: 1.2,
                                   voices: 2, seed: seed &+ 14), pan: 0.25)
                b.add(ch, at: hit, gain: 0.5)
                b.add(Instrument.bell(Note.D5, t60: 2.2, mallet: 4800, seed: seed &+ 15), at: hit + 0.01, gain: 0.55, pan: -0.2)
                b.add(Instrument.bell(Note.A5, t60: 2.0, mallet: 5000, seed: seed &+ 16), at: hit + 0.03, gain: 0.45, pan: 0.2)
                b.add(Instrument.crystal(Note.D7, t60: 1.0, seed: seed &+ 17), at: hit + 0.02, gain: 0.3)
                var rng = Noise(seed: seed &+ 20)
                let sparks = [Note.A6, Note.D7, Note.Fs6 * 2, Note.E6 * 2]
                for k in 0..<12 {
                    let at = hit + 0.14 + 0.11 * Double(k) + 0.05 * rng.unit()
                    b.add(Instrument.crystal(sparks[k % sparks.count], t60: 0.18, seed: seed &+ UInt64(30 + k)), at: at,
                          gain: 0.2 * (1 - Double(k) / 14), pan: rng.unit() * 1.4 - 0.7)
                }
                return Reverb.apply(b, Reverb.temple, tail: 2.2)
            }]

        // Break: soft and slow.
        case .breakReady:
            return [{ _ in Reverb.apply(mono(Instrument.bell(Note.E6, t60: 1.2, mallet: 3000, shimmer: 0.6, seed: seed)), Reverb.hall, tail: 0.9) }]
        case .breakStart:
            return [{ _ in Reverb.apply(mono(Instrument.bowl(Note.A4, t60: 2.6, mallet: 2000, seed: seed)), Reverb.hall, tail: 1.2) }]
        case .breakEnd:
            return [{ _ in
                var b = StereoBuffer(seconds: 2.5)
                b.add(Instrument.bell(Note.A4, t60: 2.4, mallet: 3200, seed: seed), pan: -0.1)
                b.add(Instrument.bell(Note.E5, t60: 2.2, mallet: 3400, seed: seed &+ 1), at: 0.25, gain: 0.8, pan: 0.1)
                return Reverb.apply(b, Reverb.temple, tail: 1.8)
            }]

        // MARK: The Weeping Sanctum (docs/SANCTUM_SOUND.md)

        // Coming in: a low bowl is struck, the air of the cave opens, two glass notes rise (a fifth).
        case .sanctumEnter:
            return [{ _ in
                var b = StereoBuffer(seconds: 3.2)
                b.add(Instrument.bowl(Note.D3, t60: 5.0, mallet: 1400, seed: seed), gain: 0.9)
                b.add(Synth.air(260, 820, seconds: 1.5, attack: 0.9, release: 0.6, q: 0.8, seed: seed &+ 1), gain: 0.16)
                b.add(Instrument.crystal(Note.D5, t60: 2.6, mallet: 2400, seed: seed &+ 2), at: 0.55, gain: 0.3, pan: -0.25)
                b.add(Instrument.crystal(Note.A5, t60: 2.6, mallet: 2400, seed: seed &+ 3), at: 0.95, gain: 0.24, pan: 0.25)
                return Reverb.apply(b, Reverb.sanctum, tail: 2.6)
            }]
        // Going out: the same fifth, falling, and the bowl once more, far away.
        case .sanctumLeave:
            return [{ _ in
                var b = StereoBuffer(seconds: 1.6)
                b.add(Instrument.crystal(Note.A5, t60: 1.6, mallet: 2200, seed: seed), gain: 0.5, pan: 0.2)
                b.add(Instrument.crystal(Note.D5, t60: 1.8, mallet: 2200, seed: seed &+ 1), at: 0.24, gain: 0.55, pan: -0.2)
                b.add(Instrument.bowl(Note.D3, t60: 2.2, mallet: 1200, seed: seed &+ 2), at: 0.1, gain: 0.35)
                return Reverb.apply(b, Reverb.temple, tail: 1.6)
            }]
        // A thing pointed at: one small glass note, far away (three in turn: D, A, the D above).
        case .sanctumHover:
            return [{ v in
                let f = [Note.A5, Note.D6, Note.E6][v % 3]
                return Reverb.apply(mono(Instrument.crystal(f, t60: 0.45, mallet: 2600, seed: seed &+ UInt64(v)), pan: [-0.2, 0.2, 0][v % 3]), Reverb.hall, tail: 0.7)
            }]
        // The stone card slides in, and a small bell.
        case .sanctumOpen:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.6)
                b.add(Synth.air(420, 240, seconds: 0.26, attack: 0.06, release: 0.14, q: 1.0, seed: seed), gain: 0.5)
                b.add(Instrument.stone(220, t60: 0.09, mallet: 2600, click: 0.08, seed: seed &+ 1), at: 0.2, gain: 0.7)
                b.add(Instrument.crystal(Note.D5, t60: 0.4, mallet: 2400, seed: seed &+ 2), at: 0.22, gain: 0.35)
                return Reverb.apply(b, Reverb.hall, tail: 0.5)
            }]
        case .sanctumClose:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.4)
                b.add(Synth.air(300, 190, seconds: 0.2, attack: 0.04, release: 0.12, q: 1.0, seed: seed), gain: 0.45)
                b.add(Instrument.stone(196, t60: 0.08, mallet: 2200, click: 0.06, seed: seed &+ 1), at: 0.12, gain: 0.7)
                return Reverb.apply(b, Reverb.hall, tail: 0.7)
            }]
        // Another part of the reading.
        case .sanctumTurn:
            return [{ _ in Reverb.apply(mono(Instrument.crystal(Note.A5, t60: 0.35, mallet: 2600, seed: seed)), Reverb.room, tail: 0.4) }]
        // A koi: a drop into the pool, and its echo.
        case .sanctumKoi:
            return [{ _ in
                var b = StereoBuffer(seconds: 0.5)
                b.add(Water.drip(620, rise: 0.6, t60: 0.09), gain: 0.8, pan: -0.1)
                b.add(Water.drip(980, rise: 0.5, t60: 0.06), at: 0.09, gain: 0.45, pan: 0.2)
                return Reverb.apply(b, Reverb.temple, tail: 1.0)
            }]
        // Not now (the Saint rests, or is silent): a bowl touched and held still.
        case .sanctumRest:
            return [{ _ in Reverb.apply(mono(Instrument.bowl(Note.D3, t60: 0.45, mallet: 900, seed: seed)), Reverb.room, tail: 0.5) }]
        // The Keeper prays: the bell is invited (struck once, then a lower one), and the lanterns
        // come down: three glass notes, falling.
        case .sanctumPray:
            return [{ _ in
                var b = StereoBuffer(seconds: 3.6)
                b.add(Instrument.bowl(Note.D4, t60: 4.6, mallet: 2000, seed: seed))
                b.add(Instrument.bowl(Note.A3, t60: 4.2, mallet: 1700, seed: seed &+ 1), at: 0.95, gain: 0.7)
                for (k, f) in [Note.A5, hz(77), Note.D5].enumerated() {
                    b.add(Instrument.crystal(f, t60: 1.4, mallet: 2200, seed: seed &+ 2 &+ UInt64(k)), at: 0.35 + 0.45 * Double(k), gain: 0.26,
                          pan: -0.3 + 0.3 * Double(k))
                }
                return Reverb.apply(b, Reverb.sanctum, tail: 2.6)
            }]
        // The Saint answers: a low gong, three bells rising through the open fifth, a choir that
        // opens, and three small lights as the lanterns rise.
        case .sanctumAnswer:
            return [{ _ in
                var b = StereoBuffer(seconds: 5.2)
                b.add(Instrument.gong(Note.D2, t60: 5.0, seed: seed), gain: 0.42)
                b.add(Instrument.bell(Note.D4, t60: 4.2, mallet: 2600, seed: seed &+ 1), gain: 0.9, pan: -0.15)
                b.add(Instrument.bell(Note.A4, t60: 3.8, mallet: 2800, seed: seed &+ 2), at: 0.38, gain: 0.72, pan: 0.15)
                b.add(Instrument.bell(Note.D5, t60: 3.4, mallet: 3000, seed: seed &+ 3), at: 0.76, gain: 0.6)
                b.add(Synth.choir([Note.D4, Note.A4, Note.D5], seconds: 3.6, attack: 1.3, release: 2.0, voices: 3, seed: seed &+ 4), at: 0.2, gain: 0.8)
                for (k, f) in [Note.D6, Note.A6, Note.D7].enumerated() {
                    b.add(Instrument.crystal(f, t60: 1.6, mallet: 3200, seed: seed &+ 5 &+ UInt64(k)), at: 1.7 + 0.6 * Double(k), gain: 0.2,
                          pan: [-0.4, 0.4, 0][k])
                }
                return Reverb.apply(b, Reverb.sanctum, tail: 3.2)
            }]
        // A past reading is shown again: two soft bells.
        case .sanctumRecall:
            return [{ _ in
                var b = StereoBuffer(seconds: 1.8)
                b.add(Instrument.bell(Note.D5, t60: 1.8, mallet: 2200, seed: seed), gain: 0.8, pan: -0.15)
                b.add(Instrument.bell(Note.A5, t60: 1.6, mallet: 2200, seed: seed &+ 1), at: 0.22, gain: 0.6, pan: 0.15)
                return Reverb.apply(b, Reverb.temple, tail: 1.8)
            }]
        // A lotus released, a wish granted. First the lotus turns to dust: many small glass grains,
        // rising, and a run of notes that climbs toward the light. Then, 1.5 seconds in, the light
        // comes down from the sky (the beam flares on the page at that moment): a gong and a drum
        // under four bells that open through the fifth, a full choir from low D to high A, and
        // sparks that fall after it. The grandest sound of the page.
        case .sanctumRelease:
            return [{ _ in
                var b = StereoBuffer(seconds: 6.5)
                var rng = Noise(seed: seed)
                let dust: [Double] = [86, 88, 91, 93, 96, 98, 100]
                for k in 0..<22 {
                    let u = Double(k) / 21
                    let f = hz(dust[min(dust.count - 1, Int(u * 4 + rng.unit() * 3))])
                    b.add(Instrument.crystal(f, t60: 0.5, mallet: 5200, seed: seed &+ UInt64(k)), at: 0.03 + 1.3 * pow(u, 0.8) + rng.unit() * 0.04,
                          gain: 0.16 * (1 - 0.5 * u), pan: rng.unit() * 1.4 - 0.7)
                }
                // The climb: nine notes of the mode, faster and louder, into the light.
                for (k, m) in [74.0, 77, 79, 81, 84, 86, 89, 91, 93].enumerated() {
                    let u = Double(k) / 8
                    b.add(Instrument.crystal(hz(m), t60: 0.9, mallet: 3400, seed: seed &+ 60 &+ UInt64(k)), at: 0.75 + 0.72 * pow(u, 0.75),
                          gain: 0.14 + 0.2 * u, pan: -0.5 + u)
                }
                b.add(Synth.air(500, 3200, seconds: 1.1, attack: 0.9, release: 0.2, q: 0.9, seed: seed &+ 40), at: 0.45, gain: 0.14)
                // The light.
                let at = 1.5
                b.add(Instrument.gong(Note.D2, t60: 6.0, seed: seed &+ 41), at: at, gain: 0.5)
                b.add(Synth.drum(Note.D2, seconds: 1.4, t60: 1.1, drop: 0.1, slap: 0.25, seed: seed &+ 42), at: at, gain: 0.55)
                for (k, (f, g)) in [(Note.D4, 0.95), (Note.A4, 0.8), (Note.D5, 0.7), (Note.A5, 0.5)].enumerated() {
                    b.add(Instrument.bell(f, t60: 4.4 - 0.4 * Double(k), mallet: 2800 + 300 * Double(k), seed: seed &+ 43 &+ UInt64(k)),
                          at: at + 0.13 * Double(k), gain: g, pan: [-0.25, 0.25, -0.1, 0.1][k])
                }
                b.add(Synth.choir([Note.D3, Note.A3, Note.D4, Note.A4, Note.D5], seconds: 4.4, attack: 0.45, release: 2.8, voices: 3, seed: seed &+ 50), at: at, gain: 1.0)
                b.add(Synth.choir([Note.A5], seconds: 3.4, attack: 1.2, release: 2.0, voices: 4, seed: seed &+ 51), at: at + 0.3, gain: 0.3)
                // Sparks that fall after it.
                for k in 0..<12 {
                    let u = Double(k) / 11
                    b.add(Instrument.crystal(hz([105.0, 103, 100, 98, 96, 93][k % 6]), t60: 0.7, mallet: 5600, seed: seed &+ 70 &+ UInt64(k)),
                          at: at + 0.35 + 2.1 * u + rng.unit() * 0.05, gain: 0.1 * (1 - 0.6 * u), pan: rng.unit() * 1.6 - 0.8)
                }
                return Reverb.apply(b, Reverb.sanctum, tail: 4.0)
            }]
        // Something was sent on its way (a fix, an idea's steps): the bead on her halo rings once.
        case .sanctumBless:
            return [{ _ in
                var b = StereoBuffer(seconds: 2.0)
                b.add(Instrument.bell(Note.D6, t60: 1.9, mallet: 4200, shimmer: 1.4, seed: seed), gain: 0.8)
                b.add(Instrument.crystal(Note.A6, t60: 1.2, mallet: 3600, seed: seed &+ 1), at: 0.12, gain: 0.3, pan: 0.2)
                return Reverb.apply(b, Reverb.sanctum, tail: 2.0)
            }]
        }
    }
}

extension String {
    /// A hash that stays the same between runs (Swift's own hash changes each launch).
    var hashValueStable: Int {
        var h: UInt64 = 1469598103934665603
        for b in utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Int(truncatingIfNeeded: h >> 1)
    }
}
