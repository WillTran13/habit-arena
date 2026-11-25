# Error patterns

The kinds of bugs Habit Arena has had, where each could come back, and the check that catches
it. Read this before you change the match loop, Today, or breaks: they are the three most used
features (section 2). Written on November 25, 2026, from the fixes of the past week.

## 1. The patterns

| # | Pattern | What it looked like | The check |
|---|---|---|---|
| P1 | **One rule, many doors** | A rule held at one way in, not at the others. A break and a match could overlap: Space was stopped, the menu bar, the Dock menu and Shortcuts were not (b952658). | Put the rule in the one function every door passes (`startMatch`, `beginMatch`, `post`). Then list the doors and test each one. |
| P2 | **The UI copies an engine rule** | The node chip had its own copy of the WIP limit. When a Champion could run branches side by side, the engine changed and the chip had to change too (95f9b0b). | Keep the engine's words in the copy (same SQL, same order). Test the copy with the engine's own cases. |
| P3 | **Python and Swift disagree** | Python took a list as a stretch goal; Swift did not. | `./build.sh verify` (parity on every case, the commands scripts, the fuzz scripts). A new field goes in `tools/fuzz.py` the same day. |
| P4 | **The wrong number on screen** | The Victory screen showed Embers equal to LP; it needed `reward_points` (rank revamp). | Name every number in the result (`lp_earned`, `reward_points`), never reuse one for another. Look at a shot of the screen. |
| P5 | **Feedback that does not match the outcome** | A win with 0 LP played the win fanfare (427a160). "Only 1 node can be In Progress" did not say which node (5a69c59). | Every sound and toast reads the result, not the action. A refusal names what blocks it. |
| P6 | **Demo or test data breaks the rules** | The demo had 3 nodes In Progress; a test expected the old node bonus of 40; a fixture went stale. | The demo generator runs the rule checks (`tests/test_rank_revamp.py`). After a rule change: `tools/contract.py update`, `tools/analytics_reference.py --fixtures`. |
| P7 | **Time boundaries** | The break scenes jumped at midnight UTC (4 or 5 PM in California). A free break that was over kept "Take a break" out of every menu until its Done. | Test at 04:00 (the day), Monday 04:00 (the week), midnight UTC, a season's first day, and "over" against "running". |
| P8 | **Screens on top of each other** | Match Found could open over a running break; the season opening could cover a match. | One rule per overlay: what it may cover. `maybeReveal` checks before and after its wait (`revealQuiet`). |
| P9 | **Keys go to the wrong place** | One-key shortcuts died when the Codex search held the cursor. | `TextEntry.active` and `FieldExit`; the self-test types and presses keys (`./build.sh selftest`). |
| P10 | **A write in read-only (shadow) mode** | An earned break's Done writes care points; it had to be off in shadow mode, while a free break's Done (no write) stays on. | `AppModel.doneWrites` and `.writes(model)` on every button that writes. |
| P11 | **AppKit loops in a drawing run** | A shots run switched pages ten times a second and fell into a window resize loop (b313, b314, b318). | Shots draw offscreen (`ImageRenderer`); the window never opens in a shots run; a watchdog ends the run. |
| P12 | **Stale state after a wait** | Code reads `state` or `recall` after an `await`, and it changed in the wait. | Check again after every `await` that can take time. Drop a read that a write overtook (`refresh`, see 3.2). |
| P13 | **Text that no longer fits** | The DEMO chip pushed "HABIT ARENA" onto two lines. | Look at the shot at the smallest window size (980 x 680). Long Champion and season names must wrap or shorten, never overlap. |
| P14 | **A generated asset that is wrong** | ComfyUI made iron as tiles, then with flowers; gold leaf as real leaves; glass with seams. | Look at every generated asset in a contact sheet before use. Keep the seed and the tool (`tools/season_art.py`). |
| P15 | **A tool that fails quietly** | A replacement that was not found stopped the whole edit; a test suite failed for the machine's small disk, not the code. | Tools stop loudly on a miss. Read the failing test's reason before you trust a red or a green. |

## 2. The three most used features, and their doors

| Feature | The doors (every way in) | The one place they pass |
|---|---|---|
| **The match loop**: start, the arena clock, pause, finish, the Victory screen | Space on Today, 1 to 5, the Start match button, a quest's play button, a Champion's Play, a deadline's start, the menu bar panel, the Dock menu, the Shortcuts actions, Match Found's buttons | `startMatch` (offers Match Found), `beginMatch` (writes), `finishMatch`, `post` |
| **Today's quests**: Done, make main, add, quick capture, undo | Today's rows and the hero card, the menu bar panel's rows, a deadline step, Capture (⌘K and ⌥⌘K), N, ⌘Z | `completeQuest`, `capture`, `undo`, `post` |
| **Breaks**: the earned break, the long break, the free break | The break card after a win, the menu bar panel, the Dock menu, the break screen's Done and Skip, a new match (it ends a waiting break) | `startRecall`, `startFreeBreak`, `finishRecall`, `skipRecall`, `beginMatch` |

## 3. The review of November 25, 2026: what most likely goes wrong next

### Fixed now

1. **A double click wrote twice (P1, P12).** The engine writes every command it gets. A quest's
   Done pressed twice made two "quest done" lines; an earned break's Done pressed twice gave its
   points twice. Only some buttons had a busy flag. Now `post` drops the same one-shot write
   (same path, same body) within a second, or while the first still runs
   (`AppModel.oneShotWrites`). One place, every door. Undo, redo and settings are not on the
   list: pressing them twice is meant.
2. **A refresh could undo what you just did on screen (P12).** A refresh (once a minute, or
   when the iPhone writes) asks the engine for the state. If you click Done while it waits, it
   can get the state from before your click and show it after. The quest comes back for up to a minute, or the arena
   closes right after its match started. Now a refresh whose read was overtaken by a write is
   dropped.
3. **A break's Done after the break ended (P12).** `finishRecall` now does nothing when there is
   no break. A Done queued behind the first used to log the break's points again.
4. **The season opening after its wait (P8).** `maybeReveal` checks again after it loads the
   season. A match or a break can start in that wait.
5. **The Outcome sheet's Save** now ignores a second press while the first runs.

The checks are in the shots run (`./build.sh shots`, shots.txt): the same care action twice in
a row, twice at once, another one after it, and a break's Done twice.

### Watch list (not changed: each needs your decision or a real case)

| Risk | Why it matters | What to do |
|---|---|---|
| A match keeps running while the Mac sleeps | SPEC section 4 says the clock uses start and end times, so a closed lid counts as match time. Its LP is capped by the planned time. | Fine by the spec. If it ever feels wrong, pause a running match when the Mac sleeps. |
| The first campaign season starts on January 1, 2027, 04:00 | The palette, the season look and the season opening all change on one refresh. | The look is drawn for all thirty seasons (`./build.sh lookshots`). Open the app that morning and look once. |
| An iPhone write and a Mac write at the same moment | Both logs merge; each device writes its own file. | The parity cases cover the merge. Watch for a quest done on both. |
| A text field in a sheet and Space | Space types in the field (right). A field that keeps the cursor after its sheet closes would eat Space. | The self-test covers the Codex search. Add any new page field to it. |
