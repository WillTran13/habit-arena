# ALIGNMENT: what to change outside lore/, and in what order

> Written in the alignment phase of the overnight session (December 1, 2026). Plain English.
> Nothing outside lore/ was changed tonight. Everything here waits for Will's yes.
> **Spoilers** in sections 3 to 5 (names and fixes only, no plot).

## 0. The takeaway

- **All 30 seasons have a polished draft** in lore/seasons/, checked against its sealed text. Sealing one takes about five minutes with the new copy tool (section 2).
- **Seal 2027-S1 first.** Its teaser shows on December 18, 2026. It needs no decision from you.
- **17 name changes are proposed** (section 3). Two are high priority, because the names come from banned sources: Pip Marigold and the Greywater Coast. The first season that uses either is 2028-S2 (teaser April 17, 2028), so there is time.
- **Region ids, season keys and Legend ids never change.** Only text that players read changes.
- **13 app-side items** need your call; lore cannot fix them (section 5).
- **The last hour was a hand check against the app.** Every season's mechanic, event, twist, finale and gift was compared with its sealed rules, side by side; small story fixes went into 24 seasons (CRITIQUE.md, cycles R93 to R133). The final regression is clean: 0 tool problems, 0 changes outside the story fields.

## 1. Priority order

| # | What | When | Where |
|---|---|---|---|
| 1 | Seal 2027-S1 (while it is open, also fix its finale lore: section 5, item 13) | before December 18, 2026 | section 2 |
| 2 | Decide 2027-S2's proposals: the tagline ("Salt is wealth"), Imra without "Saltwind", the Salt Crest | before April 17, 2027 (its teaser shows the tagline) | sections 3 and 4 |
| 3 | Seal 2027-S2 and 2027-S3 | before April 17 and August 18, 2027 | section 2 |
| 4 | Decide the two high name fixes (Pip Marigold, Greywater) | before April 17, 2028 | section 3 |
| 5 | Decide the 2033-S1 crest text (a throne in iron and gold) | before its teaser, December 18, 2032 | section 4 |
| 6 | Decide whether the 2036-S3 epilogue prints the Keeper's name | any time before 2036 | lore/seasons/2036-S3.md |
| 7 | The app-side items | when convenient | section 5 |
| 8 | Seal the other seasons in teaser order | at least 14 days before each season starts | section 2 |

## 2. How to seal a polished season (about five minutes)

From the repo root in your Terminal:

1. `python3 tools/content.py open <key>`
2. `python3 lore/tools/apply_polish.py lore/seasons/<key>.md content/_open/<key>.json` (a report only: it shows what will change, and lists any name, tagline or reward proposal)
3. The same command with `--write` at the end. It copies only the chapters, whispers, invocation and epilogue.
4. If the report listed proposals and you said yes, edit those fields in `content/_open/<key>.json` by hand.
5. `python3 tools/content.py seal <key>` (it runs the content checks and removes the open copy)
6. `python3 -m unittest discover tests` (the content tests check structure only: 6 chapters of 60+ words, 17 whispers)
7. Optional proof: `python3 lore/tools/canon_check.py content/sealed/<key>.seal lore/seasons/<key>.md` should now print 0 changed sentences.

**Sealing order.** Teasers show 14 days before a season starts (`campaign.teaser_days`): December 18 for S1 seasons, April 17 for S2, August 18 for S3.

| Season | Teaser | Decisions needed first |
|---|---|---|
| 2027-S1 | Dec 18, 2026 | none (while it is open, you can also fix its finale lore: section 5, item 13) |
| 2027-S2 | Apr 17, 2027 | its proposals (tagline, Saltwind, Salt Crest); the draft already uses them |
| 2027-S3 | Aug 18, 2027 | none |
| 2028-S1 | Dec 18, 2027 | none (the draft calls Imra by her first name) |
| 2028-S2 | Apr 17, 2028 | Pip Marigold, Brightgill |
| 2028-S3 to 2030-S3 | 2028 to 2030 | Juno Wire (2029-S2, 2030-S1); Ember-Hearth and Skarn (2030-S1) |
| 2031-S1 to 2036-S3 | 2030 to 2036 | see section 3 for each name; 2033-S1's crest (section 4) |

