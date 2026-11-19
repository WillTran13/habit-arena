# Habit Arena - Agent Guide for Codex & Agents

Read SPEC.md first. Build one stage at a time. Follow section 4k. Ask before you add anything not in SPEC.md.

## Principles
1. Store all rules, scoring numbers, tiers, caps in `config/rules.json`. Never hardcode numbers.
2. Put all user-facing text in `locales/en.json`. Use the glossary in Section 4r.
3. Event log is the source of truth (`events/<device>.jsonl`). SQLite is rebuilt from the event log.
4. Day boundary is 04:00 local time. Week boundary is Monday 04:00 local time. All stored timestamps in UTC.
5. Write tests first for scoring and streak logic.
6. Commit after each working step.
