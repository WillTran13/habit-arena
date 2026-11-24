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
