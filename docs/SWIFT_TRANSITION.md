# Habit Arena for Mac: the Swift transition plan

> Snapshot of the master doc: https://claude.ai/artifact/22XYawLwTmCh6GQXQkgXAJ (exported November 21, 2026). Decisions and phase status are marked in the master doc; refresh this copy at the start of each phase.

Nov 21, 2026 · @Will Tran

## 1. Summary

**Recommended path:** keep the event log, `rules.json`, the words and the sealed seasons exactly as they are. Rebuild the engine once in Swift as a shared package and prove it matches Python number for number. Then build a native Mac app on top, with a Dock window, a menu bar item, and Liquid Glass on the controls. Python keeps running until the Swift app matches it on your real data for 7 days in a row.

**What you have at the end**

- **Habit Arena in the Dock:** one native window with the sidebar, all 10 pages, the match timer and every overlay.
- **A menu bar item:** time left in a match or Recall break. Start or finish a match, capture a quest, or log care without opening the window.
- **The same history:** every event since day one, with the same LP, ranks, streaks and Embers.
- **Liquid Glass where Apple intends it:** sidebar, toolbar, timer pill, sheets and the menu bar panel. Content keeps the gold-and-navy art deco surfaces.
- **Ready for the Lite phone app:** the engine, rules, words and art are shared code.

**Build order at a glance**

0. **Before any Swift:** D2 (the move), D3 (backups), and C3 (season rules, due before January 1, 2027).
1. **Grow the contract in Python:** from 6 cases to about 16, plus full snapshots of every page's data.
2. **Swift engine, 5 phases:** foundation, event replay, scoring, page data, commands.
3. **Mac app, 5 phases:** shell and design system, the daily loop, the other pages, Stats and Season, system features.
4. **Shadow run, then switch:** 7 days with zero differences, then the Swift app becomes the writer. Python is frozen and kept as a fallback for one season. A polish phase follows.

**Three rules that make the build fast and low-bug**

1. **Port first, redesign later.** Same data shapes, same SQL, same JSON. Every improvement idea goes on a list until parity.
2. **Every phase has a test oracle.** Python produces the expected answer; Swift must match it exactly.
3. **One phase per session.** Each phase ends with green tests and a commit.

**What you do:** answer the decisions in section 3, install Xcode 27 and two small tools, and run one script when a session asks for it.

## 2. The end state

One app, two faces: a full window in the Dock for planning and review, and a menu bar item for the minute-to-minute work. Both read the same engine, so they never disagree.

### The Dock app (main window)

- **Layout:** a glass sidebar with the 9 pages, the season card, Embers and account level, as today. The page fills the rest. A slim toolbar holds the page title, **Capture** (⌘K), **Start match** (Space) and **Undo** (⌘Z).
- **During a match:** a glass timer pill floats at the bottom of the window. Click it and it grows into the full-window Arena. Close the Arena and it shrinks back into the pill.
- **Dock icon:** a thin gold ring fills as the match runs; sage for a Recall break. Right-click the icon for Start match (one line per Champion), Capture, Log care, and Recall.
- **Closing the window** keeps the app alive in the menu bar. ⌘Q quits both.

### The menu bar item

- **In the menu bar:** the app's crest (the shield and gem from the app icon) with today's daily streak when idle. During a match: the crest and the time left, for example `18:42`. During a Recall break: the crest with a hollow gem and the time left. It is one template image, so macOS tints it (a symbol inside text was dropped). The label uses the menu bar's own ink, so it reads in light and dark mode (November 22, 2026: colors in the label were too faint).
- **Click it:** a panel 340 points wide opens, on the app's own opaque lacquer (not glass: the app's light text was unreadable on light glass). From top to bottom:
  1. **Status:** daily streak, weekly streak, Embers, and this week's wins with a meter. A "Read-only mode" chip before the switch.
  2. **Now:** the match ring with Champion, quest, Back to match and Finish; or the Recall ring with Finish break; or Start match: one row per Champion with this week's wins as pips.
  3. **Up next:** three open quests; tick to complete.
  4. **Vitality:** the care actions as tiles with their CP; the line under them names the tile under the pointer, or shows today's CP. Balance on the right.
  5. **Capture:** one text field; Enter adds the quest.
  6. **Footer:** Open Habit Arena, Settings, Quit.
- **Global shortcut:** opens Capture from any app. Default ⌥⌘K, changeable in Settings. Never ⌃Space: macOS uses it to switch input sources, and you type Vietnamese.

### System features

- **Notifications** (all off by default, one switch each): match time is up, Recall break done, Weekly Checkup open, a new season page to read.
- **Shortcuts app actions:** Start match, Finish match, Log care, Quick capture, Get status. NFC tags open `habitarena://start?champion=ID`.
- **Launch at login:** a switch in Settings.
- **Focus:** Deep Work turns on during a match, through your existing Shortcut.
- **iPhone:** iCloud sync works as today. The phone's events show up within seconds.

### Performance targets

| Moment | Target |
| --- | --- |
| App opens to a usable Today page | under 1 second (SPEC 4k item 10) |
| Play button responds | under 100 ms (SPEC 4k item 10) |
| Menu bar panel opens | under 150 ms |
| One new event applied and on screen | under 50 ms |
| Full replay of 3 years of events | under 1.5 seconds |

## 3. Decisions to lock before building

Sixteen choices shape every later session. Each has a recommendation; mark your call in the last column. A session must not start until every row says Agree or has a changed answer written in.

| # | Decision | Recommendation | Why | Your call |
| --- | --- | --- | --- | --- |
| 1 | Overall path | Shared Swift engine first, then the Mac app (path C) | The phone needs the same engine; Python acts as the answer key |  |
| 2 | When to start | After C3 ships (before January 1, 2027). Phase 1 (Python contract) may start earlier | C3 is on a hard date and lives in Python |  |
| 3 | Minimum macOS | macOS 26 Tahoe; build with Xcode 27 and Swift 6.4 | Liquid Glass APIs need 26; your M4 runs 27 |  |
| 4 | UI framework | SwiftUI; AppKit only for the Dock tile, the global shortcut and the floating Capture panel | SwiftUI gives glass, springs and diffing for free |  |
| 5 | Data store | Same `.jsonl` event files; SQLite rebuilt from them through GRDB 7 (pinned). Not SwiftData | About 210 SQL statements copy over unchanged; SwiftData does not fit a replayed log |  |
| 6 | Words | Keep `locales/en.json` and a small `t()` function. No String Catalog | 1,345 strings move unchanged; the phone and the Codex share them |  |
| 7 | Rules and seasons | Same `config/rules.json` and `content/` files, copied into the app at build time | One source of truth; changing a rule stays a code change with tests |  |
| 8 | App Sandbox | Off. Hardened Runtime on. Signed with your free Apple ID ("Sign to Run Locally" also works) | The app must read the Obsidian vault, iCloud Drive and Application Support paths exactly as Python does |  |
| 9 | Paid Apple Developer account | Not needed for the Mac app. Needed later for the phone app's long-term install and widgets | Saves $99 a year until the phone phase |  |
| 10 | Fonts | Cinzel for titles (identity); SF Pro for body text and numbers, instead of Inter | SF Pro matches the glass controls and reads best on a Mac |  |
| 11 | Icons | SF Symbols for the 73 interface icons; custom art stays custom (crests, flame, Ember gem, 43 project drawings) | Native icons scale and animate; the custom art is the game's identity |  |
| 12 | Xcode project | Generated by XcodeGen from a `project.yml` file | An AI edits a short readable file; the generated project never conflicts |  |
| 13 | Outside packages | App: GRDB and KeyboardShortcuts only. Tests: swift-snapshot-testing. All pinned to exact versions | Few parts to break over 10 years |  |
| 14 | Who writes events during the move | Python only. The Swift app is read-only until the switch | Two writers on `mac.jsonl` could corrupt the log |  |
| 15 | Python after the switch | Frozen at the git tag `python-final`, runnable for one season, then archived | A tested way back if something goes wrong |  |
| 16 | Where the Swift code lives | An `apple/` folder in the same repo | Rules, words, seasons and contract cases stay in one place |  |

