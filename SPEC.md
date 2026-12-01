# Habit Arena — Build Spec for a Personal Gamified Habit Tracker

This file tells an AI coding assistant how to build a local, single-user app. The app turns skills and projects into a game. The design takes ideas from Strava (weekly streaks, a calm look) and League of Legends (matches, ranks, mastery, a victory screen). Use original art only. Do not use Riot assets, logos, or champion names.

## 1. Goals

1. Make starting a match take one click.
2. Show progress the user can see after every match.
3. Never punish one missed day. The weekly streak protects motivation.
4. Look classy: minimal, art deco, dark theme, gold details.
5. Run local first. No account, no server, no tracking. Mac–iPhone sync uses only the user's own iCloud Drive (section 4n).

## 2. Core concepts (glossary)

| Term | Meaning in the app |
| --- | --- |
| Champion | One project or skill the user works on, for example Deep Learning or Reading. Older drafts said "skill"; the app always says Champion. |
| Match | One timed work session on a Champion. Default length is 25 minutes. |
| Win | A match that reached its planned length, or ran at least 10 minutes before the user ended it. Under 10 minutes = abandoned: no win, no penalty. |
| Outcome | The one-tap result after a match: Shipped, Progress, or Stuck (section 4m). |
| LP | League Points. Wins earn LP for that Champion. |
| CP | Care points, earned by self-care actions (section 4i). |
| Rank | A tier from Iron to Challenger, based on a Champion's LP this season. |
| Mark | One of 4 steps inside a division (section 4). |
| Mastery | A lifetime level from 1 to 7 per Champion, based on total hours. |
| Daily streak | Days in a row with at least one win. |
| Weekly streak | Weeks in a row where the weekly goal was met. |
| Season | A 4-month period. There are 3 seasons per year (section 4f). |
| Day and week | A day starts at 04:00 local time. A week starts Monday 04:00 (section 4k). |
| Word list | Section 4r holds the user-facing glossary. Both lists must use the same words. |

## 3. Streak rules (the anti-discouragement system)

- Weekly streak is the main streak. The UI shows it biggest.
- The user sets a weekly goal per Champion, for example 4 matches per week.
- A week counts if the user meets the goal. The day the goal is met does not matter.
- Daily streak is secondary and shown smaller.
- Shields: the user earns 1 shield for every 7 daily wins, up to 3 shields. A shield covers one missed day automatically.
- When a streak breaks, show the best streak and total wins next to it. Never show only a zero.
- The copy stays neutral. For example: "New streak starts today. Best: 9 weeks." No guilt text.

## 4. Scoring

> **Rank revamp (November 2026).** Rank LP now comes from focused minutes, and each Champion climbs its own rank scale. The numbers in this section, in 4f, and in 4m from before the revamp still drive **reward points** (Embers, the account level, the Balance meter) and Vitality's CP ranks. The full design is `docs/RANK_REVAMP.md`. Every number is in `config/rules.json` under `rank`.
>
> 1. **Session LP:** 1 LP per focused minute up to 90 minutes, 0.5 LP per minute from 90 to 180 minutes, then none. Times the result: Shipped 1.75, Progress 1, Stuck 0.5. Times 1.25 when the match had a stretch goal (set at the start; it counts hit or missed). Integer math, rounded half up.
> 2. **Bonuses (LP):** first win of the day +10, weekly goal +60, Balanced Week +40, skill tree node +30, +90, or +240 by size (Small, Medium, Large; Medium by default), Clash Victory +100. Placements: the first 5 wins after a reset count 2x.
> 3. **Limits:** the 4-hour daily focus limit (5 hours in Clash) cuts the extra minutes, not the whole match. The bedtime guard stays. The 3-wins-a-day cap now applies to reward points only.
> 4. **Rank scales:** Light, Standard (the default), and Intense: hours a week, kept up all season, to end it in each tier (the table in `docs/RANK_REVAMP.md`, section 4). The LP lines come from the curve check (`python3 -m core.curve_check --apply`). Standard: Bronze 3390, Silver 5940, Gold 9150, Platinum 12110, Emerald 15800, Diamond 20120, Master 24930, Grandmaster 30660, Challenger 37090.
> 5. **Skill-tree gates:** Platinum needs 1 finished branch, Diamond 2, Master 75% of the tree, Grandmaster 90%, Challenger 100%. Platinum and up also need 1 node finished this season. A held rank shows the tier below at division I and keeps banking LP. With no tree, the rank stops at Gold I. The apex gate (a 6-week weekly streak) stays.
> 6. **Decay (Diamond and up):** after 14 idle days, 60 LP a day, never below Diamond IV. Busy days, frozen weeks, Normal mode, and the Bench are not idle. Lost LP fills a rested pool: each later match earns a bonus equal to its own LP until the pool is empty. The pool ends with the season. LP can now go down, but only here.
> 7. **Mastery:** 15 levels, up to M15 at 10,000 hours. It never resets.
>
> The rest of section 4 is the design from before the revamp, kept for history.

- Base win: +20 LP.
- First win of the day: +5 LP bonus.
- Weekly goal met: +30 LP bonus.
- Abandoned match (stopped before 10 minutes): 0 LP, no penalty.
- LP never goes down. The user cannot lose rank during a season. Daily cap: only the first 3 wins per Champion per day earn LP. This cap stops grinding and keeps the top ranks rare.

Base win LP depends on the match outcome (section 4m): Progress 20, Shipped 35, Stuck 10. Section 4m also holds one table with every LP and CP source.

### Rank curve

The early tiers come fast. Each tier after that needs a bigger LP gap. This design copies real League, where Gold sits near the middle of players, Diamond is about the top 5%, and Master+ is under 1%. Real League also needs extra LP above Master for Grandmaster and Challenger. LP is per Champion, per season (about 17 weeks). The thresholds below are already sized for a 17-week season.

| Tier | Start LP | LP gap to next tier | Division size (IV to I) | Pace to reach it in one season |
| --- | --- | --- | --- | --- |
| Iron | 0 | 200 | 50 | first week |
| Bronze | 200 | 300 | 75 | 1 win per week |
| Silver | 500 | 500 | 125 | 1 to 2 per week |
| Gold | 1000 | 500 | 125 | 2 per week |
| Platinum | 1500 | 650 | 162.5 | 3 per week |
| Emerald | 2150 | 800 | 200 | 4 per week |
| Diamond | 2950 | 900 | 225 | 6 per week |
| Master | 3850 | 650 | none | 9 per week |
| Grandmaster | 4500 | 1100 | none | 10 to 12 per week |
| Challenger | 5600 | top tier | none | 14 per week (2 per day) |

Rules for the code:

1. Store the table above as one constant array, sorted by start LP.
2. Find the tier: pick the highest tier whose start LP is at or below the Champion's season LP.
3. Find the division for Iron to Diamond: split the tier gap into 4 equal parts. The lowest part is IV, the highest part is I. Round LP down when you compare.
4. Master, Grandmaster, and Challenger have no divisions. Show the LP above the tier start instead, for example "Master 150 LP".
5. Extra gate for apex tiers: Master and higher also need a weekly streak of at least 6 weeks in the current season. If the LP is enough but the streak is not, show Diamond I with the label "Master ready: keep your weekly streak".
6. Write unit tests for every tier edge: 0, 199, 200, 999, 1000, 3849, 3850, 5599, 5600 LP.

Pace check (version 3, 17-week seasons): 2 wins per week ends in Gold, 4 per week ends in Emerald, and 1 win every day ends in Diamond. Master needs about 1.3 wins per day. Challenger needs 2 per day for the whole season.

### Marks (Wild Rift style)

Each division from Iron to Diamond has 4 marks. The user fills marks to climb. When all 4 marks are full, the user goes up one division, for example Emerald IV to Emerald III. LP stays the hidden engine. Marks are how the user sees progress.

1. Mark size = division size ÷ 4. Example: an Emerald division is 200 LP, so 1 mark = 50 LP.
2. Show 4 small diamond-shaped pips under the rank crest. Filled pips glow gold.
3. A mark never disappears. The app has no losses and no mark penalty.
4. Animation: a new mark fills with a short gold pulse. The fourth mark sends a light up into the crest, and the division number changes.
5. Master and higher show LP, not marks.

