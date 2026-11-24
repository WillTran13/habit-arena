# Algorithm research for Habit Arena

November 23, 2026. Will asked: "Help me brainstorm and research on what additional algorithm that would be great for a habit tracking app like this. Write an .md file with the detail of your research. Explore all the ideas." This file is the research report from that run. The build plan that maps it onto the code is `docs/ALGORITHM_PLAN.md`. Section "Review notes" near the end lists the points the build plan corrects or makes exact.

---

The best next algorithms for Habit Arena are small, honest Bayesian and smoothing models. Build these first:
- humane streak repair
- a "chance to hit the weekly goal" forecast
- a habit-strength meter
- a focus load model (Fitness / Fatigue / Form)
- a personal planning-bias correction

Leave heavy machine learning and fully automatic "insights" for later.

## TL;DR

- **Build first (small effort, high value):** streak repair with grace days and a "never miss twice" rule, a weekly-goal probability forecast, a habit-strength meter shaped like the Lally curve, data-quality checks, and fresh-start restart moments. All are deterministic, cheap, and fit the existing rules.json and Codex.
- **Build next (medium effort, high value):** a Banister-style focus load model (Fitness, Fatigue, Form, plus monotony and strain), learned prime hours with Beta-Binomial shrinkage, planning-fallacy correction with Monte Carlo deadline forecasts, and an adaptive "Goldilocks" weekly goal. These turn the event log into guidance that protects health.
- **Treat with care:** acute:chronic workload ratio, automatic correlation "insights", ultradian-rhythm break timing, variable-ratio rewards, rank decay, and any learning notification policy. The evidence is weak or the risk of anxiety, false findings, or gaming is high.

## Key findings

### What the research says, in short

- **Habits take long and vary a lot.** Lally and colleagues (2010) followed 96 people for 12 weeks. The median time to reach 95% of the automaticity plateau was 66 days. The range was 18 to 254 days. This median comes only from the 39 people whose data fit the curve well. Missing one chance to do the behaviour did not materially change the curve. A 2024 systematic review (Singh and colleagues, 20 studies, 2,601 people) found medians of 59 to 66 days and an individual range of 4 to 335 days. Only 4 of its studies measured time to habit directly. So "21 days" is a myth, and "66 days" is also not a rule.
- **Broken streaks hurt, and repair helps.** Silverman and Barasch (2023, Journal of Consumer Research, seven studies) found that a log showing an intact streak raises later engagement compared with a log showing a broken streak. The harm grows when people blame themselves. The harm shrinks when people can "repair" the streak.
- **Restart moments work.** Dai, Milkman and Riis (2014, Management Science) found that searches for "diet" rose 14.4% at the start of a new week. Gym visits and goal commitments also rose after temporal landmarks (a new week, month, or birthday).
- **Short breaks help mood more than output.** A meta-analysis (a study that combines many studies) by Albulescu and colleagues (2022, PLOS ONE, 22 studies) found small effects of breaks of 10 minutes or less on vigor (d = 0.36) and fatigue (d = 0.35). The effect on performance was not significant (d = 0.16). Longer breaks gave larger performance gains.
- **Fixed break schedules may beat "I will break when I feel like it".** Biwer and colleagues (2023, 87 students) found that self-regulated breaks led to longer study blocks, more fatigue and distraction, and similar task completion. Later studies show mixed results. So the evidence is moderate, not strong.
- **Load models from sport transfer well, but one ratio does not.** The Banister impulse-response model (1975) is the base of Strava's "Fitness & Freshness". It uses a slow fitness term (about 42 days) and a fast fatigue term (about 7 days). Foster (1998) defined training monotony (mean daily load divided by its standard deviation) and strain (weekly load times monotony). The acute:chronic workload ratio (ACWR) has serious statistical problems (Impellizzeri and colleagues, 2020).
- **If-then plans work, but less than first claimed.** Gollwitzer and Sheeran (2006, Advances in Experimental Social Psychology, 94 tests with 8,461 participants) found d = 0.65 for goal attainment. A 2024 update over 642 tests (Sheeran, Listrom and Gollwitzer, European Review of Social Psychology) reports effects of .27 ≤ d ≤ .66 across cognitive, affective and behavioural outcomes.
- **Expected tangible rewards can reduce intrinsic motivation.** Deci, Koestner and Ryan (1999, 128 studies) found that engagement-contingent, completion-contingent and performance-contingent rewards lowered free-choice motivation (d = −0.40, −0.36, −0.28). Positive informational feedback raised it (d = 0.33). This matters for Embers and LP.
- **People underestimate their time.** Buehler, Griffin and Ross (1994) asked 37 thesis students for their best estimate. They predicted 33.9 days on average but took 55.5 days. Only 29.7% finished by their own best estimate.
- **Nudges fade.** In HeartSteps (Klasnja and colleagues, 2019, Annals of Behavioral Medicine, 44 adults enrolled, 42 days), an activity suggestion raised the next 30 minutes of steps by 14% (35 additional steps over the 253-step average, p = .06). The effect could no longer be detected by about day 29.

### Ranked top 15 recommendations (value versus effort)

| Rank | Idea | Value | Effort | Why it ranks here |
|---|---|---|---|---|
| 1 | Streak repair: grace day, "never miss twice", repair quest | High | Small | Strong evidence (Silverman and Barasch; Lally). Removes anxiety. Uses existing streak data. |
| 2 | Weekly-goal probability forecast | High | Small | Turns "am I on track?" into one honest number. Simple Bayesian maths. |
| 3 | Data-quality guard (robust z-score, overnight timer) | High | Small | Protects every other number. Event sourcing makes fixes clean. |
| 4 | Habit-strength meter (smoothed repetition) | High | Small | Shows progress without the 21/66-day myth. |
| 5 | Fresh-start restart moments | Medium-High | Small | Good evidence, free to build, fits seasons and Mondays. |
| 6 | Adaptive "Goldilocks" weekly goal | High | Small-Medium | Keeps goals hard but reachable. Never raises after a strained week. |
| 7 | Focus load: Fitness / Fatigue / Form + monotony and strain | High | Medium | The Strava idea for focus. Gives an early burnout signal. |
| 8 | Planning-bias correction + Monte Carlo deadline forecast | High | Medium | Fixes the planning fallacy with the user's own history. |
| 9 | Learned prime hours (Beta-Binomial by day type and time block) | High | Medium | Replaces fixed rules with data, keeps rules as the prior. |
| 10 | If-then planner (implementation intentions) | Medium | Small | Good evidence, very cheap, no scoring change. |
| 11 | Personal records and "ghost of last week" | Medium | Small | Strava-style motivation, competes only with past self. |
| 12 | Fair-share Champion suggester (deficit round robin) | Medium | Medium | Keeps life areas near intended shares. |
| 13 | Slump detector (CUSUM or Bayesian online change-point) | Medium | Medium | Finds real shifts in focus or mood early. |
| 14 | Sleep regularity score, shift-aware | Medium | Medium | Strong cohort evidence. Needs sleep times. |
| 15 | FSRS review scheduler for study quests | Medium | Large | Best spaced repetition model, useful for the master's course. |

