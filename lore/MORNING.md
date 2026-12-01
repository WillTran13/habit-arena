# Good morning: the overnight lore session

> Plain English, with few spoilers. The details are in ALIGNMENT.md (what to do) and README.md (how lore/ is organized).

## The takeaway

- **The story core is built**, and **all 30 seasons now have a polished draft** in lore/seasons/, checked line by line against what is sealed in the app.
- **You can seal 2027-S1 today.** It needs no decision from you, and its teaser shows on December 18. Sealing takes about five minutes with a new copy tool (ALIGNMENT.md section 2).
- **Nothing outside lore/ was changed.** content/, app code and your data were only read. Nothing was pushed.

## What happened overnight

| Part | Result |
|---|---|
| Story core | CORE.md: the one law of the world, Ennoia's place in it, who the player is, and what every built feature means in the world |
| People and places | 31 Legends (CHARACTERS.md), 18 regions (CULTURES.md), a sound system for every culture and a root for every name (NAMES.md), the Keeper's language with 47 words (TONGUE.md) |
| Mysteries | 35, each with a written answer and the season that reveals it (SECRETS.md) |
| Seasons | 30 polished drafts: chapters at about 60 seconds each. The story tells every season's mechanic, event, twist, finale and gift. Each season's small scoring bonus stays on the app's season card (DECISIONS D65). In the last hour, every one of these was checked by hand against the app's rules |
| Tools | lore/tools/canon_check.py (proves a draft keeps the sealed story) and lore/tools/apply_polish.py (copies a draft into an opened season, so nothing is retyped) |
| Log | DECISIONS.md (69 choices, each with its reason), CRITIQUE.md and STATE.md (133 review cycles and what each found), 126 local commits |

## What needs your yes or no

1. **Seal 2027-S1** (no decision needed, just the steps). While it is open, you can also fix one line of its finale lore (ALIGNMENT.md section 5, item 13).
2. **2027-S2's proposals:** the tagline "Salt is wealth" (instead of water), and Imra without the surname "Saltwind". Before April 17, 2027.
3. **Name fixes** (NAMES.md section 5). Two matter most, because the names come from stories we promised not to borrow from: Pip Marigold and the Greywater Coast. You have until April 2028. Two of my own low-priority proposals turned out to echo well-known anime and game characters (Haru, Ling); NAMES.md section 4.5 has the details.
4. **The 2033-S1 crest**, which describes a throne of iron and gold. A replacement is proposed.
5. **One open story choice** for the very last season: say the Keeper's name aloud in the last lines, or leave it unsaid. Both work.
6. **Thirteen app-side items** that lore cannot fix by itself, such as a "Legacy rank" that one season mentions but the app does not have, or "embers" meaning two things since the Rewards feature arrived (ALIGNMENT.md section 5).

## Things to know

- Two check-ins were scheduled as a backup (04:30 and 06:31). If you see messages from them, they are from the night.
- In my sandbox shell, git shows 120 files as changed: 74 art files under apple/Art/StillPool and StillPoolSource, and 46 sound files under apple/Sound. All 120 are Git LFS files, and the sandbox has no git-lfs, so it reads them wrong. I did not touch them; your Terminal should show them clean. Your own uncommitted Package.swift change is still uncommitted.
- content/_open/world.json is still open from yesterday. It is identical to the sealed copy, so you can remove it.

## Where to start reading

1. ALIGNMENT.md, section 0 and section 1 (five minutes).
2. CORE.md, section 0 (two minutes; spoilers begin in section 4).
3. A season you know: lore/seasons/2027-S1.md.
