# Data and backup: where Habit Arena lives, and how it survives

**In one sentence:** your history is a few small text files (the event log); keep them on your Mac, share them through iCloud Drive, keep dated copies with history somewhere else, and keep the code in Git on GitHub, so any Mac (or phone) can rebuild everything from those files.

Status: D1, D2 and D3 are done (November 21, 2026). The backup schedule changed on November 23, 2026 (section 7). The same day the Mac app became the writer and the nightly check was added (section 8). This file is the reference; the build log is in DOCUMENTATION.md, Revision 6. When something breaks, use **docs/RECOVERY.md**.

---

## 1. What we protect, and how hard it is to replace

| What | Size | If lost | Where it lives (after the move) |
| :-- | :-- | :-- | :-- |
| **Event log** (`events/*.jsonl`) | KB, grows slowly | **Gone for good.** Every match, care point, and claim is only here. | Mac: `~/Library/Application Support/HabitArena/events/` |
| Event copies for other devices | same | Rebuilt from the Macs' and phones' own files | iCloud Drive: `HabitArena/events/` |
| Database (`habit_arena.db`) | KB to MB | Nothing: rebuilt from the events in seconds | Mac: `~/Library/Application Support/HabitArena/data/` |
| Backups (`backup_*.json`) | KB each | Lose old restore points only | iCloud Drive: `HabitArena/backups/` |
| Daily history (Git) | KB, grows slowly | Lose old versions only | `~/Library/Application Support/HabitArena/history/`, pushed to the private `habit-arena-data` repo |
| Code | MB | Lose the app, not the data | `~/Developer/habit-arena` + private GitHub repo |
| Settings like folder paths | bytes | Re-create in a minute | `~/Library/Application Support/HabitArena/storage.json` |

Only the first row matters for survival. Everything else can be rebuilt.

## 2. Why this layout (what people who build personal apps do)

1. **Never put the SQLite database in iCloud Drive (or Dropbox).** Sync services copy the database and its side files (`-wal`, `-shm`) separately and at different times. A half-synced database can break. The common advice is to keep the database local and sync something else. Ours is only a cache, so it simply stays on the Mac.
2. **Never put a Git repository in iCloud Drive.** iCloud and Git fight over the same files. People report files named "file 2", a `.git` folder turned into a "git 2" file, and lost history. Git already has its own sync: GitHub.
3. **Sync plain files, one writer per file.** Each device only ever adds lines to its own file (`mac.jsonl`, `iphone.jsonl`). iCloud never has to merge two edits of one file, which is the case sync services handle worst.
4. **Sync is not backup.** iCloud copies a deletion or a damaged file to every device. A backup must keep older versions: Time Machine, dated backup files, or Git history.
5. **The 3-2-1 rule.** At least 3 copies, on 2 kinds of storage, 1 away from home. Test the restore, because an untested backup is a guess.
6. **Local first.** The primary copy lives on your own device, the app works offline, and the data outlives any service. iCloud is a road between devices, not the home of the data.
7. **Apple's folders for app data.** Files an app manages for you belong in `~/Library/Application Support/<App>/`, which Time Machine backs up. Caches belong in `~/Library/Caches`.
8. **Pin the iCloud folder.** With "Optimize Mac Storage" on, macOS may replace iCloud files with cloud-only placeholders. Since macOS 15 you can right-click a folder in iCloud Drive and choose **Keep Downloaded**. Our Mac copy of the events is local anyway, so a placeholder only delays sharing; it cannot lose data.

Sources: sqlite.org "How To Corrupt An SQLite Database File"; Apple Developer Forums on SQLite and iCloud; Stack Overflow and Apple Community threads on Git inside iCloud Drive; Ink & Switch, "Local-first software" (2019); CISA and Backblaze on the 3-2-1 rule; Apple "File System Programming Guide: macOS Library Directory Details"; The Eclectic Light Company, "Pin files in iCloud Drive" (2026).

