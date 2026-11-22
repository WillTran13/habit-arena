# The engine contract

**In one sentence:** any app that scores Habit Arena (this Mac app, and the phone app later) must turn the same events and the same `config/rules.json` into the same numbers; these cases prove it.

## What is here

```
contract/cases/<case>/
    case.json        name, what it covers, "now" (UTC), and the time zone
    events/*.jsonl   the event log, one file per device, exactly as the apps write it
    expected.json    the numbers the Python engine gives for this log at "now"
```

| Case | What it pins |
| :-- | :-- |
| `guards-and-bonuses` | First win of the day, Shipped / Progress / Stuck, the daily cap of 3 LP wins, the bedtime guard, a match too short to win, care points |
| `two-devices` | Events from `mac.jsonl` and `iphone.jsonl` merged by time |
| `season-boundary` | LP carried into a new season, placements |
| `rewards-and-undo` | Embers from LP and CP, a claimed wish, an undone claim, a removed wish, world project funding |
| `busy-days-and-streaks` | Weekly goals over four weeks, busy days that shrink a goal, a missed week |
| `demo-three-months` | Three months of made-up everyday use, with Undo and Redo |

## How another app passes

1. Read `config/rules.json` (the same file; never copy numbers into code).
2. For each case: load every `events/*.jsonl`, sort all events by `timestamp`, set the clock to `case.json` → `now` and the time zone to `tz`.
3. Score the log, then build the same JSON shape as `expected.json`:
   - `today`: logical day and week start (the day starts at 04:00 local time; the week starts Monday 04:00).
   - `season`: key and week number.
   - `account`: level and points.
   - `daily_streak`: current, best, total wins, shields available and used.
   - `champions` (sorted by id): season LP, carried LP, placements left, rank (name, tier, division, marks), this week (wins, goal, met, frozen), the effective weekly goal, weekly streak (current, best), wins today, total hours, mastery level, CP today.
   - `ledger_by_source`: total points per source (`match`, `weekly_goal`, `care`, `season_carry`, ...).
   - `match_lp`: each match's LP, in day order.
   - `embers`: earned (every LP and CP point except season carry-over, plus the Time Machine backup Embers from `backup_confirmed` events, see SPEC 4t item 6), spent, balance. `wishes`: open and claimed names.
4. Compare with `expected.json`. Every value must match exactly.

Words (status messages, labels) are not part of the contract; they come from `locales/en.json`.

## Commands

```
python3 tools/contract.py check     # also runs in the test suite (tests/test_contract.py)
python3 tools/contract.py update    # after a rule change you meant: rewrite expected.json, then read the diff
python3 tools/contract.py build     # rewrite the hand-made cases' events (rarely)
```

A rule change that moves any expected number is a real change for every app. Update the cases in the same commit, and make the phone app pass them before it ships.
