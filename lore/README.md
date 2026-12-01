# lore/: the story bible for Habit Arena

> **Start here.** This folder holds the story core for ten years of seasons (2027 to 2036): the world, its people, its secrets, and ready-to-use text.
> Everything here is a **proposal**. Nothing in lore/ changes the app. The sealed files in content/ stay the source of truth until Will seals a change.
> **Spoilers:** SECRETS.md, ARC.md and seasons/ give away the whole story.
> **After the overnight session (December 1, 2026):** read MORNING.md first, then ALIGNMENT.md (what to change outside lore/, and in what order).

## 1. What wins when two sources disagree

1. **Built features and sealed content** (the app, content/sealed/). Canon.
2. **Will's brief** (Ennoia, the Sanctum symbols, the ranks, the logo, the mood). Canon.
3. **lore/**. Proposals that fit 1 and 2, with every change listed.

## 2. Read in this order

| # | File | What it is | Read it when |
|---|---|---|---|
| 1 | CORE.md | the world on one page: the one law, Ennoia, the player, and what every built feature means in the world | always first |
| 2 | CHARACTERS.md | all 31 Legends: want, wound, vow, flaw, turn | writing anyone |
| 3 | SECRETS.md | every mystery, its answer, and the season that reveals it | before planting a hint |
| 4 | ARC.md | the ten-year plan: 30 seasons, threads, mood rhythm | planning a season |
| 5 | CULTURES.md | the 18 regions: how each keeps promises, what real cultures inspire it | writing a place |
| 6 | NAMES.md, TONGUE.md | sound systems, every name's root, the Keeper's language (Velun) | naming anything |
| 7 | ARTIFACTS.md | ready text: Codex entries, rank masks, captions, Sanctum lines, and exact lines for content/ (section 7) | putting text in the app |
| 8 | seasons/ | all 30 seasons, polished and checked against their seals, one file each (2027-S1 and 2027-S2 first; the other 28 are bonus polishes) | sealing a season |
| 9 | RESEARCH.md | sources, risks, and the source-echo fixes | checking a borrowed idea |
| 10 | INVENTORY.md | what canon already contains (written first, from the seals) | checking a fact |

Working files: STATE.md (where the night's work stands), DECISIONS.md (every choice, one line of reasoning each), CRITIQUE.md (what each review found), BRIEF_CHECK.md (the brief, line by line). Tools: tools/canon_check.py (compares a polished season with its sealed text; read-only) and tools/apply_polish.py (copies a polished season's story text into an opened season file).

## 3. Rules that never break

1. **What is kept, stays.** Kept promises make the world solid. Every story beat obeys this.
2. **Ennoia does not move.** She holds; she answers only about the one who kneels. The story moves around her. She gets no new powers.
3. **The player is the Aspirant:** not chosen, only someone who kept coming back.
4. **Every mystery has a written answer and a reveal season** (SECRETS.md) before its first hint goes in.
5. **The story never needs a built feature to change.** It explains features, or fits around them (CORE section 7).
6. **No names, plots, places or signature ideas** from Dune, League or Arcane, Lord of the Rings, or Game of Thrones.
7. **PG-13.**
8. **A story beat is about 60 seconds:** a chapter is 150 to 200 words.
9. **Real cultures inspire, and are never named** in story text.
10. **Names follow NAMES.md:** no apostrophes, no filler endings, no "Shadow-/Dark-/Blood-", no glued English words. And in Velun, "tomorrow" (*velila*) always takes *na*.

## 4. How to add or polish a season

1. Pick the region, the Legend and the habit skill (CULTURES, ARC).
2. Fill the Legend's row: want, wound, vow, flaw in the vow, turn (CHARACTERS).
3. Pick the one thread beat this season carries (ARC thread matrix), and check the reveal calendar (SECRETS section 4).
4. Write 6 chapters of 150 to 200 words, 17 whispers, and an invocation and an epilogue of 4 lines or more.
5. Keep every built number: mechanics, weeks, rewards (rule 5).
6. Tell the season's built pieces inside the story: the mechanic, the week-6 event and its rule, the week-8 twist (every season's twist starts in week 8, so the week-9 chapter tells it), the finale, and the gift, handed over in the last chapter. The season's small scoring bonus (its `rule`) stays on the app's season card; the story does not state it (D65). Use the app's own words for counted things ("mark", "Main Quest"), and never use an app word in another sense for something the player counts (the Embers note in ALIGNMENT.md section 5).
7. Give every listed cameo at least one beat. A cameo may appear without a name (the silent monk, the man in the gold mask), but not be missing.
8. If you polish a sealed season, run the check: `python3 lore/tools/canon_check.py content/sealed/<key>.seal lore/seasons/<key>.md`. Add `--near` to see, under each changed sentence, the closest sentence in your draft. Review every sentence it lists.
9. To put it in the app: `python3 tools/content.py open <key>`, edit `content/_open/<key>.json`, then `python3 tools/content.py seal <key>`. Then copy the story text in with `python3 lore/tools/apply_polish.py lore/seasons/<key>.md content/_open/<key>.json --write` (without `--write` it only reports). It copies the chapters, whispers, invocation and epilogue, and lists any name, tagline or reward proposal for you to decide by hand. Sealing removes the open copy and runs the content checks. Then run the tests. Seal in teaser order: 2027-S1 first (its teaser shows December 18).