## 3. The layout

```
~/Developer/habit-arena/                                  code, Git, pushed to a private GitHub repo
~/Library/Application Support/HabitArena/
    storage.json                                          where each kind of file lives (written by the move)
    events/mac.jsonl, iphone.jsonl                        the event log: primary copy on this Mac
    data/arena-swift.sqlite                               database: rebuilt from events any time (habit_arena.db is the retired web app's)
    nightly.json                                          what the last nightly check found
iCloud Drive/HabitArena/                                  the road between devices
    events/mac.jsonl                                      the Mac's file, copied out at each sync
    events/iphone.jsonl                                   the iPhone's file (Shortcuts today, the phone app later)
    summary.json                                          numbers for the iPhone widgets and Shortcuts
    backups/backup_*.json                                 checked snapshots, at most one an hour, off the Mac
    history/                                              Git clone of habit-arena-data: the daily copy, every day kept (D3)
    drill.json                                            result of the last restore drill
habit-arena-data (private GitHub repo)                    the daily copy, pushed by the nightly check at 03:30 (or at wake)
Time Machine (optional external drive)                    the whole Mac, including Application Support
```

How the app finds its folders (core/paths.py): `HABIT_ARENA_HOME` (tests and demos) first, then `storage.json`, then the old place inside the code folder. Until the move, nothing changes.

## 4. When things go wrong

| Situation | What still works | What to do |
| :-- | :-- | :-- |
| Mac is off | The iPhone keeps logging to `iphone.jsonl` in iCloud | Nothing. The Mac picks the events up at its next sync. Later, the phone app shows its own numbers (it scores with the same rules). |
| Mac has no internet | Everything on the Mac | Nothing. iCloud uploads when it is back. |
| Mac is lost or broken | iPhone logging; iCloud copy of `mac.jsonl` (as of the last sync); the data repo (as of the last day) | docs/RECOVERY.md, case 4: clone the code and the data repo, copy the event files in, rebuild, run the drill. |
| A file is damaged or deleted, and iCloud copied that everywhere | The data repo and Time Machine keep older versions | Restore the file from the data repo history, then rebuild. |
| iCloud account problem | The Mac's local events; the data repo | Use the app on the Mac; fix iCloud; nothing to restore. |
| GitHub is gone | Your Mac's clone of the code; the events | Push the code to any other Git host. |

## 5. The builds

