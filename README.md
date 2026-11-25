<p align="center">
  <img src="docs/images/logo.png" width="128" alt="The Habit Arena logo: a gold four-point star inside a ring, on a navy app icon">
</p>

# Habit Arena

**A habit tracker that plays like a ranked game.** Each skill I want to grow is a Champion. Each focus session is a match. Wins earn points, points earn ranks, and a missed day never takes anything away.

It runs on my own devices only: a native Mac app in Swift, and an iPhone companion that runs as scripts in the free Scriptable app. The first version's Python engine is still here as the reference engine. No account, no server, no tracking.

![The match screen: a 25-minute focus session for the Deep Learning Champion](docs/images/match.jpg)

| Today | Champions |
| :-- | :-- |
| ![Today page: the Main Quest, quests, Champions, streaks and self-care](docs/images/today.jpg) | ![Champions page: a rank crest and weekly goal for each skill](docs/images/champions.jpg) |

Screenshots show the demo data that ships with the repo, not my own log.

## Why I built it

Ranked games are easy to start and hard to stop. One button starts a match. Every match ends with progress I can see. A rank tells me where I stand.

My real goals had none of that. So I built the same loop around them: a master's course, my job, reading, and product skills. I use it every day.

## What it does

- **Champions and matches.** A Champion is a skill or project. A match is a timed focus session (10, 25 or 50 minutes, picked by energy). A match ends as Shipped, Progress or Stuck. All three are honest answers, and none loses points.
- **Ranks.** League Points (LP) fill marks, marks fill divisions, divisions fill tiers: Bronze, Silver, Gold and up.
- **A weekly streak first.** One bad day does not break it. Meeting the week's goal keeps it. There is a daily streak too, and earned shields cover a missed day.
- **Vitality.** Sleep, exercise, meals and rest earn Care Points, with a daily cap. The app shows the balance between work and care each week.
- **Quests and deadlines.** One Main Quest for today, a short list after it, and a pace line for each deadline.
- **Seasons.** Three seasons a year. Ten years of season story are in the repo as sealed files. Each one opens on its start date.
- **Undo for everything logged today.** The log is never edited. An undo is a new event, and the points fix themselves.
- **Mac extras.** A menu bar item with the timer, a global capture shortcut, sound design, and a break timer.
- **iPhone.** Start and finish matches, log care, and see the timer on the Lock Screen. It syncs through my own iCloud Drive.

| Match found | Season | Menu bar | iPhone |
| :-- | :-- | :-- | :-- |
| ![Match found: accept a match and pick the length](docs/images/match-found.jpg) | ![Season page: the campaign, unlock schedule and milestones](docs/images/season.jpg) | ![Menu bar panel: streaks, start a match, quests, care](docs/images/menubar.jpg) | ![iPhone app: the Today tab](docs/images/iphone-today.jpg) |

## Decisions I would defend

These are the choices that shaped the product. Each one has a cost, and I chose it anyway.

| Decision | Why | Cost I accepted |
| :-- | :-- | :-- |
| **Nothing is ever taken away.** No LP loss, no red, no guilt words. | A tracker that punishes a bad week gets deleted in that week. | Ranks only go up, so a rank shows total effort, not current form. |
| **The event log is the only truth.** Every action is one line in an append-only file. The database is a cache, rebuilt from the log. | Undo, sync, and re-scoring old data with new rules all become simple. A bug in scoring cannot damage history. | Every read model must be rebuildable. No quick in-place fixes. |
| **Rules are data.** Every number is in `config/rules.json`. Every word is in `locales/en.json`. | I can tune the game without touching code, and two apps in two languages can share one rule set. | More indirection when reading the code. |
| **Local first.** No account and no server. Devices share plain files through iCloud Drive, one writer per file. | My habit data is personal. One writer per file means the sync service never has to merge. | No web access from other computers, and sync waits for iCloud. |
| **Two engines, one contract.** Python is the reference. The Swift engine had to give the same numbers on every contract case, and on my real log, before it was allowed to write. | A rewrite is where bugs enter. A number-for-number check turns "looks right" into a test. | The Swift app ran read-only beside Python until it matched. |
| **Backups are tested, not assumed.** Checked snapshots to iCloud (at most one an hour). A nightly job copies the log to a private Git repo, restores every copy into a throwaway folder, and compares the numbers. | A backup that was never restored is a hope. | More moving parts than "it is in iCloud". |

## How it works

```mermaid
flowchart LR
    MAC["Mac<br/>events/mac.jsonl"] <-->|"iCloud Drive<br/>one writer per file"| PHONE["iPhone<br/>events/iphone.jsonl"]
    MAC --> REPLAY["Replay<br/>all events in time order"]
    RULES["config/rules.json<br/>every number"] --> REPLAY
    REPLAY --> DB["SQLite<br/>a cache, rebuilt any time"]
    DB --> READ["Read models<br/>one JSON shape per page"]
    READ --> WEB["Web app (retired)<br/>Python + plain JavaScript"]
    READ --> NATIVE["Mac and iPhone apps<br/>SwiftUI"]
    WORDS["locales/en.json<br/>every word"] --> WEB
    WORDS --> NATIVE
    CONTRACT["contract/cases<br/>events in, expected numbers out"] -.->|"both engines must pass"| REPLAY
```

