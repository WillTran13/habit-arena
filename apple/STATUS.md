# Swift transition: build status

Working notes for the Swift build sessions (docs/SWIFT_TRANSITION.md is the plan).

## How a session works here
- Code lives in `apple/`. Edit in the cloud copy, pack with `apple/sync.sh`, write the tgz to
  `apple/build-output/apple-sync.tgz` on the Mac, extract, then ask the Mac to build:
  write the job word to `apple/build-output/task`, then `check` to `apple/build-output/request-<id>`.
  The helper (`apple/tools/build-agent.sh`, running in Terminal) runs `apple/build.sh <job>` and
  writes `log-<id>.txt` and `done-<id>`.
- Jobs: `test` (engine tests), `parity` (Swift vs Python on every contract case and the real log),
  `commands` (every command script through both engines), `fuzz` (random command scripts;
  `build-output/fuzz-count` and `fuzz-seed` pick which), `verify` (test + parity + commands),
  `events` (read-only copy of the real log into build-output/real-events), `gen`, `app`, `shots`.
- Never write Will's real data. The Swift app is read-only (shadow mode) on real data.

## Decisions taken during the build (deviations from the plan)
- No GRDB and no KeyboardShortcuts: a small SQLite wrapper and a Carbon hot key. Zero outside packages.
- One engine target (ArenaCore) with folders, instead of 4 targets: fewer public APIs to keep in sync.
- Read models return JSON values shaped exactly like Python's dicts, so parity is a JSON diff and the
  SwiftUI views read the same fields the web views read.

- Commands: one entry point, `Arena.perform(path, body)`, with the web API's paths and bodies, so
  the parity tool runs one script through Python's own `do_POST` and through Swift.
- Python is the answer key, except where Python crashes: a `capacity` setting that is not a whole
  number makes every `/api/state` call fail in Python (`int("None")` in queries.py). Swift shows the
  default (10) instead. Fixing Python is Will's call.

## Command parity (plan P6)
- `apple/tools/commands.py`: frozen clock and counting ids in both engines (Python's `uuid.uuid4` is
  patched; Swift's `IDSource` counts), so the event logs must be equal byte for byte, and every
  response, Banked.md, the final tables, state and page data must be equal.
- 9 fixed scripts in `apple/tools/scripts/` (382 steps) and 100 random ones (seeds 1 to 30 and
  100 to 169, about 8,500 steps): all equal.
- `world-projects` is private: the campaign opens on a stand-in day (2027-01-10) in memory only,
  nothing is saved, and a difference is reported by its path, never its text.
- Not ported (system features, done in the app phase): backups create and restore, the history
  copy, Finder reveal, opening Time Machine, iCloud export and pull, the Shortcuts simulator, Trello.
- Switch-over note: frozen Season Recaps and Year Wrapped snapshots live only in each app's own
  database (they are not events). On the switch, the Swift app should import Python's snapshot rows
  once, or recaps of old seasons will be rebuilt live from today's rules.

## Progress
- [x] Foundation: JSON, SQLite, time, rules, words, folders (tests: FoundationTests)
- [x] Replay: schema, apply (all event types), voiding, rebuild
- [x] Ledger: ledger.py, scoring, streaks, guards, schedule
- [x] Parity: all 28 tables equal on 6 contract cases and the real log (commit 754ebc2)
- [x] Read models: state, stats, recap, checkup, shop, deadlines, health, profile, seasons, unlocks, summary, campaign, codex (commit 57a17fd)
- [x] Commands: every POST endpoint the app needs, undo/redo, writer lock check (commits c91b320, f0dcdc5, cd2357a)
- [ ] Mac app: shell, design system, Today, Arena, overlays, pages, menu bar, system features
