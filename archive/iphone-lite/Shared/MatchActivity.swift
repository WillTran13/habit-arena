// The running match on the Lock Screen and in the Dynamic Island (SPEC 4n: "Live Activity").
// Shared by the phone app (starts, updates, ends it) and its widget extension (draws it).

import ActivityKit
import Foundation

struct MatchActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// When the planned time ends (moves later when the match is paused and resumed).
        var ends: Date
        /// When the clock started counting (for the count-up after time is over).
        var started: Date
        /// Set while paused: the seconds left when the pause began.
        var pausedLeft: Double?
    }
    var champion: String
    var colorHex: String
    var plannedMinutes: Int
    /// Words from en.json, passed in (the widget extension has no copy of the words).
    var pausedWord: String
    var overWord: String
}