| Part | Size | Notes |
| :-- | :-- | :-- |
| Python engine and web server | about 10,100 lines | Standard library only. No packages to install. Retired as an app; still the answer key and the home of the tools. |
| Web interface | about 5,600 lines of JavaScript, 1,800 of CSS | No framework and no build step. |
| Swift engine, Mac app, iPhone app | about 29,600 lines | No outside packages. SwiftUI, a small SQLite wrapper. |
| Python tests | 262 | Scoring, streaks, seasons, sync, backups, the nightly check, undo, and end-to-end flows. |
| Swift tests | 89 | Plus parity runs against Python. |
| Contract cases | 6 event logs with expected numbers | Both engines must match on every one. |
| Command scripts | 11 | Each script runs through both engines, and the results must be equal. |

## How I built it

I built this with AI coding agents, and I want to be clear about who did what.

- **My part:** the idea, the product rules, the spec ([`SPEC.md`](SPEC.md)), the scoring and its numbers, the art direction, daily use on my own data, and every decision on what ships.
- **The agents' part:** most of the code, written against that spec. The guides they follow are in the repo: [`CLAUDE.md`](CLAUDE.md), [`AGENTS.md`](AGENTS.md), [`GEMINI.md`](GEMINI.md).

What kept the quality up was process, not typing speed:

1. **Spec first.** One document says what to build, in stages, with guardrails ("never take LP away", "never delete history").
2. **Tests first for scoring and streaks.** The rules that decide points are pinned by tests before the code exists.
3. **An answer key for the rewrite.** The Swift engine was checked against Python on every table, on fixed cases and on random command scripts.
4. **A shadow run before the switch.** The new Mac app read my real data without writing it. A preflight check compared every event in my log through both engines before the Mac app was allowed to write.
5. **A written record.** [`DOCUMENTATION.md`](DOCUMENTATION.md) logs each revision: what changed, why, and how it was tested.

## Run it

**Mac app** (macOS 26 or newer, Xcode, and [XcodeGen](https://github.com/yonaskolb/XcodeGen)):

```bash
git clone https://github.com/WillTran13/habit-arena.git
cd habit-arena/apple
./build.sh test     # engine tests
./build.sh demo     # build, then open the app on three months of demo data
./build.sh verify   # every check: engine tests, parity with Python, the app build
```

**iPhone:** the phone scripts run in [Scriptable](https://scriptable.app) (free). `./build.sh phone` copies them to iCloud Drive. See [`docs/PHONE.md`](docs/PHONE.md).

**Python tests** (Python 3.9 or newer; they never touch your data):

```bash
python3 -m unittest discover tests     # from the repo root
```

## Where things are

| Path | What |
| :-- | :-- |
| [`SPEC.md`](SPEC.md) | The build spec: goals, rules, screens, guardrails |
| [`config/rules.json`](config/rules.json) | Every number: points, caps, tiers, timings |
| [`locales/en.json`](locales/en.json) | Every word the apps show |
| `core/`, `server.py` | The Python engine and its local API: the answer key the Swift engine is tested against |
| `apple/HabitArenaKit` | The Swift engine (ArenaCore) and sound (ArenaSound) |
| `apple/HabitArena` | The Mac app |
| `phone/` | The iPhone scripts (Scriptable) |
| [`archive/`](archive/README.md) | Retired parts: the web app's pages, `run.sh`, `menubar.py`, the Xcode iPhone app |
| [`contract/`](contract/README.md) | The engine contract: event logs and the numbers they must give |
| `tests/` | Python tests |
| [`docs/`](docs) | Data and backup, recovery, iPhone, sound design, the Swift transition plan, algorithm research and its build plan |
| [`DOCUMENTATION.md`](DOCUMENTATION.md) | The build log, revision by revision |

## Privacy and security

- **No personal data is in this repo.** Event logs, the database and backups are in `.gitignore` and were never committed. The event logs under `contract/` and `apple/tools/cases/` are made up for tests.
- **Nothing leaves the device** except files in the user's own iCloud Drive, the optional daily copy of the log to the user's own private Git repo, and the optional Trello import.
- **The Python server is local.** It listens on `127.0.0.1` and answers only requests addressed to `localhost`. A request from another website gets a 403. `python3 server.py --lan` opens it to the local network: use it only on a network you trust.
- **Backups are checked.** Each backup is read back before it counts, and older ones are removed only after that. A nightly job restores the copies and compares the numbers. See [`docs/DATA_AND_BACKUP.md`](docs/DATA_AND_BACKUP.md).
- **Sealed is not secret.** Future season content is packed so I do not read it early by accident. Anyone who reads the code can unpack it.

## Status

- The Swift Mac app is the app I use. It became the writer of my data on November 23, 2026.
- The Python web app is retired and archived (`archive/web`). Its engine stays the answer key for the tests.
- The phone runs Scriptable scripts that add to the same event log through iCloud Drive. The Xcode iPhone app is archived (`archive/iphone-lite`).

## Credits and license

- Fonts: Cinzel, Inter, Cormorant Garamond, Fraunces and Nunito (SIL Open Font License 1.1), Syncopate (Apache License 2.0). Licenses are in `apple/HabitArena/Resources/Fonts/` (the Mac app's set) and `archive/web/static/fonts/` (the web app's set, with Inter).
- The idea borrows from Strava (weekly streaks) and League of Legends (matches and ranks). This project is not affiliated with or endorsed by Strava or Riot Games. All art and sound here are original.
- © 2026 Will Tran. All rights reserved. You are welcome to read the code and run it for yourself. Please ask before you reuse the code or the art.

More of my work: [willatran.com](https://willatran.com)