## 4. What exists today

About 15,000 lines move or get replaced: 7,255 lines of Python engine in 30 files, a 1,024-line server with 68 endpoints, and 6,791 lines of web interface. Counted on November 21, 2026, at commit `1432593`.

**How each part moves**

- **Port line by line:** same logic, same SQL, same names. The Python file is the spec, and its output is the answer key.
- **Rebuild natively:** same behavior and look, but written the SwiftUI way. The JS file is a reference, not a template.
- **Stays in Python:** developer tools that never ship in the app.
- **Dropped:** things SwiftUI or macOS already does.

| Part | Files today | Lines | What it does | Swift home | How it moves |
| --- | --- | --- | --- | --- | --- |
| Time and rules | `clock.py`, `scoring.py`, `seasons_calc.py`, `guards.py` | 642 | UTC to local, the 04:00 day, ranks, marks, mastery, match length, season keys | `ArenaCore/Time`, `ArenaCore/Rules` | Port line by line |
| Event log and replay | `events.py`, `database.py`, `undo.py` | 1,201 | 33 event types, 27 tables, undo and redo, idempotent rebuild | `ArenaCore/Log`, `ArenaCore/Projection` | Port line by line; SQL copied |
| Scoring timeline | `ledger.py`, `streaks.py`, `vitality.py`, `promotions.py` | 980 | Every LP and CP point, caps, guards, bonuses, streaks, shields | `ArenaCore/Ledger` | Port line by line (highest risk) |
| Planning | `schedule.py`, `health.py`, `deadlines.py`, `tree.py` | 896 | Shifts, bedtime, healthy-week check, deadline pace, Clash, skill trees, quick capture parser | `ArenaCore/Planning` | Port line by line |
| Page data | `queries.py`, `stats.py`, `profile.py`, `seasons.py`, `shop.py`, `codex.py` | 1,979 | The state payload, stats, profiles, recaps, Year Wrapped, unlocks, Embers, Codex numbers | `ArenaCore/ReadModels` | Port line by line |
| Campaign | `content.py` | 369 | Reads sealed seasons, decides what is visible today | `ArenaContent` | Port line by line |
| Storage and sync | `paths.py`, `sync.py`, `backup.py` | 604 | Folder layout (D1), iCloud pull and push, iPhone summary, weekly backups | `ArenaStore` (Mac and iPhone I/O) | Port; file watching rebuilt natively |
| Integrations | `banked.py`, `focus.py`, `trello.py` | 260 | Banked.md export, Deep Work Focus, Trello import | App target, `Integrations/` | Port |
| HTTP server | `server.py` | 1,024 | 68 endpoints that wrap the engine | `ArenaCore/Commands` (one function per POST) and read models (one per GET) | Replaced: no server in the app |
| Terminal launcher | `menubar.py` | 124 | Quick start from the Terminal | Menu bar item | Dropped |
| Dev tools | `curve_check.py`, `contract.py`, `tools/*.py`, `shortcuts/` | about 750 | Curve tuning, contract checks, folder moves, Shortcut recipes | Stay in Python | Stay |
| App shell | `main.js`, `core.js` | 535 | Routing, sidebar, tab title, timers, keyboard, store, `t()` | App scene, `AppModel`, `T` | Rebuild natively |
| Actions | `actions.js` | 736 | 106 user actions (buttons to API calls) | `AppModel` intents | Rebuild natively |
| Overlays | `overlays.js` | 914 | 24 overlay types: start, arena, outcome, victory, recall, capture, forms, checkup, story, reveal, claim | Sheets and full-window overlays | Rebuild natively |
| Pages | `views/*.js` (9 files) | 1,760 | Today, Champions, Deadlines, Schedule, Stats, Season, Rewards, Codex, Settings | One SwiftUI folder per page | Rebuild natively |
| Art | `art.js`, `gem.js`, `projectart.js`, `icons.js` | 466 | Crests, flame, Ember gem, 43 project drawings, 73 icons | `ArenaDesign/Art` | Path data copied; icons become SF Symbols |
| Charts | `charts.js` | 221 | Bars, lines, heatmap | Swift Charts | Rebuild natively |
| Theme | `theme.js`, `campaign.js` | 184 | Season colors from content, contrast fixes, reveal timing | `ArenaDesign/Theme` | Port line by line (math) |
| Motion | `feel.js`, `morph.js` | 222 | Press physics, smooth updates | SwiftUI animations | Dropped (native) |
| Styles | `app.css` | 1,535 | Tokens, layout, 19 sections | Design tokens and view modifiers | Rebuild natively |

**Shared files that move as they are:** `config/rules.json` (29 sections), `locales/en.json` (1,345 strings in 42 sections), `content/` (a manifest, 30 sealed seasons and the world file), the fonts in `static/fonts/` (all OFL), and every `events/*.jsonl` file.

**Tests today:** 163 Python tests in 35 files, plus 6 contract cases. All of them become Swift tests or contract cases (section 10).

**The 33 event types** the replay must handle: champion created and updated; match started, canceled and finished; task created, updated, completed and reopened; main quest set; care action logged; shield granted; busy day marked and removed; tree node created and updated; settings updated; shutdown note saved; wish added, updated, removed and claimed; project funded; deadline created, updated and completed; Clash started and finished; Checkup completed; schedule week set and day set; changelog entry. Plus the 3 undo events: action logged, undone and restored.

## 5. Target architecture

One shared Swift package holds everything that is not a screen. The Mac app and, later, the phone app are thin layers on top. The engine is one actor, so only one piece of code ever writes events.

```
App targets     [ HabitArena (Mac): window, menu bar, Dock, intents ]   [ HabitArenaLite (iPhone, later) ]
                        |  commands in, AppState snapshots out
HabitArenaKit   [ ArenaDesign ]   [ ArenaCore: the engine actor ]   [ ArenaText ]
                [ ArenaContent ]                                    [ ArenaStore ]
                        |  append events; rebuild the cache
Files on disk   [ events/*.jsonl ]  [ rules.json, en.json, content/ ]  [ arena-swift.sqlite ]  [ iCloud HabitArena/ ]
```

The engine builds and tests on Linux, so most engine sessions run without a Mac. `ArenaDesign` uses SwiftUI and builds only on Apple platforms.

### Repo layout

```
habit-arena/
  config/rules.json          shared, unchanged
  locales/en.json            shared, unchanged
  content/                   shared sealed seasons, unchanged
  contract/cases/            shared test cases (6 now, 16 after phase 1)
  core/  server.py  static/  Python app (frozen at the switch)
  apple/
    project.yml              XcodeGen file; generates HabitArena.xcodeproj
    build.sh                 one command: build, test, screenshots, logs
    LATER.md                 ideas parked until after parity
    Art/                     SVGs exported once from the JS drawings
    HabitArenaKit/
      Package.swift
      Sources/ArenaCore/     Time, Rules, Log, Projection, Ledger, Planning, ReadModels, Commands
      Sources/ArenaContent/
      Sources/ArenaText/
      Sources/ArenaStore/
      Sources/ArenaDesign/   SwiftUI (Apple platforms only)
      Tests/ArenaCoreTests/  ported tests and the contract runner
    HabitArena/              the Mac app target
      App/  Store/  Pages/  Overlays/  MenuBar/  Charts/  Integrations/  Resources/
```

