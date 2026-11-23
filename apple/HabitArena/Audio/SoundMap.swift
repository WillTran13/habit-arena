// Which sound a command makes when it works (docs/SOUND.md section 3). Every logging command goes
// through AppModel.post, so one table covers every button, shortcut and menu item that logs.

import ArenaCore
import Foundation

enum SoundMap {
    static func after(_ path: String, _ body: JSON, _ result: JSON) -> SoundCue? {
        switch path {
        case "/api/tasks", "/api/quick-capture", "/api/nodes/create", "/api/shop/wish", "/api/trello/import": return .questAdded
        case "/api/tasks/complete": return .questDone
        case "/api/nodes/update": return body["state"].str == "done" ? .questDone : .saved
        case "/api/tasks/reopen", "/api/rest-day/clear", "/api/backup/snooze": return .toggleOff
        case "/api/tasks/main": return .mainQuest
        case "/api/care", "/api/care/log": return .care
        case "/api/care/rest-day", "/api/rest-day/set": return .restDay
        case "/api/mood": return .mood(body["value"].int ?? 3)
        case "/api/shutdown": return .shutdown
        case "/api/checkup/submit": return .checkup
        case "/api/deadlines": return .deadlineAdded
        case "/api/deadlines/steps": return .steps
        case "/api/deadlines/complete": return .deadlineDone
        case "/api/clash/start": return .clash
        case "/api/clash/finish": return body["is_victorious"].on ? .win : .care
        case "/api/shop/claim": return .claim
        case "/api/shop/fund": return result["built_now"].on ? .win : .claim
        case "/api/champions": return .unlock
        case "/api/season/transition": return .season
        case "/api/matches/start": return .matchStart
        case "/api/matches/pause": return .pause
        case "/api/matches/resume": return .resume
        case "/api/matches/cancel": return .endEarly
        case "/api/actions/undo", "/api/actions/redo": return .undo
        case "/api/tasks/update", "/api/tasks/archive", "/api/deadlines/update", "/api/schedule/week", "/api/schedule/day",
             "/api/schedule/apply", "/api/settings", "/api/shop/wish/update", "/api/shop/wish/remove", "/api/champions/update",
             "/api/nodes/edit", "/api/busy-days/toggle", "/api/codex/propose", "/api/backups/create", "/api/backups/restore",
             "/api/backup/confirm":
            return .saved
        // Victory plays its own (AppModel.finishMatch); reads and background syncs are silent.
        default: return nil
        }
    }
}
