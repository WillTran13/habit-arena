# Swift transition: build status

Working notes for the Swift build sessions (docs/SWIFT_TRANSITION.md is the plan).

## How a session works here
- Code lives in `apple/`. Edit in the cloud copy, pack with `apple/sync.sh`, write the tgz to
  `apple/build-output/apple-sync.tgz` on the Mac, extract, then ask the Mac to build:
  write the job word to `apple/build-output/task`, then `check` to `apple/build-output/request-<id>`.
  The helper (`apple/tools/build-agent.sh`, running in Terminal) runs `apple/build.sh <job>` and
  writes `log-<id>.txt` and `done-<id>`.
- Jobs: `test` (engine tests), `parity` (Swift vs Python on every contract case and the real log),
  `commands` (every command script through both engines), `fuzz` (random command scripts;
  `build-output/fuzz-count` and `fuzz-seed` pick which), `verify` (test + parity + commands),
  `events` (read-only copy of the real log into build-output/real-events), `gen`, `app`, `shots`, `poolframes`, `pooltest`.
- Never write Will's real data. The Swift app is read-only (shadow mode) on real data.

## Rank revamp (November 25, 2026)
- Python is still the answer key. New Swift pieces: `RankMath` and the preset ladders (Ledger/Scoring.swift), the two-stream ledger with decay and the rested pool (Ledger/Ledger.swift), `ReadModels/Proof.swift` (tree proof and `seasonRank`), schema `swift-2` (keeps `meta`, `season_snapshots`, `year_snapshots` through a version change, and saves the one-time rank note), and the new command fields (`rank_preset`, node `size`, `stretch`, `stretch_goal`, `stretch_result`).
- `apple/tools/scripts/rank-revamp.json` runs presets, sizes, stretch goals, the knee, a tree gate, decay and the rested pool through both engines. `verify` passes: 95 engine tests, parity on every case, every commands script.
- The demo dev folder reseeds itself when `contract/cases/demo-three-months/case.json` has a newer `demo_version` (old events and database move to `before-demo-N`).

## Horizons and Retired (November 30, 2026)
- New Swift pieces: `Ledger/Horizon.swift` (end date parsing and checks, `horizonInfo`), the `<preset>@<days>` ladder in `Ledger/Scoring.swift` (`horizonTable`, `apexRequirement`, `horizonFocusLimitMinutes`), the horizon in `Ledger/Ledger.swift` and `ReadModels/Proof.swift`, `retired_champions` in `ReadModels/State.swift` (and the profile in `ReadModels/Seasons.swift`), schema `swift-4` (the `end_date` column).
- The week a Champion retires in keeps its goal (`WeekRecord.sitsOut`), the same in both engines.
- Command scripts `horizon.json` and `retired.json` run both through both engines. Checked: 96 engine tests, every commands script, 47 Python suites, app build, shots (`page-champions-retired`, `page-profile-retired`, `notice-horizon-over`).

## The All-Being Insider (November 30, 2026)
- ArenaCore: `Planning/Insider.swift` (the facts, pure, with `insiderFacts()`), `Planning/InsiderLog.swift` (saved readings and the Big Idea Log: `/api/insider/save`, `/api/ideas/add|update|plan|accept`), tables `insider_readings` and `big_ideas` (Swift only, no schema bump). Tests: InsiderTests, InsiderLogTests, HorizonCodexTests.
- App: `apple/HabitArena/Insider/InsiderModel.swift` (FoundationModels: a dynamic schema with counts from rules.json, fact labels, drops items that cite no matching fact; catches errors in general because `GenerationError` is listed for macOS 26 to 27 only) and `InsiderView.swift` (the Insider page; Settings moved to Cmd+0).
- `./build.sh insidershots` runs the real model on the demo copy: last run, a reading in 6.0 s and 5 Big Idea steps in 3.6 s, nothing dropped.

