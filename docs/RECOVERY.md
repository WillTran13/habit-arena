# Recovery: getting Habit Arena back

**In one sentence:** your whole history is the event files (`events/*.jsonl`); find the newest good copy, put it in the events folder, and the app rebuilds every number from it.

Written November 21, 2026 (Revision 6, D3). Updated November 23, 2026: the Mac app writes your data now, and the web app is retired. Keep this file short and true. If a step here stops matching reality, fix this file first.

---

## Where the copies are

| Copy | Where | How fresh | Keeps old versions |
| :-- | :-- | :-- | :-- |
| Live log | `~/Library/Application Support/HabitArena/events/` | Now | No |
| Daily history | GitHub `habit-arena-data` (private), cloned at `~/Library/Application Support/HabitArena/history/` | Once a night (the nightly check at 03:30, or at wake) | Yes, every day |
| Backups | `iCloud Drive/HabitArena/backups/backup_*.json` | At most 1 hour behind (made when the log changed) | Yes: every copy for 24 hours, then 1 a day for 30 days, then 1 a week for 12 weeks |
| iCloud road | `iCloud Drive/HabitArena/events/` | At each sync | No (sync copies mistakes too) |
| Time Machine | Your external drive | When you back up (the app reminds you if you turn it on) | Yes |

**Never restore from the iCloud road alone after a mistake:** iCloud copies deletions and damage to every device. Use a backup or the daily history.

## Before you change anything

1. Quit Habit Arena (the Mac app: ⌘Q, and Quit in its menu bar panel).
2. Copy the whole `~/Library/Application Support/HabitArena/events/` folder to your Desktop. Whatever happens next, this copy stays.
3. Read the case below that fits.

The database (`data/arena-swift.sqlite`; the retired web app's is `data/habit_arena.db`) is never the problem. Deleting it is always safe; the app rebuilds it from the events at the next start.

## Case 1: the numbers look wrong, but the files are fine

1. Quit the app.
2. Delete `~/Library/Application Support/HabitArena/data/arena-swift.sqlite`.
3. Start the app. It rebuilds everything from the events.

## Case 2: something was undone, removed, or edited by mistake today

Use Undo and Redo in the app (Today's log, or ⌘Z and ⇧⌘Z). The log never loses anything; Undo only marks an action as undone.

## Case 3: an event file is damaged or emptied

1. Quit the app. Keep the Desktop copy from "Before you change anything".
2. In Terminal:
   ```bash
   cd ~/Library/Application\ Support/HabitArena/history
   git log --oneline -- events/mac.jsonl | head        # find the last good day
   git show <commit>:events/mac.jsonl > ~/Desktop/mac.jsonl.good
   ```
3. Compare `~/Desktop/mac.jsonl.good` with the damaged file. Put the good one in `~/Library/Application Support/HabitArena/events/mac.jsonl`.
4. Delete `data/arena-swift.sqlite`, start the app, check Today and Rewards.

## Case 4: the Mac is lost or broken (new Mac)

1. Sign in to iCloud on the new Mac. Turn on iCloud Drive.
2. Install the tools: Xcode from the App Store, then Homebrew, then `brew install gh xcodegen` and `gh auth login`.
3. Get the code:
   ```bash
   mkdir -p ~/Developer && cd ~/Developer
   gh repo clone WillTran13/habit-arena
   ```
4. Get the history:
   ```bash
   mkdir -p ~/Library/Application\ Support/HabitArena
   cd ~/Library/Application\ Support/HabitArena
   gh repo clone WillTran13/habit-arena-data history
   mkdir -p events && cp history/events/*.jsonl events/
   ```
5. If the iPhone kept logging, its newest file is in `iCloud Drive/HabitArena/events/iphone.jsonl`. Copy it over the one in `events/` (the iPhone's own file is always the freshest copy of the iPhone's events).
6. Write the folder settings (same as the move made on the old Mac):
   ```bash
   cd ~/Developer/habit-arena
   python3 tools/storage.py move --events ~/Library/Application\ Support/HabitArena/events
   ```
   If it says "Already moved", the settings file is already there; go on.
7. Name the Mac app as the writer, then build and install it:
   ```bash
   python3 apple/tools/writer.py swift
   cd apple && ./build.sh install
   ```
8. Check the totals against the last numbers you remember, and run `python3 tools/storage.py drill`.
9. Turn the nightly check back on: `python3 tools/nightly.py install`.

What you lose at most: the old Mac's events since its last daily copy (usually less than a day), unless iCloud had already synced them.

## Case 5: restore from a backup

Settings → Data → "Restore from a backup". The app first makes a backup of the current log, so this restore can itself be undone. The list shows every backup that is kept: pick the newest one from before the mistake. The newest backup is at most an hour behind the live log.

## Case 6: GitHub is gone or the account is locked

Your Mac still has full clones of both repos. Push them to any other Git host (`git remote set-url origin <new URL>`, then `git push`). Nothing in the app depends on GitHub.

## The restore drill (do it after any big change, and at least once a season)

```bash
cd ~/Developer/habit-arena
python3 tools/storage.py drill
```

It restores the daily history and the newest backup into throwaway folders, rebuilds the numbers, and checks them against the live log. It never touches real data. Settings → Data shows when it last passed.

## The nightly check, by hand

Every night at 03:30 (or when the Mac wakes) one job copies the event files to the data repo, runs the restore drill, checks the newest backup, and pushes new code commits. Settings → Data shows what it found.

```bash
python3 tools/nightly.py status     # what the last run found
python3 tools/nightly.py run        # run it now
python3 tools/nightly.py install    # run every night at 03:30 (again after moving the code folder)
python3 tools/history.py status     # the data repo only: where it lives, last copy, last push
```

If a push fails (no internet, expired login), the copy is still committed locally and the next run pushes it. Check the login with `gh auth status`.

Privacy: the data repo holds your whole event log, including any Trello key you saved in Settings. Keep it private.

## Case 7: the Mac app misbehaves and you need the old web app

The web app is retired, not removed: its pages are in `archive/web` (November 25, 2026). It reads the same event files.

1. Quit the Mac app.
2. Bring the web app back: the `git mv` lines in `archive/README.md`.
3. `cd ~/Developer/habit-arena && python3 apple/tools/writer.py python`
4. `./run.sh`

Nothing is lost either way: both apps write the same lines. To go forward again: stop the web app, then `python3 apple/tools/writer.py swift`, then open the Mac app.
