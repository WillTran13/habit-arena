# Habit Arena — System Architecture & Complete Build Documentation

> **Project Location:** `/Users/willtran/.gemini/antigravity/scratch/habit-arena`  
> **Theme:** Option C: The Arcane Hextech (Dark Art Deco with Piltover Gold & Hextech Cyan)  
> **Status:** All 10 Build Stages Complete & Verified (62/62 Tests Passing)  
> **Architecture:** Zero-dependency, Local-first, Append-only Event Sourcing + SQLite  

---

## Table of Contents
1. [Project Overview & Philosophy](#1-project-overview--philosophy)
2. [Absolute File Paths](#2-absolute-file-paths)
3. [Full Summary of What Was Built (Stages 1 – 10)](#3-full-summary-of-what-was-built-stages-1--10)
4. [Directory & File Map](#4-directory--file-map)
5. [The Core Mechanics (Scoring, Streaks, Vitality)](#5-the-core-mechanics-scoring-streaks-vitality)
6. [iPhone & iCloud Sync (Section 4n)](#6-iphone--icloud-sync-section-4n)
7. [How to Run the Application](#7-how-to-run-the-application)
8. [Automated Test Suite & Verification](#8-automated-test-suite--verification)

---

## 1. Project Overview & Philosophy

**Habit Arena** turns skills, habits, and coursework into an engaging game inspired by Strava's weekly streak primacy and League of Legends' competitive rank climb, while strictly upholding **anti-discouragement principles**:
- **No LP Loss:** Points never go down. Being honest about getting stuck never breaks your streak.
- **Weekly Streak Primacy:** Missing one busy day does not break your climb; meeting your weekly target keeps your streak intact.
- **Shields System:** Earn 1 shield for every 7 daily wins (up to 3 max) to automatically cover missed days.
- **70/30 Vitality Rule:** Progress requires sustainability. Self-care actions (water, walks, sleep, rest) earn Care Points (CP) to balance focus work.
- **Zero External Dependencies:** Built entirely with Python 3 standard library (`http.server`, `sqlite3`, `json`, `datetime`, `urllib`) on the backend, and vanilla modern HTML5, ES6, and CSS with inline SVGs on the frontend.
- **Local-First & Private:** Source of truth is an append-only JSONL event log in iCloud Drive (`events/<device>.jsonl`). SQLite is rebuilt idempotently from these logs. No accounts, no cloud database, no tracking.

---

## 2. Absolute File Paths

- **Project Root:**
  ```text
  /Users/willtran/.gemini/antigravity/scratch/habit-arena
  ```
- **Quick Launch Script:**
  ```text
  /Users/willtran/.gemini/antigravity/scratch/habit-arena/run.sh
  ```
- **Web Server:**
  ```text
  /Users/willtran/.gemini/antigravity/scratch/habit-arena/server.py
  ```
- **Menu Bar / Terminal Companion:**
  ```text
  /Users/willtran/.gemini/antigravity/scratch/habit-arena/menubar.py
  ```
- **Rule Configurations & Numbers:**
  ```text
  /Users/willtran/.gemini/antigravity/scratch/habit-arena/config/rules.json
  ```
- **UI Copy & Glossaries (No Guilt Words):**
  ```text
  /Users/willtran/.gemini/antigravity/scratch/habit-arena/locales/en.json
  ```
- **Apple Shortcuts Guides & Definitions:**
  ```text
  /Users/willtran/.gemini/antigravity/scratch/habit-arena/shortcuts/README.md
  ```

---

## 3. Full Summary of What Was Built (Stages 1 – 10)

### Stage 1: Core Loop (Events & Database Rebuilder)
- Append-only event sourcing (`core/events.py`). Every action (match started, match finished, quest created, care action logged) is stored as a UUID JSON event in `events/<device>.jsonl`.
- SQLite database schema (`core/database.py`) rebuilt idempotently by reading all event files.
- Laptop sleep-resilient match timer calculating elapsed duration from start and end clock times.
- Outcome selection screen: **Shipped** (win + bonus), **Progress** (win), **Stuck** (win + blocker log).
- Permanent Vitality champion auto-seeded into SQLite.

### Stage 2: Scoring, Ranks, Marks & Streaks
- LP calculation (`core/scoring.py`): Iron (0 LP) to Challenger (5600+ LP).
- 4 diamond marks per division (Wild Rift style).
- Apex tier gate: Master, Grandmaster, and Challenger require $\ge 6$ consecutive weekly streaks.
- Lifetime Champion Mastery levels M1 to M7 based on total focus hours.
- Daily LP cap: max 3 wins per champion per day earn LP (stops grinding).
- Daily 4-hour focus limit guard.
- 04:00 local day boundary and Monday 04:00 week boundary (`core/streaks.py`).
- Automatic shield replenishment (1 shield per 7 daily wins, max 3) and auto-consumption on missed days.

### Stage 3: Home & Style — Option C: The Arcane Hextech
- Arcane Hextech art deco theme (`static/style.css`): dark navy background (`#070A11`), Piltover gold borders (`#C8AA6E`), Hextech cyan glows, and custom SVG rank crests.
- Skill tree hierarchy (`core/tree.py`): branches and nodes with unlock dependencies.
- Strict WIP limit of 1: only 1 quest can be active / In Progress at a time.
- Natural quick capture bar (<kbd>⌘K</kbd>) parsing `#champion`, `!priority`, `@duration`, `^due_date`, and `-> physical_action`.
- Energy check: High, Medium, or Low (suggests 10-minute warm-up matches).
- Daily shutdown note (+5 CP and landing strip prompt for next physical actions).
- 10-day inactivity soft dimming on Champion cards.

### Stage 4: Victory Screen & Animations
- Digital count-up animation for LP gains.
- Rank promotion ascension animation (crest transitions).
- Sequential glowing pulse across the 4 diamond marks.
- Dynamic streak flame scaling: `flame-sm` (1–6d), `flame-md` (7–13d), `flame-lg` (14–27d), `flame-blaze` (28d+).
- Web Audio synthesizer generating calm art deco harmonic chimes (toggleable, off by default).
- Automatic export of `shipped` matches to `Banked.md` in the user's Obsidian vault under `data`, `school`, `social`, or `life`.

### Stage 5: Vitality & Balance (Section 4i)
- 70/30 pursuit vs self-care balance meter (`core/vitality.py`).
- 60 CP daily cap with 6 care actions (+2 to +20 CP each).
- Balanced Week bonus: +20 LP for each Champion that met its goal when weekly CP share is $\ge 25\%$.
- 2-week overload detection (*"Heavy two weeks. Plan a rest day?"*) when CP share stays $< 15\%$, offering a 1-tap rest day that grants a free shield and +10 CP.

### Stage 6: Stats & Weekly Checkup (Sections 4l & 4p)
- Level 1 Stats page (`core/stats.py`): 12-week SVG focus bars, 28-day calendar heatmap, 24-hour time-of-day distribution, and top Stuck blocker patterns.
- 7 Play Style classifications: *The Marathoner*, *The Balanced Monk*, *The Early Riser*, *The Night Owl*, *The Specialist*, *The Explorer*, *The Sprinter*.
- 4-step Weekly Checkup wizard (*Look $\to$ Reflect $\to$ Plan $\to$ Commit*) available Sunday 16:00 to Monday 23:59. Awards +10 CP outside daily cap and pins the commitment card to the Home screen.

### Stage 7: Deadlines & Real Life (Section 4q)
- Pace line calculator (`core/deadlines.py`): backwards planning with 1 buffer day and weekly pace recommendations.
- Busy days scaling: automatically reduces required weekly wins via $\lceil \text{goal} \times \text{free\_days} / 7 \rceil$.
- Sustainable capacity warning if total planned weekly matches exceed 10.
- Clash crunch mode: 14-day maximum deadline sprint. Benches/freezes other champions, expands daily focus limit to 5 hours, and awards a Clash Victory badge + 50 LP bonus.
- 7-day Recovery week following Clash: 2x Care Points and 50% weekly goal reduction.

### Stage 8: Seasons Lifecycle & Unlocks (Sections 4f, 4l, 4o)
- 3 seasons per calendar year (Dawn: Jan–Apr, Zenith: May–Aug, Dusk: Sep–Dec).
- Automatic season change check on launch at 04:00 boundary dates.
- Activity-based resets: Active Champions retain 60% LP (capped at Emerald IV); Light Champions retain 30%; Inactive Champions reset to 0 LP.
- Placement matches: first 5 wins after reset earn 2x match LP.
- Frozen historical snapshots saved to `season_snapshots` and `year_snapshots`.
- 8-card Season Recap story viewer and 12-card Year Wrapped story viewer.
- Cosmetic unlocks schedule: Dawn, Zenith, and Dusk themes; milestone crest gems at 10, 25, 50, 100, 250, and 500 lifetime focus hours.

### Stage 9: Codex & Polish (Sections 4g & 4h)
- 11-chapter interactive Codex viewer (<kbd>?</kbd>) dynamically reading values from `config/rules.json`.
- Automatic weekly JSON backup engine (`core/backup.py`) maintaining a strict 12-backup rotation.
- Settings screen for shift schedule (Morning vs Evening prime hours), bedtime cutoff, Obsidian vault folder, and sound FX.
- NFC desk tag URL scheme handler (`habitarena://start?champion=ID`).

### Stage 10: iPhone & iCloud Sync (Section 4n)
- Conflict-free multi-device synchronization engine (`core/sync.py`). Mac writes to `mac.jsonl`, iPhone writes to `iphone.jsonl`.
- Read-only `summary.json` exporter written to iCloud Drive after every rebuild for iOS consumption.
- Complete specifications and generators for the 4 official Apple Shortcuts (*Start Match*, *Finish Match*, *Log Care*, *Quick Capture*).
- Interactive iPhone Companion Simulator in the web UI featuring:
  - **Dynamic Island / Live Activity** running match timer.
  - **Lock Screen Small Widget** (weekly streak flame).
  - **Lock Screen Medium Widget** (Today's Main Quest with 1-tap start).
  - **Read-Only Ranks View** and raw `summary.json` live inspector.
- Trello Integration helper (`core/trello.py`) to import cards from Trello "In Progress" lists as quests.
- PWA manifest (`static/manifest.json`), custom SVG icon (`static/icon.svg`), and iOS safe-area styling.

### Extra macOS Polish & Curve Verification
- **macOS Focus Mode Integration (`core/focus.py`):** Suppresses notifications during matches via Apple Shortcuts CLI or system notifications.
- **Section 4m Curve Check (`core/curve_check.py`):** Verifies the 17-week season LP curve against all bonus sources.
- **Menu Bar Quick Launch (`menubar.py`):** Standalone terminal/menu bar companion to track streaks and trigger matches without opening a browser.

---

## 4. Directory & File Map

```text
/Users/willtran/.gemini/antigravity/scratch/habit-arena/
├── config/
│   └── rules.json              # All numeric rules, LP curves, caps, and season dates
├── locales/
│   └── en.json                 # UI strings, glossaries, tooltips (strict neutral copy)
├── core/
│   ├── backup.py               # 12-backup automatic rotation engine
│   ├── banked.py               # Obsidian vault Banked.md export engine
│   ├── codex.py                # 11 Codex chapters with live data binding
│   ├── curve_check.py          # Section 4m 17-week season curve simulator
│   ├── database.py             # SQLite schema and tables initialization
│   ├── deadlines.py            # Pace lines, busy days, Clash crunch mode, recovery
│   ├── events.py               # JSONL event append engine & idempotent rebuilder
│   ├── focus.py                # macOS Focus mode integration
│   ├── guards.py               # Prime hours and 10-day inactivity checks
│   ├── promotions.py           # Rank promotion and diamond mark progression checks
│   ├── queries.py              # Central application state aggregator
│   ├── scoring.py              # Match LP scoring, ranks, marks, and mastery logic
│   ├── seasons.py              # Season lifecycle, resets, recaps, and unlocks
│   ├── stats.py                # Stats metrics, play style labels, weekly checkup
│   ├── streaks.py              # Logical day (04:00) & week boundaries, shields
│   ├── sync.py                 # iCloud Drive multi-device sync & summary exporter
│   ├── tree.py                 # Skill trees, WIP limit 1, quick capture parser
│   ├── trello.py               # Trello In Progress card importer
│   └── vitality.py             # 70/30 balance meter, 60 CP cap, overload card
├── events/
│   ├── .gitkeep
│   ├── mac.jsonl               # Mac device event log (source of truth)
│   ├── iphone.jsonl            # iPhone device event log (populated by shortcuts)
│   └── summary.json            # Read-only summary exported for iOS companion
├── shortcuts/
│   ├── README.md               # Apple Shortcuts setup recipes and Siri triggers
│   └── generate_shortcuts.py   # Shortcut definitions and simulation engine
├── static/
│   ├── app.js                  # Vanilla ES6 application controller
│   ├── icon.svg                # Original Arcane Hextech SVG app icon
│   ├── index.html              # Modern semantic HTML5 single-page application
│   ├── manifest.json           # Web app manifest for iOS Add to Home Screen
│   └── style.css               # Option C Arcane Hextech dark art deco design system
├── tests/
│   ├── test_api_server.py
│   ├── test_backup_and_settings.py
│   ├── test_deadlines_clash.py
│   ├── test_event_rebuilder.py
│   ├── test_focus_and_curve_check.py
│   ├── test_prime_and_guards.py
│   ├── test_scoring.py
│   ├── test_season_lifecycle.py
│   ├── test_seasons.py
│   ├── test_shortcuts_and_trello.py
│   ├── test_skill_tree.py
│   ├── test_stage3_e2e.py
│   ├── test_stage4_e2e.py
│   ├── test_stage5_e2e.py
│   ├── test_stage6_e2e.py
│   ├── test_stage7_e2e.py
│   ├── test_stage8_e2e.py
│   ├── test_stage10_e2e.py
│   ├── test_stats_and_checkup.py
│   ├── test_streaks.py
│   ├── test_sync_engine.py
│   ├── test_victory_and_banked.py
│   └── test_vitality_and_balance.py
├── menubar.py                  # Standalone Menu Bar / Terminal Quick-Launch
├── run.sh                      # Test and launch script
├── server.py                   # Python 3 standard library HTTP REST server
├── DOCUMENTATION.md            # Complete architecture & build guide (this file)
└── README.md                   # Repository overview
```

---

## 5. The Core Mechanics (Scoring, Streaks, Vitality)

### Point Values Table (`config/rules.json`)
| Source | Value | Rule / Condition |
| :--- | :--- | :--- |
| **Win: Progress** | +20 LP | Completed match reached planned length ($\ge 10$m) |
| **Win: Shipped** | +35 LP | Match completed work/node, exports to `Banked.md` |
| **Win: Stuck** | +10 LP | Counted as a win for streaks; adds note to blocker log |
| **First Win of Day** | +5 LP | Per Champion, awarded once per logical day |
| **Weekly Goal Met** | +30 LP | Champion met or exceeded its weekly matches target |
| **Balanced Week** | +20 LP | Awarded to Champions meeting goal when weekly CP $\ge 25\%$ |
| **Tree Node Done** | +40 LP | Awarded once per conquered skill tree node |
| **Clash Victory** | +50 LP | Delivered milestone on time during Clash crunch mode |
| **Placements** | 2x LP | First 5 wins following any season reset |
| **Recall Break** | +2 CP | 5-minute break following a match |
| **Good Sleep** | +15 CP | Sleep within designated sleep window |
| **Workout / Run** | +20 CP | Physical exercise |
| **Walk / Outside** | +10 CP | Movement or eating meal outside |
| **Planned Rest Day**| +10 CP | Recovery rest day (grants free shield) |
| **Weekly Checkup** | +10 CP | Completed weekly review (outside daily 60 CP cap) |

### Logical Boundaries
- **Day Boundary:** 04:00 local time. Hours from 00:00 to 03:59 belong to the previous day.
- **Week Boundary:** Monday 04:00 local time.
- **Weekly Streak:** The primary streak. Increments every week the Champion's goal is met.
- **Daily Streak:** Secondary streak. Covered by shields when a day has zero wins.

---

## 6. iPhone & iCloud Sync (Section 4n)

### Two-Way Event Sourcing Workflow
1. **At the Desk (Mac):**
   - Work is logged into `events/mac.jsonl`.
   - SQLite updates idempotently and exports `events/summary.json`.
2. **Away from Desk (iPhone):**
   - The user runs one of the 4 Apple Shortcuts.
   - The shortcut appends a JSON line to `iCloud Drive/HabitArena/events/iphone.jsonl`.
   - The shortcut starts a 25-minute iOS timer or logs self-care.
3. **Reconciliation:**
   - When the Mac app launches or syncs (`/api/sync/pull`), it reads `iphone.jsonl`, applies new events to SQLite, updates streaks/LP, and exports fresh `summary.json`.

---

## 7. How to Run the Application

### Option A: Complete Web App (Recommended)
Open a terminal and run:
```bash
cd /Users/willtran/.gemini/antigravity/scratch/habit-arena
./run.sh
```
This script runs the automated test suite, verifies database state, and launches the server at **`http://localhost:8080`**.

### Option B: Python Server Directly
```bash
cd /Users/willtran/.gemini/antigravity/scratch/habit-arena
python3 server.py 8080
```

### Option C: Menu Bar / Terminal Quick Launch
```bash
cd /Users/willtran/.gemini/antigravity/scratch/habit-arena
python3 menubar.py
```
Provides an interactive status bar showing live streak flame, active clash status, and lets you trigger matches or log self-care with a single keypress.

---

## 8. Automated Test Suite & Verification

The project includes 22 test files covering every mathematical formula, boundary check, and end-to-end integration flow:

```bash
cd /Users/willtran/.gemini/antigravity/scratch/habit-arena
python3 -m unittest discover tests
```

**Output:**
```text
Ran 62 tests in 0.773s

OK
```

All 62 tests pass with zero external dependencies.
