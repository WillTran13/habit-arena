# Rank revamp — blueprint (November 24, 2026)

**Status:** approved design, build in progress. Research: Obsidian `Habit Arena/Rank Research/` (note 06 has the reasons).
**Goal:** the rank shows how much focused work and proof I put into a skill. Bronze = not enough work. Gold = steady work, the basics are there. Platinum to Diamond = a real grind. Master to Challenger = obsession.

## 1. Decisions (from Will, 2026-11-24)

| # | Topic | Decision |
|---|---|---|
| 1 | Meaning | Season rank (soft reset each season) + lifetime Mastery (never resets) |
| 2 | Scale | A preset per Champion: Light, Standard, Intense |
| 3 | Session LP | Grows with focused minutes. Full value to 90 min, half value from 90 to 180 min, nothing more after 180 min in one match |
| 4 | Hard practice | A stretch goal set at match start. Hit or missed, it counts ×1.25 |
| 5 | Results | Shipped ×1.75, Progress ×1, Stuck ×0.5 (today's 35 / 20 / 10 ratio). Nodes give LP by size |
| 6 | Skill tree | Bonus + gates. Gates count the whole tree; Platinum and up also need 1 node finished this season |
| 7 | Ladder | Hours per week below (the "revised" draft) |
| 8 | Mastery | Extend to M15 = 10,000 hours, hours only |
| 9 | Decay | Diamond and up, season LP only: after 14 idle days, −60 LP per idle day, never below Diamond IV. Lost LP goes to a rested pool that pays back at double speed |
| 10 | Daily cap | The 3-wins rule goes. The 4-hour daily cap and the bedtime rule stay |
| 11 | Unit | 1 LP = 1 focused minute of a Progress match |
| 12 | Old data | Recompute from the event log. The log is never edited. Ranks may move once |

## 2. Two point streams (so nothing else breaks)

The ledger keeps **two numbers on every row**:

| Stream | Used for | Rules |
|---|---|---|
| **Rank LP** (`points`) | season LP, rank, marks, stats charts | the new rules in this blueprint |
| **Reward points** (`reward_points`) | Embers, account level, the Balance meter and Balanced Week | **today's rules, unchanged**: 20 / 35 / 10 per win, +5 first win, the 3-wins daily cap, +30 weekly goal, +20 Balanced Week, +40 node, +50 Clash, CP 1:1 |

Why: Embers, wish prices, the account level and the 70/30 balance were all tuned to today's point sizes. With rank LP about 2× bigger, the Ember balance would jump and Balanced Weeks would become almost impossible. Keeping them on the old values means **your Ember balance, claimed wishes, account level and Balanced Weeks do not change at all**. The contract cases prove it: their `embers` and `account` values must stay exactly the same.

**Vitality** keeps today's rules: it earns CP, uses today's tier table (CP did not change size), and has no tree gates, stretch or decay.

## 3. Session LP (rank stream)

For one match of `m` focused minutes (paused time never counts):

1. **Win check:** `m ≥ 10` and the outcome is not abandoned (unchanged).
2. **Daily cap:** only the first 240 minutes of matches in a day count (300 during a Clash), all Champions together. A match that crosses the line counts only the minutes before it. Nothing left → guard `focus_limit`, 0 LP.
3. **Bedtime guard:** a match that starts less than 1 hour before bedtime earns 0 LP (unchanged).
4. **Knee:** `counted = min(r, 90) + ½ · (min(r, 180) − 90 if r > 90)`, where `r` is the minutes left after step 2.
5. **Result and stretch:** `LP = round(counted × result × stretch)`, with result Stuck 0.5, Progress 1, Shipped 1.75 and stretch 1.25 (else 1). Integer math, round half up, the same in Python and Swift.
6. **First win of the day** (per Champion): +10.
7. **Placements:** the first 5 wins of a season count ×2 (unchanged rule).
8. **Rested pool:** if the pool has LP, the match gets a bonus equal to its LP, up to what is left in the pool (a separate ledger row, `rested`).

| Match | LP |
|---|---|
| 25 min, Progress | 25 |
| 50 min, Progress | 50 |
| 90 min, Progress, stretch | 113 |
| 90 min, Shipped | 158 |
| 120 min, Progress | 105 |
| 180 min (or longer), Progress | 135 |

**Bonuses** double with the new LP size (a 40-minute match is now 40 LP, twice the old 20): weekly goal +60, Balanced Week +40, Clash Victory +100, node Small +30 / Medium +90 / Large +240. Old nodes have no size and count as Medium.

## 4. The ladder (per preset)

Hours of focused work per week, kept up for the whole 17-week season, to end the season in that tier:

| Tier | Light | Standard | Intense |
|---|---|---|---|
| Iron (start) | 0 | 0 | 0 |
| Bronze | 0.5 | 1 | 1.5 |
| Silver | 1.25 | 2.5 | 3.5 |
| Gold | 2.25 | 4.5 | 6.5 |
| Platinum | 3.25 | 6.5 | 9.5 |
| Emerald | 4.5 | 9 | 12.5 |
| Diamond | 6 | 12 | 15.5 |
| Master | 7.75 | 15.5 | 19 |
| Grandmaster | 9.75 | 19.5 | 22.5 |
| Challenger | 12 | 24 | 26.5 |

- **Tier start LP comes from the curve check** (`python3 -m core.curve_check --apply`, as built). For each tier's hours it plays a whole 17-week season: matches of up to 45 minutes, the typical mix (30% Shipped, 60% Progress, 10% Stuck), a Medium node every 6 focused hours, a Balanced Week half the time, a Clash when there are 2 or more matches a week, and placements. The season's final LP, rounded down to 10, is the tier's `start_lp`. Without `start_lp`, a line falls back to hours × 17 × 60 × `ladder_scale`.

  | Tier | Light | Standard | Intense |
  |---|---|---|---|
  | Bronze | 2470 | 3390 | 4320 |
  | Silver | 3880 | 5940 | 7610 |
  | Gold | 5520 | 9150 | 12110 |
  | Platinum | 7200 | 12110 | 16340 |
  | Emerald | 9150 | 15800 | 20730 |
  | Diamond | 11470 | 20120 | 24930 |
  | Master | 13830 | 24930 | 29820 |
  | Grandmaster | 16760 | 30660 | 34760 |
  | Challenger | 20120 | 37090 | 40370 |

  A mark is 1/16 of the gap to the next tier. On Standard: Iron 212 LP, Bronze 159, Silver 201, Gold 185, Platinum 231, Emerald 270. At the Gold pace a focused hour earns about 120 LP with every bonus, so a Gold mark is about an hour and a half of work.
- Divisions IV–I and 4 marks each stay. A mark is 1/16 of the tier. The next mark shows a partial fill, so long grinds still move.
- Each Champion has a preset (default Standard). Vitality uses today's table.

## 5. Skill-tree gates

| To show | You also need |
|---|---|
| Platinum, Emerald | 1 finished branch |
| Diamond | 2 finished branches |
| Master | 75% of the tree's nodes done, and the 6-week weekly streak (unchanged) |
| Grandmaster | 90% of the nodes |
| Challenger | the whole tree |
| Platinum and up | at least 1 node finished this season |

- A finished branch = a branch with at least one node, and every node done.
- When the LP is there but the proof is not, the LP keeps banking. The rank stays at the top of the tier below (division I, 3 of 4 marks) with a label like "Platinum ready: finish a skill-tree branch · 1,240 LP banked". When the proof lands, the rank jumps.
- A Champion with no tree stops at Gold until it has one.

## 6. Decay and the rested pool (Diamond and up)

- Idle day = a day with no win on that Champion. Busy days, frozen weeks (Normal mode, benched, another Champion's Clash) and retired Champions do not count as idle.
- After 14 idle days in a row, each further idle day removes 60 LP, never below the Champion's Diamond IV line. The day that is still running never decays.
- Every LP lost goes into the Champion's **rested pool**. Each later match gets a bonus equal to its own LP until the pool is empty. A break never costs more than the time it takes to come back.
- The pool empties at a season change (carry-over is capped at Emerald IV, below Diamond).
- Decay and rested rows carry 0 reward points: Embers never go down and never count twice.
- Text stays calm: "Rested: +X LP waiting", never "you lost".

## 7. Lifetime Mastery

M1 1 h, M2 5, M3 15, M4 30, M5 60, M6 100, M7 200, **M8 350, M9 600, M10 1,000, M11 1,600, M12 2,500, M13 4,000, M14 6,000, M15 10,000**. Total focused match hours, all time. Never drops.

## 8. Season reset

Unchanged rule, measured in tiers instead of fixed LP: Active keeps 60% of final LP, at most the Champion's **Emerald IV** line; Light 30%; Inactive 0. Yearly (January 1): at most 25% and the Champion's **Gold IV** line. Placements ×2 for the first 5 wins.

## 9. Data (the event log stays the source of truth)

- New event fields (all optional; old events get the default):
  - `match_started` / `match_finished`: `stretch` (default false), `stretch_goal`, `stretch_result` (`hit` or `missed`).
  - `champion_created` / `champion_updated`: `rank_preset` (default `standard`), kept in the Champion history.
  - tree node events: `size` (default `medium`).
- SQLite schema 5 → 6. The app drops the read tables and rebuilds them from the log on the next start, so every point is recomputed with the new rules. **No event is changed, moved or deleted.**
- The iPhone and Shortcut events need no change; they get the defaults.

## 10. Config and text

- Every number lives in `config/rules.json`: `rank` (unit, knee, result and stretch factors, presets, ladder weeks and scale, gates, decay), `scoring` (new bonuses), `reward_points` (today's values), `mastery_levels` (15 levels).
- Every new word lives in `locales/en.json`.

## 11. App changes

1. **Match start:** a Stretch switch; when on, one line for the goal (required).
2. **Match end:** if it was a stretch: "Stretch goal: Hit / Missed" (both count).
3. **Champion edit:** "Rank preset: Light / Standard / Intense", with how many hours a week Gold needs.
4. **Skill tree:** a size for each node (Small / Medium / Large) and its bonus.
5. **Rank card (Today, Champions):** partial fill in the next mark; the gate label and banked LP; "Rested: +X LP waiting"; at Diamond and up, a calm note on the idle days left.
6. **Mastery:** levels up to M15.
7. **One-time note** after the update: "Ranks now count focused minutes", with each Champion's old rank → new rank (read from the old database before the rebuild).
8. **Codex:** the rank rules page.

## 12. Demo

The demo case gets one Champion per preset (Light, Standard, Intense), each with its own example skill tree (sizes, finished branches, a gate that is met and one that is not), plus some stretch matches, so every new screen has something to show.

## 13. Tests and checks

1. **Tests first** (Python, the answer key): session LP table, knee rounding, partial daily cap, bedtime guard, first win, placements, the rested pool, decay (grace, rate, floor, paused days), ladder lines per preset, gates for every tier, the apex streak, 15 Mastery levels, the reset caps per preset, and "reward points = today's numbers".
2. Port to Swift (ArenaCore) with the same tests.
3. Parity: Swift = Python on every contract case and on a read-only copy of the real log.
4. Contract: `tools/contract.py update`, then check the diff: `embers` and `account` unchanged in every case; only rank fields move.
5. Curve check: the new pace table.
6. Build, app tests, screenshots, demo run. Never on Will's real data.

## 14. Order of work (a commit after each step)

1. This blueprint.
2. Python tests (failing).
3. Python engine + `rules.json` + schema 6 → tests pass → contract update.
4. Swift engine → Swift tests + parity.
5. App screens + text.
6. Demo data.
7. Bug hunt: every scenario that could break it.
8. SPEC, DOCUMENTATION, STATUS, Codex.

## 15. As built (November 25, 2026)

Everything above is built, in Python (the answer key) and in Swift, with parity on every contract case, on the read-only copy of the real log, on every commands script, and on the random fuzz scripts.

**Calls made during the build (told to Will):**

1. Two point streams. Rank LP is new. Reward points keep today's values and drive Embers, the account level, the Balance meter and the Balanced Week check, so none of those moved (the contract diff shows `embers` and `account` unchanged in every case).
2. Bonuses doubled for rank LP (first win 10, weekly goal 60, Balanced 40, Clash 100), with nodes by size (30, 90, 240).
3. A Champion with no skill tree stops at Gold I; its LP keeps banking.
4. Vitality keeps today's rules and table.

**Found and fixed while building:**

- A schema version change used to drop every table, including the frozen Season Recaps, Year Wrapped and `meta`, which are not in the event log. Both engines now keep them and rebuild only the rest.
- The Python start command took a list as a stretch goal (it became the text "['a']"); it now cleans the goal the same way as the replay, so a list or an object is no goal (Swift already did this).

**How it behaves (worth knowing):**

- A match never runs past its planned length (25 minutes by default, at most 120), so the 90-minute knee only touches long High-energy matches. A long session is several matches, and each counts in full.
- Decay looks at LP, banked LP included: a Champion held below Diamond by the tree can still lose LP above its Diamond line after 14 idle days. The rested pool gives it back the same way.
- Changing a Champion's scale moves its rank at once; the LP stays. The season reset uses the scale the Champion had at the season change.
- Frozen Season Recaps and Year Wrapped keep the rank names they had when they were made.
- On the first start after the update, the app saves each Champion's old rank before the rebuild and shows a one-time card on Today: old rank, arrow, new rank, and a line that the event log did not change.

**Demo (demo_version 2):** `tools/demo_rank_revamp.py` adds rank scales, node sizes, two new trees, and about 345 matches (some with stretch goals, a few 90 and 120 minutes) to the demo log. The original 297 lines are unchanged. It shows Deep Learning (Standard) in Platinum with one finished branch, Reading (Light) with books on three shelves, held at Gold I until one shelf is finished, Site Manager (Intense) in Bronze after 37 hours, and Product Sense (Standard) in Bronze with a tree in progress. A dev folder made from the old demo moves its events and database aside (`before-demo-2`) and starts from the new demo.

**Not built yet:** the calm "idle days left" note before decay (11.5). The Codex explains the rule instead.

## 16. Horizons and retiring (November 30, 2026)

Will's request: an optional end date on a Champion, a retired state that keeps the final rank, and a rank scale that fits the time between start and end. His answers: one ladder for the whole horizon (no season reset); the daily limit follows the preset; floors 40 / 60 / 80 h; when the end date passes, ask (retire or extend). SPEC section 4w has the rules in short.

**Encoding.** A Champion with an end date climbs the preset `<preset>@<days>`, for example `standard@30`. Days run from the day it was created to the end date, both counted (at least 1). Every place that already takes a preset (the ladder, the rank, the decay floor, the season reset) works with it unchanged. The end date is a tracked Champion key, so the ledger reads it "as it was" at each moment.

**The lines.** For each tier, `rate = season_start_lp / (hours_per_week x ladder_weeks x 60)` (LP per focused minute in the season ladder). Bronze to Diamond need `hours_per_week / 7 x days` hours; Master, Grandmaster and Challenger need `max(top_hours_per_day x days, floor_hours)`. The line is those hours x 60 x rate, and always at least 1 LP above the tier before.

| Ladder | Bronze | Gold | Diamond | Master | Grandmaster | Challenger |
| --- | --- | --- | --- | --- | --- | --- |
| `standard` (season) | 3390 | 9150 | 20120 | 24930 | 30660 | 37090 |
| `standard@30` | 855 | 2307 | 5072 | 8515 (90 h) | 11099 (120 h) | 13636 (150 h) |
| `standard@7` | 199 | 538 | 1184 | 3784 (40 h floor) | 5549 (60 h floor) | 7273 (80 h floor) |

So a 30-day course reaches Challenger with about 5 focused hours a day, and a one-week course needs 80 hours, which the 5-hour daily limit (35 h a week) cannot give.

**The ledger.** No season reset for a horizon (`activity` = `horizon`). Its rank LP counts focused minutes up to the preset's Challenger hours a day; Embers keep `limits.daily_focus_hours_limit`. The apex streak needs `min(6, max(1, days // 7 - 1))` weeks. The tree proof starts at the Champion's first day.

**Retired.** The state lists `retired_champions`: the rank from the LP of the season it retired in and the streak of that week, its hours, Mastery, tree and dates. A retired Champion gets no season reset and no decay, so that rank stays. One ledger change: retiring used to freeze the whole week it happened in, which took back that week's goal bonus (60 LP and its Embers). Now only a Champion retired at the start of a week sits that week out. The week it retires in keeps its goal; if the goal was not met, the week still sits out (no streak break, no decay).

**Worth knowing.** On Light, Master needs 2.5 hours a day, a big step up from Diamond's season pace. A Champion given an end date later keeps its past season resets; only the time after the change uses the horizon ladder.

