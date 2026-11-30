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
| P15 | **A tool that fails quietly** | A replacement that was not found stopped the whole edit; a test suite failed for the machine's small disk, not the code. The shots run set its own clock back to 2026 halfway, so a run for a later date showed 2026 in half its images. | Tools stop loudly on a miss. Read the failing test's reason before you trust a red or a green. A tool takes its clock from the run, never a date written in it. |
| P16 | **A screen made for dark only** | Match Found, Victory, the recap story and the wish moment draw their own dark screen, but took a light season's colors: dark text on dark. | Draw every overlay in a light season: `./build.sh lookshots` with a date in `build-output/look-dates` and `build-output/look-full` not empty. |
| P17 | **Counts of one** | "Daily streak: 1 days". | `AppModel.t` picks a key's `_one` form when `n` is 1. Give every new count text a `_one` form. |
| P18 | **Decoration that never stops** | The streak flames flickered forever and the rank crests' lights played forever: the window drew up to 120 times a second, a third of one core on Today and half on Champions, all day. | A moving thing plays for a few seconds (or while the pointer is on it), then rests. The self-test measures a page at rest (`cpu resting on today`, must be under 5%). |
| P19 | **A test copy writes your app's settings** | The demo copy, sandboxes, shots and the self-test share your app's ID, so its settings. A season self-test showed 2027-S1's opening and marked it seen for your app too: the opening would not have played on January 1. A notification switch turned in the demo turned yours. | Every saved mark goes through a prefix ("ha." for your app, "ha.dev." for copies): `stateKey`, `Seen.prefix`, `Notifier.prefix`, `SoundPlayer.prefix`. The self-test checks your app's mark is left as it was. |
| P20 | **A file in the cloud read as "no file"** | The phone scripts (docs/PHONE.md) would have taken an iCloud file iOS shows only as `.iphone.jsonl.icloud` for a missing file, and written a new one with only the new lines. | Before writing a file that others also hold, ask for it in every form (the file, its placeholder, the folder list) and download it; if that fails, wait. Never write a file you could not read. `phone/tests/test_phone.py` covers the placeholder and a failed download. |
| P21 | **A button for something the app already records** | Vitality had a Recall break button, but finishing a break already logged it; and a Planned rest day button, but the Schedule already knew the rest day. Two ways in for one fact: a tap could count it twice, and a missed tap lost it. | Before adding a log button, ask: does the app already see this happen? If yes, count it there and give it no button. Keep the hand-logged list in one place (rules.json `care_manual`), read by every door (Today, the menu bar, the Dock, Shortcuts, the phone), and let the engine refuse the rest (`checkManualCare`). |
| P22 | **A sound tied to a window, not to what it belongs to** | The break music stopped only when the break screen closed. A close with no window left (a display going to sleep) left it playing with nothing to stop it, and with the screen hidden there was no control for it (November 27, 2026). | A resource follows its owner: the music follows the break (BreakAmbience), not the screen. Every place that shows a running break (the screen, the pill, the menu bar) can mute it and set its volume. The self-test checks hide, mute, volume and Skip. |
| P23 | **A screen that waits for a write it does not need** | The match screen opened only after the engine had written the start. The engine does one thing at a time, so from a page still loading its own data (every page but Today) the start waited in line behind those reads: 390 to 535 ms on the demo data, more on a big log (November 30, 2026). | Show what the window already knows at once and let the write land behind it; a refused write closes the screen again (AppModel.pendingMatch). Self-test 2f: from every page the match screen is open before the start is written. |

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
   can get the state from before your click and show it after. The quest comes back for up to a
   minute, or the arena closes right after its match started. Now a refresh whose read was overtaken by a write is
   dropped.
3. **A break's Done after the break ended (P12).** `finishRecall` now does nothing when there is
   no break. A Done queued behind the first used to log the break's points again.
4. **The season opening after its wait (P8).** `maybeReveal` checks again after it loads the
   season. A match or a break can start in that wait.
5. **The Outcome sheet's Save** now ignores a second press while the first runs.
6. **A light theme: the dark moments were hard to read (P16).** Match Found,
   Victory, the recap story and the wish moment now draw in the tower's dark colors when the
   season is light, as the break screen already did. Found by drawing every screen in a light
   theme.
7. **"1 days", "1 matches" (P17).** 28 count texts got a "one" form, and `t` uses it.
8. **The app used a third of a core while it sat open (P18).** The flames now flicker a few
   times when they come into view; the crests' lights play for ten seconds and again when the
   pointer is on them. At rest: 0% on Today and on Champions (was 31% and 48%). The break
   scene went back from 44% to 18%.
9. **Return in the menu bar's empty capture field** brought a red error toast. Now it does
   nothing.
10. **A test copy marked a season's opening as seen for your app (P19).** Found tonight, by
    tonight's own season self-test; the mark was put back (`./build.sh seenrepair`), so the
    2027-S1 opening still plays on its day. The seen marks and the notification switches of the
    test copies are kept apart now, and the self-test checks it.
11. **Today said the week's whisper twice in every campaign season.** The day line drew it, and
    the whisper line under it drew it again (the web app draws it once). It would have shown from
    January 1, 2027. Found by drawing the seasons ahead of time.
12. **The card that offers a break after a win played its living scene until you answered it
    (P18).** If you walked away, it drew all day: 42% of one core. It now plays for a minute,
    then rests on that moment: 2%.
