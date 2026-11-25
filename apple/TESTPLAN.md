# Test plan: both apps, before the switch

> **Historical.** The switch happened on November 23, 2026: the Mac app writes. On November 25 the web app's pages, `run.sh` and `menubar.py` moved to `archive/web`, and the Xcode iPhone app to `archive/iphone-lite`. For data-writing tests, use the demo copy: `./build.sh demo`.

**Goal:** prove the Mac app gives the same numbers as the web app on your real data for 7 days.
Then switch with a safe way back.

**During the test:**
- The web app stays the writer. Use it as you always do: matches, care, quests.
- The Mac app only reads. It shows a "Read-only mode" tag, and its write buttons are off.
- Do not run `apple/tools/writer.py` until switch day.
- Your data is never at risk. The Mac app can't write to it, and `./build.sh events` only copies it.

---

## Part 1. Set up (once, today, about 15 minutes)

1. Push the commits:
   ```
   cd ~/Developer/habit-arena && git push
   ```
2. Start the web app as usual (`./run.sh`, then open http://localhost:8080).
3. Build and open the Mac app:
   ```
   cd ~/Developer/habit-arena/apple && ./build.sh run
   ```
4. In the Mac app, check these 3 things:
   - The pages show the read-only banner, and the menu bar panel shows "Read-only mode".
   - The menu bar shows the crest and your daily streak.
   - The buttons that save (Start match, care tiles, Capture) are off.
5. Put the two apps side by side. Compare these 6 numbers. They must be equal:

   | # | Number | Web app | Mac app |
   |---|---|---|---|
   | 1 | Daily streak | Today | Today and the menu bar |
   | 2 | Weekly streak | Today | Today |
   | 3 | Embers | Rewards | Rewards |
   | 4 | Wins this week, per Champion | Champions | Champions |
   | 5 | Balance (% care) | Today | Today |
   | 6 | Season LP and rank | Season | Season |

6. Run the engine check:
   ```
   cd ~/Developer/habit-arena/apple && ./build.sh events && ./build.sh parity
   ```
   The last line must be **PARITY PASSED**. Write the result in the log at the end of this file (Day 0).

---

## Part 2. Every day for 7 days (about 5 minutes)

**The engine check can run by itself.** `./build.sh shadow` does step 3 for you: it copies the
log, runs parity, adds a dated line to `apple/build-output/shadow-log.txt`, and says how many
days in a row have passed. To run it every night at 23:40 (and Monday at 04:30) with no Terminal:
```
cp apple/tools/com.habitarena.shadow.plist ~/Library/LaunchAgents/ && launchctl load ~/Library/LaunchAgents/com.habitarena.shadow.plist
```
You still do step 2 (the 6 numbers in both apps) by eye.

Do this at the end of your day, after your last match or care action.

1. Use the web app normally during the day. Try to use many kinds of actions over the week:
   - matches (win, loss, finish early), a Recall break, care actions;
   - add, complete and delete quests; one Undo;
   - an iPhone Shortcut, if you use one.
2. Quit the Mac app, then open it again (`./build.sh run`). Compare the 6 numbers from Part 1, step 5.
3. Run the engine check:
   ```
   cd ~/Developer/habit-arena/apple && ./build.sh events && ./build.sh parity
   ```
4. Write the result in the log.

**Most important days:**
- **Monday after 04:00.** That is the week boundary (weekly streak, weekly wins reset). Run the check on Monday morning.
- **Any day you miss a habit.** Streaks must break the same way in both apps.
- **Any day after 00:00 and before 04:00.** That time still counts as the day before.

**If a check fails** (any number differs, or parity lists differences):
1. Don't switch, and keep using the web app. Nothing is broken.
2. Send me the parity output (copy all the text after `./build.sh parity`), plus a screenshot of the two numbers that differ.
3. I fix the Mac app. Then the 7 days start again from day 1.

---

## Part 3. Mac-only features (once this week, about 20 minutes)

These features write data, so test them in the **demo copy**, never on your real data:
`./build.sh demo` (it opens the dev folder, marked DEMO).

Go through `apple/CHECKS.md` and tick each line. The most important ones:
1. Start a match from the menu bar, wait 1 minute, then Finish now. Check that the numbers change.
2. Log a care tile from the menu bar. Check that today's CP goes up.
3. Option+Cmd+K: capture a quest from another app.
4. Back up now, then Restore. Check that the numbers come back.
5. Open the Shortcuts app. Check that it lists 5 Habit Arena actions. Run Get Status.

At the end, switch back: Settings window → Data → **Use your data**.
If anything looks wrong, send me a screenshot.

---

## Part 4. Pass rule

Switch only when all 3 are true:
- [ ] 7 days in a row with **PARITY PASSED** and the 6 numbers equal (one of the 7 is a Monday after 04:00).
- [ ] Part 3 done, with no open problems.
- [ ] You have time on switch day to use the Mac app for one full day.

---

## Part 5. Switch day (about 15 minutes)

(November 22, 2026: Will chose to switch early, after one day on the web app. The check
below covers what the 7 days were for, on the data there is.)

1. Run the last check (about 3 minutes, read-only):
   ```
   cd ~/Developer/habit-arena/apple && ./build.sh preflight
   ```
   It must end with PREFLIGHT PASSED. It checks that both apps use the same folders, that the
   web app is stopped, that both engines apply every event in your log to the same numbers,
   the tests and command scripts, and that the Release app builds and starts.
2. Mark the last Python-only version:
   ```
   cd ~/Developer/habit-arena && git tag python-final
   ```
3. Stop the web server (Ctrl+C in its Terminal window). If you set it to start at login, turn that off.
4. Give the writer lock to the Mac app. This makes a backup first:
   ```
   python3 apple/tools/writer.py swift
   ```
5. Install the Release app in Applications and open it:
   ```
   cd ~/Developer/habit-arena/apple && ./build.sh install
   ```
   The "Read-only mode" tag is gone. The first time, it copies your old Season Recaps from Python once.
6. Do 3 things and check that the numbers change correctly: one match, one care action, one Undo.
7. Use only the Mac app for the full day.

## Part 6. The way back (any time)

1. Quit the Mac app (Cmd+Q).
2. Give the lock back to Python:
   ```
   python3 apple/tools/writer.py python
   ```
3. Start the web app. It reads everything the Mac app wrote, because both apps use the same event log. You lose nothing.

To see which app writes now, run `python3 apple/tools/writer.py` with no word after it.

---

## Log

| Day | Date | 6 numbers equal? | PARITY PASSED? | Notes |
|---|---|---|---|---|
| 0 | | | | Setup |
| 1 | | | | |
| 2 | | | | |
| 3 | | | | |
| 4 | | | | |
| 5 | | | | |
| 6 | | | | |
| 7 | | | | |
