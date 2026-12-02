<p align="center">
  <img src="docs/images/logo.png" width="112" alt="The Habit Arena logo: a gold compass star inside a ring, on a navy app icon">
</p>

<h1 align="center">Habit Arena</h1>

<p align="center">
  <strong>A habit tracker that plays like a ranked game.</strong><br>
  A native Mac app, built in Swift. Local-first: no account, no server, no tracking.
</p>

<p align="center">
  <img alt="macOS 26 or newer" src="https://img.shields.io/badge/macOS-26%2B-1D2A47?logo=apple&logoColor=white">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple%20silicon-M1%20or%20newer-1D2A47">
  <img alt="Swift and SwiftUI" src="https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white">
  <img alt="Local-first data" src="https://img.shields.io/badge/data-local--first-8A6D3B">
  <img alt="Code license: MIT" src="https://img.shields.io/badge/code-MIT-1D2A47">
</p>

<p align="center">
  <a href="#download"><strong>Download</strong></a> ·
  <a href="#one-match-start-to-finish">See a match</a> ·
  <a href="#whats-inside">What's inside</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="DOCUMENTATION.md">Build log</a>
</p>

![The Today page: the Main Quest, the next quests, and each Champion's rank and weekly goal](docs/images/today.jpg)

<sub>Every screenshot here shows the demo data that ships with the repo, not my own log. <code>./build.sh shots</code> draws them.</sub>

## Why I built it

Ranked games are easy to start and hard to stop. One button starts a match. Every match ends with progress I can see. A rank tells me where I stand.

My real goals had none of that. So I built the same loop around them: a master's course, my job, reading, and product skills. I use it every day.

Each skill or project is a **Champion**. Each focus session is a **match**. Wins earn League Points (LP), LP earns ranks, and a bad day never takes points away.

## One match, start to finish

| 1. Match found | 2. The arena |
| :-- | :-- |
| ![Match found: pick a Champion and your energy level](docs/images/match-found.jpg) | ![The arena: a 25-minute focus timer](docs/images/match.jpg) |
| Pick a Champion and your energy: 10, 25 or 50 minutes. | Focus until the ring closes. Ten minutes or more counts as a win. |
| **3. How did it go?** | **4. Victory** |
| ![Three outcomes to choose from: Shipped, Progress and Stuck](docs/images/outcome.png) | ![Victory: the LP and Embers earned, and the Champion's rank](docs/images/victory.jpg) |
| Shipped, Progress or Stuck. All three are honest answers, and none of them loses points. | LP fills the rank. Embers go to rewards you choose. |

## What's inside

### Champions and ranks

| The Champions page | A Champion's profile |
| :-- | :-- |
| ![The Champions page: four Champions, each with a rank crest and a weekly goal](docs/images/champions.jpg) | ![A Champion's profile: rank, weekly goal, skill tree and quests](docs/images/profile.jpg) |

- **A Champion** is a skill or a project. Each one has a weekly goal, a skill tree, quests and its own rank.
- **Ranks** work like a ranked game. LP fills marks, marks fill divisions, and divisions fill ten tiers, from Iron to Challenger.
- **Seasons reset ranks softly,** so a rank stays a fresh goal. **Mastery** counts every focused hour and never drops.
- **Each Champion has a pace:** Light, Standard or Intense. It sets how many hours a week each tier asks for.

![The rank crests for all ten tiers, from Iron to Challenger](docs/images/ranks.jpg)

### Streaks that forgive

- **The weekly streak comes first.** Meeting the week's goal keeps it, so one bad day does not break it.
- **There is a daily streak too,** and earned shields cover a missed day.
- **Busy days** (a long shift, travel, an exam, illness, family) shrink the goals. Streaks stay safe.
- **Undo works for everything logged today.** The log is never edited: an undo is a new event, and the numbers fix themselves.

### Breaks that feel like a place

| Aurora | Koi pond | Desert stars |
| :-: | :-: | :-: |
| ![Aurora: green lights over a still lake](docs/images/break-aurora.jpg) | ![Koi pond: koi and lotus flowers seen from above](docs/images/break-koi.jpg) | ![Desert stars: the Milky Way over dunes](docs/images/break-dunes.jpg) |
| **Campfire** | **First snow** | **Deep blue** |
| ![Campfire: a fire in a dark forest](docs/images/break-hearth.jpg) | ![First snow: a cabin in snowy hills](docs/images/break-snow.jpg) | ![Deep blue: jellyfish in light shafts under the sea](docs/images/break-deep.jpg) |

After a match, the app offers a short break. After a run of matches, it offers a longer one. Each break is a painted, animated scene with a breathing cue and its own sound. There are ten scenes. Some play recorded music, and the rest play music made in code.

### The Sanctum

![The Weeping Sanctum: a painted shrine, with a reading of the user's own patterns](docs/images/sanctum.jpg)

A painted shrine with its own music and waterfall. Pray, and it gives a reading of your own log: what works, your setbacks, and next steps. The app counts the facts, and Apple's on-device model puts them into words. Each line shows the count behind it, and nothing leaves your Mac. Readings need Apple Intelligence turned on.

### Seasons and recaps

| This season | The season recap |
| :-- | :-- |
| ![The Season page: this season, its unlocks and its milestones](docs/images/season.jpg) | ![A season recap card: the season's total focus hours](docs/images/recap.jpg) |

- **Three seasons a year.** Each season has its own look, unlocks and milestones.
- **A recap at the end** tells the season as story cards. A Year Wrapped does the same for the year.
- **A ten-year campaign starts on January 1, 2027:** thirty seasons of story. The story is already in the repo, sealed, and each season opens on its first day.

### Rewards, care and wellbeing

| Rewards | Wellbeing |
| :-- | :-- |
| ![Rewards: Embers to spend on rewards you choose](docs/images/rewards.jpg) | ![A weekly wellbeing check: sleep, load, recovery and mood](docs/images/wellbeing.jpg) |

- **Embers** come with every win. Spend them on real rewards you choose, like a book or new shoes. Spending never changes LP or rank.
- **Vitality:** sleep, exercise, meals with people and rest earn Care Points, with a daily cap. The app shows the balance between work and care.
- **Wellbeing:** a weekly look at sleep, load, recovery and mood, with next steps. It is a mirror, not a diagnosis.

### Plan the week

| Deadlines | Stats |
| :-- | :-- |
| ![Deadlines: a pace line for each deadline, and a capacity check for the week](docs/images/deadlines.jpg) | ![Stats: focus hours, ship rate and balance](docs/images/stats.jpg) |

- **Quests:** one Main Quest for today, a short list after it, and a first physical step for each one.
- **Deadlines** get a pace line and a forecast. "What if I rest?" shows the days you can take off and still make every deadline.
- **A capacity check** warns you when the week asks for too much.
- **Schedule:** shifts, bedtime and prime hours. A match that starts less than an hour before bedtime earns no LP.
- **Weekly checkup:** look back, reflect, plan, commit.
- **Stats** compare you only with your own past.

### Rules you can read

![The Codex: every rule, with live numbers from config/rules.json](docs/images/codex.jpg)

The Codex is the game's rule book, inside the app. Every number in it comes live from `config/rules.json`, so the book always matches the game.

### All over the Mac

<table>
<tr>
<td width="38%"><img src="docs/images/menubar.jpg" alt="The menu bar panel: streaks, start a match, quests, care and capture"></td>
<td>
<ul>
<li><strong>Menu bar panel:</strong> streaks, start a match, quests, care and capture.</li>
<li><strong>The Dock icon</strong> shows the match timer.</li>
<li><strong>Keyboard shortcuts from any app:</strong> capture an idea, or pause and resume a match.</li>
<li><strong>Sound design:</strong> each moment has its own sound, synthesized in code.</li>
</ul>
<img src="docs/images/dock.jpg" alt="Dock icons: the demo app, and the timer counting down a match">
</td>
</tr>
</table>

### On the iPhone

The phone runs small scripts in the free [Scriptable](https://scriptable.app) app. They start and finish matches, log care and mood, capture ideas, and show the timer in widgets. They add to the same event log through iCloud Drive. See [`docs/PHONE.md`](docs/PHONE.md).

## Download

**You need** macOS 26 or newer, on a Mac with Apple silicon (M1 or newer).

1. Download the zip file from the [latest release](https://github.com/WillTran13/habit-arena/releases/latest).
2. Open the zip, and move **Habit Arena** to your Applications folder.
3. Open the app. The first time, macOS blocks it, because Apple has not notarized it.
4. Open **System Settings → Privacy & Security**, and scroll down to **Security**. Click **Open Anyway** next to Habit Arena, and enter your login password. The button stays for about an hour after you try to open the app.
5. Open the app again. From now on, it opens normally.

The app starts empty. Create your first Champion on the **Champions** page, then press **Start match**.

**Where your data lives**

| Folder | What is in it |
| :-- | :-- |
| `~/Library/Application Support/HabitArena` | The event log (the source of truth), the database (a cache) and backups |
| `iCloud Drive/HabitArena` | The files the phone scripts read and write. When iCloud Drive is off, they stay in the folder above. |

To update, replace the app with a newer one. Your data stays. To remove everything, delete the app and the two folders above.

## Build from source

**You need** macOS 26, Xcode 26, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and [Git LFS](https://git-lfs.com). The art and music live in Git LFS, so clone the repo with Git. GitHub's **Download ZIP** button leaves them out.

```bash
brew install xcodegen git-lfs
git lfs install
git clone https://github.com/WillTran13/habit-arena.git
cd habit-arena/apple
./build.sh demo      # build, then open the app on three months of demo data
./build.sh test      # engine tests
./build.sh verify    # every check: engine tests, parity with Python, the app build
./build.sh release   # a Release build in apple/build-output/Release
```

A full clone downloads about 290 MB of art and music, including the raw takes they were made from. To get only the files the app needs (about 120 MB):

```bash
GIT_LFS_SKIP_SMUDGE=1 git clone https://github.com/WillTran13/habit-arena.git
cd habit-arena
git lfs pull --include="apple/Art/BreakPaint/**,apple/Art/StillPool/**"
git lfs pull --include="apple/Sound/Breaks/**,apple/Sound/Sanctum/**"
```

**Python tests** (Python 3.9 or newer, standard library only; they never touch your data):

```bash
python3 -m unittest discover tests     # from the repo root
```

## How it works

```mermaid
flowchart TB
    MAC["Mac app<br/>events/mac.jsonl"] --> REPLAY["Replay<br/>all events in time order"]
    PHONE["iPhone scripts<br/>events/iphone.jsonl"] -->|"iCloud Drive<br/>one writer per file"| REPLAY
    RULES["config/rules.json<br/>every number"] --> REPLAY
    REPLAY --> DB["SQLite<br/>a cache, rebuilt any time"]
    DB --> READ["Read models<br/>one JSON shape per page"]
    READ --> UI["Mac app pages<br/>SwiftUI"]
    READ --> SUM["summary.json<br/>the phone's widgets"]
    WORDS["locales/en.json<br/>every word"] --> UI
    CONTRACT["contract/cases<br/>events in, expected numbers out"] -.->|"Swift and Python must both pass"| REPLAY
```

### Decisions I would defend

These are the choices that shaped the product. Each one has a cost, and I chose it anyway.

| Decision | Why | Cost I accepted |
| :-- | :-- | :-- |
| **A bad day never costs points.** No red, no guilt words. Even a Stuck match earns LP. | A tracker that punishes a bad week gets deleted in that week. | A rank shows effort more than current skill. To keep ranks honest, seasons reset them softly, and Diamond and up lose season LP after 14 idle days (never below Diamond IV, and it comes back at double speed). |
| **The event log is the only truth.** Every action is one line in an append-only file. The database is a cache, rebuilt from the log. | Undo, sync, and re-scoring old data with new rules all become simple. A bug in scoring cannot damage history. | Every read model must be rebuildable. No quick in-place fixes. |
| **Rules are data.** Every number is in `config/rules.json`. Every word is in `locales/en.json`. | I can tune the game without touching code, and the Codex always shows the real numbers. | More indirection when reading the code. |
| **Local first.** No account and no server. Devices share plain files through iCloud Drive, one writer per file. | My habit data is personal. One writer per file means the sync service never has to merge. | No web access from other computers, and sync waits for iCloud. |
| **Two engines, one contract.** Python is the reference. The Swift engine had to give the same numbers on every contract case, and on my real log, before it was allowed to write. | A rewrite is where bugs enter. A number-for-number check turns "looks right" into a test. | The Swift app ran read-only beside Python until it matched. |
| **Backups are tested, not assumed.** Each backup is read back before it counts. An optional nightly job copies the log to a private Git repo, restores every copy into a throwaway folder, and compares the numbers. | A backup that was never restored is a hope. | More moving parts than "it is in iCloud". |

## How I built it

I built this with AI coding agents, and I want to be clear about who did what.

- **My part:** the idea, the product rules, the spec ([`SPEC.md`](SPEC.md)), the scoring and its numbers, the art direction, daily use on my own data, and every decision on what ships.
- **The agents' part:** most of the code, written against that spec. The guides they follow are in the repo: [`CLAUDE.md`](CLAUDE.md), [`AGENTS.md`](AGENTS.md), [`GEMINI.md`](GEMINI.md).
- **Art and music:** made for this project with image and music models that run on my Mac (ComfyUI for the art, ACE-Step 1.5 for the music). I chose, edited and placed every piece. The sound effects are synthesized in code.

What kept the quality up was process, not typing speed:

1. **Spec first.** One document says what to build, in stages, with guardrails ("never take LP away", "never delete history").
2. **Tests first for scoring and streaks.** The rules that decide points are pinned by tests before the code exists.
3. **An answer key for the rewrite.** The Swift engine was checked against Python on every table, on fixed cases and on random command scripts.
4. **A shadow run before the switch.** The new Mac app read my real data without writing it. A preflight check compared every event in my log through both engines before the Mac app was allowed to write.
5. **Research before features.** Ranks, breaks, music and the deadline forecasts each started as a research document in [`docs/`](docs).
6. **A written record.** [`DOCUMENTATION.md`](DOCUMENTATION.md) logs each revision: what changed, why, and how it was tested.

### By the numbers

As of December 1, 2026.

| Part | Size |
| :-- | :-- |
| Mac app (Swift, SwiftUI) | about 25,400 lines |
| Engine and sound (Swift: ArenaCore, ArenaSound) | about 16,700 lines |
| Python reference engine and tools | about 12,300 lines |
| Tests | 361 Python and 197 Swift tests, plus 6 contract cases that both engines must pass |
| Commits | 530 |

### Read more

| Document | What it covers |
| :-- | :-- |
| [`SPEC.md`](SPEC.md) | The build spec: goals, rules, screens, guardrails |
| [`DOCUMENTATION.md`](DOCUMENTATION.md) | The build log, revision by revision |
| [`docs/RANK_REVAMP.md`](docs/RANK_REVAMP.md) | How ranks, seasons and Mastery work, with the math |
| [`docs/BREAK_RESEARCH.md`](docs/BREAK_RESEARCH.md), [`docs/BREAK_THEMES.md`](docs/BREAK_THEMES.md) | Research and design for the ten break scenes and their sound |
| [`docs/SOUND.md`](docs/SOUND.md), [`docs/BREAK_MUSIC_RESEARCH.md`](docs/BREAK_MUSIC_RESEARCH.md) | Sound design rules, and what makes break music good |
| [`docs/STILL_POOL.md`](docs/STILL_POOL.md) | The Sanctum: art, layout and build (its first name was the Still Pool) |
| [`docs/ALGORITHM_RESEARCH.md`](docs/ALGORITHM_RESEARCH.md) | Research on small, honest models for streaks and forecasts |
| [`docs/SWIFT_TRANSITION.md`](docs/SWIFT_TRANSITION.md) | Moving from Python to Swift without risking my data |
| [`docs/DATA_AND_BACKUP.md`](docs/DATA_AND_BACKUP.md), [`docs/RECOVERY.md`](docs/RECOVERY.md) | Where the data lives, how backups work, and how to recover |
| [`contract/README.md`](contract/README.md) | The engine contract |
| [`lore/README.md`](lore/README.md) | The story bible behind the seasons (spoilers) |

## Privacy and security

- **No personal data is in this repo.** The event log, the database and backups are in `.gitignore` and were never committed. The event logs under `contract/` and `apple/tools/cases/` are made up for tests.
- **No account and no analytics.** The app's only network call is the optional Trello import. The Sanctum's readings use Apple's on-device model.
- **Your data stays in your own folders:** `~/Library/Application Support/HabitArena` on the Mac, and `iCloud Drive/HabitArena` for the phone.
- **Backups are checked.** Each backup is read back before it counts. See [`docs/DATA_AND_BACKUP.md`](docs/DATA_AND_BACKUP.md).
- **Sealed is not secret.** Future season content is packed so I do not read it early by accident. Anyone who reads the code can unpack it.
- **Found a security problem?** Please report it privately on this repo's **Security** tab ("Report a vulnerability"), not in a public issue.

## Status

- The Mac app is the app I use every day. It became the writer of my data on November 23, 2026.
- The first version, a Python web app, is retired and kept in [`archive/`](archive/README.md). Its engine stays as the answer key for the tests.
- The phone runs Scriptable scripts. A phone web app is planned: [`docs/PHONE_WEB_APP_PLAN.md`](docs/PHONE_WEB_APP_PLAN.md).

## Where things are

| Path | What |
| :-- | :-- |
| [`SPEC.md`](SPEC.md) | The build spec |
| [`config/rules.json`](config/rules.json) | Every number: points, caps, tiers, timings |
| [`locales/en.json`](locales/en.json) | Every word the app shows |
| `content/` | Season content, sealed until each season opens |
| `lore/` | The story bible behind the seasons (spoilers) |
| `apple/HabitArena` | The Mac app (SwiftUI) |
| `apple/HabitArenaKit` | The engine (ArenaCore), sound (ArenaSound) and a command-line tool |
| `apple/Art`, `apple/Sound` | Art and music, with the scripts that build them (Git LFS) |
| `core/`, `server.py`, `tools/` | The Python reference engine and its tools |
| `phone/` | The iPhone scripts (Scriptable) |
| [`contract/`](contract/README.md) | The engine contract: event logs and the numbers they must give |
| `tests/` | Python tests |
| [`docs/`](docs) | Design documents, research and plans |
| [`archive/`](archive/README.md) | Retired parts: the web app, the Xcode iPhone app |
| [`DOCUMENTATION.md`](DOCUMENTATION.md) | The build log |

## Credits

- **Fonts:** Cinzel, Cormorant Garamond, Fraunces, Nunito and Inter (SIL Open Font License 1.1), and Syncopate (Apache License 2.0), from Fontsource. The licenses are in `apple/HabitArena/Resources/Fonts/` and `archive/web/static/fonts/`.
- **Packages:** [AudioKit](https://github.com/AudioKit/AudioKit) and Tonic (MIT) for sound, and [Vortex](https://github.com/twostraws/Vortex) by Paul Hudson (MIT) for particle effects.
- **Art tools:** the MediaPipe face model (Apache License 2.0), in `apple/Art/data/`.
- **The idea** borrows from Strava (weekly streaks) and League of Legends (matches and ranks). This project is not affiliated with or endorsed by Strava or Riot Games.

## License

The code is under the [MIT License](LICENSE). The art, music, season story, and the Habit Arena name and logo are not: they are © 2026 Will Tran, all rights reserved. See [`ASSETS.md`](ASSETS.md). The fonts and packages keep their own licenses (see Credits).

More of my work: [willatran.com](https://willatran.com)