## The Still Pool (built November 30, 2026)
- The Insider's list page is now a place: the Well Keeper's cave. Plan and what was built: `docs/STILL_POOL.md`. Image prompts: `docs/STILL_POOL_PROMPTS.md`. From the image AI's files to the app: `docs/STILL_POOL_PIPELINE.md`.
- Art: Will's 15 pictures in `apple/Art/StillPoolSource/raw/`; `apple/tools/stillpool/build.py` cuts and sizes them into `apple/Art/StillPool/` (21 files, `scene.json`, `sprites.json`; Git LFS). `overlay.py` puts the scene together without the app, to measure the places.
- ArenaCore: `Planning/StillPool.swift` (pure: what is in the cave; lantern shapes and storm states from the facts and the open quests) with `StillPoolTests` (7 tests; 115 in all).
- App: `apple/HabitArena/StillPool/` (`StillPoolView`, `PoolStage`, `PoolScene`, `PoolArt`, `PoolCard`, `PoolParts`, `PoolShaders.metal`); `InsiderModel.swift` has the reading's new shape. `Shell` shows the page full window and asks its keys first; an arrow key's "numeric pad" and "function" flags no longer block the page keys.
- New build jobs: `./build.sh poolframes` (16 seconds of the moving scene as frames) and `./build.sh pooltest` (a demo copy checks the page in the real window: keys, clicks, a live reading, CPU). `shots` draws the pool in every state; `insidershots` is the live model check.
- Last runs: tests 115 pass; 47 Python suites; commands passed; shots 113, no FAIL; pooltest all PASS (a live reading in 10 to 11 s, 20% of one core while it moves).
- Not built: the new sounds and the cave ambience (the design is in `docs/STILL_POOL.md`, appendix A), the extra keys and the menu.