### How one click flows

1. A button calls an intent on `AppModel`, the interface's store, which runs on the main actor. The press animation starts at once.
2. The intent sends a `Command` to the `Engine` actor, for example `.finishMatch(outcome: .shipped, note: nil)`.
3. The engine checks the writer lock, builds the events (plus one `action_logged` event for Undo), and appends them to `mac.jsonl`.
4. It applies the new events to SQLite and recomputes the ledger, the same steps as Python's `rebuild_database`.
5. It builds a new `AppState` value and returns it, with victory data when there is a win.
6. The store publishes the new state. SwiftUI redraws only what changed, and numbers animate to their new values.

A change in the iPhone's event file starts at step 4.

### Dependency rules

- `ArenaCore`: Foundation, GRDB and the system zlib only. No SwiftUI, no AppKit, no file paths of its own.
- `ArenaText` and `ArenaContent`: Foundation only.
- `ArenaStore`: `ArenaCore` plus file and iCloud code.
- `ArenaDesign`: SwiftUI and `ArenaText`. Components take plain values (a rank name, a marks count), never engine types, so the phone can reuse them.
- The app target may use everything. No package may depend on the app target.

## 6. Python to Swift: translation rules and traps

Most engine bugs in a port come from a few places where the two languages behave differently with the same-looking code. Each trap below has one rule. Build sessions follow these rules without re-deciding them.

### Type mapping

| Python today | Swift | Note |
| --- | --- | --- |
| `date` (a habit day) | `struct LocalDay: Hashable, Comparable` with year, month, day; text form `YYYY-MM-DD` | Never use `Date` for a day |
| Naive local `datetime` | `struct WallTime: Comparable` (local clock reading, no zone) | Used where Python compares local times (bedtime, History lookups) |
| Aware UTC `datetime` | `Date` | Absolute moments: event timestamps, match start and end |
| `dict` from JSON event data | `enum JSONValue` with typed getters (`int`, `string`, `bool`, `day`) | Event `data` is free-form; never a strict `Codable` struct at the log level |
| `@dataclass` results | `struct ...: Sendable, Equatable, Codable` | `Codable` lets results dump to JSON for golden tests |
| `sqlite3.Row` | GRDB `Row` | Same column names |
| `rules_readonly()` global | `let rules: Rules` passed in | A `Codable` mirror of `rules.json` |
| `os.environ` test switches | `struct EngineEnvironment { clock, timeZone, folders }` | Injected; no globals, no environment reads inside the engine |
| `threading.RLock` around rebuild | `actor Engine` | The actor serializes every write and rebuild |
| `uuid.uuid4()` | `UUID().uuidString.lowercased()` | Swift prints UUIDs in capitals; Python in lowercase |
| `new_id("m")` = prefix + 10 hex | prefix + first 10 characters of a lowercased UUID without hyphens | Same look in the log |

### Traps and rules

| # | Trap | What goes wrong | Rule |
| --- | --- | --- | --- |
| 1 | **The 04:00 day on DST nights** | Python subtracts 4 hours from the local *clock reading*. Swift's `addingTimeInterval(-4 * 3600)` subtracts *real* hours. On the night clocks change, 04:30 can land on the wrong day. | Read local year, month, day, hour from `Calendar` with the user's time zone. If hour < `day_start_hour`, step the day back by one calendar day. Never subtract seconds. |
| 2 | **Weekday numbers** | Python `weekday()` is Monday = 0. Swift `Calendar` weekday is Sunday = 1. | One helper, `LocalDay.pythonWeekday`, used everywhere. |
| 3 | **`round()`** | Python rounds halves to even (`round(2.5) = 2`). Swift `.rounded()` rounds halves away from zero (3). JS `Math.round` rounds halves up. | A helper `pyRound(_:)` that uses `.rounded(.toNearestOrEven)`. Used for every Python `round`. |
| 4 | **`round(x, 1)` for display** | Decimal rounding of binary floats differs at the edges. | The engine returns whole numbers (minutes, points). The interface formats them. The contract checks whole numbers exactly and decimals within 0.05. |
| 5 | **`//` and `%`** | Python floors; Swift truncates toward zero. They differ for negative numbers. | Helpers `floorDiv` and `floorMod`. Every `//` and `%` in Python uses them. |
| 6 | **`int(x)`** | Both truncate toward zero. Safe. | `Int(x)`, but only after checking the value is finite. |
| 7 | **Dictionary order** | Python dicts keep insertion order. Swift dictionaries do not. Lists built by walking a dict come out shuffled. | Wherever Python walks a dict to build output, Swift sorts by the same key or keeps an ordered array. |
| 8 | **Sort ties** | Python's sort is stable; events with equal timestamps keep file order. | Sort events by (time, file name, line number). Never depend on a sort being stable. |
| 9 | **Truthiness** | Python treats `0`, `""`, `[]` and `None` as false. | Port `_truthy`, `_int`, `_size` and `_bool_int` exactly, with tests for each odd input. |
| 10 | **Loose event data** | Shortcuts and old builds send numbers as text, sizes as `"m"`, and missing keys. Python coerces them. | Read through `JSONValue` getters that coerce the same way. A bad field never fails the whole event. |
| 11 | **Timestamps in the log** | Python writes `2026-11-21T23:51:02.123456+00:00` and drops the fraction when it is zero. It also reads `Z` and date-only text. | Swift writes exactly Python's format (6-digit fraction, `+00:00`). The parser accepts all 5 shapes: with or without a fraction, 3 or 6 digits, `Z` or an offset, date only, naive local. |
| 12 | **Broken lines** | A half-synced line must never stop the replay. | Skip lines that fail to parse; record events that fail to apply in `processed_events` with `error:` as Python does. |
| 13 | **gzip in sealed seasons** | Apple's Compression framework reads raw DEFLATE, not gzip, and is missing on Linux. | Use the system `zlib` with gzip window bits (`inflateInit2` with 16 + 15). Works on macOS and Linux. |
| 14 | **Regex in quick capture** | Python `re` and Swift `Regex` differ on `\w`, case folding and anchors. | Port each pattern, then test with Vietnamese text (đ, ơ, ư, tone marks). |
| 15 | **Hard-coded English in Python** | Some labels are built in Python (for example "Master ready: keep your weekly streak"). | Move each one to `locales/en.json` during the port. The engine returns keys and numbers, never sentences. |
| 16 | **Floats from `rules.json`** | Division sizes like 47.52 are floats; `lp // size` floors a float. | Keep them as `Double`; use `floorDiv` on doubles; test every tier boundary. |
| 17 | **Overflow** | Swift stops the app on integer overflow; Python never overflows. | Values here are small, but sums use `Int` (64-bit) only. |
| 18 | **SQLite differences** | Python's `sqlite3` returns `int`, `float` or `str`; booleans are 0 and 1. | Read columns with explicit types. Keep 0 and 1 for booleans, so the SQL stays identical. |
| 19 | **Time zone in tests** | Python reads `HABIT_ARENA_TZ` and `HABIT_ARENA_NOW`. | Tests pass the zone and "now" into `EngineEnvironment`. The real app uses the system zone and the system clock. |

