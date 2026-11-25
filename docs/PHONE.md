# Habit Arena on the iPhone, with Scriptable

Free, and nothing to reinstall every 7 days. Scriptable (a free App Store app) runs two
JavaScript files from iCloud: `phone/scriptable/Habit Arena.js` and `HA Core.js`. They replace
the Xcode-built iPhone app, which is retired (archive/iphone-lite).

## What it does

- **Match timer:** start, pause, resume, finish (Shipped, Progress or Stuck, an optional note),
  or end without logging under 10 minutes. A notification rings when the planned time is over,
  also when the phone is locked.
- **Widgets:** the timer counts down live on the home screen and the lock screen; without a
  match, the daily streak and each Champion's rank and week.
- **Log care, Mood today (the evening face), Quick capture, Quest done, Stats.**
- **Undo** the last thing logged on the phone (within `phone.undo_hours` in rules.json): the
  engine's own undo event, so the Mac drops it too. A finished match takes its start with it.
- **A match started on the Mac** shows on the phone, and you can finish it there.
- **Shortcuts and Siri:** the same actions by text (below).

## Set up (once)

1. Install Scriptable from the App Store on the iPhone and open it once.
2. On the Mac: `cd ~/Developer/habit-arena/apple && ./build.sh phone`. It copies the scripts
   and `HA Config.json` into Scriptable's iCloud folder; they show up on the phone in a minute.
3. In Scriptable: Settings > File Bookmarks > Add Bookmark > Pick Folder > iCloud Drive >
   HabitArena. Name it `HabitArena`.
4. Install the Mac app with this version (`./build.sh install`), so summary.json carries
   today's quests and the running match's id.
5. Tap **Habit Arena** in Scriptable.

Widgets: long-press the home screen (or the lock screen > Customize) > + > Scriptable > a size.
Tap the widget > Script: Habit Arena. Parameter: empty (the timer when a match runs, else
stats), or `stats` for stats only.

After a change to the scripts: run `./build.sh phone` again.

## Shortcuts and Siri

In Shortcuts: New Shortcut > Run Script (Scriptable) > Script: Habit Arena > Parameter: a text.
Name the shortcut what you will say to Siri; it can also go on the Action button.

| Parameter | What it does |
|---|---|
| `start Reading` | Starts a normal match for Reading (asks the length and quest when run in the app) |
| `pause`, `resume` | Pauses or resumes this phone's match |
| `finish progress` | Finishes the running match as Progress (`shipped`, `stuck` too) |
| `cancel` | Ends the match without logging, under 10 minutes |
| `care workout_or_run` | Logs care you log by hand: a workout or run, a meal or time outside or with people, sleep in your window (also their words in rules.json care_aliases: `run`, `walk`, `sleep`...). A recall break and a planned rest day count by themselves on the Mac, so the phone says so instead. |
| `mood 4` | Today's mood, 1 (very low) to 5 (great); a second one today replaces it |
| `capture Read chapter 3 #reading tomorrow` | Adds a quest, read like the Mac's capture bar |
| `status` | Gives back the running match or the daily streak as text |

From Siri nothing can be shown, so a choice (which Champion, which outcome) must be in the text.

## How the data moves

1. Each action makes events in the iPhone app's format (ArenaCore Commands.swift) and puts them
   in a local outbox on the phone (`habit-arena-phone.json` in Scriptable's local folder).
2. A flush brings `events/iphone.jsonl` down from iCloud, keeps every line, adds the outbox
   events it does not have (by event id) on fresh lines, writes it, and reads it back. Only then
   does the outbox let go. A file iCloud cannot bring down now, or shows only as a
   `.iphone.jsonl.icloud` placeholder, is never replaced: the events wait for the next run.
3. The Mac pulls the phone's file when it changes, joins it by event id, and counts everything.
   It writes summary.json, which the phone reads for its numbers. The phone never computes LP,
   so after a phone match the LP shows once the Mac has synced.
4. A phone match finished on the Mac ends on the phone too (it finds the Mac's finish in the
   event files).

## Limits

- The numbers on the phone are as fresh as summary.json: the Mac must run to update them.
- A pause made on the Mac is not known to the phone; a Mac match finished on the phone counts
   its pauses as play (capped at the planned time, as always).
- Widgets redraw when iOS allows (the countdown itself is always live).

## Tests

`python3 phone/tests/test_phone.py` runs the scripts in Node with fake Scriptable APIs
(`harness.js`) through a day of use, failures of iCloud included, and has the Python engine read
every line. `PHONE_WRITE_CASE=1` also writes that log as the parity case
`apple/tools/cases/phone-scriptable`, so `./build.sh verify` checks Swift reads it the same way.
