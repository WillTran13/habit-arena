# Habit Arena — Arcane Hextech Edition

> **A local-first, art deco gamified habit tracker inspired by Strava weekly streaks and League of Legends competitive ranks.**

- **Project Location:** `/Users/willtran/.gemini/antigravity/scratch/habit-arena`
- **Documentation:** [`DOCUMENTATION.md`](DOCUMENTATION.md) (comprehensive architecture & build guide)
- **Specification:** [`SPEC.md`](SPEC.md) (full build specification)

---

## Quick Start

```bash
cd /Users/willtran/.gemini/antigravity/scratch/habit-arena
./run.sh
```

Then open **`http://localhost:8080`** in your browser.

To run the terminal / menu bar quick launcher:
```bash
python3 menubar.py
```

To run all 62 automated unit and integration tests:
```bash
python3 -m unittest discover tests
```

---

## Highlights

- **Anti-Discouragement Core:** No LP loss, weekly streak primacy, 3 automatic shields, neutral copy without guilt words.
- **70/30 Vitality Split:** Progress balanced with self-care; 60 CP daily cap, overload guard cards, and Balanced Week bonuses.
- **Option C Arcane Hextech Theme:** Dark deco palette (`#070A11`), Piltover gold (`#C8AA6E`), Hextech cyan glows, and custom SVG crests.
- **Full Real-Life Integration:** Deadlines with pace lines, Clash crunch mode, Recovery weeks, and Obsidian vault `Banked.md` export.
- **Multi-Device iCloud Sync:** Append-only event logs (`mac.jsonl` + `iphone.jsonl`), read-only `summary.json`, 4 Apple Shortcuts, and interactive iOS Lock Screen & Widgets simulator.
- **Zero Dependencies:** Pure Python 3 standard library + vanilla modern HTML5, ES6, and CSS.