### Style rules for Swift code

- Swift 6 language mode with complete concurrency checking from the first commit.
- Plain names that match the Python names, so a reader can open both files side by side (`computeLedger`, `toLogicalDay`).
- A short comment at the top of each Swift file: "Ported from `core/ledger.py`, commit `1432593`".
- No force unwraps (`!`) in the engine. Fail into a clear error or a safe default, as Python does.
- The engine never imports SwiftUI or AppKit, so it builds and tests on Linux.

## 7. Web UI to SwiftUI

The look and the words stay; the machinery changes. Every page keeps its layout, its text keys and its art. SwiftUI replaces the HTML, the CSS and the hand-built motion code.

### Pages

| Page today | SwiftUI view | Notes |
| --- | --- | --- |
| Sidebar and its footer | `Sidebar` inside `NavigationSplitView` | Season card, Embers, level, match pill and Recall pill move to the sidebar footer |
| Today | `TodayView` | Main quest card, Up next, Champions, and the right column (streaks, Balance, Vitality) |
| Champions and a profile | `ChampionsView`, `ChampionProfileView` | Grid of cards; profile with skill tree, heatmap, history, best rank |
| Deadlines | `DeadlinesView` | Pace bars, capacity check, Busy days strip, Clash |
| Schedule | `ScheduleView` | Week grid, healthy-week check, draft and Save week |
| Stats | `StatsView` | Period picker, 4 numbers, Swift Charts, "Show table" |
| Season | `SeasonView` with 4 tabs | Season, Story, Legends, World; recaps play as full-window stories |
| Rewards | `RewardsView` | Ember hero, Wishlist, World projects |
| Codex | `CodexView` | Chapter list and reader with Previous and Next, as fixed in U1 |
| Settings | A native `Settings` window (⌘,) | Tabs: Work and sleep, Prime hours, Notifications, Integrations, Data, Appearance |

### The 24 overlays

| Overlays today | SwiftUI form |
| --- | --- |
| Start (energy check), outcome, all forms (Champion, quest, deadline, node, busy day, wish), propose change | `.sheet` with a `Form` |
| Arena (running match) | Full-window layer; the timer pill grows into it and shrinks back |
| Victory, claim, built | Full-window celebration, 3 seconds or less, skippable |
| Recall | Sheet, plus the sidebar pill and the menu bar |
| Capture | Floating panel (like Spotlight), also opened by the global shortcut |
| Confirm | `.confirmationDialog` |
| Weekly Checkup | Multi-step sheet |
| Story, reveal, chapter, legend | Full-window story layer with arrow keys |
| Today's actions log (Undo list) | Popover from the toolbar Undo button |
| More (phone tab bar) | Not needed on the Mac |

### Design system (`ArenaDesign`)

- **Colors:** the CSS variables become one `Palette` struct with the same names: `abyss`, `rail`, `lacquer`, `raised`, `well`, `gold`, `goldHi`, `goldLo`, `goldInk`, `hex`, `ivory`, `slate`, `faint`, `sage`, `amber`, `accent2`. Views read it from the environment. Season palettes come from a line-by-line port of `themeVars()`, including `mix`, `contrast` and `readable`.
- **Light seasons:** some campaign seasons are light. The palette sets the window's color scheme to match.
- **Type:** Cinzel 600 for titles (30, 22, 17 pt); SF Pro for body (15, 13.5, 12.5 pt); numbers use `.monospacedDigit()`. Season display faces (Syncopate, Cormorant Garamond, Fraunces, Nunito) load only for the season that uses them.
- **Shapes:** the art deco cut corner becomes `DecoFrame: Shape` with a 12-point step and a 3-point radius, plus a `.decoFrame()` modifier.
- **Components built once, used everywhere:** `DecoFrame`, `Card`, `Meter`, `RankCrest`, `MarksRow`, `StreakFlame`, `EmberGem`, `ChampionDot`, `Chip`, `KeyHint`, `Toast`, `EmptyState`, `SectionHeader`, `NumberText`.
- **Season backgrounds:** the CSS noise textures become small PNG tiles, made once by a script. Light gradients become SwiftUI gradients. Both sit in the window background, under the content, so the glass picks up their color.

### Motion (CSS today to SwiftUI)

| Today | SwiftUI | Name in code |
| --- | --- | --- |
| `--ease: cubic-bezier(.2,.8,.2,1)` | `.timingCurve(0.2, 0.8, 0.2, 1, duration:)` | `Motion.ease(_:)` |
| `--spring: cubic-bezier(.34,1.4,.64,1)` | `.spring(duration: 0.38, bounce: 0.3)` | `Motion.spring` |
| Press: 70 ms down, 380 ms spring back; depth .965 buttons, .985 cards, .975 nav, .88 icons | A `ButtonStyle` that scales by `depth` while pressed: fast ease down, spring up | `PressStyle(depth:)` |
| Gold burst from the press point | Overlay drawn at the pointer location, gold buttons only | `TapBurst` |
| Numbers that count (`.num`) | `.contentTransition(.numericText(value:))` | `NumberText` |
| `morph.js` smooth updates | Native: every row has a stable `id` (event id, Champion id) | (none) |
| Page rise and hairline sweep | `.transition(.opacity.combined(with: .offset(y: 8)))` and an animated gradient line | `PageEnter` |
| Toast slide-up | Glass capsule with `.move(edge: .bottom)` and opacity | `Toast` |
| Victory LP count and mark fill | `PhaseAnimator` and `KeyframeAnimator` | `VictoryView` |
| Pill to Arena | `glassEffectID` with a shared namespace | `TimerPill` |

Reduce motion: when the macOS setting or the app's own setting is on, every `Motion` value becomes an instant change.

### Liquid Glass placement

Apple's rule: glass is for controls that float above content, never for content. One glass layer only; never glass on glass.

| Element | Glass | How |
| --- | --- | --- |
| Sidebar | Yes (system) | Default in `NavigationSplitView`; `.backgroundExtensionEffect()` lets the season art run under it |
| Toolbar buttons | Yes (system) | Start match uses the prominent glass style, tinted gold; the rest stay plain glass |
| Match and Recall pill | Yes | `.glassEffect(.regular.tint(...).interactive(), in: .capsule)` |
| Arena buttons (Finish, Stuck, End) | Yes | One `GlassEffectContainer` around the row |
| Sheets, popovers, menus | Yes (system) | Default on macOS 26 |
| Capture panel, toasts | Yes | Glass background on a single container |
| Menu bar panel | **No** | Opaque lacquer, so the Mac's light or dark mode never changes how it reads |
| Cards, lists, ledger, charts, Codex text, crests | **No** | Opaque art deco surfaces |

Checks before a screen is done: text on glass reaches 4.5:1 contrast; the screen reads well with Reduce Transparency on, and with the macOS 27 glass slider at both ends.

### Art

- **Icons:** each of the 73 interface icons maps to an SF Symbol (a table made in phase 7). Icons with no good match become custom symbols.
- **Crests, flame, Ember gem, 43 project drawings:** a Node script calls the existing JS drawing functions and saves every SVG. Swift reads the path strings with a small `SVGPath` parser, so shapes stay identical. Gradients, glows, the gem shine and the project light fill are rebuilt with SwiftUI gradients and masks.
- **App icon:** made in Apple's Icon Composer from the layers of `static/icon.svg`, so it gets the glass look in the Dock.