## The Still Pool, redesigned: the Iron Saint (November 30, 2026)
- Will's redesign the same day: the Iron Saint statue stands in the pool, the Keeper prays before her, lanterns are what works, koi are setbacks, lotus are next steps; the stone, the storms, the tablet, the altar and the boats are gone. SPEC 4x has the rules.
- Art: the Saint and the Keeper's two poses from Gemini (`p14`, `p16`, `p17`), pale and gold koi from Hugging Face (Z-Image, `p18`). `build.py` also makes the masks the app lights on their own: the gold of the painting and the figures, and the water on the Saint.
- Code: `StillPool.swift` (kinds keeper, saint, lantern, koi, lotus), `PoolScene.swift` (the prayer's clock, the Saint with her reflection and the water on her, koi that steer around her, lanterns that come down dark and rise lit, lotus that turn to dust, the moonlight through her halo onto the Keeper), `PoolCard.swift` (one card with the whole reading and a row of parts), `StillPoolView.swift`.
- Waiting on art: `p15_saint_lit` (her eyes, cracks and bead with their light on). The code already uses it when it is there.
- Not done yet: the old pieces' files are still in `apple/Art/StillPool/` (keeper with the stone, storms, altar, tablet, boats); the Keeper's motion between poses is a crossfade (a video model on Hugging Face needs the two pictures at a public address); the docs `STILL_POOL.md`, `STILL_POOL_PROMPTS.md` and `STILL_POOL_PIPELINE.md` still describe the first design in their bodies; sound.
- Last runs: tests 114 pass; 47 Python suites; commands passed; shots 115, no FAIL; pooltest all PASS (a prayer answered in 10.5 to 11 s).

## Decisions taken during the build (deviations from the plan)
- No GRDB and no KeyboardShortcuts: a small SQLite wrapper and a Carbon hot key. Zero outside packages.
- One engine target (ArenaCore) with folders, instead of 4 targets: fewer public APIs to keep in sync.
- Read models return JSON values shaped exactly like Python's dicts, so parity is a JSON diff and the
  SwiftUI views read the same fields the web views read.

- Commands: one entry point, `Arena.perform(path, body)`, with the web API's paths and bodies, so
  the parity tool runs one script through Python's own `do_POST` and through Swift.
- Python is the answer key, except where Python crashes: a `capacity` setting that is not a whole
  number makes every `/api/state` call fail in Python (`int("None")` in queries.py). Swift shows the
  default (10) instead. Fixing Python is Will's call.

## Command parity (plan P6)
- `apple/tools/commands.py`: frozen clock and counting ids in both engines (Python's `uuid.uuid4` is
  patched; Swift's `IDSource` counts), so the event logs must be equal byte for byte, and every
  response, Banked.md, the final tables, state and page data must be equal.
- 9 fixed scripts in `apple/tools/scripts/` (382 steps) and 100 random ones (seeds 1 to 30 and
  100 to 169, about 8,500 steps): all equal.
- `world-projects` is private: the campaign opens on a stand-in day (2027-01-10) in memory only,
  nothing is saved, and a difference is reported by its path, never its text.
- System features ported in P11 (commits 4a38ba2 and later): backups create, list and restore,
  iCloud pull and push, summary.json, Trello import, the Shortcut recipes. Still Python only: the
  Shortcuts simulator (a test tool). The history copy runs from its own launch agent for both apps.
- Switch-over note: frozen Season Recaps and Year Wrapped snapshots live only in each app's own
  database (they are not events). Done: the first time the Mac app is the writer on your data, it
  copies Python's snapshot rows once (`importPythonSnapshots`, opening `habit_arena.db` read-only).

## Log safety (November 22, 2026)
- The writer never joins a new event to a cut-off line, and syncs to disk (EventWriterTests).
- The reader splits lines on scalars: a file with Windows line ends used to lose every event in
  Swift ("\r\n" is one Character). Backups read the same way (EventReaderTests).
- `apple/tools/cases/messy-log` (made by `apple/tools/messy.py`) runs in every parity: cut lines,
  repeated events, a conflict copy, odd times, text numbers. Both engines agree.
- Python gaps, left for Will (Python is the answer key): an event file cut inside a non-English
  letter stops Python's rebuild (UnicodeDecodeError; Swift skips only that line); `append_event`
  can join a new event to a cut-off line; a file that starts with a byte-order mark loses its
  first event in both engines.
- Plan section 10 still open: the DST cases and 8 more contract cases (layer 2) were never added.
- `./build.sh shadow` runs the daily check and counts the days in a row (TESTPLAN part 2).

## Mac app (plan P7 and P8)
- `apple/HabitArena`: SwiftUI, macOS 26, XcodeGen (`project.yml`), on ArenaCore. `./build.sh app` builds
  it; `./build.sh shots` draws every page and moment to `build-output/shots/`.
- Layout: `App/` (store, shell, menus, Settings window, snapshots), `Design/` (palette, type, frames,
  buttons, fields), `Art/` (crests, flame, Ember, stage crystals, dial, campaign emblems, project
  drawings, an SVG path reader), `Pages/` (the 9 pages and their charts), `Overlays/` (sheets, the
  arena, Victory, Recall, Checkup, stories, rewards moments, chapter reader, season opening),
  `MenuBar/` (menu bar panel, Capture panel, hot key, Dock tile and menu), `System/` (Focus, Time
  Machine, notifications, chimes).
- The views read the engine's JSON with the same field names the web views read, and every word
  comes from `locales/en.json` (`mac` holds the Mac-only words). A key check runs before each build.
- Real data opens read-only (shadow mode). Writes need a dev folder (Settings window, or `--demo`,
  `--sandbox DIR`) until the switch (decision 14).
- Snapshots run in a throwaway folder seeded with the demo case, on its clock, with ImageRenderer
  (no window capture: drawing the window frame with cacheDisplay hung on macOS 26, run b19). Fields,
  menus and scroll views draw a still look-alike while `\.snapshotting` is on. A watchdog in the app
  and a 400-second limit in `build.sh` stop a run that hangs, and a failed build never runs an
  older app. A shots run also writes `boot.txt` (each launch step, with seconds) and, if it hangs,
  `sample.txt` (the main thread's stack, from `/usr/bin/sample`).
- Fixed in the screenshot review (runs b21 to b25): the app hung at launch and grew to 38 GB because
  a TimelineView in the menu bar label redrew in a loop (the label now reads `MenuTicker`, once a
  second); a dark square around the 4th stage crystal (a ZStack stretched its fill to the aura);
  the Champion profile now has the web's Deadlines, Mastery path, season names, match titles and
  guards, and the web's Vitality body (CP per week, care log); the unlock timeline and milestones
  fill the row; the Stats heatmap is larger, with month and weekday labels; the app's own −/+
  stepper replaces AppKit's.
- P11 system features (all write only when the Mac app is the writer):
  - iCloud: on each refresh the app looks for a changed iPhone file and syncs (pull, push, rebuild,
    summary.json); Sync now in Settings. summary.json follows every change, byte-equal to Python's.
  - Backups: weekly at launch and every hour, Back up now, the list, Restore (safety backup first).
  - The history copy: status from its `.status.json`; Copy now asks its launch agent to run.
  - Trello: the app fetches the cards (the engine never goes online); the engine imports them.
  - Shortcuts app: Start Match, Finish Match, Log Care, Quick Capture, Get Status (App Intents).
  - The writer lock is in Python too (commit ee1e9ca): with the lock on swift, Python only reads.
  - `apple/tools/writer.py swift|python` writes the lock on switch day (a backup first).
  - Manual checks for your Mac: `apple/CHECKS.md`.

## Progress
- [x] Foundation: JSON, SQLite, time, rules, words, folders (tests: FoundationTests)
- [x] Replay: schema, apply (all event types), voiding, rebuild
- [x] Ledger: ledger.py, scoring, streaks, guards, schedule
- [x] Parity: all 28 tables equal on 6 contract cases and the real log (commit 754ebc2)
- [x] Read models: state, stats, recap, checkup, shop, deadlines, health, profile, seasons, unlocks, summary, campaign, codex (commit 57a17fd)
- [x] Commands: every POST endpoint the app needs, undo/redo, writer lock check (commits c91b320, f0dcdc5, cd2357a)
- [x] Mac app builds: shell, design system, every page, Arena, overlays, menu bar, system features (commit 5948f6f)
- [x] Mac app screenshots reviewed: 40 shots of every page, sheet and moment (`./build.sh shots`, run b25)
- [x] P11 system features: iCloud sync and summary.json, backups and restore, Trello, Shortcuts actions,
      the history status, snapshot import; command scripts 11 of 11 equal (sync-and-backups, trello-and-shortcuts)
- [x] New logo (November 23, 2026): Will's compass-star design, drawn by `apple/Art/logo.py` for the Mac and iPhone icons,
      the iPhone's first screen, the README and GitHub's social card; the menu bar and the sidebar (`LogoMark`) draw it in code
- [x] Menu bar redesign: the label is the app's crest and the streak or time, as one template image in the menu bar's own ink; the panel on its own opaque surface
- [x] Rank crests are Will's ten painted emblems (apple/Art/ranks), cut out and lined up on one ring size by apple/Art/rank_emblems.py; Crest draws the painting with a sheen sweep, breathing gems and glints (still when small, in snapshots and with Reduce Motion)
- [x] Top bar redesign: no title bar toolbar (hiddenTitleBar); Capture, Undo and Start match sit in a top bar inside the page column, so it looks the same in full screen. One-key shortcuts are off while a text field has the cursor (Codex search, forms, the outcome note). `./build.sh selftest` checks typing and full screen on the demo data
      (status on top, Now, Up next, Vitality tiles, Capture, footer); shots of idle, match, break, and on a white desk
- [x] Match found replaces the start sheet (November 22, 2026): a League-style moment with a calm ring
      (12 seconds, then it refills and says there is no rush), Accept!, Decline, the energy check with
      Medium picked, Left and Right to change the Champion. Shots match-found and match-found-low.
- [x] Calm break screen (November 23, 2026; it replaces the hourglass): a started break covers every
      screen with an opaque calm scene (pink petals on a slow wind, dusk glows, ribbons of wind, a faint
      light that breathes 6 times a minute), a small timer, and one calm line at a time from 151
      (recall.tips; shuffled, none repeats until all are shown; rewritten November 24 to 114 lines that
      only calm or encourage, none naming what is on the screen). A quiet wind with its own switch, and a
      soft bell at the end. Esc hides it and the break goes on (menu bar, pill); switching apps hides it
      too. A break not started is a small card (Return starts, Esc is Later) and "Break ready" in the menu
      bar panel. Shots recall, recall-small-screen, recall-ready, recall-over, pill-recall,
      pill-break-ready, panel-menubar-break-ready; `./build.sh selftest` step 5 checks it live.
- [x] Menu bar in place (November 23, 2026): the panel starts a match at Low, Medium or High with no
      window (AppModel.quickMatch), finishes it with Shipped, Progress or Stuck, shows the result and
      offers the break, all without bringing the app forward; the Dock menu likewise. The break screen
      gives the keyboard back to the app you were in. Shots panel-menubar, panel-menubar-finish,
      panel-menubar-result.
- [x] Dock tile (November 23, 2026; it replaces the thin ring, which was bigger than the icon): drawn in
      the icon's 824 square with Core Graphics: minutes left, the Champion's ring with a star at its tip,
      beads that light at each quarter, grey when paused, pink for a break, gold with the logo's star when
      the time is up. Shots dock-tiles, dock-tile-match, dock-tile-paused.
- [x] Sounds as Mac sound effects (November 23, 2026): SoundPlayer plays through System Sound Services
      (no audio device of its own), so sounds follow "Play sound effects through" and the Alert volume and
      should no longer pull AirPods from the iPhone (to be confirmed with AirPods). The break wind is a
      chain of 4-second sound-effect pieces with 1-second crossfades (WindLoop). The self-test checks that
      the sounds are registered and play, at level 0.
- [x] Story recap rebuilt (presentation only; the engine's cards are unchanged): it plays by itself (about
      7 s a card, Space pauses, click or arrows to move, cards that ask for input wait, no auto-play with
      VoiceOver), each card reveals in order with the number counting up, and each kind of card has its own
      scene and color (laurel, Champion shield, rank crest with rays, flame with embers, constellation,
      24-hour dial, 52-week grid). Shots story-1 to story-8 and story-year-calendar.
- [x] Pause a match (November 23, 2026): Pause and Resume in the arena, Space there, Option-Command-P
      anywhere, and the Match menu. Paused time never counts; after 30 minutes paused the app asks
      once: resume, finish with the time so far, or cancel. Swift-only events match_paused and
      match_resumed, table match_pauses. Tests: PauseTests (8).
- [x] Rest day planner (November 23, 2026; Planning/Rest.swift): one rest day a week, on the day it
      lowers fatigue most (shift hours at 8 or more, sleep before each day, quick returns, the week's
      match need, deadlines that need the day). Any other day can be picked on the Schedule page, in
      the Checkup and on Today. Tests: RestTests (7).
- [x] Wellbeing check (November 23, 2026; Planning/Wellbeing.swift, Pages/WellbeingViews.swift): is
      this a healthy week? Sleep (planned nights from the shifts, quick turnarounds), Load (shift +
      match hours projected at the usual pace, the jump against the last 4 weeks, long days),
      Recovery (days in a row with matches, late finishes; few breaks is only a tip) and Mood (a new
      evening mood check, 1 to 5, Swift-only event mood_logged and table moods; low energy at match
      start). Each part Good, Watch or Strained (rules.json "wellbeing", with the research). Today shows
      at most one calm note a day; the Schedule page shows the week and the recent weeks as dots; the
      Checkup shows how the week went. Codex chapter Wellbeing. Tests: WellbeingTests (13).
- [x] Deadlines page, dynamic (November 23, 2026; Planning/DeadlinePlan.swift, Pages/DeadlinePlanViews.swift):
      edit in place (rename, the due date in a calendar that previews the forecast first, one match
      more or less, the next step), a forecast on each card (on track with the latest start, tight,
      or late by some matches: earliest deadline first on each day's free hours up to the focus
      limit), "What if I rest?" for the next 14 days (safe, tight or late; rest there in one click),
      and Split into steps (quests due before the plan end, one undo; Swift-only table deadline_steps).
      Tests: DeadlinePlanTests (5).
- [x] Keyboard after a text field (November 23, 2026; App/Shell.swift): the one-key shortcuts have their
      own small focus spot, so focus never lands in the first text field of a page (it used to land
      in the Codex search, and then no shortcut worked). Esc leaves the Codex search, the shutdown
      note and the deadline edits; a field that goes away while it has the cursor (the page changes,
      a prompt is saved) gives the keys back at once. Snapshots and the self-test never add or clear
      a notification. `./build.sh selftest` checks typing, Esc, G then T, ?, Space (Match found and
      Esc), Space on the match screen (pause and resume, dev data), and a sheet opened with N and
      closed with Esc.
- [x] Sound design (November 23, 2026; docs/SOUND.md): calm stone, bronze, bowl and wind for every
      action; drums, a choir and bell cascades for big moments; a match is silent except for its
      start, the last minute and time's up. All sounds are made in code (HabitArenaKit/ArenaSound:
      modal bells, bowls, stone, crystal, frame drum, formant choir, Freeverb), 75 takes measured by
      `./build.sh sounds` (WAV + report). On by default; Settings > Sound has a volume and a switch
      per kind with a preview. One audio engine (Audio/SoundPlayer.swift) that sleeps after a quiet
      minute; frequent sounds made at launch (23 in 0.1 s), the rest on first use, 12 MB at most.
      Self-test checks the sound path silently. Tests: ArenaSoundTests (6).
- [x] iPhone Lite (November 23, 2026; retired November 25: archive/iphone-lite, replaced by the Scriptable phone app): SwiftUI app on the same ArenaCore and ArenaSound,
      run on a local copy of the event files; writes only events/iphone.jsonl. Today (capture,
      Main Quest, quests, streaks, ranks), Match (start, pause, finish, Lock Screen Live Activity,
      the time's-up bell as a notification), Log (Vitality, mood). Folder picked once in iCloud Drive
      (free Apple ID: no iCloud container); coordinated reads and writes; the phone's file joined with
      its iCloud copy by event id (EventLines, tests: EventLinesTests 4). The Mac now pushes mac.jsonl
      after each change. `./build.sh ios` and `ios-shots` (simulator, demo data).
- [x] Simulations (November 23, 2026; Tests/ArenaCoreTests/SimulationTests.swift and
      SyncSimulationTests.swift, `./build.sh sim`): thousands of generated weeks through the rest
      planner, the wellbeing check, the deadline forecast and latest start, pause, and the Mac and
      the iPhone logging and syncing at random. Fixed what they found: the rest day picker now uses
      the deadline forecast's own check (DeadlinePlanner.restBlocks), so it agrees with "What if I
      rest?"; wellbeing projects this week's own pace only after 3 days when there is no usual week
      (rules.json wellbeing.projection_min_days); an older event from another device that comes in
      late makes the rebuild replay the log in time order (Swift and Python, the same rule), so both
      devices show the same numbers. The phone's sync is ArenaCore's DeviceSync now.
- [x] Engine speed (November 23, 2026): a rebuild with the same event files on the same day returns
      at once, each event's time is read once, and ArenaCore is always optimized. A year of events
      (2,200): state read 47 -> 6 ms, one log 189 -> 89 ms (debug build).
- [x] Odd lines and odd commands (November 23, 2026; MalformedLinesTests, CommandFuzzTests): a line a
      Shortcut or a hand edit got wrong never stops a rebuild or a page, in Swift or Python (13
      kinds, plus fuzzing: 1,800 odd lines and 1,500 odd commands, 0 stops, no crash). Fixed on the
      way: a number too big for Int crashed the Swift app (wholeNumber now), strict UTF-8 reading
      stopped Python at a line cut inside a letter, an id or device that was a list stopped both,
      and a deadline with no readable due date stopped every page (now left out of the list).
- [x] Fuzz round 2 (November 23, 2026, 05:30-06:40): every page after odd lines in whole case
      histories (Python 5,000+ histories, about 90,000 page reads; Swift testFuzzedLinesNeverStopAnyPage),
      and odd commands through each app's own router with a new rule: a command that fails writes
      no line (Python 15,000 commands, Swift 5,000: 0 half writes; CommandFuzzTests asserts it).
      Fixed: Python state reads stopped at 6 more odd lines (an action's "vars", odd Checkup plans
      among them: the whole app); a Checkup that failed half-way had already saved itself and its
      +10 CP (both engines: everything is read before the first line now); a list or a number as
      an id was written, then refused with a 500 (both: 400 "must be text" before any write);
      Python's append glued a new event onto a line cut by a crash (now a fresh line, and fsync,
      as Swift); a failed iCloud pull was never tried again until the phone wrote (both); the
      iPhone app stayed on its error screen after one failed read; the Lock Screen timer stopped at
      0:00 instead of counting up after the planned end. Later (06:45-07:15): Python's sync copies
      go through a temporary file (no half files); match lengths, claims and funds beyond 5e9 are odd
      lines in both engines (two of them overflowed SUM and stopped the state read); a typed year or
      season that is not a number gets a 400; the web app runs one command at a time (a double
      click on Start match started two matches, 20 of 20 tries); and a log written while mac.jsonl
      was being copied to iCloud is no longer left out of the copy (APPEND_LOCK).
- [ ] P11 manual checks on the Mac (`apple/CHECKS.md`)
- [~] P12 shadow run: 1 day on record (November 22) of the 7 planned; Will switched on day 2
- [x] P12 switch day (November 23, 2026; `python3 apple/tools/writer.py swift`). Preflight the same day:
      passed after the parity tool learned that a log with Swift-only events (pauses, moods) may fill
      the Swift-only fields. Backups moved to the new schedule in Swift too; the nightly check
      (`tools/nightly.py`) replaced the web app's hourly history copy. Python gets no new features
      from now on (DOCUMENTATION.md, "Switch day").
- [x] Break themes (November 24, 2026, overnight; docs/BREAK_THEMES.md, SPEC 4v): ten scenes, each with
      its own generated sound (ArenaSound/Ambience: scores, instruments, nature, an FDN reverb), a
      shuffle with no repeats, the free break, Settings > Break screen. The white-noise wind is gone;
      the break music plays as normal audio. New jobs: soundtest, ambience, breakshots.
- [x] Break music and scenes, second pass (the same night): a rondo form (A B A C B A, parts at
      2:30 and in each breath), melodies on motifs with arching phrases, echoes, a gesture into
      each part, a close on the home chord, the music picking up where the break is; no note
      rubs against the harmony (tools/ambience_scores.py); scenes refined (aurora, desert stars,
      koi, fireflies, campfire, shore, rain, deep, snow). Fixes: a long break's notification
      title, a screen change restarting the music, the music restarting on every reopen.
- [x] Third pass (the same night, before dawn): depth in the scenes (koi, desert dunes, fireflies,
      snow, the aurora's lake, campfire smoke, the shore's wet sand), a 10-second breath in every
      scene, the 85% light rule checked (tools/scene_light.py), the timer line in each scene's
      light; the snow's opening, the campfire's and the deep's nature made audible, the rain under
      the music; a pick-up after Esc that goes on exactly as the piece would have (and the koi and
      desert levels it had skewed); a preview page (tools/break_preview.py). Fixes: scenes jumping at midnight UTC
      (SceneClock, tested), a crash risk when the audio output changes, a finished free break
      hiding "Take a break", a break's end notice arriving mid-match, pines hanging off slopes.
- [x] Fourth pass (near dawn): the skylines' fractal dimension measured (tools/scene_fractal.py)
      and raised with trees: a spruce shore under the aurora, a far tree line behind the campfire,
      a far reef in the deep (and fainter far jellyfish), far wooded hills behind the fireflies. The music's bed breathes with each
      scene's 10-second light; the shore's waves break with the wave on the screen; the campfire's
      logs pop, heard and seen at once (FirePops); rain falls beyond the window as hard as it
      sounds (RainShower); snow slides off a pine as you hear it (BranchSnow); the petals' chimes
      ring with the wind (PetalWind); the deep's bubbles rise as you hear them (DeepBubbles). LUFS in
      tools/ambience_loudness.py (break music about -24 LUFS). Fixes: the break sound button with
      the app's sound off, a free break's Done in shadow mode, a fresh break's first notes, the rain and the
      petals' wind out of step with their sound after a pickup past 4 PM (midnight UTC), the music
      up to 3 seconds off the picture after an output change (AirPods in or out).
- [x] test_storage on Will's Mac (November 25, 2026, 07:05): 5 tests pass (69 s). It cannot run in
      Claude's sandbox (its disk is too small), so the overnight Python check of November 25 is now
      complete: every suite passes.
- [x] The phone in Scriptable (November 25, 2026; docs/PHONE.md, phone/): free, no 7-day reinstall.
      A match timer with widgets (home and lock screen) and a notification, care, mood, capture,
      quest done, stats, Undo, Shortcuts and Siri words. Events in the iPhone app's format into
      events/iphone.jsonl through a local outbox; summary.json now carries the running match's id,
      today's quests and each Champion's match length. ./build.sh phone copies the scripts.
- [x] Retired (November 25, 2026; archive/README.md): the Xcode iPhone app (archive/iphone-lite; the
      phone runs the Scriptable scripts), the web app's pages, run.sh and menubar.py (archive/web; the
      Python engine and server.py stay as the answer key), and the Settings window's dev folder switch
      (the demo copy, ./build.sh demo, opens the dev folder on its own).
- [x] Break music (November 27, 2026; P22): it plays on when the break screen hides and stops when
      the break ends, is skipped or done, or is muted. The screen, the pill and the menu bar each have
      a mute button and the music's own volume (match.break_volume_default). A display going to sleep
      no longer leaves the music playing with no screen. Self-test: 5 new checks.
- [x] Match screen at once from every page (November 30, 2026; P23): Accept opens the match screen
      before the engine writes the start (AppModel.pendingMatch: the match as it will be written). It
      used to wait for the write, in line behind the page's own reads, so it came late from every page
      but Today. A refused start closes it again. Self-test 2f checks every page and the keys.
- [x] Schedule: a change to a day that has passed asks first (November 30, 2026). Save, a health
      suggestion and the rest-day picker each show a calm confirm (schedule.past) when the change
      touches a day before today; Cancel writes nothing and keeps the draft. Self-test 2g.
- [x] Koi pond (November 30, 2026): the koi steer around the two rocks above the water (the gold one
      swam under the upper rock 23% of the time); a smooth push bends each path away near a rock
      (KoiPaint.steer). The small koi is black and white (the red-and-white art, red turned black,
      mirrored). Shots check: every koi's body stays outside both rocks for an hour of swimming.
- [x] Claim sound (November 30, 2026): claiming an Ember reward plays a fanfare in the app's own
      synthesized style (a big moment: flare, drum pick-ups, a D major chord with choir and bells,
      sparks), made while the claim sheet is open. Funding a project keeps the old crystal cascade
      (the new cue fund). Test: the claim is louder and longer than fund, shorter than a promotion.