### Comparison table of all ideas

| # | Idea | Area | Value | Effort | Data already recorded? |
|---|---|---|---|---|---|
| 1 | Habit-strength meter | Habit strength | High | S | Yes (matches, care actions) |
| 2 | Monthly self-report automaticity check (SRBAI, 4 items) | Habit strength | Medium | S | No (new check-in event) |
| 3 | Grace day / repair quest / "never miss twice" | Streaks | High | S | Yes |
| 4 | Fresh-start restart moments | Streaks | Medium-High | S | Yes (calendar) |
| 5 | Streak-anxiety guard (hide counter option, gentle copy) | Streaks | Medium | S | Yes |
| 6 | Adaptive Goldilocks weekly goal | Adaptive goals | High | S-M | Yes |
| 7 | Glicko-style user-versus-task difficulty | Adaptive goals | Low-Medium | M | Partly (outcomes) |
| 8 | Rested bonus after time away | Adaptive goals | Medium | S | Yes |
| 9 | Learned prime hours | Best hours | High | M | Yes |
| 10 | Thompson-sampling slot suggestion | Best hours | Medium | M | Yes |
| 11 | Focus Fitness / Fatigue / Form | Load | High | M | Yes |
| 12 | Monotony and strain | Load | Medium-High | S | Yes |
| 13 | Shift-aware sleep regularity index | Load / health | Medium | M | Partly (needs bed and wake times) |
| 14 | Slump detector (CUSUM, BOCPD) | Load | Medium | M | Yes |
| 15 | Adaptive break length | Breaks | Medium | S | Yes (pause checks, energy) |
| 16 | Weekly-goal probability | Forecasting | High | S | Yes |
| 17 | Personal estimation bias per task type | Forecasting | High | M | Partly (needs estimate field) |
| 18 | Monte Carlo deadline forecast | Forecasting | High | M | Yes (throughput) |
| 19 | Moore-Hodgson and least-slack planner modes | Scheduling | Medium | S | Yes |
| 20 | Fair-share Champion suggester | Allocation | Medium | M | Yes |
| 21 | Rule-based notification policy (JITAI-style) | Interventions | Medium | M | Partly |
| 22 | FSRS review scheduler | Spaced repetition | Medium | L | No (review events) |
| 23 | Insights engine with false-discovery control | Insights | Medium | M | Yes |
| 24 | N-of-1 A/B week experiments | Insights | Medium | M | Yes |
| 25 | Data-quality guard | Anomalies | High | S | Yes |
| 26 | Personal records and ghost pacing | Records | Medium | S | Yes |
| 27 | Weekly-state clustering for play styles | States | Low-Medium | M | Yes |
| 28 | Hidden Markov model states (flow, slump, recovery) | States | Low | L | Yes |
| 29 | Embers economy simulator | Economy | Medium | M | Yes |
| 30 | Quick-capture Champion classifier and duration guess | Text | Medium | M | Yes (quest text) |
| 31 | If-then planner | Motivation | Medium | S | No (new plan event) |
| 32 | Temptation bundle tag | Motivation | Low-Medium | S | No (new tag) |

S = small, M = medium, L = large.

## Details

### Shared engineering rules for every new algorithm

These rules keep the "engine contract" intact between Python and Swift.

- **Pure functions of events plus rules.json.** No wall-clock reads inside the math. Pass "now" as an argument.
- **Fixed rounding.** Compute in 64-bit floats, then round outputs to a fixed number of decimals (for example 3) before display and before parity tests. Avoid library functions whose last bits differ between platforms (for example log-gamma). Use closed forms or tables.
- **Seeded randomness only.** For Monte Carlo, implement the same small generator in both engines (for example SplitMix64 or PCG32) and seed it from a hash of the week id. The same events then give the same forecast.
- **Explainability.** Each new number gets a Codex entry with the formula, the parameters from rules.json, and one worked example.
- **Health first and no rank harm.** None of the new models may lower LP or rank. They may only show information, suggest, or add bonuses.
- **Cold start.** Each model has a prior from rules.json. It shows "not enough data yet" until a minimum sample size.

### 1. Habit strength and automaticity

**Idea 1: Habit-strength meter.**
- *What:* A 0 to 100 bar per habit (each Champion and each care action) that shows how "automatic" the routine probably is.
- *Why:* Lally and colleagues (2010) showed automaticity grows along an asymptotic curve (fast early gains, then a plateau). The time to plateau varies from weeks to most of a year. One missed day did not matter much. Singh and colleagues (2024) confirm the wide spread. The evidence for the curve shape is moderate. The evidence for any fixed day count is weak.
- *How:* Use an exponential smoothing of daily repetition (exponential smoothing means a running average where old days count less and less). Let x_t = 1 if the habit was done on day t in its planned context, else 0. Then H_t = H_{t−1} + α·(x_t − H_{t−1}). Default α = 0.05 (a half-life of about 14 days). This gives the same asymptotic shape as the Lally model, A·(1 − e^(−kt)). Show H_t × 100. Only planned days count. Off days and rest days are skipped, not counted as misses. A single miss lowers H by only 5%, which matches "one miss does not matter".
- *Cold start:* Start at H = 0. Show a range, not a promise: "People in studies took 18 to 254 days. You are at 42/100."
- *Data:* Already recorded (matches, care actions, day types).
- *Fit:* Deterministic and configurable (α in rules.json). Show it on the Champion page and in the weekly checkup. It does not affect LP.
- *Risks:* Users may read it as a real psychological measure. Label it "repetition consistency", not "automaticity".
- *Effort / value:* Small / High.

**Idea 2: Monthly automaticity check (SRBAI).**
- *What:* Once a month, ask four short questions per main habit (the Self-Report Behavioural Automaticity Index, which is the automaticity part of the Self-Report Habit Index). For example: "I do this without having to consciously remember."
- *Why:* Lally and colleagues measured habit this way. It is the standard tool in habit research.
- *How:* Mean of 4 items on a 1 to 7 scale. Plot it next to the meter. If the two disagree for 2 months, the Codex explains that repetition is not the same as automaticity.
- *Data:* New "checkin.srbai" event.
- *Risks:* Survey fatigue. Keep it monthly and skippable.
- *Effort / value:* Small / Medium.

### 2. Humane streak mechanics