| Build | What | Who does what |
| :-- | :-- | :-- |
| **D1 Foundations** (done) | Folder settings in code (`core/paths.py`, `storage.json`), the safe move tool (`tools/storage.py`), a fixed clock for tests, and the engine contract (`contract/`) for the phone app. Nothing moves yet. | Claude |
| **D2 The move** (done November 21, 2026) | 1. Will creates a private GitHub repo and pushes the code. 2. Will drags the code folder from `~/.gemini/antigravity/scratch/` to `~/Developer/`. 3. Claude runs `tools/storage.py move --dry-run`, then `move`, and checks the totals. 4. Will right-clicks `iCloud Drive/HabitArena` and chooses Keep Downloaded. 5. Settings shows where the data lives and when it last synced. | Will: steps 1, 2, 4. Claude: 3, 5. |
| **D3 Backups and recovery** (done November 21, 2026) | Daily copy of the event files into the private `habit-arena-data` repo (`tools/history.py`, a launch agent at 03:30, and the app's hourly check); weekly backups in iCloud Drive; `docs/RECOVERY.md`; the restore drill (`tools/storage.py drill`); the Time Machine reminder (off until turned on; +25 Embers at most every 90 days). | Claude builds; Will runs `tools/history.py setup` and `install` once. |
| Then: **Lite phone app** | Logs matches and care, shows today's numbers, reads and writes `iCloud Drive/HabitArena/events`, scores with the same `config/rules.json`, and passes the same contract cases. | Later |

## 6. Rules that keep it alive for years

- The event log is plain JSON lines. Any language can read it, with or without this app.
- Python standard library only (no packages to break).
- Every number lives in `config/rules.json`. Every word lives in `locales/en.json`.
- Agent notes for any AI tool: CLAUDE.md, AGENTS.md, GEMINI.md.
- Nothing points at one machine: no paths are hard-coded in the code; folders come from `storage.json`.
- Change the scoring only together with `python3 tools/contract.py update`, and read the diff of `contract/cases/*/expected.json` before you commit.

## 7. The backup schedule (changed November 23, 2026)

**In one sentence:** when you logged something, a full copy of the event log goes to your iCloud Drive within the hour, and old copies thin out the way Time Machine's do.

| Question | Answer | Number in `config/rules.json` |
| :-- | :-- | :-- |
| When is a backup made? | At launch and at every check, if the newest backup is 60 minutes old **and** the event log changed. No change, no new file. | `backup.every_minutes` |
| Which backups stay? | Every backup from the last 24 hours. Then the newest of each day for 30 days. Then the newest of each week for 12 weeks. The newest backup always stays. | `keep_all_hours`, `keep_daily_days`, `keep_weekly_weeks` |
| How many files is that? | About 65 at most. Each is KB today. | |
| What is the most you can lose? | The last hour of logging on a Mac that is lost. The iCloud road (`events/mac.jsonl`) usually has even that hour. | |

**Why it is safe:**

1. **Checked before it counts.** A backup is written under a temporary name, read back, and counted. Only a copy that holds every event takes the `backup_*.json` name, in one step. iCloud never sees half a backup.
2. **Old copies go only after a good new one.** If a backup fails its check, nothing is removed.
3. **Versions, not a mirror.** Sync copies a mistake to every device. A dated backup from before the mistake does not change.
4. **Only your own iCloud.** The app sends backups nowhere else. Apple encrypts iCloud Drive in transit and on its servers. With **Advanced Data Protection** turned on (System Settings → your name → iCloud), iCloud Drive is end-to-end encrypted: only your devices hold the keys. Source: Apple, "iCloud data security overview" (support.apple.com/102651).
5. **Only names the app made.** Thinning touches only files named `backup_<date>_<time>.json`. Any other file in the folder is left alone.

**One known gap:** the Trello key and token are saved as a `settings_updated` event, so they are inside the event log and every copy of it. If you use the Trello link, treat every copy of the log as a secret. Moving them out of the log is an open task.

## 8. Who does what since November 23, 2026

**In one sentence:** the Mac app writes and backs up while it runs, and one nightly job makes sure every copy is current even when no app is open.

| Job | Who | When |
| :-- | :-- | :-- |
| Write events | The Mac app (the writer lock `events/.writer` names it) | When you log something |
| Share with the iPhone | The Mac app, through iCloud Drive | After every change |
| Backups to iCloud Drive | The Mac app | A check every 10 minutes; a backup at most once an hour, when the log changed |
| Event files to the private data repo | The nightly check | 03:30, or when the Mac wakes |
| Restore drill | The nightly check | Every night, after the copy |
| Code to GitHub | The nightly check | Every night: commits only, never forced. Work that is not committed is counted, not sent. |

The nightly check is `tools/nightly.py` (`core/nightly.py`), run by one macOS launch agent. Turn it on once: `python3 tools/nightly.py install`. Its numbers are in `config/rules.json` (`backup.nightly`): the time, how far a backup may fall behind (36 hours), and `push_code`. It never shows an alert. It writes `nightly.json` next to the data, and Settings → Data shows the result: "Every copy was current", or what to fix.

**The web app is retired, not removed.** It gets no new features. Its engine is still the answer key for the tests and the contract, and the tools above are Python. Its pages, `run.sh` and `menubar.py` are in `archive/web` (November 25, 2026). The way back is in docs/RECOVERY.md, case 7.