13. **Match Found left open breathed forever (P18).** Its ring now holds still a minute after
    it refills.
14. **The arena cost 63% of one core while in front.** Found part by part with the self-test:
    the rolling time digits. They are drawn on the graphics card now: 41%, and they look the
    same (the arena shots before and after match).

The checks are in the shots run (`./build.sh shots`, shots.txt): the same care action twice in
a row, twice at once, another one after it, and a break's Done twice. The light-season screens
are checked by drawing them (`./build.sh lookshots`, see P16).

### Redundant features (P21): the afternoon review of November 25, 2026

Fixed:

15. **Recall break and Planned rest day buttons.** Both happen inside the app. A recall break
    counts when you press Done on the break screen; a planned rest day counts by itself from the
    start of the day (a match that day ends it). The care-log command refuses them by hand.
16. **The overload card's "Plan rest day" gave +10 CP at once**, without a rest day, and the
    rest day itself could count again. It now gives the shield and opens the Schedule's rest-day
    picker; the CP comes on the rest day.
17. **Settings > iPhone.** The Shortcut recipes (the phone app replaces them, and a Shortcut
    writing iphone.jsonl beside it is a second writer of one file), "Sync now" (the Mac reads the
    phone's file every 2 seconds by itself) and the NFC links the iPhone could not open
    (habitarena://) are gone; the links now open the phone script.

Your call: Will chose to remove all three (November 25, 2026). How to bring each back: `archive/README.md`.

| Feature | What happened |
|---|---|
| Settings window > Data > "Use dev folder" | Removed. `./build.sh demo` opens the demo as a separate, marked copy, so real matches never land in test data. |
| The Xcode iPhone app (HabitArenaLite) | Moved to `archive/iphone-lite`. The Scriptable phone app replaces it. The `ios` modes of `build.sh` now print a note. |
| The web app's pages (static/), run.sh, menubar.py | Moved to `archive/web`. server.py and core/ stay: Python is the answer key for parity. Without the pages, the server answers each page with a short note. |

### Watch list (not changed: each needs your decision or a real case)

| Risk | Why it matters | What to do |
|---|---|---|
| A match keeps running while the Mac sleeps | SPEC section 4 says the clock uses start and end times, so a closed lid counts as match time. Its LP is capped by the planned time. | Fine by the spec. If it ever feels wrong, pause a running match when the Mac sleeps. |
| The first campaign season starts on January 1, 2027, 04:00 | The palette, the season look and the season opening all change on one refresh. | The look is drawn for all thirty seasons (`./build.sh lookshots`). Open the app that morning and look once. |
| An iPhone write and a Mac write at the same moment | Both logs merge; each device writes its own file. | The parity cases cover the merge. Watch for a quest done on both. |
| The arena in front costs about 40% of one core (it was 63%) | Measured by the self-test, part by part. The time digits roll for 0.42 s every second, and each frame of it drew the gold digits and their glow on the processor: they are drawn on the graphics card now (fix 14), which took a third off. Without the dial the arena costs 16%; halving its clocks or turning off the ring's blurs and shadows changed nothing (tried again after fix 14: the ring at 30 a second still cost 41%). Hidden (Esc) during a match: 1%. | Next: the roll itself (0.42 s of every second at the screen's full rate). Try the roll only on the digit that changes, then measure with the self-test (it fails above 80%) and compare the arena shots. |
| Anything that shows only in a campaign season | It cannot be seen before January 1, 2027 in daily use: the whisper twice (fixed above) was there since the Mac app was built, and would first have shown on that day. | Before changing a page, draw it in a season: `./build.sh lookshots` (all thirty), or the self-test with `build-output/selftest-now`. |
| A season recap with exactly 1 match won says "1 matches won" | The recap text is made by the engine (Python and Swift, parity-tested), not the app. | Rare in real use. Change both engines and the parity cases together if it shows. |
| The self-test's two "at rest" CPU checks fail (November 25, from about 14:45) | Champions at rest costs about 31% of one core; the break card check sits on Champions, so it fails too. Today at rest is 0%. They passed at 14:24. They fail the same way on the committed code (dc6964a) and on a fresh demo copy, so the retirements did not cause it. | Find what keeps moving on Champions (a sample of the app during the check). Leads: a crest woken again and again, or a view made new every second. |
| A match started on the iPhone while the Mac runs a break | The phone cannot see the break: a break lives only in the Mac app, not in the event log. So the match starts, and the Mac's break keeps running beside it. On the Mac, Space then opens the arena (`startMatch` checks for a running match before the break), so the arena and the break screen are both up. | Your call: when a phone match shows up, should the Mac end its break (and keep an earned break's points if its time is over)? Then add the case to the self-test with a phone line in the demo. |
| An odd check-up answer gets a server error | The command fuzz sends odd values. The Swift engine answers two of them on `/api/checkup/submit` with 500 (a server error), for example "champion_plans must be a list of plans", where 400 (a bad request) fits. Nothing is written: the fuzz checks that. | The app never sends these values. When you next change the check-up, make both engines answer 400 and keep the case in the fuzz. |
| A text field in a sheet and Space | Space types in the field (right). A field that keeps the cursor after its sheet closes would eat Space. | The self-test covers the Codex search. Add any new page field to it. |
