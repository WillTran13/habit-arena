// The Shortcuts app's actions (plan section 8): Start match, Finish match, Log care, Quick
// capture, Get status. Each runs through the same commands as a click, so the writer lock
// holds: in shadow mode they answer with the read-only reason and write nothing.
//
// Words: Shortcuts reads titles, parameter names and phrases when the app is built, so they
// are written here, not in en.json. What an action says when it runs comes from en.json.

import AppIntents
import ArenaCore
import Foundation

// MARK: - Champions and choices

struct ChampionEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Champion"
    static let defaultQuery = ChampionQuery()
    var id: String
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ChampionQuery: EntityQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [ChampionEntity] {
        await AppModel.shared.waitUntilReady()
        return Self.active().filter { identifiers.contains($0.id) }
    }

    @MainActor func suggestedEntities() async throws -> [ChampionEntity] {
        await AppModel.shared.waitUntilReady()
        return Self.active()
    }

    @MainActor static func active() -> [ChampionEntity] {
        AppModel.shared.activeChampions.map { ChampionEntity(id: $0["id"].str, name: $0["name"].str) }
    }
}

enum MatchOutcome: String, AppEnum {
    case shipped, progress, stuck
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Outcome"
    static let caseDisplayRepresentations: [MatchOutcome: DisplayRepresentation] = [
        .shipped: "Shipped", .progress: "Progress", .stuck: "Stuck",
    ]
}

/// The care actions on Today (CARE_ACTIONS), by their rules.json keys.
enum CareChoice: String, AppEnum {
    case workout_or_run, meal_outside_people, sleep_in_window, planned_rest_day, recall_break_finished
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Care action"
    static let caseDisplayRepresentations: [CareChoice: DisplayRepresentation] = [
        .workout_or_run: "Workout or run", .meal_outside_people: "Meal away from desk, outside, or people",
        .sleep_in_window: "Slept in my sleep window", .planned_rest_day: "Planned rest day",
        .recall_break_finished: "Recall break",
    ]
}

/// What an action says when it could not run (the read-only reason, or the app's error).
struct ArenaIntentError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

@MainActor
private func writeOrThrow(_ path: String, _ body: JSON) async throws -> JSON {
    let model = AppModel.shared
    await model.waitUntilReady()
    guard model.canWrite else { throw ArenaIntentError(message: model.t("mac.shadow_tip")) }
    guard let r = await model.post(path, body) else { throw ArenaIntentError(message: model.lastError ?? model.t("common.error")) }
    return r
}

// MARK: - Actions

struct StartMatchIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Match"
    static let description = IntentDescription("Starts a match on a Champion in Habit Arena.")
    @Parameter(title: "Champion") var champion: ChampionEntity?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        await model.waitUntilReady()
        if model.state["active_match"].on { return .result(dialog: "\(model.t("errors.match_running"))") }
        // No match during a break (asked for on November 25, 2026).
        if let left = model.breakSecondsLeft() {
            return .result(dialog: "\(model.t("recall.no_match_now", ["min": max(1, Int((left / 60).rounded(.up)))]))")
        }
        guard let id = champion?.id ?? model.activeChampions.first?["id"].str else {
            throw ArenaIntentError(message: model.t("errors.champion_required"))
        }
        _ = try await writeOrThrow("/api/matches/start", ["champion_id": .string(id), "energy": "medium"])
        let name = model.champion(id)?["name"].str ?? ""
        return .result(dialog: "\(model.t("mac.status_started", ["name": name]))")
    }
}

struct FinishMatchIntent: AppIntent {
    static let title: LocalizedStringResource = "Finish Match"
    static let description = IntentDescription("Finishes the running match with an outcome. The Mac computes the LP.")
    @Parameter(title: "Outcome", default: .progress) var outcome: MatchOutcome
    @Parameter(title: "Note") var note: String?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        await model.waitUntilReady()
        guard model.state["active_match"].on else { throw ArenaIntentError(message: model.t("errors.no_match")) }
        var body: JSON = ["outcome": .string(outcome.rawValue), "note": .string(note ?? ""), "complete_task": false]
        if outcome == .stuck { body["blocker_note"] = .string(note ?? "") }
        let r = try await writeOrThrow("/api/matches/finish", body)
        return .result(dialog: "+\(r["victory"]["lp_earned"].i) LP")
    }
}

struct LogCareIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Care"
    static let description = IntentDescription("Logs a care action for Vitality. The 60 CP daily cap applies.")
    @Parameter(title: "Care action") var action: CareChoice

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = try await writeOrThrow("/api/care/log", ["action_type": .string(action.rawValue)])
        let model = AppModel.shared
        return .result(dialog: "\(model.t("care_actions.\(action.rawValue)")) · +\(r["care_action"]["cp_awarded"].i) CP")
    }
}

struct QuickCaptureIntent: AppIntent {
    static let title: LocalizedStringResource = "Quick Capture"
    static let description = IntentDescription("Adds a quest. Use #tag for the Champion and a date word like tomorrow.")
    @Parameter(title: "Quest") var text: String

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = AppModel.shared
        guard !t.isEmpty else { throw ArenaIntentError(message: model.t("errors.empty")) }
        let r = try await writeOrThrow("/api/quick-capture", ["text": .string(t)])
        let name = model.champion(r["task"]["champion_id"].str)?["name"].str ?? ""
        return .result(dialog: "\(model.t("capture.added", ["name": name]))")
    }
}

struct StatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Status"
    static let description = IntentDescription("Says your daily streak, this week's wins, and the running match.")

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let model = AppModel.shared
        await model.waitUntilReady()
        let s = model.state
        var parts = [model.t("mac.status_streak", ["n": s.at("daily_streak.current").i])]
        let wins = model.activeChampions.reduce(0) { $0 + $1["wins_this_week"].i }
        let goal = model.activeChampions.reduce(0) { $0 + $1["effective_weekly_goal"].i }
        parts.append(model.t("mac.status_wins", ["n": wins, "goal": goal]))
        if s["active_match"].on, let n = model.matchNumbers() {
            parts.append(model.t("mac.status_match", ["name": s["active_match"]["champion_name"].str, "time": Fmt.clock(max(0, n.left))]))
        }
        let text = parts.joined(separator: " · ")
        return .result(value: text, dialog: "\(text)")
    }
}

struct HabitArenaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartMatchIntent(), phrases: ["Start a match in \(.applicationName)", "\(.applicationName) start match"],
                    shortTitle: "Start Match", systemImageName: "play.fill")
        AppShortcut(intent: FinishMatchIntent(), phrases: ["Finish my match in \(.applicationName)"],
                    shortTitle: "Finish Match", systemImageName: "flag.checkered")
        AppShortcut(intent: LogCareIntent(), phrases: ["Log care in \(.applicationName)"],
                    shortTitle: "Log Care", systemImageName: "leaf")
        AppShortcut(intent: QuickCaptureIntent(), phrases: ["Capture in \(.applicationName)"],
                    shortTitle: "Quick Capture", systemImageName: "plus")
        AppShortcut(intent: StatusIntent(), phrases: ["How am I doing in \(.applicationName)"],
                    shortTitle: "Get Status", systemImageName: "flame")
    }
}