### Charts

Swift Charts with the same rules as `charts.js`: thin bars with 4-point rounded tops, 2-point lines with direct labels, the 5-step gold heatmap ramp, a crosshair only under the pointer, and a "Show table" switch.

## 8. Menu bar, Dock, notifications, shortcuts

Each system feature maps to one standard macOS API, so none of them needs a workaround.

| Feature | API | Details |
| --- | --- | --- |
| Menu bar item | `MenuBarExtra` with `.menuBarExtraStyle(.window)` | The label redraws once a second with `TimelineView(.periodic(from:by: 1))` while a match or break runs; otherwise only on change |
| App stays alive without a window | `NSApplicationDelegateAdaptor`; `applicationShouldTerminateAfterLastWindowClosed` returns `false` | ⌘Q quits everything |
| "Show in Dock" switch | `NSApp.setActivationPolicy(.regular or .accessory)` | Off = menu bar only |
| Dock ring | `NSDockTile.contentView` holding a small SwiftUI ring | Redrawn every 5 seconds during a match, not every second |
| Dock menu | `applicationDockMenu(_:)` | Start match per Champion, Capture, Log care, Recall |
| Global shortcut | `KeyboardShortcuts` package | Default ⌥⌘K for Capture; changeable in Settings |
| Capture panel | `NSPanel` (floating, closes on Escape or when you click away) with SwiftUI inside | Opens centered on the active screen |
| Notifications | `UNUserNotificationCenter`, time-based requests | Scheduled at match start for the planned end; canceled when the match ends early. The system delivers them even if the app is busy or the Mac slept. All off by default (SPEC 4k) |
| Shortcuts and Siri | App Intents: `StartMatchIntent`, `FinishMatchIntent`, `LogCareIntent`, `QuickCaptureIntent`, `StatusIntent`; an `AppShortcutsProvider` | Champions appear as an `AppEntity` so Shortcuts can list them |
| Links and NFC | URL scheme `habitarena://` with `.onOpenURL` | `start?champion=ID`, `capture?text=...`, `open?page=today` |
| Launch at login | `SMAppService.mainApp.register()` | The switch in Settings shows the real status |
| Deep Work Focus | `Process` running `/usr/bin/shortcuts run "Habit Arena Focus On"` | Same Shortcut names as `focus.py` |
| Day change, sleep and wake | `NSWorkspace.didWakeNotification` plus a timer set for the next 04:00 local | Refreshes the day, runs the season check once, makes the weekly backup |
| iPhone events | `DispatchSource` file watcher on the iCloud `events` folder | Replaces Python's check on every state request |

### Keyboard (all of today's keys keep working)

| Key | Action | Where it lives |
| --- | --- | --- |
| Space | Start match | Window, when no text field is active |
| 1 to 5 | Start match for Champion 1 to 5 | Window |
| N | Add quest | Window |
| ? | Open the Codex | Window |
| G then T, C, D or S | Go to Today, Champions, Deadlines, Stats | Window |
| ⌘1 to ⌘9, ⌘0 | Go to page 1 to 10 (⌘0: Settings, since the Insider page, November 30, 2026) | View menu (new) |
| ⌘K | Capture | File menu |
| ⌥⌘K | Capture from any app | Global |
| ⌘Z and ⇧⌘Z | Undo or redo today's last action | Edit menu (text fields keep their own undo) |
| ⌘Return | Finish match | Arena |
| 1 to 3 | Low, Medium, High energy | Match found (Enter accepts, Esc declines, Left and Right change the Champion) |
| Left and right arrows, Space | Story pages | Story layer |
| Escape | Close or hide the top layer | Everywhere |

## 9. Data compatibility and the switch-over

The event log never changes format, so either app can read what the other wrote. That one fact makes the switch safe and the way back simple.

### What both apps share

| File | Python today | Swift app | Rule |
| --- | --- | --- | --- |
| `events/*.jsonl` | Reads all, writes `mac.jsonl` | Reads all; writes `mac.jsonl` only after the switch | Byte-compatible lines (trap 11). Round-trip test: Swift writes, Python reads, same numbers |
| `storage.json` (D1) | Finds the folders | Same lookup order, ported from `paths.py` | Works because the app is not sandboxed |
| SQLite database | `data/arena.db` | Its own file, `data/arena-swift.sqlite` | A cache. Each app owns its own file; neither ever opens the other's |
| iCloud `HabitArena/` | Pushes `mac.jsonl`, pulls `iphone.jsonl`, writes `summary.json` | The same, after the switch | `summary.json` has a golden test, so the phone sees no change |
| Backups | Weekly JSON, keep 12 (`backup.py`) | Same, ported | The D3 daily Git copy runs as its own scheduled job, outside both apps, so it survives the switch |

### The writer lock (added to Python in phase 1)

A small file, `events/.writer`, names the one app allowed to write: `{"app": "python", "since": "..."}`. Each app checks it before every write. An app that is not the writer refuses to write and shows "Read-only: the other app is active." This makes two writers impossible, even by mistake.

A new install (added December 1, 2026): when the event folder has no event files and no lock file, the Mac app writes the lock for itself at first launch, so a downloaded copy can log at once. A folder that already has events keeps its writer until `apple/tools/writer.py` changes it.

### Shadow mode (phases 7 to 11)

- The Swift app reads the live event folder. Append-only files make this safe; a half-written last line is skipped, as Python does.
- It builds its own database and shows every page with real data.
- Every button that would write is disabled, with the tip "Shadow mode: Python is the writer."
- A hidden Parity page (and a command-line tool) compares the Swift state with Python's for today and lists every difference.

### Switch-over day (phase 12)

1. Confirm 7 days in a row with zero differences on the Parity page.
2. Make a full backup (D3) and tag the repo `python-final`.
3. Stop the Python server and remove its login item.
4. Write `events/.writer` with `swift`.
5. Open the Swift app. It leaves shadow mode and rebuilds once from all events.
6. Run one match, one care action and one Undo. Check the numbers on the Parity page against a fresh Python read-only run.
7. Use it for a full day. Nothing is deleted at any step of this plan.

### The way back (any time in the first season)

1. Quit the Swift app.
2. Write `events/.writer` with `python`.
3. Start the Python server. It reads the events the Swift app wrote, because the format is the same.

### Database rules

- The Swift schema starts at version `swift-1` and copies Python's 27 tables, so the SQL stays identical.
- Any schema change bumps the version. On a mismatch the app drops the database and rebuilds it from the log, as Python does.
- `season_snapshots` and `year_snapshots` are written outside the log in Python. The port keeps that behavior, and the contract checks they come out the same.

## 10. Testing strategy

Python is the answer key. Every Swift phase is "done" only when its output equals Python's output for the same input. Five layers catch different kinds of bugs.

| Layer | What it checks | Where it runs | When |
| --- | --- | --- | --- |
| 1. Ported unit tests | Each rule in isolation: ranks, marks, streaks, caps, guards, rounding, DST | `swift test` (Linux or Mac) | Written first, in each engine phase |
| 2. Contract cases | Whole event logs scored to the same numbers | `swift test` and `tools/contract.py check` | Every engine phase |
| 3. Golden page data | The full data behind every page, field by field | `swift test` | Phases 5 and 6 |
| 4. Random logs | 1,000 generated event logs scored by both engines | A script on the Mac, about 2 minutes | End of phases 4, 5, 6, and before the switch |
| 5. App checks | Screens, flows, speed | Xcode on the Mac | Phases 7 to 13 |

