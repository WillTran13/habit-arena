# Habit Arena Lite (iPhone)

> For daily use, the free Scriptable version needs no reinstall every 7 days: docs/PHONE.md.

The phone companion of SPEC 4n, in Swift. It runs the same engine as the Mac (ArenaCore) on a copy
of the event files and writes only its own file, `iCloud Drive/HabitArena/events/iphone.jsonl`.

## What it does

- **Today:** quick capture (the same `#tag tomorrow` words as the Mac), the Main Quest with Start
  match, today's quests to check off, streaks, today's plan, and every Champion's rank and week.
- **Match:** pick a Champion and your energy, start, pause, finish with Shipped, Progress or Stuck,
  or end without logging. The clock shows on the Lock Screen and in the Dynamic Island, and the
  app's own bell rings when the planned time is over (a notification, also when locked). A match
  started on the Mac shows here too.
- **Log:** Vitality in one tap each (the Mac applies the daily cap) and the evening mood face.
- Undo after each log, sounds (the silent switch mutes them), haptics, light and dark.

## How the data moves

1. The Mac sends its own file (`mac.jsonl`) to the iCloud folder when it changed, and pulls the
   phone's file when it changed: the web app does both on each state read (`push_own_log`,
   `pull_if_changed`), the Mac app after every change and on its 2-second refresh (`pushOwnLog`,
   `pullIfChanged`). Whichever app writes your data does it. A pull that fails (a file iCloud is
   still writing) is tried again at the next read.
2. The phone syncs when it opens, on pull to refresh, after each log (the buttons do not wait for
   it) and when it goes to the background. It copies in the other devices' files that changed, and
   joins its own file with the iCloud copy by event id both ways (`DeviceSync`, `EventLines`): a
   line from a Shortcut or an older install is never lost, and nothing is counted twice.
3. Every read and write in iCloud goes through a file coordinator. The phone never writes the
   Mac's file, summary.json, backups or season events. A file iCloud has not brought to the phone
   yet is asked for and read at the next sync (a log never waits for a download), and never
   replaced. A line cut short (the app stopped while writing) spoils only that line.
4. An event that comes in late (older than something the device already logged) makes the engine
   replay the log in time order, so the Mac and the phone always show the same numbers. The
   two-device simulation checks this (`SyncSimulationTests`).
5. Each folder you pick gets its own copy on the phone, so two folders never mix.

## Install (with a free Apple ID)

1. On the iPhone: Settings > Privacy & Security > Developer Mode: on (the phone restarts).
2. Connect the iPhone to the Mac with a cable, unlock it, and tap Trust.
3. On the Mac: `cd ~/Developer/habit-arena/apple && ./build.sh gen`, then open
   `HabitArena.xcodeproj` in Xcode.
4. Xcode > Settings > Accounts: add your Apple ID (once).
5. Select the HabitArenaLite target > Signing & Capabilities > Team: your Personal Team. Do the
   same for HabitArenaLiteWidgets. If Xcode says the bundle ID is taken, change
   `com.willtran.habitarenalite` (and `.widgets`) in both targets.
6. Choose the HabitArenaLite scheme and your iPhone at the top, then Run (Cmd+R).
7. First launch only: iPhone Settings > General > VPN & Device Management > your Apple ID > Trust.
8. In the app: Choose the HabitArena folder > iCloud Drive > HabitArena.

A free Apple ID signs apps for 7 days. After that the app stops opening: connect the phone and
Run again from Xcode (your data is safe; it lives in iCloud and on the Mac).

Note: `./build.sh` regenerates the Xcode project from `project.yml`, which clears the Team you
picked in Xcode. Put your Team ID (Xcode > Settings > Accounts) into `DEVELOPMENT_TEAM` of the two
iOS targets in `apple/project.yml` to keep it.

## For development

- `./build.sh ios`: build for the simulator. `./build.sh ios-shots`: run it on the demo data in the
  iPhone 17 simulator and save screenshots to `build-output/ios-shots/`.
- Launch options: `--demo` (the demo case in a local folder), `--now ISO`, `--tab today|match|log`,
  `--setup`, `--start-match`, `--shots` (no sound, notifications or Live Activity).
