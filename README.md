# Habit Arena — Arcane Hextech Edition

> **A local-first, art deco gamified habit tracker inspired by Strava weekly streaks and League of Legends competitive ranks.**

- **Project Location:** `/Users/willtran/.gemini/antigravity/scratch/habit-arena`
- **Documentation:** [`DOCUMENTATION.md`](DOCUMENTATION.md) (architecture, build guide, and section 0: what Revision 2 changed)
- **Specification:** [`SPEC.md`](SPEC.md) (full build specification)

---

## Quick Start

```bash
cd /Users/willtran/.gemini/antigravity/scratch/habit-arena
./run.sh
```

The browser opens **`http://localhost:8080`**. The first start after Revision 2 rebuilds the database from your event log; nothing is lost.

```bash
./run.sh test     # run all 92 automated tests (they never touch your real data)
./run.sh --lan    # let your iPhone on the same Wi-Fi open the app (NFC tags, browser)
python3 menubar.py   # terminal quick launcher (start ./run.sh first)
```

---

## Your data

Your history is the event log (`events/*.jsonl`); everything else is rebuilt from it. Where it lives, how it reaches the iPhone, and how it is backed up: **docs/DATA_AND_BACKUP.md**. See where your data is now:

```bash
python3 tools/storage.py status
```

## Highlights

- **Anti-Discouragement Core:** No LP loss, weekly streak primacy (the current week never breaks a streak), 3 automatic shields, neutral copy without guilt words.
- **Undo anything you logged today:** an Undo button on every message, ⌘Z / ⇧⌘Z, and Today's log. The event log is never edited; points fix themselves.
- **Work schedule, day by day:** set each day as AM, PM, Full day, or Off on the Schedule page or in the Weekly Checkup. Bedtime, the sleep window, and prime hours follow each day's shift.
- **Healthy-week check:** 7.5 hours of sleep every night and one rest day. Work sets the shifts, so the app suggests lighter days (a rest day, Busy days after short nights) and changes nothing until you press Apply.
- **One LP ledger:** every LP and CP point is computed from the event log with the rules as they were at that time, so the Mac and the iPhone always agree.
- **70/30 Vitality Split:** Progress balanced with self-care; 60 CP daily cap, overload card, and Balanced Week bonuses.
- **Arcane Hextech interface (Revision 2):** dark art deco, Piltover gold, hextech blue for live energy, bundled Cinzel + Inter fonts, works offline, keyboard-first (Space, N, ⌘K, ?), phone-size layout, reduce motion.
- **Full Real-Life Integration:** Deadlines with pace lines, busy days, Clash crunch mode, Recovery weeks, and Obsidian vault `Banked.md` export.
- **Multi-Device iCloud Sync:** Append-only event logs (`mac.jsonl` + `iphone.jsonl`), read-only `summary.json`, 4 Apple Shortcuts; the Mac reads new iPhone events on its own.
- **Zero Dependencies:** Pure Python 3 standard library + plain HTML, JavaScript modules, and CSS.