### Layer 1: the 163 Python tests

Port the tests before the code they test (CLAUDE.md principle 5). The Python test files map to Swift test files by topic: `test_scoring.py` to `ScoringTests.swift`, `test_streaks.py` to `StreakTests.swift`, and so on (appendix, section 14). Add tests for the traps in section 6 that Python never needed: DST nights, weekday numbers, half rounding, negative floor division.

### Layer 2: grow the contract from 6 to 16 cases

The existing 6 cases stay. Add 10 more in phase 1, still in Python:

- [ ] `dst-spring-forward`: matches and care around 02:00 to 04:00 on March 8, 2026
- [ ] `dst-fall-back`: the repeated hour on November 1, 2026, including a match that crosses it
- [ ] `clash-and-recovery`: a Clash, the frozen Champions, the 5-hour limit, the Recovery week at 2x CP and 50% goals
- [ ] `schedule-and-bedtime`: AM, PM, full and off days; the bedtime guard following the day's plan
- [ ] `skill-tree-nodes`: node bonuses, in-progress limits, quests tied to nodes
- [ ] `checkup-and-balanced-week`: the Weekly Checkup events and the Balanced Week bonus
- [ ] `deadline-pace`: pace numbers, capacity check, deadline done
- [ ] `season-transition-full`: bench freeze, retired Champion, snapshots, Season Recap numbers
- [ ] `focus-and-prime`: the daily focus limit and prime-hour hit rate
- [ ] `messy-log`: broken lines, numbers sent as text, old event shapes, unknown event types, duplicate event ids

### Layer 3: golden page data

Extend `core/contract.py` so each case also saves what every read endpoint returns, with words removed: state, stats for each period, shop, schedule, season history, recaps, Year Wrapped, a Champion profile, unlocks, Codex numbers and `summary.json`. Saved as `expected/<endpoint>.json` in each case folder. The Swift read models must produce the same JSON. This also gives the interface ready-made preview data for every screen.

### Layer 4: random logs (differential testing)

A Python script generates realistic random logs: Champions come and go; matches land at odd hours; undo, redo and phone events mix in. Both engines score each log. Any difference prints the smallest log that shows it, which becomes a new contract case.

### Layer 5: app checks

- **Previews:** every screen has SwiftUI previews fed by golden page data: dark, light season, empty state, long names.
- **Snapshot tests:** the 10 pages and 8 key overlays at 1440×900 and 1280×800, in a default season only (no spoilers).
- **UI tests:** 6 flows with XCUITest: start and finish a match, Undo it, Capture a quest, claim a wish, a Recall break, the Weekly Checkup.
- **Speed:** launch time and Play response measured with `XCTApplicationLaunchMetric` and signposts, against the targets in section 2.
- **Accessibility:** VoiceOver labels on every control, full keyboard use, contrast checks, Reduce Motion and Reduce Transparency on.

## 11. Build phases

Fourteen phases in four stages, about 33 build sessions in all. A stage ends at a gate: a test that passes or fails, never a judgment call. Each session updates its row in the tracker.

```
Prepare (Python)    P0 Prerequisites -> P1 Contract to 16 cases
   Gate A: C3 shipped; 16 contract cases and goldens green
Engine (Swift)      P2 Foundation -> P3 Replay -> P4 Scoring -> P5 Page data -> P6 Commands
   Gate B: every golden equal; 1,000 random logs, zero differences
Mac app (shadow)    P7 Shell -> P8 Daily loop -> P9 Pages -> P10 Season -> P11 System
   Gate C: 7 days in a row with zero differences on your data
Switch and after    P12 Shadow and switch -> P13 Polish -> Lite phone app
```

### Tracker

| Phase | Sessions (rough) | Runs where | Status |
| --- | --- | --- | --- |
| P0 Prerequisites | 1, plus your installs | Your Mac | Not started |
| P1 Contract to 16 cases | 2 | Build sandbox | Not started |
| P2 Foundation | 2 | Build sandbox | Not started |
| P3 Replay | 2 | Build sandbox | Not started |
| P4 Scoring | 3 | Build sandbox | Not started |
| P5 Page data | 3 | Build sandbox | Not started |
| P6 Commands | 3 | Build sandbox | Not started |
| P7 Shell and design system | 3 | Sandbox and your Mac | Not started |
| P8 Daily loop | 3 | Sandbox and your Mac | Not started |
| P9 Other pages | 3 | Sandbox and your Mac | Not started |
| P10 Stats, Season, Codex, Checkup | 3 | Sandbox and your Mac | Not started |
| P11 System features | 2 | Sandbox and your Mac | Not started |
| P12 Shadow run and switch | 1, plus 7 days of use | Your Mac | Not started |
| P13 Polish | 2 | Sandbox and your Mac | Not started |

### Phase cards

**P0 Prerequisites.** Goal: a safe base before any Swift exists.

- D2 and D3 are done: code on GitHub, data in Application Support and iCloud, the daily Git copy, weekly backups, and one restore drill.
- C3 has shipped.
- You install Xcode 27 from the App Store, then XcodeGen (`brew install xcodegen`), and sign in to Xcode with your Apple ID.
- The session checks whether Swift 6.4 for Linux installs in the build sandbox. If not, engine tests run on your Mac with `swift test`.
- Exit: `xcodebuild -version` prints 27 on your Mac, and `swift --version` works wherever engine sessions will run.

**P1 Contract to 16 cases (Python only).** Goal: a complete answer key before the first Swift line.

- The 10 new cases from section 10, the golden page data for every case, and `tools/random_logs.py`.
- The writer lock (`events/.writer`) in Python, and a test that Python reads lines in the exact format Swift will write.
- Move hard-coded English out of the Python engine (trap 15), so goldens hold keys and numbers only.
- Exit: `tools/contract.py check` passes all 16 cases with goldens; all Python tests pass.

**P2 Foundation.** Goal: Swift reads everything Python reads.

- Package with 5 targets in Swift 6 mode. `Rules` decodes the real `rules.json`, and a test proves every key is read. `t()` formats `{name}` placeholders exactly like `core.js`.
- `LocalDay`, `WallTime`, `Clock`, `Timestamps`, `JSONValue`, the event log reader and writer, the seal reader, `Paths`.
- Tests first: the local-day tests from `test_revision_engine.py`, DST nights, all 5 timestamp shapes, all 31 sealed files decoded to the same JSON as Python.
- Exit: on a copy of your real log, Swift lists the same events in the same order as Python (a Python dump of event ids to compare).

**P3 Replay.** Goal: the same 27 tables from the same log.

- `Schema.swift` (SQL copied), `Apply.swift` (33 event types with the coercion helpers), voiding for Undo, `Rebuild.swift` with one savepoint per event and error records.
- Tests first: `test_event_rebuilder.py`, the engine parts of `test_undo.py`.
- Exit: for all 16 cases, a dump of every table (ledger tables excluded) equals Python's dump. New tool: `tools/contract.py tables`.

**P4 Scoring.** Goal: every point the same. The highest-risk phase; go slowly.

- `Guards`, `Rank`, `MatchScoring`, `Streaks`, `Schedule` (the ledger needs bedtimes), `History`, `Ledger`, `Vitality`, `Promotions`, season reset.
- Tests first: `test_scoring.py`, `test_streaks.py`, `test_prime_and_guards.py`, `test_vitality_and_balance.py`, `test_schedule.py`, the calculation parts of `test_season_lifecycle.py`.
- Exit: all 16 `expected.json` match; ledger tables equal; 1,000 random logs with zero differences; a 10-year generated log replays and its time is recorded.

