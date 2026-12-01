# The brief, checked line by line

> First written in cycle R4. Refreshed in cycle R44 (04:16) and in the alignment phase (06:30). Every requirement in the overnight brief, where it is met, and what is still open.
> ✓ = met. ◐ = partly met (the gap is named). ✗ = not met.

## Mission

| Requirement | Where | Status |
|---|---|---|
| Build the story core for 10 years of seasons | CORE.md, ARC.md | ✓ |
| Every future campaign, feature, character and art can build on it | CORE section 7 (every built feature), CULTURES, NAMES section 6 (reserved roots), ARTIFACTS | ✓ |
| Depth and consistency over volume; a strong foundation plus 2 polished seasons | 2027-S1 and 2027-S2 polished first (the brief's two). Then the other 28 seasons as bonus polishes, each checked against its sealed text. | ✓ |

## Time and memory rules

| Requirement | Where | Status |
|---|---|---|
| Run `date` at the start and after every cycle; log it | STATE.md time log; every commit prints the time | ✓ |
| Build until 06:30; alignment 06:30-07:00 | STATE.md phase; two scheduled check-ins (04:30, 06:31) as a safety net | ✓ |
| Don't stop when it "feels done"; revise the weakest piece | revision cycles R1-R133; the last hour re-checked every season's built pieces by hand against the app (R93 to R133) | ✓ |
| Save after every step; survive a reset | every step committed; STATE.md says what comes next. The context did reset, and the work went on from STATE.md. | ✓ |
| Never wait for Will; log choices | DECISIONS.md (69 entries, D1-D69) | ✓ |
| Write only inside lore/; no app code or live data | only lore/ committed; content/ only read (seals copied out to compare, never changed) | ✓ (checked at alignment: `git log --stat` shows no file outside lore/ in 126 commits) |
| Commit locally after each cycle; never push | 126 local lore commits since 01:49; nothing pushed | ✓ |

## Existing canon to keep

| Requirement | Where | Status |
|---|---|---|
| Ennoia: statue, Weeping Sanctum, moonlit cave pool | CORE section 4 | ✓ |
| Her face is the cracked-stone Iron mask | CORE section 4; ARTIFACTS masks; SECRETS S25 | ✓ |
| Water runs from her eyes | CORE section 4 (tears = held promises, S4) | ✓ |
| A hooded Pool Keeper prays before her in an invented language | CORE section 5; TONGUE.md | ✓ |
| Ennoia must deepen the story, never feel bolted on | she is the first stone of the creation verse (S3). 9 of the 31 Legends have a direct tie to her (CHARACTERS section 4, in bold); Kassur's is indirect. She is named in the chapters of only 6 of 30 seasons, and always by someone else. | ✓ |
| Sanctum symbols: koi = setbacks, lanterns = insights, lotus = next steps | CORE section 4 table | ✓ |
| Ranks use the League tier names | CORE section 7; ARTIFACTS "The ten masks" | ✓ |
| The logo (four-point star, ring broken at four points, a bead in each break) | the Mended Ring: CORE section 7, ARTIFACTS section 3, SECRETS S26 | ✓ |
| Mood: Mythic Penitent Brutalism; Bloom seasons break it | CORE section 10; ARC section 5 | ✓ |
| Cultures inspired by real ones, never named; one Vietnamese-inspired | CULTURES (the Lacquer Delta); banned-word scans | ✓ |

## Hard rules

| Rule | Where | Status |
|---|---|---|
| 1. Techniques, never content from the four sources | RESEARCH section 2: a full scan of all 30 seasons. 3 high echoes (Pip Marigold, the Greywater Coast, the 2033-S1 throne crest) and 3 medium (water as wealth, the prophecy line, the 2033-S1 iron chair). Fixes proposed; the prophecy line is kept and turned around. | ✓ (fixes need Will's yes) |
| 2. PG-13 | every file checked | ✓ |
| 3. The story serves the app; decide who the player is | CORE section 6 (the Aspirant) and section 7. Every polished season tells its built mechanic, event, week-8 twist, finale and gift inside the story, re-checked by hand in R94 to R96. The small scoring bonus stays on the app's season card (D65). | ✓ |
| 3. A story beat takes about 60 seconds | all 30 polished seasons: 180 chapters, 150 to 200 words each | ✓ (drafts; sealing them is Will's call) |
| 4. Built features and defined seasons are canon | every proposal keeps ids, keys, mechanics and numbers. All 30 polished seasons are checked against their sealed text with tools/canon_check.py, and every reworded sentence was read. | ✓ |
| 5. Every mystery has an answer and a reveal season | SECRETS.md: 35 mysteries, all answered, all scheduled (14 answered in canon, 21 written tonight) | ✓ |
| 6. Story text literary; notes plain English | each file starts with a plain takeaway; the readability pass (R5) removed one idiom and found no Latin abbreviations | ✓ |

## Naming system

| Requirement | Where | Status |
|---|---|---|
| Every name: root, source language, meaning, why it fits | NAMES section 4 | ✓ |
| A sound system for each culture first | NAMES section 3 (15 systems) | ✓ |
| Banned patterns found and fixed | NAMES section 5: 17 changes in 8 priority rows | ✓ (fixes need Will's yes) |
| Test each major name: say aloud, memorable, web search | pronunciation guides; all 39 names searched (NAMES 4.5), including the Keeper's secret name. None comes from a banned source. Two proposed renames need a second look: "Rin and Haru" and "Ling" match well-known anime and game characters. | ✓ (two proposals flagged for Will) |
| The Keeper's prayer language: a small grammar and 30-50 roots | TONGUE.md: 12 grammar rules, 40 roots plus 7 joined words | ✓ |

## Layer plan

| Layer | File | Status |
|---|---|---|
| L0 Inventory | INVENTORY.md | ✓ |
| L1-L8 (my plan; the brief was cut off) | RESEARCH, CORE, CULTURES, NAMES, TONGUE, CHARACTERS, SECRETS, ARC, ARTIFACTS, seasons/ | ✓ |
| Alignment | ALIGNMENT.md, MORNING.md | ✓ |

## Open items for the morning

1. **Will's yes** on the name fixes (NAMES section 5) and the source fixes (RESEARCH section 2).
2. **Will's yes** on sealing the polished seasons into content/, in teaser order (2027-S1 first: its teaser shows December 18). 2027-S2's draft already uses its proposed fixes; if Will says no to them, put the canon words back first.
3. **A decision:** should the 2036-S3 epilogue print the Keeper's name, or leave it unsaid? (ARTIFACTS section 7)
4. **13 app-side items** that lore cannot fix by itself: listed in ALIGNMENT.md section 5.