**Idea 3: Grace day, repair quest, and "never miss twice".**
- *What:* A missed day does not break the streak at once. The user gets until the end of the next day to "repair" it with a slightly larger action.
- *Why:* Silverman and Barasch (2023) found that broken streaks lower later engagement, more so when the person blames themselves, and that repair options reduce this harm. Lally found one miss had little effect on habit formation. Duolingo's own tests found that a "Streak Wager" raised day-7 retention by 14%, the largest of its significant gains at day 1, 7 and 14 (Kai Herng Loh, Duolingo blog, 2017). The same post reports that learners who binge on lessons were "much more likely to abandon the app" than learners who pace themselves. Evidence is moderate to strong, though much of the product data is company-reported.
- *How:*
  - State machine per streak: ACTIVE → AT_RISK (one planned day missed) → ACTIVE (repaired) or BROKEN (second miss in a row).
  - Repair rule: on the next day, do the normal action plus a repair bonus (default: one extra match of at least 10 minutes, or one extra care action). Store as "streak.repaired".
  - "Never miss twice" is the rule itself: two misses in a row break the streak. Shields still work as before.
  - Weekly streak: allow one "repair week" per season if the following week reaches 120% of goal.
  - Days marked as health (sick, short night after a quick return) count as "excused" and are not misses. Deadlines and busy days never cause a miss.
- *Data:* Already recorded.
- *Fit:* Deterministic. Parameters in rules.json. Menu bar shows a calm "Repair today" chip, not a red alarm. The Codex explains the rule.
- *Risks:* Too much forgiveness can empty the streak of meaning. Cap repairs (for example 2 per month). Never send "You broke your streak!" messages; Silverman and Barasch advise against highlighting broken streaks.
- *Effort / value:* Small / High.

**Idea 4: Fresh-start restart moments.**
- *What:* After a break or a bad week, the app offers a "new start" at a natural landmark: a Monday, the first day of a month, a season start, the first day after a shift block, or the start of a semester.
- *Why:* Dai, Milkman and Riis (2014) found more goal-directed behaviour after such landmarks. Evidence is moderate (field data, effects vary by landmark). The same paper notes motivation tends to fall as a period goes on.
- *How:* landmark(d) = true if d is Monday 04:00, month start, season start, semester start (from a user-set date), or the first work day after 2 or more off days. If the user had a miss streak of 3 or more days and landmark(d) is true, show a "New chapter" card. The card offers one small if-then plan and resets the visible "days since restart" counter. It never resets LP.
- *Data:* Already recorded, plus an optional semester date.
- *Risks:* Users may wait for Monday instead of starting today. Always show "or start today".
- *Effort / value:* Small / Medium-High.

**Idea 5: Streak-anxiety guard.**
- *What:* Options to hide the daily streak number, show weekly streaks only, and soften language.
- *Why:* The same loss aversion that makes streaks work also creates stress. Silverman and Barasch show the display alone changes behaviour.
- *How:* A rules.json flag "streakDisplay": "full" / "weeklyOnly" / "hidden". If mood is 1 or 2 on 3 of the last 5 logs, suggest the softer mode once.
- *Effort / value:* Small / Medium.

### 3. Adaptive goals and dynamic difficulty

**Idea 6: Adaptive "Goldilocks" weekly goal.**
- *What:* The weekly match goal adjusts to recent real performance, so it is hard but reachable.
- *Why:* Goal-setting theory (Locke and Latham) says specific, hard goals raise performance, but only when they are reachable. Flow theory (Csikszentmihalyi) links engagement to a balance of challenge and skill. The goal-gradient effect says effort rises near a goal, but the famous coffee-card study was small (n = 108). Evidence for the general idea is strong. Evidence for any exact percentage is weak.
- *How:*
  - Base = median of completed matches in the last 6 non-recovery weeks (median resists outliers).
  - Proposed goal G = round(Base × 1.05), with limits: G ≤ capacity from the work schedule, and |G − last goal| ≤ 2.
  - Health guard: if last week was "strained" or the overload warning fired, G = min(G, last goal). Never raise in a recovery week.
  - Target success rate: if the goal was met in 5 or 6 of the last 6 weeks, allow +1. If met in 2 or fewer, suggest −1.
  - The user always accepts or edits. The app only proposes.
- *Cold start:* Use the default weekly matches from capacity for the first 4 weeks.
- *Data:* Already recorded.
- *Fit:* Rank rewards control. The goal adapts to busy weeks, so busy weeks do not lower anything.
- *Risks:* Gaming (doing less to lower the goal). The median and the ±2 limit slow this down.
- *Effort / value:* Small to Medium / High.

**Idea 7: Glicko-style user-versus-task difficulty.**
- *What:* Each quest type gets a hidden "difficulty rating" and the user gets a hidden "skill rating" per Champion, like League's hidden MMR behind visible LP.
- *Why:* Glicko-2 (Glickman) adds a rating deviation (uncertainty) and a volatility to Elo. Default values are rating 1500, deviation 350, volatility 0.06, and a system constant τ between 0.3 and 1.2. The deviation grows during inactivity, so absence does not lower the rating, only the certainty. This is a humane alternative to rank decay.
- *How:* Treat each match as a game between the user (per Champion) and the quest type. Score 1 for Shipped, 0.5 for Progress, 0 for Stuck. Update once per week (a "rating period"). Use it only to suggest quest sizes ("This quest type is hard for you; split it into 2 steps").
- *Risks:* Outcome labels are self-reported, so the model is noisy. Never show it as a second rank.
- *Effort / value:* Medium / Low-Medium.

**Idea 8: Rested bonus after time away.**
- *What:* Like World of Warcraft's rested experience. After planned off days or a holiday, the first matches give a small LP bonus.
- *How:* Rested pool R grows by 1 match-worth per planned rest day (cap 3). Each new match uses one unit and gets +50% LP. Unplanned absence also fills the pool, but more slowly (0.5 per day), so returning is always rewarded, never punished.
- *Why:* This turns "coming back" into a positive event. It supports the fresh-start effect and avoids rank decay.
- *Risks:* Could reward skipping. Cap and slow fill prevent this.
- *Effort / value:* Small / Medium.

### 4. Learning the user's best hours