## 3. Name changes (proposals, NAMES.md section 5)

Counts are how many times each name appears today, in the sealed content and in the polished drafts' story text. A rename touches the world file too (Legend and region names), through `python3 tools/content.py open world`.

| Priority | Change | Today in content/ (sealed seasons and the world file) | In the polished drafts' story text | How to apply |
|---|---|---|---|---|
| High | Pip Marigold → **Olivo** | Pip 30 (2028-S2 5, 2031-S2 17, 2033-S2 2, 2036-S3 1, world 5); Marigold 7 | Pip 30, Marigold 4 | replace "Pip Marigold" first, then "Pip" |
| High | the Greywater Coast → **the Glawmor Coast** | 6 (2034-S1 3, world 3) | 1 (2034-S1) | the region id stays `greywater` |
| Medium | Nyx Lumen → **Suan** | Nyx 41 (2032-S3 30, 2036-S1 3, 2036-S3 1, world 7); Lumen 3 | Nyx 42 | replace "Nyx Lumen" first, then "Nyx" |
| Medium | Teva → **Hoku** | 15 (2033-S3 13, world 2) | 17 (2033-S3) | |
| Medium | Juno Wire → **Ling** | Juno 29 (2029-S2 18, 2030-S1 3, 2032-S1 2, 2034-S3 2, 2036-S2 1, 2036-S3 1, world 2); "Juno Wire" 5 | Juno 30 | replace "Juno Wire" first, then "Juno"; never the plain word "wire". Web check: "Ling" is also the name of well-known anime and game characters (NAMES 4.5), so you may want another root |
| Medium | drop the glued surnames: Imra Saltwind, Tiko Brightgill, Tavi Highstring, Hollis Ember-Hearth | Saltwind 7, Brightgill 5, Highstring 4, Ember-Hearth 4 | 0, 2, 1, 1 | "the Saltwind crest" becomes "the Salt Crest" (2027-S2) |
| Medium | Grandmother Jade-Steam → **Grandmother Yibei** | 13 (2035-S1 10, 2036-S1 1, world 2) | 12 | |
| Medium | the Mothwood → **Liosan** (and "the moth forest") | 12 (2032-S3 5, 2036-S1 1, 2036-S3 1, world 5) | 4 | |
| Medium | the Starwake → **Waiara** | 4 (2033-S3 1, world 3) | 0 | |
| Medium | the Jadecloud Terraces → **the Yunti Terraces** | 2 (world) | 0 | |
| Medium | the Sunfield Jubilee → **the Long Table Jubilee** | 3 (2031-S2 2, world 1) | 1 | |
| Medium | "the Kite Runner" → **"the Kite Fighter"** (Tavi's title) | 1 (world) | 0 | |
| Low | Skarn → **Arinn** | 13 (2030-S1 7, world 6) | 7 (2030-S1 5, 2034-S1 2) | |
| Low | Ael → **Haru** ("Rin and Haru") | 7 (2036-S1 4, world 3) | 7 | web check: "Rin and Haru" is already a famous anime pair, so look for another root first (NAMES 4.5) |

The counts come from a whole-word search, run read-only tonight. The drafts' counts cover only the story text that the copy tool copies (chapters, whispers, invocation, epilogue); a name in a draft's title or notes is not counted. **No rename appears in app code, SPEC.md or locales/en.json**, so every rename is a content change only.

## 4. Source fixes and reward text

| Fix | Where | State |
|---|---|---|
| Pip Marigold (two names from one banned source) | rename, section 3 | needs your yes |
| The Greywater Coast (a banned source's place name) | rename, section 3 | needs your yes |
| The 2033-S1 crest, "a stepped throne in iron and gold" (a banned source's most famous object) | 2033-S1 reward text (crest and flavor): "a stepped seat of black stone with a gold seal" | needs your yes; the copy tool lists it |
| The 2033-S1 iron chair | chapter 1 | already fixed in the draft (a black stone chair) |
| Water as wealth (a banned source's signature idea) | 2027-S2 whisper 2 and tagline; the Ashen Reach "people" field in the world file | whisper fixed in the draft; tagline and world line need your yes |

## 5. App-side items (lore cannot fix these)

| # | Item | Where | Suggested fix |
|---|---|---|---|
| 1 | SPEC.md section 4x is titled "The Still Pool, the Well Keeper and the Big Idea Log"; the app and the lore say "the Keeper" (the Pool Keeper) | SPEC.md section 4x | pick one name and use it in both |
| 2 | Ennoia's reading asks for "the rising lanterns, the storms, and river lanterns", but the Sanctum shows koi (setbacks), small lanterns (insights) and lit lotus (next steps) | locales/en.json: the `insider.model` prompt (about line 355) and the item at about line 1831 | use the Sanctum's three symbols, so the words match the pictures |
| 3 | 2031-S1's canon finale promises "your Legacy rank across 5 years"; SPEC.md has no Legacy rank | content 2031-S1 (finale text) | change the line, or build the rank |
| 4 | 2031-S1's rule says "10 steps in a row reach a landing", but its canon lore says the Procession "never moves backward" and waits on missed days | content 2031-S1 (mechanic) and the engine | check what the engine does, then make the words match |
| 5 | Kassur's tie in the world file says "twenty years"; canon elsewhere says forty (2027), forty-five (2032), fifty (2036) | the world file | "forty years" |
| 6 | The Ashen Reach's "people" field in the world file still says water is wealth | the world file | "salt and time", as the 2027-S2 draft already says |
| 7 | 2034-S3's canon mask twist "no screens after dark" is something the app cannot see | content 2034-S3 (chapter 2) | keep it as an honor rule, or swap it for a twist the app can check |
| 8 | Paper koi are a joyful festival thing in 2029-S2, while koi mean setbacks in the Sanctum | 2029-S2 | no change needed; just know it |
| 9 | 2027-S1's canon epilogue says "The monk said two words this season"; he says three ("Sister", "Not yet") | content 2027-S1 (epilogue) | "said almost nothing this season", or keep it |
| 10 | content/_open/world.json is still open from yesterday; it is identical to the sealed world file | content/_open/ | remove it (sealing removes open copies by itself) |
| 11 | 2034-S1's canon salvage rule says a salvaged wreck will "recover a mark", and its twist "restores one lost mark". But SPEC.md says marks and LP never go down (section 4, and the "No punishment" rule). 2031-S1's "a Crucible mark that cannot be lost" hints the same. The salvage engine is not built yet | content 2034-S1 (mechanic, twist); 2031-S1 (twist) | when you build salvage, decide what "recover" means (for example, a bonus mark after a missed week), then make the words match. The 2034-S1 draft follows the canon words |
| 12 | Since the Rewards feature (SPEC.md section 4s, November 20), "Embers" are points you spend and a "Reward" is a real-life treat. Four older sealed seasons use the same words for other things: 2030-S1 counts "embers" as fuel for its Hearth (30 make a shield), 2028-S3's forge turns CP into bronze for "small rewards you choose (... a treat you define)", 2029-S2's night-market stalls each give "one small, fun reward", and 2034-S2's storm week promises "bigger rewards" | content 2030-S1 (mechanic, finale, gift "The Ember Box"); 2028-S3, 2029-S2 and 2034-S2 (mechanic) | rename the Hearth's unit (for example "coals"); decide whether forge treats become Rewards; say "more LP" for the storm week. If you rename, the 2030-S1 draft needs the same change ("ember" appears 6 times in its story) |
| 13 | 2027-S1's canon finale lore says the first door opens for "one long, quiet piece of work, done well, while the city sleeps". In a season about sleeping on time, that tells the player to work at night, and the sleep window gives 0 LP to a match that starts within an hour of bedtime | content 2027-S1 (finale lore) | "one long, quiet piece of work, done well". The polished chapter 6 already says it the safe way |

## 6. What lore/ already holds, so nothing is lost

- ARTIFACTS section 7 (lines for content/): every line is now inside its polished season, sometimes in slightly different words. The season file wins.
- ARTIFACTS section 6: six new sayings for the world file (optional).
- CHARACTERS section 7: a Legend card for the Keeper (optional; it never prints her name).
- SECRETS.md: 35 mysteries, each with its answer and the season that reveals it.

## 7. What does not change

Region ids, season keys, Legend ids, mechanics, numbers, weeks, rewards and built features, except the proposals named above.
