# Algorithm build plan

November 23, 2026. This plan turns the research in `docs/ALGORITHM_RESEARCH.md` into code. For each algorithm it says what you will see, the exact math, which files change, which events and rules it needs, how it is tested, and when it is done.

## In one minute

- **Build in four stages:** F (foundations, about 3 evenings), A (7 quick wins, about 15 evenings), B (7 medium projects, about 21 evenings), and C (8 later projects, after about 6 months of data).
- **Two kinds of work.**
  - Rule changes move LP, streaks or tables: streak repair, match corrections and the rested bonus. They go into the Python engine first (the answer key), then the Swift engine. The contract cases prove both engines agree.
  - Read-only analytics only show, suggest or forecast. They live in one new Swift folder, `ArenaCore/Analytics/`, with Swift tests. A small Python reference tool makes their test numbers.
- **Nothing here takes LP away, sends an alert you did not turn on, or adds random rewards** (SPEC 4k).
- **Section 0 has 7 decisions for you.** SPEC 4k says to ask before adding anything not in SPEC, and your answers are that approval. Stage F can start before you answer, because it adds nothing you can see.

## Contents

0. [Decisions for Will](#0-decisions-for-will)
1. [The pattern every algorithm follows](#1-the-pattern-every-algorithm-follows)
2. [Stage F: foundations](#2-stage-f-foundations)
3. [Stage A: quick wins](#3-stage-a-quick-wins)
4. [Stage B: medium projects](#4-stage-b-medium-projects)
5. [Stage C: later, with more data](#5-stage-c-later-with-more-data)
6. [Order, dependencies and time](#6-order-dependencies-and-time)
7. [Not building, and why](#7-not-building-and-why)
8. [File map](#8-file-map)

---

## 0. Decisions for Will

| # | Question | Recommendation | Why |
|---|---|---|---|
| D1 | **Streak repair.** After a missed day with no Shield left, may 2 wins on the next day keep the daily streak? At most 2 repairs in any 30 days. | Yes | Research idea 3: a repair option lowers the harm of a broken streak. Shields still come first, so nothing you have today changes. |
| D2 | **Rested bonus.** After rest days, your first wins get +50% LP (at most 3 wins in a row). | Yes, but build it in Stage B, and only if the season curve check still passes | It adds LP and never removes any, but it changes the season curve. |
| D3 | **Goal proposals.** In the Monday checkup, the app proposes a new weekly goal for each Champion. You accept, edit or keep. It never changes a goal by itself. | Yes | Your choice stays yours (self-determination theory: autonomy). |
| D4 | **Work shifts in the load model.** Count shift hours at half weight beside your matches. | Yes, at 0.25 to start | Your shifts tire you, so the model should see them. At 0.5, an 8-hour shift outweighs two matches, so start lower and tune after a month. |
| D5 | **Where the analytics code lives.** Read-only analytics go only in the Swift engine, with Swift tests and a Python reference tool for their test numbers. Rule changes go into Python first. | Yes | SPEC 4t item 8: the Python app gets no new features, and Python stays the answer key for scoring. |
| D6 | **Reminders.** Plan cues and forecasts never send notifications unless you turn them on (one switch in Settings, off by default). | Yes | SPEC 4k: no alert you did not turn on. |
| D7 | **Learned prime hours.** The app shows your learned best hours. They replace the fixed prime hours only when you turn that on. | Yes | Otherwise the meaning of "prime-time hit rate" would change without your say. |

---

## 1. The pattern every algorithm follows

### 1.1 Two kinds of work

| Kind | Examples | Code | Proof that it is right |
|---|---|---|---|
| **Rule change**: moves LP, streaks or tables | A1 match correction, A2 streak repair, B3 rested bonus | Python `core/` first (tests first, as CLAUDE.md asks for scoring and streaks), then the Swift port | `contract/cases` updated with `python3 tools/contract.py update`, Swift passes them, `./build.sh parity` is clean |
| **Read-only analytics**: shows, suggests, forecasts | Weekly-goal chance, habit meter, load, records, prime hours, deadline dates | Swift `ArenaCore/Analytics/` only | Swift tests with fixtures made by `tools/analytics_reference.py`, a second, separate implementation of the math |

### 1.2 How data flows

```
events/*.jsonl ─► projection (tables) ─► ledger ─► Engine.state()        (as today)
                                                └► Engine.analytics()   (new)
AppModel.state, AppModel.analytics ─► views (Today, menu bar, profile, checkup, Stats, Deadlines)
```

- **`AnalyticsInput`** (new, `Analytics/Input.swift`) is built once per call from SQLite. It holds one row per logical day (04:00 boundary) with:
  - matches: count, minutes, wins, shipped, energy, warm-up, start time, Champion, deadline;
  - care actions; the day type from `schedule_days` (no entry means Off); busy days;
  - moods, and pauses from `match_pauses`.

  It also holds per-week rows from `weeks` (goal, wins, met, frozen), plus deadlines and tasks.
- **Every analytic is a pure function:** `(AnalyticsInput, Rules, now) -> JSON`. It reads no clock inside, and its only randomness is a seeded generator (1.4).
- **`Engine.analytics()`** runs them all and returns one JSON object. `AppModel` loads it next to the state after each command, and views read `model.analytics["weekly_chance"]` the way they read `model.state` today.
- **Parity:** `Engine.parityReads()` gets an `analytics` entry. `apple/tools/parity.py` lists `reads.analytics` in `SWIFT_ONLY`, the same way `tables.moods` is listed today.

### 1.3 Numbers that must match everywhere

- **Rounding.** Every decimal output goes through `floor(x × 1000 + 0.5) / 1000`, in both languages. Do not use Python's `round()` (it rounds halves to even) or Swift's `.rounded()` (it rounds halves away from zero): they disagree on exact halves.
- **Quantiles.** One method everywhere: linear interpolation between sorted values (the common "type 7").
- **Random numbers.** Use SplitMix64, a tiny generator that is easy to copy exactly into two languages.
  - The seed is the 64-bit FNV-1a hash of a text key, for example `"deadline|<id>|2026-11-23"`.
  - A uniform number is `(next() >> 11) × 2^−53`.
- **No log-gamma.** Probabilities use multiplication recurrences instead (A3).

### 1.4 Where numbers, words and rules go

- **Numbers:** a new `analytics` block in `config/rules.json`, with one sub-block per algorithm. Every default below goes there.
- **Words:** `locales/en.json`, under `analytics.*`, written to SPEC 4r (plain, calm, no guilt). `apple/tools/keycheck.py` must pass.
- **Codex:** a new chapter `forecasts-and-habits`. Rule changes also update `streaks-shields` (A2), `lp-scoring` (B3), `matches-breaks` (B6), `deadlines-busy-clash` (B5), `weekly-checkup` (A5, B2) and `wellbeing` (B1).
- **SPEC:** a new section "4u. Analytics and forecasts", one paragraph per approved item.

### 1.5 Done means (every item)

1. The SPEC 4u paragraph is written and approved.
2. The tests are written first:
   - rule changes: Python tests in `tests/`;
   - analytics: Swift tests in `HabitArenaKit/Tests/ArenaCoreTests/AnalyticsTests.swift`, with fixtures.
3. The code is written:
   - rule changes: Python, then `python3 tools/contract.py update` (read the diff), then the Swift port;
   - analytics: Swift only.
4. `./build.sh test`, `./build.sh parity` (contract cases and your real log) and `./build.sh shots` all pass. Every new card gets a picture.
5. Numbers are in rules.json, words are in the locale file, and the Codex chapter is updated.
6. DOCUMENTATION.md and apple/STATUS.md each get a line. Make one commit per working step.

---

## 2. Stage F: foundations

About 3 evenings. Nothing you can see changes. Everything after this stage builds on it.

| Step | What | Files |
|---|---|---|
| F1 | Shared helpers: rounding (1.3), SplitMix64, FNV-1a, median, MAD (median absolute deviation, a spread that ignores outliers), type-7 quantile, exponential smoothing | `Analytics/Common.swift`; tests in `AnalyticsTests.swift` |
| F2 | The Python reference tool. The same helpers in plain Python, plus a `--fixtures` mode that runs each analytic on the contract cases and writes the expected numbers as JSON | `tools/analytics_reference.py`; output in `apple/HabitArenaKit/Tests/ArenaCoreTests/Fixtures/analytics/` |
| F3 | `AnalyticsInput` builder. Test: on `contract/cases/demo-three-months`, the daily rows add up to the same match count, minutes and wins as the state | `Analytics/Input.swift` |
| F4 | `Engine.analytics()` returning `{"version": 1}`, `AppModel.analytics` loaded with the state, the `parityReads` entry, `reads.analytics` in parity's `SWIFT_ONLY`, an empty `analytics` block in rules.json, and a stub Codex chapter | `Analytics/Analytics.swift`, `Projection/Engine.swift`, `ReadModels/State.swift`, `HabitArena/App/AppModel.swift`, `apple/tools/parity.py`, `config/rules.json`, `locales/en.json` |

**Done when:** every contract case returns `{"version": 1}`, parity passes, and the Swift helper tests match the Python fixtures to 3 decimals.

---

## 3. Stage A: quick wins

### A1. Data-quality guard (research idea 25), a rule change

**What you see**
- When a match runs far past its plan, a calm note appears on Today and in the menu bar match card: "Still on it? This match passed its time by 1 h 10 min." It has two buttons: *Finish at the planned end* and *Keep going*.
- In Stats, a short *Data check* list shows past matches that look wrong, each with a *Fix* button.

**Math**
- **Live check** (the match that is running now): over = elapsed − planned. Flag it when over > max(`forgotten_after_minutes`, planned).
- **History checks** (each finished match):
  1. The duration is over `max_match_minutes`.
  2. The match crosses 04:00 (the day line) or the bedtime cutoff.
  3. The robust z-score z = 0.6745 × (minutes − median) / MAD is above 3.5. It is worked out per Champion, only when the Champion has at least `min_matches` matches, and it is skipped when MAD = 0.
  4. Two matches overlap.

**The fix**
- A new event, `match_corrected` {match_id, end_time, reason}. The projection sets the new end and duration and keeps the outcome. The new duration is never below `match.min_win_minutes`, so a win stays a win (SPEC 4k: never take LP away). The original event stays in the log.
- *Finish at the planned end* calls `/api/matches/finish` with an optional `end_time`, between start + `min_win_minutes` and now. The `match_finished` event already carries `end_time`.

**Files**
- Python first: `core/events.py` (`_apply_event` handles `match_corrected`); tests in `tests/test_event_rebuilder.py`; a new contract case `contract/cases/data-fixes`.
- Swift: `Projection/Apply.swift`, `Commands/Commands.swift` (`/api/matches/correct`, and `end_time` on finish), `Analytics/Quality.swift`.
- UI: `Pages/TodayView.swift` (`TodayNotices`), `MenuBar/MenuBar.swift` (match card), `Pages/StatsView.swift` (*Data check*).
- Rules: `analytics.quality` = {forgotten_after_minutes: 30, max_match_minutes: 180, robust_z: 3.5, min_matches: 10}.

**Done when:** the `data-fixes` case passes in both engines, and the shot `notice-forgotten-match` shows the note.

### A2. Streak repair and "never miss twice" (ideas 3 and 5), a rule change, needs D1

**What you see**
- After a missed day with no Shield left: "Repair today: 2 wins keep your 12-day streak." It appears as a gold chip in the menu bar header and on the Today streak card. It is never red, and it never sends a notification.
- Settings > Streak display: *Full*, *Weekly only*, *Hidden*.

**Math.** Repair goes into the existing day-by-day walk in `compute_daily_streaks` (`core/streaks.py`). Busy days and Shields keep their place in front, so nothing that works today changes.

```
for each day from the first win to today:
    if a miss is pending (yesterday):
        if this day has >= repair_wins wins and repairs in the last 30 days < max_repairs:
            the missed day counts as a streak day (repaired); repairs += 1
        elif this day is today and still open:
            state = "repair_today"          # the streak waits; nothing breaks yet
        else:
            streak = 0                       # never miss twice, or no repair
    then the existing rules for this day:
        win day -> streak += 1 (Shields earned as now)
        busy day -> keeps the streak (as now)
        today without a win -> still open (as now)
        missed day, Shield left -> use it (as now)
        missed day, no Shield -> mark it pending (new; before, the streak broke here)
```

- **New result fields:** `repair_needed_today`, `repairs_used_30d`, `repairs_left`. They go into `state.daily_streak`.
- **The anxiety guard:** a Settings key `streak_display` (full, weekly_only, hidden), saved through the existing `settings_updated` event. Hidden means the number is hidden. The streak still counts.
- **Weekly streak repair** (idea 3's "repair week") waits for Stage B, after a season of daily-repair data.

**Files**
- Python first, tests first: `core/streaks.py`, `core/queries.py`, and `tests/test_streaks.py`. The new cases:
  - a miss that is repaired;
  - a miss followed by only 1 win;
  - two misses in a row;
  - the 30-day cap reached;
  - a Shield available (the Shield is used, not a repair);
  - a busy day between.
- Contract: add these to `busy-days-and-streaks`, then run `python3 tools/contract.py update` and read the diff.
- Swift: `Ledger/Scoring.swift` (`computeDailyStreaks`), `ReadModels/State.swift`.
- UI: `MenuBar/MenuBar.swift` (header chip), `Pages/TodayView.swift` (`StreakSection`), `Pages/SettingsPage.swift` (streak display).
- Rules: `limits.repair_wins: 2`, `limits.max_repairs_per_30_days: 2`. Codex: `streaks-shields`.

**Done when:**
- the tests and the contract pass in both engines;
- parity on your real log shows only the streak change you expect, if any;
- the shot `today-streak-repair` shows the chip.

### A3. Weekly-goal chance (idea 16), analytics

**What you see**
- On Today, next to each Champion's goal bar: "68% likely by Sunday".
- In the menu bar, the same number appears in the Champion row's tooltip.
- A second line says what one more match does: "1 more match today: 81%."

**Math** (exact, with no Monte Carlo)

1. For Champion c: need = effective goal − wins this week. If need ≤ 0, the chance is 100%.
2. **History.** Over the last `lookback_weeks` complete weeks, for each day type d (AM, PM, Full, Off): wins_d = c's wins on days of type d, and days_d = the number of those days. Busy days are left out of both.
3. **Prior.** The rate mean is m = goal ÷ 7, and the strength is s = `prior_days`. Then a_d = s·m + wins_d and b_d = s + days_d. With no history, this is your goal's own pace.
4. **Days left.** k_d = the number of days of type d left this week, without busy days. Today counts as the share of its waking time still left, (bedtime − now) ÷ (bedtime − wake), where wake = bedtime + `schedule.sleep_target_hours`.
5. **One type.** The wins over k_d days follow a negative binomial (a count model that allows extra spread), with r = a_d and p = b_d ÷ (b_d + k_d):
   pmf(0) = p^r, and pmf(x+1) = pmf(x) × (x + r) ÷ (x + 1) × (1 − p).
6. **All types.** Add the types together by convolution (combining the pmfs term by term), keeping only x < need. Then chance = 1 − Σ_{x<need} pmf_total(x). For "with one more match", use need − 1.
7. **Not enough data.** Show the number only after `show_min_weeks` weeks of history. Before that, the existing pace bar stays alone.

**Files**
- Swift: `Analytics/Forecast.swift` (`weeklyGoalChance`), with tests for need = 0, need = 1 with half a day left, a week of only Off days, and the Python fixtures.
- UI: `Pages/TodayView.swift` (`GoalBar`, `RosterRow`), `MenuBar/MenuBar.swift` (`PanelChampionRow` help).
- Rules: `analytics.weekly_chance` = {lookback_weeks: 8, prior_days: 2, show_min_weeks: 2}. Codex: `forecasts-and-habits`.

### A4. Habit meter (idea 1), analytics

**What you see:** "Repetition 64/100" on each Champion's profile and on the checkup's *Look* step, with one honest line: "In studies, habits took 18 to 254 days to settle."

**Math**
- **Champions** (they have weekly goals, not planned days):
  - x_w = min(1, wins_w ÷ effective goal_w) for each finished week; frozen weeks are skipped.
  - H_w = H_{w−1} + α·(x_w − H_{w−1}), with α = 1 − 0.5^(1 ÷ half_life_weeks).
  - With a 2-week half-life, nine perfect weeks reach 95%. That is close to the 59 to 66-day median in the studies.
- **Care habits** (daily): x_d = 1 if the care action was logged that day. The half-life is 14 days, which also reaches 95% in about 60 days. This runs only for care types logged at least `min_logs` times.
- **Display:** round(100 × H). The label says "repetition", never "automaticity" or "habit formed". The meter starts at 0 and never touches LP.

**Files**
- Swift: `Analytics/Habit.swift`, with tests.
- UI: `Pages/ChampionsView.swift` (`ChampionProfileView`), `Overlays/Moments.swift` (`CheckupSheet`, *Look* step).
- Rules: `analytics.habit` = {half_life_weeks: 2, care_half_life_days: 14, min_logs: 8}.

### A5. Fresh-start card and if-then plans (ideas 4 and 31), analytics plus a Swift-only table

**What you see**
- **The fresh-start card.** It appears on the first day back after `idle_days` or more days without a win (busy days do not count as idle), and only until your first win that day.
  - On a landmark day it says so: "A new week starts today."
  - On any other day it says "Start today": the research warns that people otherwise wait for Monday.
  - It offers a 10-minute warm-up (the menu bar quick match at Low) and *Add an if-then plan*.
  - It never resets LP or streak numbers.
- **If-then plans.** You write "If [cue], then [Champion, energy]" in the checkup's *Plan* step or on a Champion page.
  - The cues are: after a shift ends (from your schedule), at a set time, after a run (the care action `workout_or_run`), and after a match.
  - When the cue happens, the plan shows once on Today and in the menu bar's idle section, with a *Start* button.
  - It sends no notification unless you turn that on (D6).

**Math**
- **Landmarks:** a Monday; the 1st of a month; a season start; the semester start (a new Settings date); the first work day after `off_days_landmark` or more Off days.
- **Cue matching:** each cue fires at most once a day. A plan counts as "kept" when a match on its Champion starts within `kept_minutes` after the cue. Each plan shows its hit rate over 30 days.

**Data**
- New events: `plan_created` {id, cue_type, cue_value, champion_id, energy, text} and `plan_archived` {id}.
- A new table, `plans`. Add `tables.plans` to parity's `SWIFT_ONLY` and both events to `SWIFT_ONLY_EVENTS`. Python ignores them: they score nothing.

**Files**
- Swift:
  - `Projection/Schema.swift` and `Projection/Apply.swift` (the table and the events);
  - `Commands/Commands.swift` (`/api/plans`, `/api/plans/archive`);
  - `Analytics/Restart.swift` (the landmark, the card and the cue check).
- UI:
  - `Pages/TodayView.swift` (`TodayNotices`: FreshStartCard, PlanCueCard);
  - `MenuBar/MenuBar.swift` (the idle-section card);
  - `Overlays/Moments.swift` (*Plan* step);
  - `Overlays/Sheets.swift` (a new `PlanForm`);
  - `Pages/SettingsPage.swift` (semester date, plan reminders off).
- Rules: `analytics.restart` = {idle_days: 3, off_days_landmark: 2} and `analytics.plans` = {kept_minutes: 60, max_active: 5}. Codex: `weekly-checkup`.

### A6. Monotony and strain (idea 12), analytics

**What you see:** one gentle line on the checkup's *Look* step, only when a flag is on. For example: "Every day last week looked the same. Plan one light day." Or: "Your heaviest week in a while."

**Math**
- **Daily load:** L_d = Σ match minutes × weight. The weights are: Low or warm-up 0.8, Medium 1.0, High 1.2. Add shift hours × 60 × `shift_weight` (D4).
- **For the last full week:**
  - the mean and the population standard deviation (divide by 7) of daily load;
  - monotony = mean ÷ sd. If sd = 0 and mean > 0, monotony = `monotony_cap`. If mean = 0, monotony = 0;
  - strain = weekly load × monotony.
- **Flags:**
  - "monotonous" when monotony > `monotony_flag`;
  - "high strain" when strain is above the `strain_percentile` of your own last `strain_weeks` weeks (this needs at least 8 weeks).

**Files**
- Swift: `Analytics/Load.swift` (shared with B1).
- UI: `Overlays/Moments.swift` (*Look* step).
- Rules: `analytics.load` = {weights: {low: 0.8, medium: 1.0, high: 1.2}, shift_weight: 0.25, monotony_flag: 2.0, monotony_cap: 10, strain_percentile: 90, strain_weeks: 12}.

### A7. Healthy records and the ghost of last week (idea 26), analytics

**What you see**
- In Stats, a *Records* section:
  - your best focus day, your best 7 days and your best 28 days;
  - your longest run of Shipped matches;
  - your best balanced week.
- A new record gets one line on the Victory screen, with no LP.
- On Today, last week appears as a dotted "ghost" line under this week's progress.

**Math**
- **Window records:** a sliding-window maximum over daily focus minutes, computed with a monotonic deque so it takes one pass.
- **The health cap:** each day counts at most `limits.daily_focus_hours_limit` hours, so overwork can never set a record.
- **Best balanced week:** the highest care share among the weeks that met every goal.
- **The ghost:** cumulative wins by hour of the week, last week against this week.

**Files**
- Swift: `Analytics/Records.swift`, with tests (the deque against brute force on random data).
- UI: `Pages/StatsView.swift` (*Records*), `Overlays/Moments.swift` (`VictoryView` line), `Pages/TodayView.swift` (`FocusSection` ghost).
- Rules: `analytics.records` = {windows_days: [1, 7, 28]}.

---

## 4. Stage B: medium projects

### B1. Fitness, Fatigue and Form, with a morning line (idea 11), analytics

**What you see**
- In the Wellbeing panel, a chart of three lines.
- On Today in the morning, one line: "Form: Building. A medium day fits."
- The rest-day planner uses Form when it rates candidate rest days.

**Math**
- Daily load L_d comes from A6.
- Fitness CTL_d = CTL_{d−1} + (L_d − CTL_{d−1}) × (1 − e^(−1/42)).
- Fatigue ATL_d is the same, with 7 in place of 42.
- Form TSB = CTL − ATL.
- **Start:** both begin at the mean of the first 14 days. Nothing shows before 28 days of data.
- **Bands** by TSB ÷ CTL: below −0.30 *Heavy*, −0.30 to −0.10 *Building*, −0.10 to 0.15 *Steady*, above 0.15 *Fresh*. No band when CTL is near 0.
- **The rest planner** (`Planning/Rest.swift`, which is Swift-only today) adds `form_weight × max(0, −TSB ÷ CTL)` to a day's fatigue score. It gets new cases in `RestTests.swift`.
- **Never:** LP for Fitness (Goodhart's law).

**Files:** `Analytics/Load.swift`, `Planning/Rest.swift`, `Pages/WellbeingViews.swift` (`WellbeingPanel` chart), `Pages/TodayView.swift` (`DayLine`). Rules: `analytics.load` adds {fitness_days: 42, fatigue_days: 7, start_days: 14, show_after_days: 28, bands: [−0.30, −0.10, 0.15], form_weight: 1}. Codex: `wellbeing`.

### B2. Goldilocks goal proposal (idea 6), analytics, needs D3

**What you see:** in the checkup's *Plan* step, for each Champion: "Deep Learning: 4 → 5? *Accept* / *Keep 4*."

**Math** (worked out each checkup, per Champion)
- **Base:** the median wins of the last 6 finished weeks that were not recovery weeks.
- **Proposal:** round half up of base × 1.05. It is limited three ways:
  - the sum of all goals, plus what the deadlines need, stays within capacity (as `check_capacity` does);
  - |proposal − current| ≤ 2;
  - if last week was *strained* (the healthy-week check) or the overload warning was on, the proposal is ≤ current.
- **Recent success:** the goal was met in 5 or 6 of the last 6 weeks → +1 is allowed. Met in 2 or fewer → suggest −1.
- **Cold start:** no proposal in the first 4 weeks.
- **Accept** sends the existing `/api/champions/update` (`weekly_goal`). Nothing changes on its own.

**Files:** `Analytics/Goals.swift`, `Overlays/Moments.swift` (*Plan* step). Rules: `analytics.goals` = {weeks: 6, growth: 1.05, max_step: 2, raise_if_met: 5, lower_if_met: 2, start_weeks: 4}.

### B3. Rested bonus (idea 8), a rule change, needs D2

**What you see:** after rest days, the Victory screen shows "Rested +12 LP" as its own line.

**Math** (Python first, tests first)
- **A new ledger source:** `rested`.
- **The pool R**, capped at `max_pool`:
  - +1 for each day with the care action `planned_rest_day`;
  - +`idle_fill` for each other day without a win that is not a busy day.
- **Each counted win** uses 1 unit while R ≥ 1 and gets +`bonus` (50%) of its match LP, rounded half up.
- It never lowers anything, and Embers follow the LP as they do for every source.
- `core/curve_check.py` must still pass with the new source. The season must not end more than one division higher for a typical player.

**Files:** `core/ledger.py`, `tests/test_scoring.py`, `core/curve_check.py`, a new contract case `rested-bonus`, `Ledger/Ledger.swift`, `Overlays/Moments.swift` (`VictoryView` breakdown). Rules: `scoring.rested` = {bonus: 0.5, max_pool: 3, idle_fill: 0.5}. Codex: `lp-scoring`.

### B4. Learned prime hours (idea 9), analytics, needs D7

**What you see**
- In Stats, a heatmap of ship rate by day type and 2-hour block, with "learned" marks on the strong blocks.
- In Settings, a switch: *Use learned prime hours* (off by default).

**Math**
- **Cells:** day type × 2-hour block, by match start time. Warm-ups are left out.
- **Counts:** s = Shipped matches, n = finished matches.
- **Prior:** α0, β0 = 3, 2 inside the rules' `prime_hours`, and 2, 2 elsewhere.
- **Pooling:** the posterior mean p = (α0 + s) ÷ (α0 + β0 + n) is pulled toward the day type's mean, with weight n ÷ (n + 6).
- **The 80% band:** p ± 1.2816 × √(p(1 − p) ÷ (α0 + β0 + n + 1)), a normal approximation that is fine once n ≥ 8.
- **Learned prime:** n ≥ 8 and the lower band edge is above the day type's mean.
- **Stage C extension:** a second clock, "hours since wake", for shift weeks. The app keeps whichever model scores better on leave-one-week-out log score.

**Files:** `Analytics/Prime.swift`, `Pages/StatsView.swift` (heatmap), `Pages/SettingsPage.swift`, `ReadModels/State.swift` (`is_prime_hours` uses learned blocks when the switch is on). Rules: `analytics.prime` = {block_hours: 2, min_n: 8, pool_k: 6, z80: 1.2816}.

### B5. Deadlines: your estimation bias, Monte Carlo dates and a Moore-Hodgson view (ideas 17, 18, 19), analytics

**What you see**
- **On the deadline form:** "You usually need 1.4× your guess. Plan 7 matches?"
- **On each deadline card:** "50% by Mar 9, 85% by Mar 12".
- **When everything cannot fit,** the planner marks the smallest set of deadlines to renegotiate or shrink, never "failed".

**Math**
- **Bias.** For each finished deadline, with estimate E (`estimate_matches`, already stored) and actual A (the matches with that `deadline_id`): r = ln(A ÷ E).
  - Per Champion: the median r̃, shrunk toward the median of all deadlines: r̂ = (n·r̃ + 5·r̃_all) ÷ (n + 5).
  - It shows only after `min_done` finished deadlines.
- **Monte Carlo.** Remaining work W = ceil(E × e^r̂) − matches done. Work for the same Champion's earlier-due deadlines comes first (earliest due date, as the planner orders them).
  - Run `runs` simulations, seeded by FNV-1a of `"deadline|<id>|<today>"`.
  - Each day from tomorrow, draw that day's matches from the Champion's own days of the same type in the last `lookback_weeks` weeks. Busy days give 0.
  - Report the 50th and 85th percentile finish dates, and the chance of finishing by the due date minus the buffer days.
- **Moore-Hodgson** (the fewest late deadlines):
  1. Sort by due date and add the deadlines one by one.
  2. When the running work passes a due date, drop the largest job so far.
  3. The dropped ones are marked "needs a decision".

**Files:** `Analytics/Forecast.swift`, `Planning/DeadlinePlan.swift`, `Pages/DeadlinePlanViews.swift` (`ForecastLine`), `Pages/DeadlinesView.swift` (`DeadlineCard`), `Overlays/Sheets.swift` (`DeadlineForm` hint). Rules: `analytics.deadlines` = {runs: 2000, lookback_weeks: 8, shrink: 5, min_done: 3, percentiles: [50, 85]}. Codex: `deadlines-busy-clash`.

### B6. Fair-share "next up" and adaptive breaks (ideas 20 and 15), analytics plus break timing

**What you see**
- A small star on one Champion in the menu bar list, and "Next up" on Today's hero: the Champion furthest behind its share this week.
- A Recall break whose length fits the work before it.

**Math**
- **Next up:**
  - share_i = goal_i ÷ Σ goals; target_i = share_i × all focus minutes this week; deficit_i = target_i − minutes_i.
  - Pick the largest deficit among allowed Champions: not at the daily LP-win cap, not benched, not Vitality.
  - A Clash's Champion comes first. Ties go to the Main Quest's Champion, then to the larger share.
- **Break length:** minutes = clamp(5 + `per_minute` × (focus minutes since the last long break − 25), 5, `max`).
  - Add `low_energy_extra` minutes if the energy check was Low or the match had 2 or more pauses.
  - Suggest the long break after `long_after_minutes` of focus without one.
  - The length is fixed once the break starts.
  - The break's CP stays the same.

**Files:** `Analytics/Share.swift`, `HabitArena/App/AppModel.swift` (`finishVictory` takes the break minutes from analytics), `MenuBar/MenuBar.swift`, `Pages/TodayView.swift` (`Hero`). Rules: `analytics.share` = {}, `analytics.breaks` = {per_minute: 0.1, max: 20, low_energy_extra: 5, long_after_minutes: 90}. `match.recall_break_minutes` becomes the minimum. Codex: `matches-breaks`.

### B7. Embers economy check (idea 29), a tool

**What it does:** like the season curve check, `tools/economy_check.py` simulates 17 weeks for three kinds of player: light, typical and heavy. It samples whole weeks from the demo case with a seeded generator.

**It checks three things:**
- a typical week funds one small wish;
- a heavy week earns at most 1.5 × a typical week, so overwork is not paid;
- care points give at least 30% of all Embers.

**Files:** `tools/economy_check.py`, `tests/test_shop.py` (runs the tool), `config/rules.json` → `shop` (only if a check fails).

---

## 5. Stage C: later, with more data

These need months of data, or new data you do not record yet. Each gets its own short spec before it starts.

| Item | What | Main files | Needs |
|---|---|---|---|
| C1 | **Slump detector** (idea 14). CUSUM on weekly focus hours and weekly mean mood, standardized by median and 1.4826 × MAD over 12 weeks. S = max(0, S + (μ − x)/σ − 0.5), with a flag at 4. It asks one calm question only when both signals agree. | `Analytics/Change.swift`, checkup *Look* step | 12+ weeks, moods |
| C2 | **One finding a week** (idea 23). A fixed list of pairs (sleep → ship rate, care → mood, shift type → focus hours; lag 0 and lag 1), seeded permutation tests (1,000 shuffles), Benjamini-Hochberg at q = 0.10, at least 20 days per group, effect of at least 10 points. Worded "linked with", never "causes". | `Analytics/Insights.swift`, checkup *Look* step | 6 months |
| C3 | **Self-experiments** (idea 24). 6 weeks, 3 A and 3 B in a seeded order, with a randomization test at the end only. | Events `experiment_started` and `experiment_ended` (Swift-only), Stats | Your idea to test |
| C4 | **Sleep regularity** (idea 13). SRI = 200 × P(same state 24 h apart) − 100, per 14 days, plus a same-day-type version for shift weeks. Shown in the Wellbeing panel only, never tied to LP. | Event `sleep_logged` {bed, wake} from a morning entry or HealthKit on iPhone, `Analytics/Sleep.swift` | Bed and wake times |
| C5 | **Review scheduler** (idea 22). Leitner boxes first (1, 3, 7, 14, 30 days), then FSRS with its published default weights. "Reviews due" on Today. | A review flag on quests, event `review_logged` {task_id, grade}, `Analytics/Review.swift` | Study quests |
| C6 | **Quick-capture guess** (idea 30). Naive Bayes for the Champion (shown above 0.7), TF-IDF neighbours for the size. A shared tokenizer: lowercase, split on non-letters. | `Analytics/Capture.swift`, `Planning/QuickCapture.swift`, capture preview | 5+ quests per Champion |
| C7 | **Reminders** (idea 21), rules only and off by default. Decision points are wake + 1 h, shift end + 30 min, and 2 h before the bedtime cutoff. At most 2 a day, only on a day with no match, only when the weekly chance is under 60%. | `HabitArena/System/System.swift` (`Notifier`), Settings | D6 switch on |
| C8 | **Week types for play styles** (idea 27). k-means with k = 4 and a seeded k-means++ start, on medians and MADs of 6 weekly features. Shown in the season recap. | `Analytics/WeekTypes.swift`, `Overlays/Story.swift` | 30+ weeks |

---

## 6. Order, dependencies and time

One "evening" is about 2 to 3 hours. The sum is about 39 evenings for Stages F, A and B.

| Order | Item | Depends on | Evenings | Kind |
|---|---|---|---|---|
| 1 | F1 to F4 foundations | | 3 | Plumbing |
| 2 | A1 data-quality guard | F | 2 | Rule change (Python first) |
| 3 | A2 streak repair | D1 | 3 | Rule change (Python first) |
| 4 | A3 weekly-goal chance | F | 2 | Analytics |
| 5 | A4 habit meter | F | 1 | Analytics |
| 6 | A6 monotony and strain | F | 1 | Analytics |
| 7 | A7 records and ghost | F | 2 | Analytics |
| 8 | A5 fresh start and if-then plans | F, D6 | 4 | Analytics + Swift-only table |
| 9 | B1 Fitness, Fatigue, Form | A6 | 3 | Analytics + rest planner |
| 10 | B2 goal proposal | A3, D3 | 2 | Analytics |
| 11 | B5 deadline bias and dates | F | 5 | Analytics + deadline planner |
| 12 | B6 next up and breaks | F | 3 | Analytics + break timing |
| 13 | B4 learned prime hours | F, D7 | 3 | Analytics |
| 14 | B7 economy check | | 2 | Tool |
| 15 | B3 rested bonus | D2, B7 | 3 | Rule change (Python first) |
| Later | C1 to C8 | data | | |

**Why this order**
- **A1 comes first:** a bad match (a timer left running overnight) would distort every later number.
- **A2 is the highest-value rule change**, and it reuses the streak walk you already trust.
- **B3 comes last in Stage B,** after the economy check, because it is the only item that adds LP.

---

## 7. Not building, and why

| Idea | Why not |
|---|---|
| Acute:chronic workload ratio | Statistical artefacts and weak evidence (Impellizzeri 2020). B1 covers the need. |
| Rank decay for time away | Breaks SPEC 4k (never take LP away) and the rule that rank rewards what you control. |
| Random or loot rewards | SPEC 4k forbids random rewards. Expected rewards can also lower motivation (Deci 1999). |
| LP for records, Fitness or minutes | Invites overwork and gaming the number (Goodhart's law). |
| "21 days" or "66 days to a habit" | Myths as rules. A4 shows the real range instead. |
| Self-learning reminder bandits | Effects fade (HeartSteps), and they are hard to explain in the Codex. C7 uses fixed rules. |
| Hidden Markov model of states | Unstable on months of data, hard to explain. Revisit after C8. |
| Glicko user-versus-task rating | Low value for the work. Self-reported outcomes are too noisy. |
| Monthly automaticity survey (SRBAI) | Optional. Add it to the checkup later if A4 and your own sense disagree. |
| Thompson-sampling slot suggestions | Wait until B4 has a season of data. |

---

## 8. File map

**New files**

| Path | Items |
|---|---|
| `apple/HabitArenaKit/Sources/ArenaCore/Analytics/Common.swift` | F1 |
| `.../Analytics/Input.swift` | F3 |
| `.../Analytics/Analytics.swift` | F4 (runs everything) |
| `.../Analytics/Quality.swift` | A1 |
| `.../Analytics/Forecast.swift` | A3, B5 |
| `.../Analytics/Habit.swift` | A4 |
| `.../Analytics/Restart.swift` | A5 |
| `.../Analytics/Load.swift` | A6, B1 |
| `.../Analytics/Records.swift` | A7 |
| `.../Analytics/Goals.swift` | B2 |
| `.../Analytics/Prime.swift` | B4 |
| `.../Analytics/Share.swift` | B6 |
| `apple/HabitArenaKit/Tests/ArenaCoreTests/AnalyticsTests.swift` and `Fixtures/analytics/` | every analytics item |
| `tools/analytics_reference.py` | F2, fixtures |
| `tools/economy_check.py` | B7 |
| `contract/cases/data-fixes`, `contract/cases/rested-bonus` | A1, B3 |
| `HabitArena/Overlays/Sheets.swift` → `PlanForm` (a new view in an existing file) | A5 |

**Changed files**

| Path | Items |
|---|---|
| `core/events.py` | A1 (`match_corrected`) |
| `core/streaks.py`, `core/queries.py` | A2 |
| `core/ledger.py`, `core/curve_check.py` | B3 |
| `tests/test_event_rebuilder.py`, `tests/test_streaks.py`, `tests/test_scoring.py`, `tests/test_shop.py` | A1, A2, B3, B7 |
| `contract/cases/busy-days-and-streaks` | A2 |
| `apple/tools/parity.py` | F4, A5 |
| `.../Projection/Apply.swift`, `Schema.swift`, `Engine.swift` | F4, A1, A5 |
| `.../Commands/Commands.swift` | A1, A5 |
| `.../Ledger/Scoring.swift`, `Ledger.swift` | A2, B3 |
| `.../ReadModels/State.swift` | F4, A2, B4 |
| `.../Planning/Rest.swift`, `DeadlinePlan.swift` | B1, B5 |
| `HabitArena/App/AppModel.swift` | F4, B6 |
| `HabitArena/Pages/TodayView.swift` | A1, A2, A3, A5, A7, B1, B6 |
| `HabitArena/MenuBar/MenuBar.swift` | A1, A2, A3, A5, B6 |
| `HabitArena/Pages/ChampionsView.swift` | A4 |
| `HabitArena/Overlays/Moments.swift` (`CheckupSheet`, `VictoryView`) | A4, A5, A6, A7, B2, B3 |
| `HabitArena/Pages/StatsView.swift` | A1, A7, B4 |
| `HabitArena/Pages/WellbeingViews.swift` | B1 |
| `HabitArena/Pages/DeadlinesView.swift`, `DeadlinePlanViews.swift` | B5 |
| `HabitArena/Pages/SettingsPage.swift` | A2, A5, B4 |
| `HabitArena/App/Snapshots.swift` | one shot per new card |
| `config/rules.json` | `analytics.*`, `limits.repair_*`, `scoring.rested` |
| `locales/en.json` | `analytics.*`, Codex chapter `forecasts-and-habits` |
| `SPEC.md` | section 4u |
| `DOCUMENTATION.md`, `apple/STATUS.md` | one line per item |
