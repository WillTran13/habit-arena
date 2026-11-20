# Habit Arena — Apple Shortcuts & iPhone Companion Guide

> **Local-First, Zero Cloud Server, iCloud Drive Sync** (Section 4n)

This directory provides the official Apple Shortcuts definitions and sync tools for running Habit Arena on iPhone alongside your Mac desktop app.

---

## The 4 Official Shortcuts (Section 4n Phase A)

| Shortcut | Description | Voice Trigger | Action Modes |
| :--- | :--- | :--- | :--- |
| **Start Match** | Prompts for Champion, logs `match_started` to `iphone.jsonl`, and starts an iOS timer (25 min). | *"Hey Siri, Start Match"* | Home Screen, Action Button, NFC Tag, Siri |
| **Finish Match** | Prompts outcome (*Shipped* / *Progress* / *Stuck*) and optional note, logs `match_finished`. | *"Hey Siri, Finish Match"* | Home Screen, Timer End Automation, Siri |
| **Log Care** | Quick-picks one of 6 Vitality self-care actions (+2 to +20 CP), logs `care_action_logged`. | *"Hey Siri, Log Care"* | Apple Watch, Back Tap, Siri |
| **Quick Capture** | Prompts quest title, syntax tags, and next physical action, logs `task_created`. | *"Hey Siri, Quick Capture"* | Action Button, Lock Screen Widget, Siri |

---

## How iCloud Drive Sync Works

1. **One file per device:**
   - Mac app writes to `iCloud Drive/HabitArena/events/mac.jsonl`
   - iPhone Shortcuts / Companion writes to `iCloud Drive/HabitArena/events/iphone.jsonl`
   - Two devices **never** write to the same file, avoiding iCloud sync conflicts completely.
2. **Local SQLite stays local:**
   - SQLite is stored only on your Mac (`arena.db`), rebuilt idempotently from all device `*.jsonl` files.
3. **Read-only iPhone Summary:**
   - After each database rebuild, Mac exports `summary.json` to `iCloud Drive/HabitArena/summary.json`.
   - iPhone companion and Lock Screen widgets read `summary.json` to display ranks, marks, daily streak flames, and today's main quest.

---

## NFC Tags & Desk Automation (Section 4g item 7)

Habit Arena supports the `habitarena://` URL scheme:

- **Start Match for Champion:**
  `habitarena://start?champion=c_deep_learning`
  *(Tap your physical desk NFC sticker with your iPhone to instantly launch a 25-minute match!)*
- **macOS / iOS Focus Mode:**
  `habitarena://focus?state=on` or `habitarena://focus?state=off`
  *(Automatically suppresses notifications during prime work matches!)*

---

## Testing & Simulating from Web UI

You can test iPhone shortcut logging directly in Habit Arena:
1. Open the **Sync & Shortcuts** panel from the top bar or sidebar.
2. Click **"Simulate iPhone"** on any shortcut card to append an `iphone.jsonl` event and test instant reconciliation.
3. Preview the **Live Activity & Lock Screen Widget** simulator in real time!
