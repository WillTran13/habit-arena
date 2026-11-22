# Data and backup: where Habit Arena lives, and how it survives

**In one sentence:** your history is a few small text files (the event log); keep them on your Mac, share them through iCloud Drive, keep dated copies with history somewhere else, and keep the code in Git on GitHub, so any Mac (or phone) can rebuild everything from those files.

Status: D1, D2 and D3 are done (November 21, 2026). This file is the reference; the build log is in DOCUMENTATION.md, Revision 6. When something breaks, use **docs/RECOVERY.md**.

---

## 1. What we protect, and how hard it is to replace

| What | Size | If lost | Where it lives (after the move) |
| :-- | :-- | :-- | :-- |
| **Event log** (`events/*.jsonl`) | KB, grows slowly | **Gone for good.** Every match, care point, and claim is only here. | Mac: `~/Library/Application Support/HabitArena/events/` |
| Event copies for other devices | same | Rebuilt from the Macs' and phones' own files | iCloud Drive: `HabitArena/events/` |
| Database (`habit_arena.db`) | KB to MB | Nothing: rebuilt from the events in seconds | Mac: `~/Library/Application Support/HabitArena/data/` |
| Weekly backups (`backup_*.json`) | KB each | Lose old restore points only | iCloud Drive: `HabitArena/backups/` |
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
    data/habit_arena.db                                   database: rebuilt from events any time
iCloud Drive/HabitArena/                                  the road between devices
    events/mac.jsonl                                      the Mac's file, copied out at each sync
    events/iphone.jsonl                                   the iPhone's file (Shortcuts today, the phone app later)
    summary.json                                          numbers for the iPhone widgets and Shortcuts
    backups/backup_*.json                                 weekly snapshots, off the Mac
    history/                                              Git clone of habit-arena-data: the daily copy, every day kept (D3)
    drill.json                                            result of the last restore drill
habit-arena-data (private GitHub repo)                    the daily copy, pushed at 03:30 (or at wake) and by the app every 20 hours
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