**Idea 9: Learned prime hours.**
- *What:* The app learns when the user really ships work, per day type (AM, PM, Full, Off) and time block.
- *Why:* Chronotype research describes a "synchrony effect": better performance at one's preferred time of day. The evidence is mixed. A 2025 systematic review (Chauhan and colleagues, Chronobiology International) found that over 80% of studies showed no main effect of chronotype. A synchrony effect appeared in 29 of 64 studies of adults aged 18 to 45, mostly for attention, inhibition and memory. A 2023 multiverse study in Collabra: Psychology found no robust general synchrony boost. So the population evidence is weak, which is exactly why the app should learn the user's own pattern instead of assuming one.
- *How:* Beta-Binomial model (a simple Bayesian model for a success rate). For each cell (day type × 2-hour block), count s = Shipped matches and n = all matches. Prior from rules.json prime hours: α0 = 2, β0 = 2 for normal blocks; α0 = 3, β0 = 2 for configured prime blocks. Posterior mean p = (α0 + s) / (α0 + β0 + n). Show the 80% interval. Mark a block as "learned prime" only when n ≥ 8 and the lower interval bound beats the day-type average. Use partial pooling: if a cell has few matches, shrink it toward the day-type average.
- *Shift work:* Index time by "hours since wake" as well as clock time, because a PM shift moves the whole day. Compare both models with the same counts and keep the one with better leave-one-week-out log score.
- *Data:* Already recorded.
- *Fit:* Replaces the fixed list only after enough data. Prime-time hit rate stays the same metric.
- *Risks:* Selection bias: the user may only start matches when feeling good. Show "Your data suggests" not "Your best time is".
- *Effort / value:* Medium / High.

