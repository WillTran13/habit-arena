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

- **Tier start LP = hours × 17 weeks × 60 × `ladder_scale`.** The scale is set by the curve check (SPEC 4m.7): a typical mix (30% Shipped, 60% Progress, 10% Stuck, plus every bonus) at each pace must end within one division of this table.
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