Verified output of the rank function (Python test run):

| Season LP | Rank shown |
| --- | --- |
| 0 | Iron IV, 0/4 marks |
| 199 | Iron I, 3/4 marks |
| 200 | Bronze IV, 0/4 marks |
| 1000 | Gold IV, 0/4 marks |
| 3849 | Diamond I, 3/4 marks |
| 3850 | Master 0 LP |
| 5599 | Grandmaster 1099 LP |
| 5600 | Challenger 0 LP |

Simulated 17-week season: 2 wins/week → Gold II; 4 → Emerald IV; 7 → Diamond II; 10 → Grandmaster; 14 → Challenger.

Season resets follow the activity rules in section 4f. Keep a season history with a badge for each final rank.

Mastery by total lifetime hours per Champion: M1 1h, M2 5h, M3 15h, M4 30h, M5 60h, M6 100h, M7 200h. Mastery never resets.

## 4b. Natural work rhythm

The game layer sits on top of healthy work habits. It does not replace them. People keep habits longer when the habit has rest built in.

1. **Recall (short break):** after each match, the app starts a 5-minute break timer. Finishing the break gives +2 Care points (section 4i). Rest earns points.
2. **Long break:** after 3 matches in a row, the app suggests a 20-minute break. This matches the daily cap of 3 LP wins per Champion.
3. **Rest days are part of the plan:** the weekly goal means 2 or 3 rest days a week never break the weekly streak.
4. **Daily cap:** the 3-win cap also stops burnout.
5. **Energy check:** before a match, one tap rates energy (low, medium, high). On low days, the app offers a 10-minute "warm-up match" that still counts toward the daily streak. Medium starts the Champion's own length. High starts a long match: twice the Champion's length, rounded to 5 minutes, at most 90 minutes (changed November 21, 2026; numbers in rules.json → match). Each button shows its length. LP does not grow with length.
6. **Prime hours:** the user picks the best focus hours. The Play button glows during those hours.
7. **Shutdown:** at the end of the day, a 1-line note: "What is the first step tomorrow?" The note shows on the next match screen, so starting is easy.
8. **Placement week:** the first week of each new season is for placements. Home shows placement progress instead of the rank drop, so the reset feels like a fresh start.

## 4c. Verification plan

1. Unit test every function in the scoring, mark, streak, shield, and season code.
2. Use a fake clock in tests to simulate full 17-week seasons and a full year with 3 season changes at 2, 4, 7, 10, and 14 wins per week. The ranks must match the table in section 4.
3. Test edges: the 04:00 day boundary, week boundary (weeks start on Monday), daylight saving time change, and a missed day covered by a shield.
4. After each build stage, the AI runs all tests and reports pass or fail before it moves on.

## 4d. Champions: managing many projects at once

Each skill or project is a Champion. School, work, and personal goals each get their own Champion with its own rank, marks, mastery, and streak. The user manages all of them from one roster.

1. **Roster:** the user creates Champions in groups called Roles: School, Work, Health, Personal. Limit: 5 active Champions, not counting Vitality. Each Champion also has a Banked.md section (data, school, social, or life), set separately from its Role. Extra Champions go to the Bench, where they keep their stats and lose nothing.
2. **Skill tree:** each Champion has a tree of 3 to 5 branches. A branch is a sub-skill or a milestone. Example for Deep Learning: Theory, Assignments, Exam Prep. Each branch has nodes, and each node is a concrete task.
3. **Node states:** locked, ready, in progress, done. A node unlocks when the node before it is done. Done nodes glow gold, and the lines between them light up.
4. **Quests (the to-do layer):** every task belongs to a node. A task has a title, an optional due date, and a size: small (1 match), medium (2 to 3), or large (break it into smaller tasks first).
5. **Today view:** one list for all Champions, sorted by due date, then by the user's priority. It shows the week's one Main Quest first, then up to 3 other quests. Clicking a task starts a match on that Champion.
6. **Weekly plan (Sunday draft):** step 3 of the Weekly Checkup (section 4p), where the user sets each Champion's weekly goal and picks Main Quests. Ranked and Normal mode: a Champion in a busy week can switch to Normal mode, with no weekly goal and no streak risk. A Normal-mode Champion still earns LP. At season change, it counts as Light activity if it had at least 1 win in the last 8 weeks.
7. **Account level:** total LP + total CP (section 4i), so work on any project and self-care both count.
8. **Balance hint:** if one Champion has no match for 10 days, its card dims a little and shows "Ready when you are". No red alerts.

Data additions: champions (role, mode, bench flag), tree\_nodes (champion\_id, parent\_id, title, state, order), tasks (node\_id, title, due, size, priority, done\_at).

## 4e. UX principles

The design takes the best parts of gamified apps and avoids their known problems.

1. **The task comes first, the game comes second.** The Today list is the home screen. Game visuals surround the tasks and never cover them.
2. **Fast capture:** a quick-add bar (shortcut Cmd+K) creates a task in under 3 seconds. Natural input, for example "read ch 4 #DL tomorrow".
3. **No punishment.** Research on Habitica found that many users felt its penalties were stressful, not helpful. So marks and LP never go down, as section 4 says.
4. **Levels must mean something.** Early levels come fast, and higher levels need real effort. Each new tier unlocks one small thing: a new crest frame, a new victory animation, or a profile border.
5. **Ownership:** onboarding lets the user design each Champion's crest color and icon. People care more about what they build.
6. **Calm by default:** one gold accent per screen, motion only for rewards, and notifications are off unless the user turns them on.
7. **Keyboard first:** every main action has a shortcut. Space starts a match, N adds a task, 1 to 5 picks a Champion.
8. **Empty states teach:** a new Champion shows one sentence and one button: "Add the first node of your skill tree."
9. **The match screen is a focus room (added November 22, 2026, UI pass U3):** always dark; gold frames, and the Champion's own color is the magic that shows progress. Four steps (one per quarter) climb to a big 4th. Big motion plays only at the win, at each quarter, and when the full match is done.