**Idea 10: Thompson-sampling slot suggestion.**
- *What:* When the user plans the week, the app suggests a focus slot. Thompson sampling (draw one random sample from each block's Beta posterior and pick the highest) mixes "use the best known block" with "try other blocks".
- *Why:* HeartSteps used a contextual bandit with Thompson sampling for activity suggestions (Liao and colleagues, 2020).
- *How:* Seeded random draws (seed = hash of week id) keep it deterministic. Exclude blocks that break sleep window, bedtime cutoff, or quick-return rules.
- *Risks:* Random suggestions can feel arbitrary. Explain: "Trying Tuesday 14:00 to learn more."
- *Effort / value:* Medium / Medium.

### 5. Fatigue, load and burnout early warning

**Idea 11: Focus Fitness / Fatigue / Form.**
- *What:* Strava's "Fitness & Freshness" for mental work. Fitness is long-term focus capacity. Fatigue is recent load. Form is the difference.
- *Why:* The Banister impulse-response model (1975) models performance as fitness minus fatigue. Strava and TrainingPeaks use it with a 42-day fitness constant and a 7-day fatigue constant. It is well tested in endurance sport, with "varying success" in prediction. It has not been validated for cognitive work, so treat it as a descriptive tool.
- *How:*
  - Daily load L_d = Σ (match minutes × effort weight). Effort weight from the energy check: Low 0.8, Medium 1.0, High 1.2. Add work-shift hours × 0.5 so job load counts.
  - Fitness: CTL_d = CTL_{d−1} + (L_d − CTL_{d−1}) × (1 − e^(−1/42)).
  - Fatigue: ATL_d = ATL_{d−1} + (L_d − ATL_{d−1}) × (1 − e^(−1/7)).
  - Form: TSB_d = CTL_d − ATL_d.
  - Show bands: Form < −30% of CTL = "Heavy", −30% to −10% = "Building", −10% to +15% = "Steady", > +15% = "Fresh".
- *Cold start:* Start CTL and ATL at the mean daily load of the first 14 days. Hide the chart until 28 days of data.
- *Data:* Already recorded.
- *Fit:* Feeds the rest-day planner and the healthy-week check. It never lowers LP.
- *Risks:* Users may chase "Fitness" like a score. Do not reward CTL with LP.
- *Effort / value:* Medium / High.

**Idea 12: Monotony and strain.**
- *What:* A weekly flag for "same heavy load every day, no easy days".
- *Why:* Foster (1998) studied 25 athletes. Monotony = mean daily load / standard deviation of daily load over 7 days. Strain = weekly load × monotony. Illnesses clustered when athletes passed their own strain thresholds. Evidence is moderate and based on illness, not injury.
- *How:* Compute both each Monday. Flag "monotonous" if monotony > 2.0 (a common practitioner threshold). Flag "high strain" if strain > the user's own 90th percentile of the last 12 weeks. Suggest a light day, not a rest penalty.
- *Effort / value:* Small / Medium-High.

**Idea 13: Shift-aware sleep regularity.**
- *What:* A 0 to 100 score for how regular sleep timing is.
- *Why:* The Sleep Regularity Index (Phillips and colleagues, 2017) is the chance of being in the same state (asleep or awake) at two times 24 hours apart. In a UK Biobank study of 60,977 adults with more than 10 million hours of actigraphy (Windred and colleagues, 2024, SLEEP), sleep regularity predicted mortality more strongly than sleep duration. The National Sleep Foundation panel still says catch-up sleep has value, so this is not a strict rule.
- *How:* From bed and wake times, build a minute-level asleep/awake series. SRI = 200 × P(same state at t and t+24h) − 100. Compute it per 14-day window. For rotating shifts, also compute it within the same day type, so a regular PM pattern is not marked "irregular".
- *Data:* Partly. The app records "sleep in window". It needs bed and wake times (manual, or later from HealthKit on iPhone).
- *Risks:* Shift work makes the score low for reasons the user cannot control. Never tie it to LP. Show it only in the healthy-week check.
- *Effort / value:* Medium / Medium.

**Idea 14: Slump detector.**
- *What:* Detects a real change in focus hours, ship rate, or mood, not just a bad day.
- *Why:* CUSUM (cumulative sum control chart) is a classic method for finding shifts. Bayesian online change-point detection (Adams and MacKay, 2007) tracks the "run length", the time since the last change. With a constant hazard H = 1/λ, the chance of a change at each step is fixed.
- *How (CUSUM, simple):* Standardize weekly focus hours with the median and MAD of the last 12 weeks (MAD = median absolute deviation). S_t = max(0, S_{t−1} + (μ − x_t)/σ − k), with k = 0.5. Flag when S_t > h = 4. For mood, use the same on the weekly mean.
- *How (BOCPD, later):* Normal model with unknown mean, λ = 26 weeks. Flag when P(run length < 3) > 0.5.
- *Fit:* A flag opens a gentle weekly-checkup question ("Things look different since 2 weeks ago. Want to plan a lighter week?"). No LP effect.
- *Risks:* False alarms. Require 2 signals (for example hours and mood) or a high threshold.
- *Effort / value:* Medium / Medium.

**Avoid: the acute:chronic workload ratio (ACWR).** Impellizzeri and colleagues (2020, International Journal of Sports Physiology and Performance) showed that the ratio creates statistical artefacts, uses arbitrary windows, and lacks evidence for load management. Their later work found that random chronic loads predicted injury about as well as real ones. Use Fitness / Fatigue / Form and strain instead.

### 6. Break science

**Idea 15: Adaptive break length.**
- *What:* The Recall break and long break scale with how long and how hard the last block was.
- *Why:* Albulescu and colleagues (2022) found micro-breaks reduce fatigue and raise vigor, and longer breaks give more performance benefit. Biwer and colleagues (2023) found fixed schedules gave less fatigue and distraction than self-chosen breaks, though a later Flowtime study found Pomodoro breaks gave a faster rise in fatigue. The popular "ultradian 90-minute rhythm" and "52/17" rules have weak direct evidence for knowledge work. Treat them as myths for design purposes.
- *How:* Break minutes B = clamp(5 + 0.1 × (consecutive focus minutes − 25), 5, 20). If the energy check was Low or the pause check shows many pauses, add 5 minutes. After 90 minutes of total focus without a long break, suggest the long break. Keep the schedule fixed once a match starts, which follows the Biwer finding.
- *Data:* Already recorded.
- *Effort / value:* Small / Medium.

### 7. Forecasting and planning

**Idea 16: Weekly-goal probability.**
- *What:* "68% chance to reach your weekly goal by Sunday."
- *Why:* A probability is clearer than a pace bar. It also lets the app warn early without blame.
- *How:* Gamma-Poisson model (a Bayesian count model). For each remaining day d, look up the day-type rate λ_type = (a0 + matches on that type) / (b0 + days of that type), with a0 = 2, b0 = 1 as a weak prior. Sum the expected counts for the remaining days. The remaining count follows a negative binomial (a count model that allows extra spread). P(goal) = P(remaining ≥ goal − done). For parity, compute it with 10,000 seeded Monte Carlo draws, or with the exact negative binomial sum.
- *Fit:* Shown in the menu bar as a small percent, and on Today. Off days and planned rest days have low expected counts, so the forecast respects the work schedule.
- *Risks:* A low number may discourage. Show it with one action: "1 match today raises this to 81%."
- *Effort / value:* Small / High.

**Idea 17: Personal estimation bias per task type.**
- *What:* The app learns how much the user under-estimates each kind of quest.
- *Why:* Buehler, Griffin and Ross (1994): thesis students predicted 33.9 days and took 55.5. Only 29.7% finished on time. Reference-class forecasting (Kahneman and Lovallo; Flyvbjerg) corrects plans with the outcomes of similar past tasks. Evidence is strong.
- *How:* For each finished quest with an estimate E and actual focus time A, store r = ln(A / E). Per Champion and tag, keep the median r̃ and the spread. Shrink toward the global median: r̂ = (n·r̃_group + 5·r̃_global) / (n + 5). The corrected estimate is E × e^r̂. Show "You usually need 1.6× your guess for Thesis quests."
- *Data:* Partly. Quests need an optional estimate field. Actual time comes from matches linked to the quest.
- *Effort / value:* Medium / High.

**Idea 18: Monte Carlo deadline forecast.**
- *What:* "80% chance to finish this deadline by 12 March", based on real throughput.
- *Why:* Kanban teams forecast with resampled past throughput instead of guesses. It needs no model of task size, only history.
- *How:* Remaining work W in matches (bias-corrected from idea 17). For each of 5,000 seeded runs, walk day by day from today. For each day, draw a match count from the history of the same day type (last 8 weeks). Stop when the sum reaches W. Report the 50th and 85th percentile dates. Compare with the due date minus buffer days. This replaces or explains the "On track / Behind" status.
- *Effort / value:* Medium / High.

**Idea 19: More planner modes.**
- *What:* Add Moore-Hodgson (minimizes the number of late deadlines) and least-slack / critical-ratio views to the earliest-due-date planner.
- *Why:* Earliest due date minimizes the maximum lateness, but when overload is real, Moore-Hodgson gives the fewest late items. Critical ratio = (time left) / (work left) shows urgency. Weighted shortest job first (cost of delay divided by size) helps when deadlines have different importance.
- *How:* Moore-Hodgson: sort by due date; add jobs one by one; when the running total passes a due date, drop the longest job so far. Mark dropped jobs "needs a decision" (renegotiate or shrink), not "failed".
- *Effort / value:* Small / Medium.

### 8. Allocating time across life areas

**Idea 20: Fair-share Champion suggester.**
- *What:* The "next match" suggestion keeps Champions close to intended weekly shares (for example Course 40%, Work 30%, Side project 30%).
- *Why:* Deficit round robin and stride scheduling are standard fair-share algorithms from operating systems and networks. They are simple, deterministic and explainable.
- *How:* Each Champion i has a weight w_i. Deficit D_i += w_i × (minutes this week so far) / Σw − minutes_i. Suggest the Champion with the largest D_i that is allowed now (not past daily caps, not outside prime or energy rules). Deadline Clash overrides it.
- *Fit:* A suggestion only. It works with the 70/30 work/care target by treating care as one more "Champion" with weight 30.
- *Effort / value:* Medium / Medium.

### 9. Just-in-time adaptive interventions

**Idea 21: Rule-based notification policy.**
- *What:* A small set of reminders that fire only at good moments, with daily limits.
- *Why:* Nahum-Shani and colleagues (2018) define a JITAI (just-in-time adaptive intervention) by six parts: distal outcome, proximal outcome, decision points, intervention options, tailoring variables, and decision rules. Receptivity (the ability to receive and act on a prompt) is a key tailoring variable. HeartSteps showed a real but fading effect.
- *How:* Decision points: wake + 1 h, shift end + 30 min, 2 h before bedtime cutoff. Rules: send only if the day has no match yet, the user is not in a shift, the forecast (idea 16) is below 60%, and fewer than 2 prompts today. Rotate message types to slow habituation. Log "notif.sent" and "notif.opened" events so effects can be checked later.
- *Ethics:* One user means no randomized trial is needed. The user should still see every rule in the Codex and be able to turn it off. No guilt copy.
- *Effort / value:* Medium / Medium.

### 10. Spaced repetition for study

**Idea 22: FSRS review scheduler.**
- *What:* Study quests ("review lecture 5") get a next-review date based on a memory model.
- *Why:* FSRS (Free Spaced Repetition Scheduler) models each item with difficulty (D), stability (S, days until recall chance falls to 90%), and retrievability (R, recall chance now). In the open srs-benchmark from Anki review data, FSRS predicts recall better than SM-2 for nearly all users. SM-2 dates from 1987 and has only one "ease" number. Evidence is strong for flashcards. It is weaker for large topics like "a lecture".
- *How:* After each review, the user rates Again / Hard / Good / Easy. Use the published FSRS default weights. Retrievability in FSRS-4.5 and later follows a power curve, R(t) = (1 + (19/81)·t/S)^(−0.5). Schedule the next review when R falls to the target retention (default 0.9). Do not train weights on-device until there are many hundreds of reviews.
- *Data:* New "review" events.
- *Effort / value:* Large / Medium. A simpler Leitner box system (fixed intervals 1, 3, 7, 14, 30 days) is a Small first version.

### 11. Personal insights engine

**Idea 23: Insights with false-discovery control.**
- *What:* Weekly short findings such as "On days after 7+ hours of sleep, your ship rate was higher (62% versus 45%)."
- *Why:* Many tests on small data will produce false "findings". The Benjamini-Hochberg procedure controls the false discovery rate (the share of reported findings that are false).
- *How:* Pre-define a small list of pairs (sleep → ship rate, care CP → mood, shift type → focus hours, lag 0 and lag 1). For each pair, compute a permutation test p-value with a seeded shuffle (1,000 shuffles). Sort p-values. Keep findings where p_(i) ≤ (i/m) × q, with q = 0.10. Require n ≥ 20 days per group and an effect of at least 10 percentage points.
- *Phrasing:* "Linked with", never "causes". Add "This could be because of other things, like workload."
- *Effort / value:* Medium / Medium.

**Idea 24: N-of-1 A/B weeks.**
- *What:* The user runs a self-experiment, for example "morning focus first" in A weeks versus "evening focus" in B weeks.
- *How:* Randomize the order of 6 weeks (3 A, 3 B) with a seeded shuffle. Compare weekly ship rate with a simple randomization test. Report the difference and its interval at the end, not during.
- *Why:* Randomization is the only clean way to get causal answers for one person. This gives the "N-of-1 trial" design used in personalized medicine.
- *Risks:* Shifts and deadlines add noise. Six weeks give only a rough answer. Say so.
- *Effort / value:* Medium / Medium.

### 12. Anomaly detection and data quality

**Idea 25: Data-quality guard.**
- *What:* Finds suspicious events and suggests fixes: a timer left running overnight, a 6-hour match, a match during a shift, a duplicate event from two devices.
- *How:* Robust z-score z = 0.6745 × (x − median) / MAD per Champion. Flag |z| > 3.5. Hard rules: match crosses the bedtime cutoff, match longer than the "max match" from rules.json, or overlaps with another match. Suggest a correction as a new "match.corrected" event. The original stays in the log, so event sourcing stays clean and both engines rebuild the same state.
- *Effort / value:* Small / High.

### 13. Personal records and racing your past self

**Idea 26: Personal records and ghost pacing.**
- *What:* Strava-style "best efforts": most focus minutes in 1 day, 7 days, 28 days; longest run of shipped matches; best week for balance. A "ghost" line shows where the user was at the same time last week.
- *How:* Sliding-window maximum over daily totals (a deque gives O(n)). A record counts only if it obeys all health caps (bedtime, daily limit), so the user cannot set records by overworking. Ghost: cumulative matches by hour of week for last week, drawn as a dotted line on Today.
- *Risks:* Records can push overload. Add "healthy records" only, and add a "best balanced week" record.
- *Effort / value:* Small / Medium.

### 14. Data-driven play styles and states

**Idea 27: Weekly-state clustering.** Build a weekly feature vector (focus hours, ship rate, CP share, mood mean, prime hit rate, rest days). Standardize with medians and MADs. Run k-means with k = 4 and a fixed seeded start (k-means++ with a set seed). Name clusters by hand ("Sprint week", "Steady week", "Recovery week", "Scattered week"). Show it in the season recap. With fewer than 30 weeks the clusters are unstable, so keep the current rule-based play styles until then. Medium / Low-Medium.

**Idea 28: Hidden Markov model states.** A hidden Markov model (a model with unseen states that produce the data) could label days as flow, slump or recovery. With a few months of data, parameter estimates are unstable and hard to explain in the Codex. Large / Low. Postpone.

### 15. Rewards economy balancing

**Idea 29: Embers economy simulator.**
- *What:* An offline tool, like the existing LP "curve check", that simulates a season of Embers income and spending.
- *How:* Define 3 player archetypes from real past weeks (light, typical, heavy). Simulate 17 weeks with seeded sampling of real weeks. Track sources (LP, CP), sinks (shop, world projects), and price-to-income ratio. Check targets, for example "a typical week funds one small wish", "a heavy week earns no more than 1.5× a typical week" (so overwork is not paid), and "CP gives at least 30% of Embers".
- *Why:* Game economies inflate when sources grow faster than sinks. A simulator catches this before a rules change ships.
- *Effort / value:* Medium / Medium.

### 16. On-device text intelligence for quick capture

**Idea 30: Champion classifier and duration guess.**
- *What:* When the user types a quest, the app guesses the Champion and the expected matches.
- *How:* Multinomial naive Bayes on word tokens with Laplace smoothing (add 1 to each count). P(champion | words) ∝ P(champion) × Π P(word | champion). Show a guess only when the top probability > 0.7 and there are at least 5 past quests for that Champion. For duration, use the median matches of the 5 most similar past quests by TF-IDF cosine similarity (TF-IDF weights words that are frequent in this quest but rare overall). Apple's NaturalLanguage framework can do tokenization on-device, but the Python engine must match it, so use a simple shared tokenizer (lowercase, split on non-letters) for parity.
- *Privacy:* All on-device. No cloud.
- *Effort / value:* Medium / Medium.

### 17. Motivation science as guard rails

**Idea 31: If-then planner.**
- *What:* When the user creates a quest or a weekly plan, they can add "If [cue], then I will [action]". For example: "If I get home from a PM shift, then I do a 10-minute warm-up match on Deep Learning."
- *Why:* Gollwitzer and Sheeran (2006) found d = 0.65 across 94 tests with 8,461 participants. The 2024 update across 642 tests (Sheeran, Listrom and Gollwitzer) reports a range of .27 ≤ d ≤ .66 by outcome type. It is still one of the best-supported, cheapest techniques.
- *How:* Store "plan.ifthen" events with a cue type (time, place, after-shift, after-run). When the cue happens (for example a shift ends by schedule), show the plan once. Track the plan's hit rate.
- *Effort / value:* Small / Medium.

**Idea 32: Temptation bundle tag.**
- *What:* Tag a pleasant thing (a podcast, a game of League) as "only after a match" or "only during a run".
- *Why:* Milkman, Minson and Volpp (2014) found that gym visits rose up to 51% early when audiobooks were only available at the gym, but the effect faded after a holiday break. A large follow-up (Kirgios and colleagues, 2020, 6,792 people) found small effects from teaching the idea. Evidence is moderate and effects fade.
- *How:* A tag on wishlist items that unlocks after a match. Do not enforce it. Track use only.
- *Effort / value:* Small / Low-Medium.

**General guard rails for all ideas.**
- *Overjustification:* Deci, Koestner and Ryan (1999) found expected, contingent tangible rewards lower intrinsic motivation. So keep Embers informational and modest, and make feedback about competence ("You shipped 3 times this week") more visible than currency.
- *Goodhart's law:* "When a measure becomes a target, it stops being a good measure." Do not pay LP for metrics the user can inflate (for example raw minutes, CTL, or records).
- *Self-determination theory:* Support autonomy (the user accepts or edits every suggestion), competence (clear feedback), and relatedness (meal with people already counts).

### 18. Other ideas from products

- **Apple Fitness rings:** three simple daily rings (Focus, Care, Rest) are clearer than many numbers. Small / Medium.
- **Whoop / Oura readiness:** a morning "readiness" card that combines Form (idea 11), last night's sleep, and today's day type. Keep the formula public in the Codex, unlike these products. Medium / Medium.
- **Beeminder:** commitment with a "safety buffer" view (days of margin before a goal is missed). This fits deadlines well. Small / Medium.
- **Duolingo weekend amulet:** Duolingo saw weekend active users drop 5 to 10% and built a weekend pass. For Habit Arena, an "Off-day pass" for planned off days is already close to grace days.
- **Forest / Finch:** gentle, caring characters. The Champion could show "tired" art when Form is Heavy, as a soft health hint.

## Recommendations

### Suggested roadmap

**Phase 1: Quick wins (about 2 to 4 weeks of evenings)**
1. Data-quality guard (idea 25). Do this first because it protects every later number.
2. Streak repair, grace day and "never miss twice" (idea 3), with the anxiety guard (idea 5).
3. Weekly-goal probability (idea 16) in the menu bar.
4. Habit-strength meter (idea 1).
5. Fresh-start restart card (idea 4) and if-then planner (idea 31).
6. Monotony and strain (idea 12) in the weekly checkup.
7. Personal records with health caps (idea 26).

**Phase 2: Medium projects (about 1 to 2 months)**
1. Focus Fitness / Fatigue / Form (idea 11), feeding the rest-day planner.
2. Adaptive Goldilocks weekly goal (idea 6) and rested bonus (idea 8).
3. Learned prime hours (idea 9).
4. Estimation bias (idea 17) and Monte Carlo deadline forecast (idea 18), plus Moore-Hodgson mode (idea 19).
5. Fair-share suggester (idea 20) and adaptive breaks (idea 15).
6. Embers economy simulator (idea 29).

**Phase 3: Larger projects (after 6+ months of data)**
1. Slump detector (idea 14), then insights engine with Benjamini-Hochberg (idea 23), then N-of-1 weeks (idea 24).
2. Sleep regularity with HealthKit (idea 13).
3. FSRS reviews (idea 22), starting with Leitner boxes.
4. Quick-capture classifier (idea 30).
5. Rule-based notification policy (idea 21).
6. Weekly clustering (idea 27). Consider HMM (idea 28) only if clusters prove useful.

### For each new model, write one parity test first

Write a JSONL fixture of events, the expected outputs at 3 decimals, and run it in both engines. Add a "golden season" fixture that covers shifts, off days, deadlines and a repair.

## Caveats

### Ideas to avoid or treat with care

- **Acute:chronic workload ratio:** statistical artefacts and weak evidence (Impellizzeri and colleagues, 2020). Use Fitness / Fatigue / Form instead.
- **"21 days" or "66 days to a habit" messages:** both are myths as rules. Show ranges.
- **Rank decay for inactivity:** breaks the rule that rank rewards only what the user controls. Use rating uncertainty (Glicko idea) or a rested bonus instead.
- **Variable-ratio or random loot rewards:** they drive compulsive use, and expected tangible rewards can lower intrinsic motivation (Deci, Koestner and Ryan, 1999).
- **Automatic causal claims from correlations:** with one user and many variables, false findings are likely. Always use false-discovery control and soft wording.
- **Ultradian 90-minute cycles and "52/17" as fixed rules:** weak direct evidence for knowledge work.
- **Self-learning notification bandits:** effects fade (HeartSteps), and a learning policy is hard to explain and to keep identical across engines. Start with fixed rules.
- **Sleep or circadian scores that blame the user for shift timing:** shift schedules are outside the user's control. Show them only as health information.
- **Rewarding records or Fitness with LP:** this invites overwork and Goodhart effects.

### Limits of this research

- Much streak evidence comes from Duolingo's own blog posts and from secondary write-ups. These are company-reported numbers, not peer-reviewed trials.
- The synchrony-effect literature has inconsistent counts. The Chauhan 2025 abstract reports 29 of 64 studies, while its results section reports 22 of 45. Both show the effect is not universal.
- The later implementation-intention effect sizes (642 tests) come partly from secondary summaries. The 2024 meta-analysis reports a sample-weighted average of d = .36, and a secondary summary reports a publication-bias-corrected estimate of d = 0.15. Treat the planner as helpful but modest.
- Sports-load models (Banister, Foster) were built for physical training. Their use for focus work is an analogy that needs the user's own data to confirm.
- All default parameters in this report (α = 0.05, 1.05 goal growth, thresholds) are starting points. Put them in rules.json and tune them after one season.

## Review notes (checked against the code, November 23, 2026)

The research was written without the code in view. These points are where the build plan (`docs/ALGORITHM_PLAN.md`) is more exact or differs:

1. **Weekly-goal chance (idea 16).** Each day type has its own Gamma-Poisson rate, so each type gives its own negative binomial. Their sum is not one negative binomial. The plan sums them exactly by convolution, which needs no Monte Carlo and no log-gamma. The prior mean comes from the Champion's goal (goal ÷ 7 wins a day), because a fixed a0 = 2 means 2 wins a day, which is too high for one Champion.
2. **Habit meter (idea 1).** Champions have weekly goals, not planned days. The plan uses a weekly series for Champions (share of the goal met) and a daily series only for care habits.
3. **Streak repair (idea 3).** Shields already forgive misses on their own (`core/streaks.py`). The plan puts repair after busy days and Shields in the same day-by-day walk. Health days already exist as busy days.
4. **Deadlines already store `estimate_matches`** (idea 17). The estimation-bias model needs no new field for deadlines. Quests have a size, not a time estimate.
5. **The rest planner and the deadline planner are Swift-only** since switch day (`Planning/Rest.swift`, `Planning/DeadlinePlan.swift`). Work that feeds them is Swift work with Swift tests.
6. **Rounding for parity.** Python's `round()` rounds halves to even; Swift's `rounded()` rounds halves away from zero. The plan uses `floor(x × 1000 + 0.5) / 1000` in both.
7. **Match corrections (idea 25)** must never take a win away (SPEC 4k: never take LP away), so a corrected duration never goes below the 10-minute win line.
8. **Notifications (idea 21)** stay off until turned on (SPEC 4k: no alert the user did not turn on).
9. **The rested bonus (idea 8)** adds LP, so it changes the season curve. It needs Will's approval and a passing curve check.
10. **Learned prime hours (idea 9)** must not change the meaning of "prime-time hit rate" by surprise. The plan makes them opt-in.

## Sources

- Lally and colleagues (2010), habit formation modelling: https://limitlessretreats.de/en-US/research/papers/habit-formation-modelling-2010
- How habits are formed (Lally 2010 summary): https://instituteofinnertechnology.com/learning-hub/how-are-habits-formed-lally-et-al-2010/
- How long it takes to form a habit (research summary): https://getfitcraft.com/science/how-long-does-it-take-to-form-a-habit-research
- How long does it take to form a habit: https://psychologybybogdanova.com/publications/how-long-does-it-take-to-form-a-habit-what-research-shows/
- Habit formation, 66 days: https://consistencycalendar.com/science/habit-formation-66-days
- Promoting habit formation: https://www.cykelvaeksthuset.dk/media/az3linp0/promoting-habit-formation.pdf
- Singh and colleagues (2024) systematic review: https://www.mdpi.com/2076-328X/14/4/310 and https://ouci.dntb.gov.ua/en/works/7BYjKk39/
- Silverman and Barasch (2023), broken streaks: https://www.colorado.edu/business/faculty-research/2023/04/19/or-track-how-broken-streaks-affect-consumer-decisions and https://www.semanticscholar.org/paper/On-or-Off-Track:-How-(Broken)-Streaks-Affect-Silverman-Barasch/edfc39fd411eec3313d9a70bdf87acbd88d67bfc
- Streaks news summary: https://phys.org/news/2024-03-streaks.html
- Dai, Milkman and Riis (2014), the fresh start effect: https://static1.squarespace.com/static/5353b838e4b0e68461b517cf/t/53b17c1be4b09fe9f6e12f32/1404140571261/the-fresh-start-effect.pdf
- Fresh start effect summary: https://oriamind.com/blog/the-fresh-start-effect-the-science-of-new-beginnings/
- Duolingo, how streaks keep learners committed: https://blog.duolingo.com/how-streaks-keep-duolingo-learners-committed-to-their-language-goals/
- Duolingo streak write-up: https://hosdocumentary.com/articles/duolingo-streak
- Albulescu and colleagues (2022), micro-break meta-analysis: https://www.ncbi.nlm.nih.gov/pmc/articles/PMC9432722/ and https://www.semanticscholar.org/paper/%22Give-me-a-break!%22-A-systematic-review-and-on-the-Albulescu-Macsinga/c8adf55059d9d444f99fa13da599e6a2b536e271
- Pomodoro versus self-regulated breaks: https://www.scribd.com/document/711542604/Understanding-effort-regulation-Comparing-Pomodoro-breaks-and-self-regulated-breaks
- Break study follow-up: https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12292963/
- Training load metrics: https://hashiri.ai/knowledge/training-load-metrics-decoded
- Strava Fitness and Freshness: https://stories.strava.com/articles/how-to-use-stravas-fitness-and-freshness-tool and https://road-bike-training.com/blog/strava-fitness-score-explained/
- Foster (1998), monotony and strain: https://www.semanticscholar.org/paper/Monitoring-training-in-athletes-with-reference-to-Foster/59629df5a87418e5653956d54bf8630a102544ae
- Session RPE load: https://athloperformance.com/en/resources/guides/how-to-calculate-training-load-with-srpe
- Workload management basics: https://www.athletemonitoring.com/wordpress/wp-content/uploads/2017/06/Workload-Management-Basics.pdf
- Impellizzeri and colleagues (2020), ACWR pitfalls: https://github.com/jacquescorbytuech/running-knowledge-base/blob/main/sources/impellizzeri-2020-acwr-pitfalls.md
- Has the ACWR been debunked: https://www.globalperformanceinsights.com/post/has-the-acute-chronic-workload-ratio-been-debunked
- Deci, Koestner and Ryan (1999), rewards and intrinsic motivation: https://www.selfdeterminationtheory.org/SDT/documents/2001_DeciKoestnerRyan.pdf
- Buehler, Griffin and Ross (1994), the planning fallacy: https://web.mit.edu/curhan/www/docs/Articles/biases/67_J_Personality_and_Social_Psychology_366,_1994.pdf
- Glicko rating system: https://en.wikipedia.org/wiki/Glicko_rating_system, https://metricgate.com/docs/glicko-2-rating/, https://pkg.go.dev/github.com/toremify/rating-algorithms/glicko2, https://gist.github.com/gpluscb/302d6b71a8d0fe9f4350d45bc828f802
- Chronotype and time of day: https://www.tandfonline.com/doi/full/10.1080/07420528.2025.2490495 and https://online.ucpress.edu/collabra/article/9/1/88337/197502/The-Interplay-of-Time-of-day-and-Chronotype
- HeartSteps micro-randomized trial: https://academic.oup.com/abm/article/52/6/446/4733473 and https://www.researchgate.net/publication/327451781_Efficacy_of_Contextually_Tailored_Suggestions_for_Physical_Activity_A_Micro-randomized_Optimization_Trial_of_HeartSteps
- Sleep regularity index: https://dimesociety.org/wp-content/uploads/2024/04/Emerging-Measure-Sleep-regularity-index.pdf
- Bayesian online change-point detection: https://arxiv.org/pdf/0710.3742v1
- FSRS versus SM-2: https://lingokeep.com/blog/fsrs-explained, https://atomus.app/blog/fsrs-vs-sm2, https://imprimo.app/blog/fsrs-vs-sm2-why-your-flashcard-app-uses-outdated-algorithm
- Temptation bundling: https://nesslabs.com/temptation-bundling, https://www.getpositive.app/blog/temptation-bundling-research, https://www.researchgate.net/publication/346246007_Teaching_temptation_bundling_to_boost_exercise_A_field_experiment, https://shoptoothily.com/blogs/smileforward/temptation-bundling-katy-milkman
- Other papers and pages the research read: https://arxiv.org/pdf/2504.09759, https://bura.brunel.ac.uk/handle/2438/31067, https://arxiv.org/pdf/2601.00604, https://ctyeh.com/articles/14687?lang=en, https://arxiv.org/pdf/2503.14841, https://www.mdpi.com/2076-328X/16/7/1158, https://arxiv.org/pdf/1302.2544, https://www.sciencedirect.com/org/science/article/pii/S1438887125016279, https://arxiv.org/pdf/2011.08302, https://arxiv.org/html/2508.02817, https://arxiv.org/pdf/2411.10620, https://arxiv.org/pdf/2605.27767
- Example projects: https://github.com/kpsafvan/dashboarder, https://github.com/justinhojt/strava-viz, https://github.com/FC7-42/Fefe
