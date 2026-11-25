// The break themes (docs/BREAK_THEMES.md): ten full-screen scenes, each with its own sound.
// The ids are stable: settings and a running break save them.

import Foundation

public enum BreakTheme: String, CaseIterable, Sendable, Codable {
    case petals, shore, rain, aurora, fireflies, deep, dunes, koi, hearth, snow

    /// The order the themes are listed in (Settings) and drawn from.
    public static var ids: [String] { allCases.map(\.rawValue) }
}

/// The clock a break scene moves by: seconds since the start of the day (UTC) on which the screen
/// came up. Within that day it is the time of day, so each break shows another moment of its
/// scene; past midnight it keeps counting. (It was the time of day itself, which went back to 0
/// at midnight UTC, 4 or 5 PM in California, and every scene on the screen jumped at once.)
public struct SceneClock: Sendable {
    /// The start of the day the screen came up, in seconds since 2001 (Date's reference).
    public let day: Double

    public init(_ start: Date = Date()) {
        day = (start.timeIntervalSinceReferenceDate / 86_400).rounded(.down) * 86_400
    }

    /// The scene's time at `now`, in seconds.
    public func time(_ now: Date) -> Double { now.timeIntervalSinceReferenceDate - day }
}

/// The campfire's pops: now and then a log pops, a quick flurry of crackles with a puff of
/// sparks. They come on the scene's clock (seconds since the start of the UTC day, as SceneClock
/// counts and as a break's sound is told: AmbienceStream's `sceneClock`), so the sound (Fire) and
/// the picture (HearthArt) pop at the same moment, however the break began or was picked up. About
/// 6 in 10 of the 10-second stretches have one, at a moment drawn from a seed; the pattern repeats
/// each day, so a clock counted from the day before gives the same pops.
public enum FirePops {
    /// The pop in the 10 seconds from 10 k on the clock, if there is one: when, and how big (0.5 ... 1).
    public static func pop(_ k: Int) -> (at: Double, size: Double)? {
        let day = ((k % 8640) + 8640) % 8640
        var n = Noise(seed: 0xF1_2E_9A_7B &+ UInt64(day) &* 0x9E37_79B9_7F4A_7C15)
        guard n.unit() < 0.6 else { return nil }
        return (Double(k) * 10 + 0.5 + 9 * n.unit(), 0.5 + 0.5 * n.unit())
    }

    /// The pops from `a` up to (not including) `b` seconds on the clock, in order.
    public static func pops(from a: Double, to b: Double) -> [(at: Double, size: Double)] {
        guard b > a else { return [] }
        var out: [(at: Double, size: Double)] = []
        for k in Int((a / 10).rounded(.down))...Int((b / 10).rounded(.down)) {
            if let p = pop(k), p.at >= a, p.at < b { out.append(p) }
        }
        return out
    }
}

/// The night rain's shower: it grows and eases over minutes, like a real one, on the scene's clock
/// (as FirePops), so the rain you hear on the window (Rain) and the rain you see falling beyond
/// it (RainArt) grow heavy and ease together. 0.24 (a light rain) to 1 (a downpour).
/// It swells 891 and 2107 times a day (every 97 and 41 seconds): whole numbers, so the shower is
/// the same each day, as the pops are, and a break picked up past midnight UTC (its sound counted
/// from the day it began, its new screen from today) hears the rain it sees.
public enum RainShower {
    public static func intensity(_ clock: Double) -> Double {
        let turn = 2 * Double.pi * clock / 86_400
        return 0.62 + 0.25 * sin(891 * turn + 1.3) + 0.13 * sin(2107 * turn)
    }
}

/// The first snow's slides: now and then snow slides off a pine branch, in about one in three of
/// the 10-second stretches, on the scene's clock (as FirePops), so you hear it (SnowNight) when
/// and where you see it fall (SnowArt). `x` is where across the screen, 0 ... 1; `size` 0.5 ... 1.
public enum BranchSnow {
    public static func slide(_ k: Int) -> (at: Double, x: Double, size: Double)? {
        let day = ((k % 8640) + 8640) % 8640
        var n = Noise(seed: 0x5_A0B1 &+ UInt64(day) &* 0x9E37_79B9_7F4A_7C15)
        guard n.unit() < 0.3 else { return nil }
        return (Double(k) * 10 + 0.5 + 9 * n.unit(), 0.08 + 0.84 * n.unit(), 0.5 + 0.5 * n.unit())
    }

    /// The slides from `a` up to (not including) `b` seconds on the clock, in order.
    public static func slides(from a: Double, to b: Double) -> [(at: Double, x: Double, size: Double)] {
        guard b > a else { return [] }
        var out: [(at: Double, x: Double, size: Double)] = []
        for k in Int((a / 10).rounded(.down))...Int((b / 10).rounded(.down)) {
            if let s = slide(k), s.at >= a, s.at < b { out.append(s) }
        }
        return out
    }
}

/// The petals' wind: slow gusts carry the petals across the dusk (BreakArt), and the garden's wind
/// chimes (Chimes) ring more while it blows and less in the calm, on the scene's clock.
public enum PetalWind {
    /// The two sways' speeds in radians a second: 619 and 1513 turns a day (every 140 and 57
    /// seconds), whole numbers, so the wind is the same each day, as RainShower is.
    static let slow = 2 * Double.pi * 619 / 86_400, quick = 2 * Double.pi * 1513 / 86_400