**P5 Page data.** Goal: every page's data, field for field.

- `StateBuilder` (from `queries.py`), stats, weekly recap, Checkup, profile, Season Recap, Year Wrapped, unlocks, shop, deadlines, healthy-week check, skill tree, campaign view, Codex numbers, `summary.json`.
- Exit: every golden file equal for all 16 cases.

**P6 Commands.** Goal: every write the same.

- One Swift function per write endpoint, grouped by area; undo grouping; writer lock; the quick capture parser; the season change (runs once, same result if run again); Checkup submit; schedule apply.
- Tests: the `test_api_flow.py` and `test_stage*_e2e.py` flows become command scripts. Both engines run each script from an empty folder; the written events (ids and times aside) and the final state must match. Random command sequences too.
- Exit: all scripts equal. Tag the repo `swift-engine-1`. The engine is complete.

**P7 Shell and design system.** Goal: a real app on your Mac that shows real data, read-only.

- `project.yml`, `build.sh`, the window and menu bar scenes, shadow mode, the file watcher.
- `Palette` and theme math, fonts, tokens, `Motion`, `PressStyle`, `DecoFrame` and the components, the SF Symbol map, the art export and `SVGPath`, the app icon, sidebar, toolbar, timer pill.
- A hidden Gallery page shows every component in 3 seasons (default seasons only in screenshots).
- Exit: the app opens in under 1 second, and the menu bar shows a match you started in Python.

**P8 Daily loop.** Goal: everything you touch every day.

- Today, the start sheet, Arena, outcome, victory, Recall, the Capture panel, quest forms, the Undo popover, toasts.
- Writes are tested in a dev data folder (a copy of the demo contract case) where Swift is the writer. Your real data stays read-only.
- Exit: UI tests pass for start, finish and Undo; Capture; Recall. Screenshots match today's web layout.

**P9 Other pages.** Champions and profiles, Deadlines, Schedule, Rewards (gem, claim, world projects), and the Settings window. Exit: snapshot tests for each page; claim flow UI test passes.

**P10 Stats, Season, Codex, Checkup.** Swift Charts, the Season tabs, recap and Year Wrapped stories, reveal pages, legends, the Codex reader, the Weekly Checkup. Exit: snapshot tests; Checkup UI test passes; no season content appears in any test output.

**P11 System features.** Notifications, App Intents, URL scheme, global shortcut, Dock ring and menu, launch at login, Focus, iCloud push and pull, `summary.json`, backups, Banked.md, Trello. Exit: each feature has a one-line manual check in `apple/CHECKS.md`, all ticked on your Mac; the Shortcuts app lists the 5 actions.

**P12 Shadow run and switch.** The Parity page runs daily for 7 days of normal use. Then the switch-over steps in section 9. Exit: Gate C, then one full day on the Swift app.

**P13 Polish.** A motion pass against the table in section 7, an accessibility pass, the speed targets in section 2, and a review of `apple/LATER.md` with you. Then the Lite phone app plan starts from this same package.

## 12. Risks

The biggest risk is a Swift engine that scores slightly differently from Python without anyone noticing. Most of this plan exists to make that impossible. The other risks are smaller and each has a set response.

| # | Risk | Early sign | Prevention | If it happens |
| --- | --- | --- | --- | --- |
| 1 | Swift scores differently | A contract, golden or random-log difference | Python as the answer key at every phase; 7 clean shadow days before the switch | Find the smallest log that shows it; it becomes a new contract case; fix Swift |
| 2 | Time zone and DST bugs | Differences only near 04:00 or on clock-change nights | Two DST cases; `LocalDay` and `WallTime` types; trap rules 1 and 2 | Same as risk 1 |
| 3 | Two apps write at once | The writer lock refuses a write | The writer lock; Swift is read-only until the switch | Replay is idempotent by event id; duplicates count once. Restore from backup if needed |
| 4 | Losing history | Missing events after a move or a crash | D2 and D3 first; nothing is ever deleted; the log is append-only | Restore from the daily Git copy or a weekly backup (D3 drill) |
| 5 | The rebuild turns into a redesign | New features appear in a port phase | Rule 1 in section 1; ideas go to `apple/LATER.md` | Move the feature to a phase after the switch |
| 6 | Glass hurts reading over season textures | Text on glass below 4.5:1; busy backgrounds behind controls | Glass only on controls; Reduce Transparency and slider checks | Drop the tint, or use the solid style for that control |
| 7 | The build sandbox cannot run Xcode | Sessions stall waiting for app builds | The engine builds and tests on Linux; app builds run from one Mac script | You run `apple/build.sh`, or allow computer use for that session |
| 8 | The Xcode project file gets tangled | Merge errors in `project.pbxproj` | XcodeGen generates it; the generated file is never edited | Delete it and generate again |
| 9 | An outside package breaks or is abandoned | Build errors after an Xcode update | Only 2 app packages, pinned to exact versions | Keep a copy of the pinned source in the repo |
| 10 | Season spoilers leak | Decoded season text in logs, previews or screenshots | Sealed files are read only at run time; previews and snapshots use a fake season | Remove the leaked file; nothing else changes |
| 11 | C3 slips | Swift work starts before C3 ships | Swift phases wait for C3; only phase 1 may run earlier | Pause Swift work until C3 ships |
| 12 | Swift 6 concurrency errors slow the work | Many `Sendable` errors in the interface | One `Engine` actor; the interface on the main actor; only value-type snapshots cross between them | Fix at the boundary, never with `@unchecked Sendable` in the engine |
| 13 | Apple changes Liquid Glass again | Odd glass after a macOS update | System styles and documented modifiers only; no hand-made imitation glass | Usually fixed for free by the system |
| 14 | Full replay gets slow after years of data | Replay over 1.5 seconds | Measure in phase 4 with a 10-year generated log | Apply new events in increments; recompute the ledger from the first changed week only |
| 15 | Too long before anything is useful | Months of engine work with nothing to use | The read-only menu bar timer arrives in phase 7, while Python still writes | Reorder: ship the menu bar earlier |

## 13. How each build session runs

Every session follows the same checklist, so no session re-plans what this doc already decided. This doc is the master copy. `docs/SWIFT_TRANSITION.md` in the repo is a snapshot of it, refreshed at the start of each phase so build sessions can read it offline. Start a session with one line:

```
Build phase N of the Swift transition plan (docs/SWIFT_TRANSITION.md). Follow section 13.
```

### Before writing code

1. Read `CLAUDE.md`, then sections 3, 6 and the phase card in section 11 of this doc.
2. Pull the latest code. Run the Python tests and `tools/contract.py check`. Both must be green before anything changes.
3. Check that the previous phase's exit test is met. If not, finish that first.
4. List the files this phase touches, from the phase card and the appendix (section 14).

### While writing code

5. Port or write the tests first.
6. Port one file at a time. Each Swift file starts with: `Ported from core/<file>.py at commit <hash>`.
7. Run `swift test` after each file. Never leave more than one file failing.
8. No new features. Any idea goes to `apple/LATER.md` with one line on why.
9. No numbers in code (`rules.json`) and no words in code (`locales/en.json`). The same rules as CLAUDE.md.
10. For interface work: build with `apple/build.sh`, then check screenshots at 1440×900 and 1280×800 in a default season only. Check the glass rules (section 7), Reduce Motion and the keyboard.