Sources: [Habitica penalty study summary](https://muragej.substack.com/p/i-love-gamified-apps), [level design guidance](https://sa-liberty.medium.com/the-31-core-gamification-techniques-part-1-progress-achievement-mechanics-d81229732f07).

## 4f. Seasons and rank resets

The app runs 3 seasons per year, and each season lasts 4 months. Real League also splits each ranked year into 3 seasons ([source](https://turbosmurfs.gg/article/all-league-of-legends-seasons-start-and-end-dates)), with a full rank reset only once a year ([source](https://gamespace.com/all-articles/news/league-of-legends-runs-three-seasons-a-year-now-and-only-one-of-them-resets-your-rank/)). This app adds one change: an inactive Champion drops at each season change, so a stale rank never sits there.

| Season | Starts | Ends |
| --- | --- | --- |
| Season 1 | January 1 | April 30 |
| Season 2 | May 1 | August 31 |
| Season 3 | September 1 | December 31 |

Automatic change: at 04:00 local time on the start date (the day boundary), the app closes the old season, saves the final ranks and badges, and applies the reset below. If the app was closed at that moment, it runs the change at the next launch, using the saved dates. A week that crosses a season boundary counts in the season where it started.

> **Rank revamp (November 2026):** the caps below are now tier lines on each Champion's own scale: Active keeps at most its Emerald IV line, and the yearly reset at most its Gold IV line. The percentages stay. The LP numbers in this table are from before the revamp.

Season-change reset per Champion. Activity = how many of the last 8 weeks met the weekly goal.

| Activity in last 8 weeks | New season LP | Example: Diamond II at season end |
| --- | --- | --- |
| Active (4 to 8 weeks) | 60% of final LP, max 2150 (Emerald IV) | Platinum I |
| Light (1 to 3 weeks) | 30% of final LP | Gold IV |
| Inactive (0 weeks) | 0 LP (Iron IV) | Iron IV |

Yearly reset (January 1, on top of the season change): the app runs the normal season-change reset first, then caps the result at 25% of final LP or 1000 (Gold IV), whichever is lower. This gives a fresh start each year.

Rules that keep resets from feeling bad:

1. **Placement matches:** after any reset, the first 5 wins give double LP, so the climb back feels fast.
2. **Mastery, history, and badges never reset.** The Champion profile always shows the best rank ever.
3. **Bench freeze:** a benched Champion keeps its rank for 1 season change. After that, the inactive rule applies.
4. **Comeback mode:** when the user returns to an inactive Champion, the app shows "Welcome back. Placements ready." with no mention of the drop.
5. **Season-end screen:** a short summary per Champion (final rank, hours, best streak) and one question: "Keep, bench, or retire this Champion?" This is the natural moment to restart or drop goals.

Verified with a Python simulation over 17-week seasons: 4 wins/week ends in Emerald IV and carries to Gold II (active); 10 wins/week ends in Grandmaster and carries to Emerald IV.

## 4g. Fit with Will's daily system

The app must work with the tools Will already uses. It must not replace them.

1. **Build small first.** Build Stages 1 and 2, then use them for 2 weeks. Add more stages only if the app makes work happen. Will keeps his systems simple on purpose, and the app must not become a system to polish instead of doing the work.
2. **WIP limit of 1:** up to 5 active Champions, but only 1 quest can be In Progress at a time. *(November 25, 2026: a Champion set to "Several branches at once", for example Reading with a few books at the same time, may have 1 skill tree node In Progress in each branch instead; its nodes do not count toward the limit of 1, and a retired Champion's node never counts.)*
3. **Trello stays the home for deadlines.** The app tracks matches. Optional: import cards from the Trello In Progress list as quests through the Trello API. No second deadline list.
4. **Prime hours follow the shift.** The user works rotating shifts (for example, morning 10:00–18:00 and evening 15:00–23:30). The user picks the shift for the week, and the prime-hours window moves with it.
5. **Banked.md export:** each win can add one line to Banked.md in the Obsidian vault, under data, school, social, or life. Each Champion maps to one of those four sections.
6. **Landing strip:** the end-of-day note asks for the next 1 or 2 physical actions. The note shows when the next match starts.
7. **NFC start:** a URL scheme (habitarena://start?champion=ID) lets an Apple Shortcut on the deep-work desk NFC tag start a match.
8. **Low-decision mode:** on hard days, the Today view shows only 1 next quest.
9. **Prime-hours focus:** during a match, the app can turn on a macOS Focus mode through Shortcuts, to block feeds and alerts.

## 4h. Codex (the in-app rulebook)

The Codex is one screen that explains every rule in the app. The user opens it with the ? key or the book icon in the sidebar.

**Structure:** a left sidebar lists 11 chapters in a fixed order. Each chapter is one page.

1. Quick Start: the core loop in 5 steps
2. Matches, Breaks, and Outcomes
3. LP and Scoring (with the full point table)
4. Ranks and Marks
5. Streaks and Shields
6. Seasons, Resets, Recaps, and Unlocks
7. Champions, Skill Trees, and Quests
8. Vitality and Balance
9. Deadlines, Busy Days, and Clash
10. Weekly Checkup
11. Changelog: every rule the user added or changed, newest first, with the date

**Same template on every page:**

| Part | What it holds |
| --- | --- |
| In one line | The rule in one plain sentence |
| How it works | 3 to 6 numbered rules |
| Numbers | A small table of the exact values |
| Example | One real case, for example "4 wins this week → +30 LP bonus" |
| Related | Links to other chapters |

**Rules for the Codex:**

1. **Live numbers:** every number on a Codex page comes from the same config file the scoring code uses. When a value changes, the Codex updates by itself and never goes out of date.
2. **Search:** a search bar at the top finds any word across all chapters.
3. **Help in context:** each rank crest, mark, streak flame, and shield has a small ? icon that opens the matching Codex chapter.
4. **Adding a rule:** a "Propose change" button on each page opens a short form (what, why). Saving it adds a Changelog entry. The AI builder then updates the config and the chapter.
5. **Storage:** chapters are Markdown files in the app's data folder, so they can also be opened in Obsidian.
6. **Style:** the same dark art deco look as the rest of the app, with a serif chapter title and plenty of empty space.

## 4i. Vitality and Balance (the 70/30 rule)

The target split is 70% pursuit and 30% self-care. Self-care earns points too, so taking care of yourself also moves you forward.

1. **Vitality Champion:** a fixed Champion that cannot be benched or retired. It earns Care points (CP) instead of LP and uses the same ranks, marks, and seasons.
2. **Care actions:** one tap to log the ones only you can know; the app counts the rest by itself, so nothing is logged twice. Daily cap: 60 CP.

> **Change (November 25, 2026).** The Recall break and Planned rest day buttons are gone: both happen inside the app, so a button was a second way to log the same thing. The care-log command takes only the care in `care_manual` (rules.json) and the break screen's recall break; a planned rest day counts by itself (`care_auto`). Both engines do it the same way (`tests/test_care_auto.py`, the parity case `care-auto`).

| Care action | CP | How it counts |
| --- | --- | --- |
| Recall break finished | +2 each | By itself, when you press Done on the break screen |
| Sleep started inside the planned sleep window | +15 | One tap |
| Workout or run | +20 | One tap |
| Planned rest day | +10 | By itself, from the start of a day you marked as rest on or before the day. A match that day ends the rest day and its CP. |
| Meal away from the desk, time outside, or time with people | +10 | One tap |
| Shutdown note done before the cutoff | +5 | By itself, when you save the note |

3. **Balance meter:** a thin two-color bar on Home shows this week's split of LP and CP. The target is 30% CP. A CP share of 25% or more = Balanced Week. There is no upper limit, because extra rest is never a problem. A Balanced Week gives +20 LP to every Champion that met its weekly goal, and counts toward the Vitality weekly streak.
4. **Account level:** total LP + total CP. Work and care both raise the account level.
5. **Over-pursuit guards:**
   1. **Daily focus limit:** after 4 hours of matches in one day (all Champions together), new matches earn 0 LP, and the app suggests a stop.
   2. **Sleep window:** a match that starts less than 1 hour before planned bedtime earns 0 LP. The sleep window follows the weekly shift (section 4g).
   3. **Overload check:** if CP share stays under 15% for 2 weeks in a row, Home shows one calm card: "Heavy two weeks. Plan a rest day?" Accepting gives a free shield and opens the rest-day picker; the rest day's CP comes on the day itself (until November 25, 2026, accepting also gave +10 CP at once, so one rest day could count twice).
6. **Never shame:** low CP never removes LP. The guards only stop new LP from being earned.

## 4j. The science behind the design

Each main mechanic is based on a known research finding. The AI builder must keep these links when it changes features.

| Mechanic | Research finding | Source |
| --- | --- | --- |
| Weekly streak, shields | Missing one day does not harm habit formation. Habits took a median of about 66 days to become automatic. | Lally et al., 2010 |
| Seasons, yearly reset, placements | People start goals more often after time markers such as a new month or year (the fresh start effect). | Dai, Milkman & Riis, 2014 |
| 4 marks, progress bars | People work harder as they get closer to a reward (the goal-gradient effect). | Kivetz, Urminsky & Zheng, 2006 |
| User picks Champions, goals, and modes | Motivation lasts longer when people feel autonomy and competence (Self-Determination Theory). | Deci & Ryan, 2000 |
| No LP loss, no penalties | Rewards that feel controlling lower inner motivation. Rewards that give feedback do not. | Deci, Koestner & Ryan, 1999 |
| No penalties (also) | Many Habitica users felt its punishments were stressful, not helpful. | Diefenbach & Müssig, 2019 |
| Landing strip note | A plan in the form "when X, I will do Y" raises follow-through (implementation intentions). | Gollwitzer, 1999 |
| Recall breaks | Short breaks during work raise energy and lower fatigue. | Albulescu et al., 2022 (meta-analysis) |

**Healthy excitement, not compulsion:** the app gives fixed, predictable rewards. It has no random loot, no gambling-style chance rewards, and no countdown pressure. Excitement comes from visible progress, promotions, and unlocks the user can see in advance.

## 4k. Builder guardrails (read before you code)

**Must do:**

1. Put every number (LP values, caps, tiers, CP, season dates, limits) in one file: config/rules.json. The scoring code and the Codex both read this file. No number appears anywhere else in the code.
2. Day boundary = 04:00 local time, not midnight, because evening shifts end near 23:30. A week starts Monday 04:00.
3. Store all timestamps in UTC. Turn them into local days only in the date logic.
4. The match timer uses the start and end clock times, not a counting loop, so it stays correct if the laptop sleeps.
5. The season change runs exactly once per season boundary. It writes a log row and gives the same result if it runs again (idempotent).
6. Never delete matches or history. "Retire" only hides a Champion.
7. Make automatic JSON backups into a backup folder (schedule changed November 23, 2026, at Will's request; all numbers in `backup.*`). A backup is due when the newest is `every_minutes` old and the event log changed since. Keep every backup from the last `keep_all_hours`, then the newest of each day for `keep_daily_days`, then the newest of each week for `keep_weekly_weeks`. The newest backup always stays. Read each backup back and check it before it takes its place; remove older backups only after that check.
8. Work offline. Network calls happen only for the optional Trello and Apple Health links.
9. Accessibility: text contrast at WCAG AA level, full keyboard use, and the reduce-motion setting respected.
10. The app opens in under 1 second, and the Play button responds in under 100 ms.
11. The local web server answers only its own pages (added November 23, 2026, before the code went public). Without `--lan`, a request must be addressed to `localhost`, `127.0.0.1` or `[::1]`. When a browser sends an `Origin` header, it must match the host the request went to. Anything else gets 403 and changes nothing. With `--lan`, any device on the same network can use the app: use it only on a network you trust.

**Must not do:**

1. Take LP, CP, or marks away for any reason.
2. Send guilt-style alerts, or any alert the user did not turn on.
3. Add random rewards, leaderboards against other people, or paid items.
4. Add a feature that is not in this spec without asking first.

**Done means (for each stage):** all tests pass; the AI shows a short demo path (steps to click); every new number lives in config/rules.json; the matching Codex chapter is updated; every new piece of app text lives in locales/en.json and follows section 4r.

## 4l. Stats and Recaps

The app gives stats at 4 levels: a live Stats page, a Weekly Recap, a Season Recap, and a Year Wrapped. Every recap compares the user only to his own past, never to other people.

### Design principles (from Spotify Wrapped, Strava Year in Sport, and Duolingo)

1. **Story cards:** recaps show one big fact per card, full screen. The user taps or presses → to go to the next card. Each card has one number, one short sentence, and one simple visual.
2. **Good news first:** the first cards show wins and records. Drops come later and use neutral colors (gray, not red).
3. **A style label for every user:** Duolingo found that mostly top users shared their recaps, so it added a personality-style label that gave average users a card worth sharing ([source](https://www.breef.com/breefingroom/articles/spotify-wrapped-participation-marketing)). This app gives each season and year a "Play style" label, so a light season still gets a good card.
4. **Specific numbers:** "41 hours on Deep Learning" beats "You worked a lot".
5. **User control:** the user can skip any recap, replay it later from the Stats page, and pick which cards go into a saved image ([source](https://wrappeddfy.com/case-studies/strava-year-in-sport/)).

### Level 1: Stats page (always open)

- A time filter at the top: Week, Month, Season, Year, All time.
- Charts:
  - focus hours per week for the last 12 weeks (bars)
  - calendar heatmap
  - LP line per Champion
  - time-of-day chart (which hours you work best)
  - LP-to-CP balance line
- A Champion filter shows the same charts for one Champion.

### Level 2: Weekly Recap (step 1 of the Weekly Checkup, section 4p)

One screen, not a story. It shows last week, plus the 4 weeks before it as small bars, so the user sees the past month week by week.

| Metric | Definition |
| --- | --- |
| Focus hours | Sum of finished match minutes ÷ 60 |
| Matches won | Count of wins |
| Ship rate | Shipped matches ÷ all wins, plus the count of shipped items |
| Weekly goals met | Champions that met their goal ÷ active Champions |
| Balance | CP share of (LP + CP) for the week, with the Balanced Week badge at 25% or more |
| Best day | Day with the most focus minutes |
| Prime-time hit rate | Share of matches started inside prime hours |
| Quests done | Quests marked done |
| Top blocker | The most common Stuck note of the week |
| Trend | Each metric vs the 4-week average: an up arrow, a down arrow, or "steady" (within ±10%) |

### Level 3: Season Recap (at each season change, before the reset screen)

A story of 8 cards:

1. Total focus hours and matches this season
2. Top Champion by hours
3. Final and peak rank for each Champion
4. Best week (most focus hours) and longest weekly streak
5. Skill tree progress: nodes and quests done
6. Vitality: CP, Balanced Weeks, rest days taken
7. Best working hours (time-of-day chart)
8. Season Play style label, then the "keep, bench, or retire" question from section 4f

### Level 4: Year Wrapped (January 1, after the Season 3 Recap and before the yearly reset)

A story of 12 cards that joins all 3 seasons:

1. Total focus hours for the year, with a fun comparison (for example "= 12 books' worth of reading time" when Reading hours are high)
2. Weeks active out of 52
3. Top 3 Champions by hours
4. Rank journey: one line per Champion across Seasons 1, 2, and 3
5. Peak moment: the highest rank reached, with its date
6. Longest weekly streak and longest daily streak
7. Busiest month and quietest month (neutral tone)
8. Best time of day and best weekday
9. Vitality year: CP, runs, rest days, Balanced Weeks
10. Banked.md lines added, by section (data, school, social, life)
11. Year Play style label
12. "One goal for next year": the user writes one line, and it shows on Home all January

Export: the user can save chosen cards as a PNG image.

### Play style labels

The app picks one label for each season and year. Each rule uses only stored data. If two labels match, the first match in this table wins.

| Label | Rule |
| --- | --- |
| The Marathoner | Weekly goal met in 80% or more of weeks |
| The Balanced Monk | Balanced Week in 60% or more of weeks |
| The Early Riser | 50% or more of matches start before 10:00 |
| The Night Owl | 50% or more of matches start after 20:00 |
| The Specialist | One Champion has 60% or more of all hours |
| The Explorer | 4 or more Champions each have 10% or more of hours |
| The Sprinter | Default when no rule above matches: work comes in strong bursts |

### Data rules for the builder

1. Compute weekly stats from the raw matches table. Do not store weekly stats as the source of truth.
2. At each season change and year change, save a frozen snapshot (season\_snapshots, year\_snapshots) before the reset runs. Later changes to rules.json must not change old recaps.
3. Put all metric definitions and label thresholds in config/rules.json. The Codex chapter "Seasons, Resets, and Recaps" shows them.
4. Test with a fake year of data: check every metric against hand-calculated values, and check that each Play style label triggers.

## 4m. Results, not only time (match outcome)

LP must measure progress, not only time spent. Every match ends with one outcome tap.

> **Rank revamp (November 2026):** the outcome now multiplies the match's minutes (Shipped 1.75x, Progress 1x, Stuck 0.5x; see section 4). The point table below now lists **reward points** (Embers, the account level, the Balance meter), which keep these values. Rank LP bonuses are in section 4. Rule 7 is replaced: the curve check now builds each scale's LP lines.

| Outcome | Meaning | LP effect |
| --- | --- | --- |
| Shipped | Something is finished: a task, a section, a submission | Base LP + 15 LP bonus, and one line goes to Banked.md |
| Progress | Real work moved forward, but nothing is finished yet | Base LP |
| Stuck | Time spent, but no progress | Half base LP (10), plus a prompt: "What blocked you?" (one line, saved) |

Rules:

1. The outcome screen appears right after the timer ends, before the Victory screen. It takes one tap. A note field is optional.
2. **Node bonus:** finishing a skill tree node gives +40 LP to its Champion, once per node.
3. **Quest link:** marking the linked quest done counts as Shipped automatically.
4. **Stuck is never a loss.** Stuck still counts as a win for streaks and weekly goals. Being honest must never cost the streak.
5. **Blocker log:** Stuck notes collect on the Champion profile. The Weekly Recap shows the top blocker of the week.
6. **New stats:** Ship rate = Shipped ÷ all matches. The Weekly Recap and the Season Recap show the Ship rate and the number of shipped items.
7. **Curve check:** the rank thresholds in section 4 assume about 20 LP per win. The AI builder must run the 17-week season simulation again with a mix of 30% Shipped, 60% Progress, and 10% Stuck, plus every other bonus in the point table below: first-win, weekly goal, Balanced Week (assume 50% of weeks), node bonus (assume 1 node every 2 weeks), placements, and one Clash Victory per season. If the ranks move more than one division from the table in section 4, raise all tier thresholds by the same percentage in config/rules.json until they don't.

### All point sources (copy into config/rules.json)

| Source | Points | Section |
| --- | --- | --- |
| Win with outcome Progress | 20 LP | 4m |
| Win with outcome Shipped | 35 LP (20 + 15) | 4m |
| Win with outcome Stuck | 10 LP | 4m |
| First win of the day, per Champion | +5 LP | 4 |
| Weekly goal met | +30 LP | 4 |
| Balanced Week, per Champion that met its goal | +20 LP | 4i |
| Skill tree node done | +40 LP | 4m |
| Clash Victory | +50 LP | 4q |
| Placements: first 5 wins after any reset | Win LP × 2 | 4f |
| Care actions | 2 to 20 CP each, max 60 CP a day | 4i |
| Weekly Checkup done | +10 CP, outside the daily CP cap | 4p |
| Recovery week after Clash | All CP × 2 | 4q |

Limits on LP: 3 LP wins per Champion per day; 0 LP after 4 hours of matches in a day (5 hours during Clash); 0 LP for a match that starts less than 1 hour before planned bedtime. Matches over a limit still count for streaks, pace, and stats.

## 4n. iPhone and sync

The Mac app is the main app. The iPhone logs matches and Care actions away from the desk, and shows the timer on the Lock Screen. Sync runs through iCloud Drive, with no server and no account.

### Sync design (decide in Stage 1, because it shapes the data)

1. **Event log as the source of truth:** every action (match started, match finished, outcome, Care action, quest done) is one event: a JSON line with a unique id (UUID), the device name, a UTC timestamp, a type, and data.
2. **One file per device:** each device appends events only to its own file, for example iCloud Drive/HabitArena/events/mac.jsonl and iphone.jsonl. Two devices never write to the same file, so iCloud never creates conflicts.
3. **Rebuild:** on launch and when a file changes, the Mac app reads all event files, skips event ids it has seen, and updates SQLite. The SQLite database stays in the local app folder, never in iCloud, because iCloud can corrupt a database that is open.
4. **Same rules everywhere:** only the Mac app calculates LP and ranks, using config/rules.json. The iPhone only records events.
5. **Test:** create events on both devices while offline, then reconnect. The result must be the same as if all events came from one device, and no event may count twice.

### Phase A: Shortcuts (no iPhone app needed, build first)

| Shortcut | What it does |
| --- | --- |
| Start Match | Asks which Champion, writes a match-started event, starts an iPhone timer |
| Finish Match | Asks Shipped, Progress, or Stuck, then writes the events |
| Log Care | Picks a Care action from a list and writes the event |
| Quick Capture | Adds a quest to the inbox |

Will can run these from Home Screen icons, the Action Button, Siri, Back Tap, or the existing NFC tags.

### Phase B: native iPhone companion (after the Mac app is stable)

> **Retired (November 25, 2026).** A free Apple ID signs an app for 7 days, so the Xcode app needed reinstalling every week. The phone now runs Habit Arena in Scriptable (`docs/PHONE.md`), with the same event file (`iphone.jsonl`) and summary.json. The app below is kept in `archive/iphone-lite`.

- Build with Tauri 2 mobile from the same code, or a small SwiftUI app if the agent recommends it for widgets.
- **Live Activity:** the running match timer shows on the Lock Screen and the Dynamic Island.
- **Lock Screen widgets:** a small widget for the weekly streak flame, and a medium widget for today's main quest with a start button.
- **Read-only rank view:** the Mac app writes a small summary.json file to iCloud after each rebuild, and the iPhone reads it to show ranks and marks.
- Needs Xcode and an Apple Developer account for long-term install on the phone.

## 4o. Season unlock schedule (keeps the fun from wearing off)

New things unlock across each season, not all at once. Every unlock is cosmetic or a feature. No unlock changes how LP is earned.

**Season themes** (original art deco palettes, one per season, repeating each year with new details):

| Season | Theme | Accent colors |
| --- | --- | --- |
| Season 1 (Jan–Apr) | Dawn | Ivory and pale gold |
| Season 2 (May–Aug) | Zenith | Emerald and bright gold |
| Season 3 (Sep–Dec) | Dusk | Navy and copper |

**Weekly timeline inside each season:**

| Season week | What unlocks |
| --- | --- |
| Week 1 | New theme, new crest frame, season intro screen |
| Week 3 | New match timer ring style |
| Week 6 | Mid-season event: 2 weeks where finishing a skill tree node gives a special badge |
| Week 9 | New victory animation |
| Week 12 | New profile border and an optional sound pack |
| Week 15 | Finals: the last 2 weeks show a season-end countdown on the Home screen |
| Season end | Season badge, Season Recap, and the season's final crest kept forever |

Calendar unlocks need at least 1 win in that season, so the user must play to see them.

**Milestone unlocks (lifetime, any season):** total focus hours 10, 25, 50, 100, 250, and 500 each unlock a crest gem or a title. The Collection screen shows locked items as gold outlines with their exact unlock rule, so the user always knows what is coming. There are no random rewards.

All unlock dates and rules live in config/rules.json, and the Codex lists them.

## 4p. Weekly Checkup (stats → decision)

Once a week, a 5-minute Checkup turns last week's stats into next week's plan. It opens from Sunday 16:00 and stays open until Monday 23:59. If the user opens it on Sunday, the recap counts the week up to that moment, and matches later on Sunday still count for that week. The Home screen shows a small gold "Checkup ready" badge, with no alert unless the user turns one on.

**4 steps, one screen each:**

1. **Look (1 minute):** the Weekly Recap from section 4l: focus hours, wins, Ship rate, Balance, goals met, and the 4-week trend bars. The top blocker from Stuck notes shows at the bottom.
2. **Reflect (2 minutes):** 3 short questions, one line each:
   1. What worked this week?
   2. What blocked me? (the app pre-fills the top blocker; the user can edit it)
   3. What will I change next week? (one change only)
3. **Plan (2 minutes):** set each Champion's weekly goal and mode (Ranked, Normal, Bench, or Clash from section 4q). The app warns if the plan is over capacity (section 4q). Pick the Main Quest for the week. Only one quest can be the Main Quest, which matches the WIP limit of 1. The app shows the shift for next week, so the plan fits the work schedule.
4. **Commit:** one summary card with next week's goals, the Main Quest, and the one change. The card stays pinned at the top of Home all week.

**Rules:**

1. Finishing the Checkup gives +10 CP, because planning is part of self-care.
2. Each step has a Skip button. A skipped Checkup keeps last week's goals and never breaks a streak.
3. **Suggestions, not orders:** the app shows at most 2 hints based on data, for example "Deep Learning missed its goal 3 weeks in a row. Lower the goal to 3?" or "Most Shipped matches started before 12:00." The user accepts or ignores each hint with one tap.
4. **Check last week's change:** the next Checkup shows last week's "one change" and asks: "Did it help? Yes / Partly / No." This closes the loop.
5. All answers are saved as events (section 4n). The Season Recap and Year Wrapped can show them, for example "Your most common blocker this season: unclear next step."
6. Optional export: the Checkup saves a short Markdown note to the Obsidian vault folder.

## 4q. Deadlines and real life

The rank rewards what the user controls: showing up and doing the work. Deadlines and busy days come from outside, so they get their own tools and never lower a rank.

### 1. Two kinds of goals

| Kind | Example | How it is tracked |
| --- | --- | --- |
| Habit | Read 4 times a week | Weekly goal, streaks, ranks |
| Deadline | CS 7643 Assignment 3 due Dec 5 | A dated quest with a pace line (below) |

A deadline quest belongs to a Champion's skill tree, so deadline work still earns LP for that Champion. Due dates come from Trello when the Trello link is on, so Trello stays the home for deadlines.

### 2. Pace line (plan backward from the due date)

1. When the user adds a deadline, the app asks for its size in matches, with an estimate helper: small 2, medium 6, large 12, or a custom number.
2. The app spreads the matches over the available days before the due date and keeps 1 buffer day at the end.
3. The deadline card shows a pace bar, like a running pace: **Ahead**, **On pace**, or **Behind**, with "2 matches this week keeps you on pace."
4. Pace counts finished matches, not LP. Matches above the daily LP cap still count toward the pace.
5. Each deadline quest must have a "next physical action", for example "open the notebook and read Q1". The match screen shows this action, so starting is easy.
6. If a deadline feels too hard to start, the user can start a 10-minute warm-up match on it. A warm-up counts toward the pace and the daily streak.

### 3. Busy days

1. The user marks days as Busy: long shift, travel, exam, sick, or family. Shift days can also be filled in from the weekly shift.
2. Weekly goals scale down by itself: new goal = goal × free days ÷ 7, rounded up, minimum 1.
3. A Busy day never breaks the daily streak, and it does not use a shield.

### 4. Capacity check

1. Weekly capacity = the number of matches the user says he can do in a normal week, set once and changed in the Checkup.
2. In the Checkup plan step, the app adds all weekly goals + all deadline pace needs. If the total is over capacity, it shows: "Planned 14 matches. Capacity 10. Lower a goal, bench a Champion, or start Clash?"

### 5. Clash (crunch mode for a deadline)

Clash is a short, planned sprint for one deadline. The name comes from League's tournament mode.

1. **When:** a deadline is 14 days away or less, and the pace bar shows Behind, or the capacity check is over.
2. **During Clash (max 14 days, one Clash at a time):**
   1. The Clash Champion gets a gold Clash frame and comes first in the Today list.
   2. Other Champions switch to a freeze: no weekly goal, and their streaks and ranks are kept, not lost. Frozen weeks are skipped when the season reset counts activity in the last 8 weeks.
   3. The daily focus limit rises from 4 to 5 hours. The sleep-window rule stays on, because sleep protects deadline work too.
   4. The Vitality minimum stays: at least 1 Care action a day is still expected, and it keeps the Vitality daily streak alive.
3. **Finish:** delivered on time or early = a Clash Victory badge and +50 LP. Late = no badge and no LP lost.
4. **Recovery week (always after Clash):** Care points count double, weekly goals are 50% of normal, and the frozen Champions come back with their streaks.
5. **Cooldown:** a new Clash can start only 7 days after the Recovery week ends, unless two real deadlines overlap.

### 6. Builder notes

1. Deadlines, Busy days, and Clash are events (section 4n), so the iPhone can mark a Busy day too.
2. All numbers here (buffer days, estimate sizes, Clash length, limits, bonuses) live in config/rules.json.
3. Test: a 3-week season slice with one deadline, one Clash, and a Recovery week. Check that no streak breaks, no LP is lost, and the frozen Champions return correctly.

## 4r. App wording (UX writing guide)

Every word in the app must be clear on the first read. The user reads English as a second language, so plain words beat clever words.

### Rules

1. **Short:** buttons have 1 to 3 words. Messages have 1 sentence, at most 12 words when possible.
2. **Common words:** "start", not "commence"; "done", not "completed successfully".
3. **Verb first on buttons:** "Start match", "Add task", "Save plan". Never "OK" or "Submit".
4. **Active voice, talk to "you":** "You reached Gold IV", not "Gold IV has been achieved".
5. **No idioms or slang,** except in the game names listed below.
6. **One word for one thing:** use only the words in the glossary below. Never swap synonyms (a match is never also called a "session" or "sprint").
7. **Game word + plain meaning:** the first time a game word appears, and in every tooltip, show a plain subtitle. Example: "Clash — a short sprint for one deadline".
8. **Numbers, not adjectives:** "2 matches keep you on pace", not "You're doing great!"
9. **Kind, never guilty:** no "You failed", "You lost", or "Don't break your streak!". Say what is true and what comes next.
10. **Errors say what to do:** "Can't reach iCloud. Your data is safe on this Mac. We'll sync later."

### Glossary (the only names the app uses)

| App word | Plain meaning shown in the tooltip |
| --- | --- |
| Champion | A project or skill you work on |
| Match | One timed work session |
| Win | A finished match |
| LP | Points that move your rank up |
| Mark | One of 4 steps to the next division |
| Rank | Your level for this season, from Iron to Challenger |
| Mastery | Your lifetime level, based on total hours |
| Streak | Days or weeks in a row you met your goal |
| Shield | Covers one missed day |
| Recall | A 5-minute break after a match |
| Vitality | Your self-care Champion |
| Care points (CP) | Points for taking care of yourself |
| Quest | A task |
| Main Quest | Your one most important task this week |
| Clash | A short sprint for one deadline |
| Busy day | A day with less free time; goals shrink to fit |
| Checkup | Your 5-minute weekly review |
| Codex | The rulebook |
| Embers | Points you spend on rewards; every LP and CP point gives one |
| Reward | Something you plan to buy in real life, with a price in Embers |
| Claim | Mark a reward as bought; its price leaves your Embers |

### Examples: before and after

| Moment | Do not write | Write |
| --- | --- | --- |
| Streak ends | "You lost your 9-week streak." | "New streak starts today. Best: 9 weeks." |
| Match ends | "Session terminated. Please rate output." | "Match done. How did it go?" |
| Behind on a deadline | "Warning: you are falling behind!" | "3 matches this week gets you back on pace." |
| Daily focus limit | "Limit exceeded. No further LP." | "4 hours today. Matches still count, but LP is done for today. Rest well." |
| Season reset | "Your rank was reduced." | "New season. Placements ready: your first 5 wins give double LP." |
| Empty Champion | "No data available." | "Add the first step of your skill tree." |
| Stuck outcome | "Unproductive session." | "Noted. What blocked you?" |

### Tone by moment

| Moment | Tone |
| --- | --- |
| Victory, promotion, unlock | Proud and short. Let the animation carry the feeling. |
| Daily use (Today list, timer) | Calm and quiet. Almost no text. |
| Setbacks (streak end, Stuck, late deadline) | Kind and factual, with the next step. |
| Health guards (limits, sleep window) | Caring, never strict. |

### Builder rules

1. Put all app text in one file: locales/en.json. No text is hard-coded in components. This keeps the wording consistent and easy to edit.
2. Before each stage is "done", the AI checks every new string against the rules and the glossary above.
3. Will can change any wording in locales/en.json without touching the code.

## 4s. Rewards: Embers and the Wishlist (added November 20, 2026, Revision 5)

Goal: work should feel like it buys something real. LP is never spent, so a purchase never moves the rank (guardrail 4k "Must not do" 1 stays true).

1. **Embers:** every LP and CP point earned also gives Embers (`shop.embers_per_point`, 1). Season carry-over does not count again. Embers bank forever and never reset. Past points count, so the first balance is the lifetime total.
2. **Wishlist (shelf 1):** the user adds rewards: a name, a price in Embers, and an optional note. Each one shows progress and about how many hours of matches it takes (lifetime Embers per match hour).
3. **Claim:** after buying the real thing, the user presses Claim and confirms. The price leaves the balance, the reward moves to "Claimed" with its date, and a short claim moment plays. Claim works only with enough Embers. Undo works like any other action.
4. **World projects (shelf 2, chunk E2):** each region the campaign has shown has a small, a medium, and a large project. Give Embers a little at a time; when the funds reach the price, the project is built, a short moment plays, and it stays on the World tab for good.
5. No real money, no random rewards, no buying LP, rank, or shields.

## 4t. Where data lives and how it survives (added November 20, 2026, Revision 6)

Goal: the history outlives any one computer, tool, or service. Full plan: docs/DATA_AND_BACKUP.md.

1. The event log is the only thing that cannot be rebuilt. Its primary copy lives on each device (Mac: `~/Library/Application Support/HabitArena/events`). The database stays local and is never synced.
2. iCloud Drive (`HabitArena/`) carries each device's own event file to the other devices. One writer per file.
3. Backups keep history: checked snapshots in iCloud Drive (at most one an hour, when the log changed; section 4k item 7), a daily copy of the event files in a private Git repo, and Time Machine if available. A restore is tested at least once. Backups stay inside the user's own iCloud account; nothing goes to a third party.
4. The code lives in Git with a private GitHub remote, outside any synced folder.
5. Engine contract: every app that scores Habit Arena reads the same config/rules.json and passes the cases in contract/.
6. Time Machine reminder (added November 21, 2026, at Will's request): off until turned on in Settings. When the last Time Machine backup is older than `backup.time_machine.remind_after_days`, a quiet card on Today (never a pop-up or system alert) offers Done, In 1 week, and Turn off. Done gives `reward_embers` Embers, at most once per `reward_every_days`. Embers only: LP, ranks and account level never change. The app reads the last backup date from macOS when it can; otherwise Done is trusted. Recovery steps: docs/RECOVERY.md.
7. Nightly check (added November 23, 2026, at Will's request): once a night (`backup.nightly.hour`:`minute`; a missed run happens at wake) one job copies the event files to the private data repo, runs the restore drill, checks that the newest backup is not more than `backup_stale_hours` behind a log that changed, and pushes code commits to GitHub when `push_code` is true. It never forces a push, never commits for the user, never deletes, and never shows an alert. Settings shows the result and what to fix.
8. Since switch day (November 23, 2026) the Swift Mac app writes the data. The Python web app gets no new features from then on. It stays as a read-only fallback and as the answer key for tests (docs/SWIFT_TRANSITION.md, section 9).

## 4v. Break themes and free breaks (added November 24, 2026)

Will asked for this on November 24, 2026. The design is in `docs/BREAK_THEMES.md`, the evidence in `docs/BREAK_RESEARCH.md` and `docs/BREAK_MUSIC_RESEARCH.md`, each piece's intention page in `docs/BREAK_SCORES.md`.

1. **Ten themes.** The full-screen break shows one of ten scenes, each with its own sound: Petals at dusk, Shore at sunset, Night rain, Aurora, Fireflies, Deep blue, Desert stars, Koi pond, Campfire, First snow.
2. **The shuffle.** Each break draws the next theme like a card from a shuffled deck: every theme in play shows once before any shows again, and a new round never starts with the theme just shown. The deck lives in the app's settings on this Mac, not in the event log.
3. **The sound.** Original music in the manner of calm film scoring (Ghibli, Zelda, Spirit Blossom as inspiration for technique, never notes), with a quiet nature layer that fits the scene. The aim, in Will's words: "make GREAT music, that also gives a calming feeling". Each piece is composed from a one-page intention (the feeling, a story, what it calls up besides calm), with written themes and a solo violin as its new voice. It is made while it plays, so it never loops and has no seam, however long the break. Each piece has a form, a rondo (an opening, a second part, the opening again, a quiet interlude, the second part, home), with rests between its phrases, so a 5-minute break hears a small journey and a 20-minute one the whole round. In places the music answers the screen (the shore's waves, the petals' wind, the rain's shower, the snow off a branch, the desert's shooting stars). It plays as normal audio (exact timing for music; AirPods may switch to the Mac during a break). It plays for the whole break, also with the screen hidden, and stops when the break ends, is skipped or done (November 27, 2026). A speaker button and the music's own volume are on the break screen, the pill at the bottom of the window and the menu bar; the menu bar's right-click menu can turn it off too. The white-noise wind is gone. The app's short sounds stay Mac sound effects.
4. **Free break.** When no match runs, "Take a break" (the menu bar panel, its right-click menu, the Match menu) starts the full-screen break for 5, 10, 15 or 20 minutes (rules `match.free_break_minutes`). It earns no points and writes nothing to the event log. A break already running comes back to the screen; an earned break waiting to start starts instead, so its points are not lost.
5. **Settings > Break screen:** Shuffle (the default) or keep one scene; a switch for each scene, with a still preview. At least one stays on.
6. Motion is slow and soft, with no flashes; Reduce Motion shows one still frame. Nothing here changes LP, CP, streaks or tables.

## 4w. Target End Dates and retiring (added November 30, 2026)

Will asked for this on November 30, 2026. The numbers live in `config/rules.json` (`rank.horizon`); the math and examples are in `docs/RANK_REVAMP.md`, section 16.

1. **Target End Date.** A Champion may have one, set when you create or edit it. Its horizon runs from the day the Champion was created to the end date, both days counted. A Champion without one keeps everything as before: the season ladder, the season resets, and Mastery up to 10,000 hours.
2. **A ladder scaled to the horizon.** Iron to Challenger runs the whole horizon, with no season reset. Bronze to Diamond keep the preset's season pace (hours a week / 7 x days). Master, Grandmaster and Challenger need hours a day x days, and at least a floor: Light 2.5 / 3.25 / 4, Standard 3 / 4 / 5, Intense 4 / 5 / 6 hours a day, and 40 / 60 / 80 hours at least, so a one-week course cannot reach the top. Hours turn into LP at each tier's own rate in the season ladder, so LP means the same everywhere. Mastery stays lifetime hours.
3. **Its daily limit.** Its rank LP counts focused time up to the preset's Challenger hours a day (4 / 5 / 6 h). Embers keep the 4-hour limit and 3 wins a day.
4. **Gates.** Decay and the skill tree gates stay. "A node finished this season" means since the Champion started. The apex streak needs the horizon's whole weeks minus 1, from 1 to 6.
5. **When the end date passes,** Today shows one calm card per Champion: Retire (its rank becomes the final rank) or New end date. The rank keeps counting until you choose.
6. **Retired.** Retire still only hides a Champion (section 4k: never delete history). The Champions page lists it under Retired with the rank it had on the day it retired, its hours, Mastery and dates; its profile is read only. Retiring never takes back what a week earned: a weekly goal met before retiring keeps its bonus. A Champion retired at the start of a week sits that week out.

## 4x. The Still Pool, the Well Keeper and the Big Idea Log (added November 30, 2026)

Will asked for this on November 30, 2026: on-device insights with Apple's FoundationModels framework, shown in the game's own style, not as a chat. It began the same day as the "All-Being Insider", a list page; Will then asked for a place to be in, and it became the Still Pool, the home of the Well Keeper (`docs/STILL_POOL.md`). Mac only (macOS 26 or later, Apple Intelligence on); nothing leaves the Mac. Numbers live in `config/rules.json` (`insider`); words in `locales/en.json` (`insider`); where things sit in the painting is art data, in `apple/Art/StillPool/scene.json`. Code: `Planning/Insider.swift`, `Planning/InsiderLog.swift` and `Planning/StillPool.swift` (ArenaCore), `apple/HabitArena/Insider/` and `apple/HabitArena/StillPool/`.

1. **The app counts, Ennoia explains.** The app counts the last 4 weeks: focus by weekday and hour, the peak window, prime hours, late starts, weekly goals, canceled matches, Stuck results with the latest blocker, overdue quests, deadlines, late nights, idle days off, low energy. "Missed or delayed" uses what the app already has; there are no planned time slots. It keeps at most 12 facts, each with an id (F1, F2, ...) and a label: strength, problem, watch or summary.
2. **Guided generation.** A prayer sends only the fact sheet to Apple's on-device model, which answers in fixed sections: Ennoia's one sentence; up to 3 lanterns (what works; each cites strength or summary facts); up to 3 setbacks (each cites problem or watch facts, with a root cause and one fix); and 3 next steps for the next 7 days (a Champion, a weekday and time, how long, and the fact it answers). An item that cites no matching fact is dropped. Every number on screen comes from the app's count, never from the model.
**Names on screen:** the statue is **Ennoia** (December 1, 2026; a Greek word for "thought"; the code keeps "saint"). She is part of the campaign's world (`content/sealed/world.seal`). The page is called "The Weeping Sanctum"; the sidebar says "Sanctum". The code, the files and this section keep the working name "Still Pool". After a reading, a new prayer waits `insider.pray_cooldown_seconds` (30), so a stray Space does not ask the model twice. Ennoia speaks once a day (`insider.prayers_per_day`; the day begins at 04:00): after today's reading, Space and a click on the Keeper ask for nothing, and the Keeper says to return at dawn. The way out is the card's "Hold to pray again", a press held for `insider.pray_hold_seconds` (1.5). A pointed thing shows two short lines (what it is, what it says) after a short delay. The page has its own sound in three parts, each with a small switch in the cave: music (a harp "fountain"; it rests while a break's music plays), the waterfall, and effects (a sound for every moment, and a prayer's sound for as long as Ennoia reads). With all on, the music plays at 50% and the waterfall at 30% of the effects' level: `docs/SANCTUM_SOUND.md`.

3. **The Still Pool page (redesigned November 30, 2026).** A painted cave that fills the window (the art comes from image AIs; the code only places it and moves it). Ennoia (named the Iron Saint until December 1, 2026), a statue with the Iron rank's marble mask and a steel halo, stands in the pool; water runs from her eyes. The Keeper kneels before her, in the moonbeam that falls through Ennoia's halo. Click the Keeper, or press Space: she prays. The lanterns come down to the pool's rim and go dark, the unused lotus turn to dust, the koi dive, and Ennoia thinks (the on-device model reads). With the answer the lanterns light and rise. One rule maps the reading: lanterns in the air are what works (a round one for the summary, a tall one for a peak window, a small one for a strength; the app picks the shape from the facts the lantern cites), koi in the water are setbacks (a big one cites a problem, a small one only things to watch, a calm one has its fix as an open quest), lotus on the water are next steps. "Release it as a Quest" on a lotus makes the quest: the lotus turns to gold dust that drifts to Ennoia's palms, her bead flares, and light falls on the Keeper's face. Nothing is drawn over the world to mark a thing: what is pointed at or open only grows brighter (a koi turns gold). One card of stone and gold on the right (from the bottom on a narrow window) shows the whole reading; a row at its top shows one part (What works, Setbacks, Next steps, Big Ideas, The count, Past); a click on a thing in the cave opens its part with its item in front, and a pointer on an item lights its thing. Each reading is saved in the event log as written (Swift-only event), so it never changes; Undo takes it back. A lantern's shape, a koi's look and whether a lotus is released are worked out each time from the facts and the open quests, never stored. With Apple Intelligence off, Ennoia is silent and the count still shows. A reading needs at least 5 wins in the 4 weeks. Keys: Space, the arrows, Return, Esc, S (the whole reading).
4. **Big Idea Log.** In the card's Big Ideas part: capture a long-term goal (title, why, optional someday date). Ask Ennoia for 3 to 5 first steps (a title, a size, a first action); untick the ones you don't want, pick a Champion, and release them as quests (Ennoia's bead flares once); Mark done, Archive, Reopen. Big Ideas have no object in the cave.
5. **Weekly Checkup.** Reflect shows the last reading's setbacks, read only.
6. The Python engine skips these events (`apple/tools/parity.py` lists them as Swift only), like the mood check.

## 5. Screens

1. **Home:** the pinned Checkup card, the Today list (section 4d), the Balance meter (section 4i), and Champion cards. Each card shows the rank crest, marks, mastery level, and weekly streak flame, with a Play button.
2. **Match screen:** a full-screen timer with a circular ring, the quest's next physical action, and an optional note.
3. **Outcome screen:** Shipped, Progress, or Stuck, in one tap (section 4m).
4. **Victory screen:** after each win. Animated LP gain, mark fill, and streak update. 3 seconds or less, and the user can skip.
5. **Champion profile:** skill tree, calendar heatmap, weekly bar chart, match history, blocker log, mastery path, and best rank ever.
6. **Create Champion:** name, icon, color, Role, Banked.md section, weekly goal, default match length.
7. **Deadlines:** deadline cards with pace bars, Busy days, and the Clash button (section 4q).
8. **Stats:** the Stats page and saved recaps (section 4l).
9. **Weekly Checkup:** the 4-step flow (section 4p).
10. **Season page:** current ranks, season history, badges, and the unlock timeline (sections 4f and 4o).
11. **Collection:** unlocked and locked items with their unlock rules (section 4o).
12. **Codex:** the rulebook (section 4h).
13. **Settings:** shift schedule, sleep window, prime hours, capacity, Trello link, iCloud folder, Obsidian folder, notifications (all off by default).

## 6. Visual style

- Dark navy or near-black background. Gold (#C8AA6E) for accents. One soft secondary color per Champion. Each season theme (section 4o) changes the accent details, not the base navy and gold.
- Art deco shapes: thin gold lines, stepped corners on cards.
- Fonts: a serif display font for titles (for example Cinzel or Marcellus), a clean sans font for data (for example Inter).
- Lots of empty space. Only one main action on each screen.
- Rank crests: original geometric badges, one shape per tier, which get more detailed at higher tiers.

## 7. Animations

- Victory: the crest fades in, a gold light passes across it, and the LP number counts up.
- Rank promotion: a longer animation (about 2 seconds). The old crest breaks apart and the new crest forms.
- Streak flame: a small, gentle flicker. It grows each week the streak continues.
- Use spring easing. Respect the system's reduce-motion setting.
- Sound effects in every part of the app, on by default, with a volume and a switch per kind (docs/SOUND.md; Will's choice, November 23, 2026).

## 8. Tech stack

- Desktop app: Tauri (Rust shell) + React + TypeScript + Vite.
- Styling: Tailwind CSS. Animation: Framer Motion.
- Storage: an append-only event log in iCloud Drive as the source of truth (section 4n), and a local SQLite database built from it (through the Tauri SQL plugin).
- Charts: Recharts or a hand-built SVG heatmap.
- Export and import: one JSON file for backup.

SQLite tables (all rebuilt from the event log): champions, matches (champion_id, start, end, minutes, outcome, note, lp_earned), weeks (champion_id, week_start, goal, goal_met, frozen), tree_nodes, tasks, care_actions, deadlines, busy_days, clashes, checkups, seasons, season_snapshots, year_snapshots, shields, unlocks, changelog.

## 9. Build stages

Build and test each stage before you start the next.

1. **Stage 1, Core loop:** create a Champion, run the match timer, pick the outcome, save every action as an event in the event log (section 4n), build the SQLite tables from it, and show a simple list. Set up config/rules.json and locales/en.json from day one.
2. **Stage 2, Scoring:** add LP, the daily cap, ranks, marks, mastery, both streak types, and shields. **Then stop and use Stages 1–2 for 2 weeks (section 4g) before going on.**
3. **Stage 3, Home and style:** show 2–3 mockups first (section 11). Then build the Today list, quests, skill trees, Champion cards, dark art deco theme, fonts, and crests.
4. **Stage 4, Victory and animations:** the outcome and victory screens, mark and promotion animations, and the streak flame.
5. **Stage 5, Vitality and Balance:** care actions, the Balance meter, account level, and the focus, sleep, and overload guards (section 4i).
6. **Stage 6, Stats and Weekly Checkup:** the Stats page, Weekly Recap, and Checkup (sections 4l and 4p).
7. **Stage 7, Deadlines and real life:** pace lines, Busy days, the capacity check, and Clash with Recovery week (section 4q).
8. **Stage 8, Seasons:** automatic season change, resets, placements, snapshots, Season Recap, Year Wrapped, themes, and unlocks (sections 4f, 4l, 4o).
9. **Stage 9, Codex and polish:** the Codex, keyboard shortcuts, weekly backup, menu bar quick start, Banked.md export, Trello import, URL scheme for NFC, and macOS Focus.
10. **Stage 10, iPhone:** Phase A Shortcuts, then Phase B companion app later (section 4n). Phase A can move up to right after Stage 2 if Will wants phone logging early.

## 10. Rules for the AI builder

- Ask before you add a feature that is not in this file.
- Write tests for the scoring and streak logic first. Those rules must be exact.
- Keep the code in plain English: clear names and short comments that explain why.
- After each stage, give a short summary and the commands to run the app.

## 11. How to run a fully AI-built project

Will does not write code. The AI agent writes all code, and Will tests each stage by clicking through it.

1. Create an empty folder and a Git repository. Save this doc in it as SPEC.md.
2. Add a short agent file (CLAUDE.md for Claude Code, AGENTS.md for Codex, GEMINI.md for Gemini). It says: "Read SPEC.md first. Build one stage at a time. Follow section 4k. Ask before you add anything not in SPEC.md."
3. Start each stage in a new agent session with: "Build Stage N from SPEC.md. Write the tests first. Stop when the stage meets 'Done means'."
4. The agent makes a Git commit after each working step, so any mistake can be undone.
5. At the end of each stage, the agent gives: test results, the commands to run the app, and a click-path demo. Will runs the demo. If something feels wrong, Will describes it in plain words, and the agent fixes it.
6. Before Stage 3, the agent shows 2 or 3 small visual mockups of the Home screen. Will picks one, and that look becomes the style for every screen.
7. Use the cheaper model for normal stages. Switch to the strongest model only when the agent is stuck twice on the same problem.