    /// The gusts' sway across the screen (a share of its width) for a depth of petals (0 far ... 2 near).
    public static func gust(_ t: Double, depth: Double = 1) -> Double {
        0.05 * sin(t * slow + depth) + 0.02 * sin(t * quick)
    }

    /// How hard the wind carries the middle petals now: 0 (the calm between gusts) ... 1 (a gust).
    /// It is how fast the gusts move them (gust's slope), from its slowest to its fastest; on top
    /// of the petals' steady drift, the wind never stops or turns back.
    public static func strength(_ t: Double) -> Double {
        let top = 0.05 * slow + 0.02 * quick
        let v = 0.05 * slow * cos(t * slow + 1) + 0.02 * quick * cos(t * quick)
        return (v + top) / (2 * top)
    }
}

/// The deep's bubbles: in most 10-second stretches a cluster rises from one of the two vents on
/// the sea floor, on the scene's clock (as FirePops), so you hear it (Undersea) as you see it
/// rise (DeepArt). `vent` 0 is the left one (30% across), 1 the right one (75%).
public enum DeepBubbles {
    public static func cluster(_ k: Int) -> (at: Double, vent: Int, count: Int)? {
        let day = ((k % 8640) + 8640) % 8640
        var n = Noise(seed: 0xB0_BB1E &+ UInt64(day) &* 0x9E37_79B9_7F4A_7C15)
        guard n.unit() < 0.85 else { return nil }
        return (Double(k) * 10 + 0.5 + 9 * n.unit(), n.unit() < 0.5 ? 0 : 1, 5 + min(9, Int(n.unit() * 10)))
    }

    /// The clusters from `a` up to (not including) `b` seconds on the clock, in order.
    public static func clusters(from a: Double, to b: Double) -> [(at: Double, vent: Int, count: Int)] {
        guard b > a else { return [] }
        var out: [(at: Double, vent: Int, count: Int)] = []
        for k in Int((a / 10).rounded(.down))...Int((b / 10).rounded(.down)) {
            if let c = cluster(k), c.at >= a, c.at < b { out.append(c) }
        }
        return out
    }
}

/// The desert's shooting stars: now and then a slow one crosses high up, in about one in nine of
/// the 10-second stretches on the scene's clock (as FirePops), so the picture (DunesPaint, and the
/// drawn desert) and the music (a soft glint as it passes: DesertStars) agree, however the break
/// began or was picked up. `x` and `y` place where it starts (0 ... 1, across the sky and down its
/// upper part), `length` how far it goes (0 short ... 1 long); it crosses in `seconds`. It repeats
/// each day, as the pops do.
public enum ShootingStars {
    public static let seconds = 1.8

    /// The star in the 10 seconds from 10 k on the clock, if there is one.
    public static func star(_ k: Int) -> (at: Double, x: Double, y: Double, length: Double)? {
        let day = ((k % 8640) + 8640) % 8640
        var n = Noise(seed: 0x57A2_5EED &+ UInt64(day) &* 0x9E37_79B9_7F4A_7C15)
        guard n.unit() < 0.11 else { return nil }
        return (Double(k) * 10 + 0.5 + 7.5 * n.unit(), n.unit(), n.unit(), n.unit())
    }

    /// The stars that start from `a` up to (not including) `b` seconds on the clock, in order.
    public static func stars(from a: Double, to b: Double) -> [(at: Double, x: Double, y: Double, length: Double)] {
        guard b > a else { return [] }
        var out: [(at: Double, x: Double, y: Double, length: Double)] = []
        for k in Int((a / 10).rounded(.down))...Int((b / 10).rounded(.down)) {
            if let s = star(k), s.at >= a, s.at < b { out.append(s) }
        }
        return out
    }
}

/// Themes in random order with no repeat, like a deck of cards: every theme in play comes up
/// once before any comes up again, and a new round never starts with the one just shown.
/// A theme turned off is skipped; a theme turned on during a round joins the next round.
public struct ThemeShuffle: Codable, Equatable, Sendable {
    /// The round's order.
    public private(set) var order: [String] = []
    /// Where the next draw is in `order`.
    public private(set) var position = 0
    /// The theme drawn last (a new round never starts with it).
    public private(set) var last: String?

    public init() {}

    /// The next theme from `inPlay` (the themes turned on); nil when none is.
    public mutating func draw<G: RandomNumberGenerator>(from inPlay: [String], using g: inout G) -> String? {
        let pool = Set(inPlay)
        guard !pool.isEmpty else { return nil }
        while position < order.count, !pool.contains(order[position]) { position += 1 }
        if position >= order.count {
            // Sorted first, so the same generator always gives the same order (sets have none).
            var fresh = pool.sorted().shuffled(using: &g)
            if fresh.count > 1, fresh[0] == last {
                let k = Int.random(in: 1..<fresh.count, using: &g)
                fresh.swapAt(0, k)
            }
            order = fresh
            position = 0
        }
        let id = order[position]
        position += 1
        last = id
        return id
    }

    /// The next theme, with the system's random numbers.
    public mutating func draw(from inPlay: [String]) -> String? {
        var g = SystemRandomNumberGenerator()
        return draw(from: inPlay, using: &g)
    }
}