### Finishing

11. Every check is green: Python tests, contract, `swift test`, and for interface phases the snapshot and UI tests.
12. Update the phase status in section 11 and add a revision note to `DOCUMENTATION.md`.
13. Commit on the working branch with the standard message and co-author lines. One commit per finished step.
14. Report in a few lines: what changed, what you need to run or check (if anything), and the next phase.

### What you do in a session

- **Engine phases (1 to 6):** nothing, unless a decision comes up. These run fully in the build sandbox.
- **Interface phases (7 to 13):** run `apple/build.sh` when asked. It builds the app, runs the app tests, saves screenshots and logs to `apple/build-output/`, and the session reads them from there. Or allow computer use for that session, and the session runs it.

## 14. Appendix: file-by-file map

Every file today has one home in Swift, so no session has to decide where code goes. Paths are relative to `apple/`; `Kit` means `HabitArenaKit/Sources`.

### Engine (Python to Swift)

| Today | Swift file(s) | Phase |
| --- | --- | --- |
| `core/clock.py` | `Kit/ArenaCore/Time/Clock.swift`, `LocalDay.swift`, `WallTime.swift`, `Timestamps.swift` | 2 |
| `core/scoring.py` (rules part) | `Kit/ArenaCore/Rules/Rules.swift` (a `Codable` mirror of `rules.json`) | 2 |
| `core/seasons_calc.py` | `Kit/ArenaCore/Time/SeasonCalendar.swift` | 2 |
| `core/content.py` | `Kit/ArenaContent/Seal.swift`, `Campaign.swift` | 2 |
| `core/codex.py` and `t()` in `core.js` | `Kit/ArenaText/Text.swift`, `Codex.swift` | 2 |
| `core/paths.py` | `Kit/ArenaStore/Paths.swift` | 2 |
| `core/events.py` (log part) | `Kit/ArenaCore/Log/Event.swift`, `JSONValue.swift`, `EventLog.swift`, `Voiding.swift` | 2 |
| `core/database.py` | `Kit/ArenaCore/Projection/Schema.swift` (SQL copied as one string) | 3 |
| `core/events.py` (apply part) | `Kit/ArenaCore/Projection/Apply.swift` (33 event types), `Rebuild.swift` | 3 |
| `core/guards.py` | `Kit/ArenaCore/Ledger/Guards.swift` | 4 |
| `core/scoring.py` (rank, match) | `Kit/ArenaCore/Ledger/Rank.swift`, `MatchScoring.swift` | 4 |
| `core/streaks.py` | `Kit/ArenaCore/Ledger/Streaks.swift` | 4 |
| `core/schedule.py` | `Kit/ArenaCore/Planning/Schedule.swift` | 4 |
| `core/ledger.py` | `Kit/ArenaCore/Ledger/Ledger.swift`, `History.swift` | 4 |
| `core/vitality.py`, `core/promotions.py` | `Kit/ArenaCore/Ledger/Vitality.swift`, `Promotions.swift` | 4 |
| `core/health.py` | `Kit/ArenaCore/Planning/HealthCheck.swift` | 5 |
| `core/deadlines.py` | `Kit/ArenaCore/Planning/Deadlines.swift` | 5 |
| `core/tree.py` | `Kit/ArenaCore/Planning/SkillTree.swift`, `QuickCapture.swift` | 5 |
| `core/queries.py` | `Kit/ArenaCore/ReadModels/AppState.swift`, `StateBuilder.swift` | 5 |
| `core/stats.py` | `Kit/ArenaCore/ReadModels/Stats.swift`, `WeeklyRecap.swift`, `Checkup.swift` | 5 |
| `core/profile.py` | `Kit/ArenaCore/ReadModels/ChampionProfile.swift` | 5 |
| `core/seasons.py` | `Kit/ArenaCore/ReadModels/SeasonRecap.swift`, `YearWrapped.swift`, `Unlocks.swift` | 5 |
| `core/shop.py` | `Kit/ArenaCore/ReadModels/Shop.swift` | 5 |
| `core/sync.py` (summary part) | `Kit/ArenaStore/Summary.swift` | 5 |
| `server.py` (68 endpoints) | `Kit/ArenaCore/Commands/` one file per area: `Matches`, `Tasks`, `Champions`, `Care`, `Deadlines`, `Clash`, `Schedule`, `Settings`, `Shop`, `Checkup`, `Tree`, `Season`, `Undo` | 6 |
| `core/undo.py` | `Kit/ArenaCore/Commands/Undo.swift` | 6 |
| `core/sync.py` (files part), `core/backup.py` | `Kit/ArenaStore/CloudSync.swift`, `Backups.swift` | 11 |
| `core/banked.py`, `core/focus.py`, `core/trello.py` | `HabitArena/Integrations/Banked.swift`, `Focus.swift`, `Trello.swift` | 11 |
| `tests/test_*.py` (35 files) | `HabitArenaKit/Tests/ArenaCoreTests/*Tests.swift`, same topics | 2 to 6 |
| `core/curve_check.py`, `core/contract.py`, `tools/`, `shortcuts/` | Stay in Python | none |

### Interface (web to SwiftUI)

| Today | Swift file(s) | Phase |
| --- | --- | --- |
| `app.css` (tokens) | `Kit/ArenaDesign/Tokens.swift`, `Typography.swift`, `Motion.swift` | 7 |
| `theme.js` | `Kit/ArenaDesign/Theme/Palette.swift`, `ThemeMath.swift` | 7 |
| `components.js` | `Kit/ArenaDesign/Components/*.swift` | 7 |
| `feel.js` | `Kit/ArenaDesign/Components/PressStyle.swift`, `TapBurst.swift` | 7 |
| `icons.js` | `Kit/ArenaDesign/Icons.swift` (SF Symbol names) | 7 |
| `art.js`, `gem.js`, `projectart.js` | `Art/*.svg` (exported once) and `Kit/ArenaDesign/Art/*.swift` | 7 |
| `main.js` | `HabitArena/App/HabitArenaApp.swift`, `RootView.swift`, `Sidebar.swift`, `AppCommands.swift` | 7 |
| `core.js` (store, toast, API) | `HabitArena/Store/AppModel.swift`, `Toasts.swift` | 7 |
| `menubar.py` | `HabitArena/MenuBar/MenuBarLabel.swift`, `MenuPanel.swift` | 7 |
| `views/today.js` and the match overlays | `HabitArena/Pages/Today/`, `HabitArena/Overlays/Match/` | 8 |
| `actions.js` | `HabitArena/Store/AppModel+Intents.swift`, split by area | 8 to 10 |
| `views/champions.js`, `deadlines.js`, `schedule.js`, `rewards.js`, `settings.js` | `HabitArena/Pages/<Page>/` | 9 |
| `views/stats.js`, `charts.js` | `HabitArena/Pages/Stats/`, `HabitArena/Charts/` | 10 |
| `views/season.js`, `campaign.js`, story overlays | `HabitArena/Pages/Season/`, `HabitArena/Overlays/Story/`, `Kit/ArenaContent/RevealSchedule.swift` | 10 |
| `views/codex.js` | `HabitArena/Pages/Codex/` | 10 |
| `morph.js` | Nothing (SwiftUI does this) | none |
| `static/fonts/` | `HabitArena/Resources/Fonts/` | 7 |
| `static/icon.svg` | `HabitArena/Resources/AppIcon.icon` (Icon Composer) | 7 |
