# L0 Inventory: what already exists

> **Spoilers.** This file lists the sealed ten-year story. Written 01:55-02:20, December 1, 2026.

## 1. The takeaway

The ten-year campaign is **already written**. It is not a frame waiting for content.

- 30 seasons (2027-S1 to 2036-S3), every one complete: 6 chapters, 17 whispers, an invocation, an epilogue, rules, rewards and a gift.
- A world bible: the world **Vael**, 18 regions, 31 Legends, 6 factions, 10 tiers, a history and 11 sayings.
- The app already shows it: the Season page, the Codex, the teaser 14 days before each season, the chapters week by week.

So tonight's job is **not** to start over. Rule 4 says built features and defined seasons are canon. Tonight's job is to give that story a deeper core, fix what breaks the new rules, answer every open mystery, and polish the first two seasons.

## 2. Where the canon lives

| Thing | Where | Notes |
|---|---|---|
| The season files | `content/sealed/<key>.seal` (30 files) | Each is gzip + base64, so it shows no text on GitHub. |
| The world bible | `content/sealed/world.seal` | Regions, Legends, history, tiers, factions, sayings. |
| The list of seasons | `content/manifest.json` | Keys and file names only. |
| Open, seal, check | `tools/content.py` | `open <key>`, `seal <key>`, `check`. |
| The rules every file must pass | `core/content.py` (`check_all`), Swift copy in `ArenaCore/Content/Campaign.swift` | See section 7. |
| Reveal timing | `config/rules.json` → `campaign` | Teaser 14 days before. Chapters unlock on season weeks 1, 3, 6, 9, 12, 15. |
| What a season may change | `max_rule_pct` 25 | A season changes LP or CP by at most 25%. |

**How the app reveals the story:**
- A locked card, then a teaser 14 days before a season, then the full season on its first day.
- Chapters unlock on weeks 1, 3, 6, 9, 12 and 15. One whisper shows each week (17 per season).
- The epilogue and the gift open when the season ends.
- A Legend's first bio paragraph shows when you meet them. The rest opens after their season, or on their `secret_until` season.
- History entries can carry `from`: they stay hidden until that season starts.

## 3. The world bible, in short

- **Vael** is "a world of stone, sea, and sand, held together by old vows."
- **The law of the world:** a kept promise makes the ground firm. Before the first vow, nothing stayed where it was put.
- **The Tenfold Stair:** a stepped tower of ten tiers above the city of **Ossuar**. Each tier is one year of the campaign.
- **The Last Bell** hangs at the top. When it rang, every vow in Vael felt new. It has been silent for 100 years, and it has a hidden crack inside.
- **The Undertow:** a cold, quiet tide of forgetting. It whispers "tomorrow". It rose the night the Bell stopped. It is calmed by small kept vows, never beaten.
- **The player is the Aspirant:** the first person in a century to climb. "This year, the first door opened by itself."
- **Rule of tone:** "Discipline is chosen, never forced. A missed day is weather, not sin. The Undertow is beaten by returning, not by being perfect."
- **Creation verse:** a woman with no name stood on a stone and said "I will come back here tomorrow." She did. The stone remembered her. That was the first vow.
- **History eras:** the Unsworn Age; the First Stones (Ossuar grew around one stone a thousand people promised to return to); the Casting of the Bell (300 years ago, by Hephra); the Age of Bells; the Night the Bell Stopped (100 years ago); What Really Happened (hidden until 2032-S2: Sevrin's impossible vow); the Long Quiet; the Weeping Sanctum (Ennoia; added on Dec 1 before this session); the Aspirant.
- **The ten tiers (and their gifts):** 1 Threshold (Light), 2 Forge (Rhythm), 3 Colonnade (Clarity), 4 Reliquary (Keeping), 5 Crucible (Balance), 6 Abyss (Truth), 7 Council (Direction), 8 Storm (Recovery), 9 Archive (Memory), 10 Summit (Renewal).
- **Factions:** the Bellkeepers (grey monks; only Kassur is left), the Crimson Procession (penitents in red who walk the Stair at dusk), the Hall of Tiers (rules Ossuar; has refused every climber), the Salt Caravans, the Wayfinders, the Drowned Archive.

## 4. The 30 seasons

Kinds: **Rite** keeps the tower look and happens in Ossuar. **Voyage** travels. **Bloom** breaks the mood (the contrast seasons).

| Key | Kind | Season | Region | Legend | Mechanic |
|---|---|---|---|---|---|
| 2027-S1 | rite | Ash Vigil | Ossuar | Kassur | vigil (rest on time) |
| 2027-S2 | voyage | Salt Road | Ashen Reach | Imra | waystones |
| 2027-S3 | bloom | Moon of a Thousand Lanterns | Lacquer Delta | Ivi | lanterns |
| 2028-S1 | voyage | Wine-Dark Crossing | Meridae Isles | Odalys | islands |
| 2028-S2 | bloom | Coral Carnival | Coral Verge | Tiko | parade |
| 2028-S3 | rite | Bronze Oath | Ossuar | Hephra | forge |
| 2029-S1 | rite | Marble Silence | Ossuar | the Quiet Archon | silence |
| 2029-S2 | bloom | Neon Vesper | Vesper Ward | Juno | night_market |
| 2029-S3 | voyage | Sea of Dunes | Ashen Reach | Ysmay | echoes |
| 2030-S1 | bloom | Frost Hollow | Skarn | Hollis | hearth |
| 2030-S2 | voyage | Homeward Cliffs | Meridae Isles | Ilyra | homecoming |
| 2030-S3 | rite | Gilded Bones | Ossuar | the Reliquarian | relics |
| 2031-S1 | rite | Crimson Procession | Ossuar | Mother Carmine | procession |
| 2031-S2 | bloom | Sunfield Jubilee | Solare | Pip | feast |
| 2031-S3 | voyage | Gilt Plains | Gilt Plains | Sancha | field_bells |
| 2032-S1 | voyage | The Drowned Library | Calyx | Archivist Calyx | archive |
| 2032-S2 | rite | Iron Undercroft | Ossuar | the Chained Saint (Sevrin) | undercroft |
| 2032-S3 | bloom | Mothwood | Mothwood | Nyx | moth_light |
| 2033-S1 | rite | Hall of Tiers | Ossuar | Regent Aurel | council |
| 2033-S2 | bloom | Kite Steppe | Varan Steppe | Tavi | kites |
| 2033-S3 | voyage | Starwake | Starwake | Teva | wayfinding |
| 2034-S1 | voyage | Greywater Wrecks | Greywater Coast | Morrow | salvage |
| 2034-S2 | rite | Thunder Penance | Ossuar | Storm-Bishop Vorne | storm_weeks |
| 2034-S3 | bloom | Ember Masquerade | Velmora | Duchess Velia | masks |
| 2035-S1 | bloom | Moonlit Terraces | Jadecloud Terraces | Grandmother Jade-Steam | one_cup |
| 2035-S2 | voyage | Oasis of Echoes | Sirrah Oasis | Sirr | stories |
| 2035-S3 | rite | Carved Reliefs | Ossuar | Corvin | reliefs |
| 2036-S1 | bloom | Orchard of Last Blossom | Saelune Groves | Rin and Ael | blossom |
| 2036-S2 | rite | The Final Vigil | Ossuar | the Undertow | final_vigil |
| 2036-S3 | voyage | Dawn Above the Clouds | Ossuar | the Aspirant | summit |

**The spine of the plot, as written:**
1. 2027-2028: the Stair opens. Kassur's silent vigil, Imra's road, Ivi's lanterns, Odalys's way home, Tiko's parade, Hephra's forge.
2. 2029-2031: the cost of perfection. The exiled Archon, the sleepless Juno, the blind Ysmay, rest in Skarn, Ilyra's waiting, the Reliquarian's hoard, Carmine's hidden vow.
3. 2032: the truth. The Drowned Library's missing record, then Sevrin under the Stair: his impossible vow cracked the Bell and made the Undertow.
4. 2033-2035: the people who fear the Bell (Aurel, Vorne), the ones who let go (Tavi, Teva), the masks, the tea, the true stories, the carvings.
5. 2036: the last blossom, the final vigil (the Undertow wears your face and is calmed), and the Bell rings.

## 5. The 31 Legends

| Legend | Title | Region | Debut | Role in one line | Open thread in canon |
|---|---|---|---|---|---|
| Kassur | the Bellkeeper | Ossuar | 2027-S1 | Silent monk; 40 years of one candle | His broken promise to his sister |
| Imra Saltwind | the Caravan Mistress | Ashen Reach | 2027-S2 | Never late; Kassur's sister | Letters he never answers |
| Ivi | of the Nine Lanterns | Lacquer Delta | 2027-S3 | Paints lanterns that glow for kept promises | - |
| **Ennoia** | of the Weeping Sanctum | Ossuar | 2027-S3 (guest) | The weeping statue; answers only for the one who kneels | Who made her; the woman with no name |
| Odalys Vane | the Captain | Meridae | 2028-S1 | Ten years trying to sail home | Her compass spins |
| Tiko Brightgill | the Drum Diver | Coral Verge | 2028-S2 | Turns practice into a parade | - |
| Hephra | the Forge-Mother | Ossuar | 2028-S3 | Cast the Bell 300 years ago; forged Sevrin's chains | **Why she is still alive** |
| the Quiet Archon | - | Ossuar | 2029-S1 | Exiled teacher; asks only questions | - |
| Juno Wire | the Shrine Hacker | Vesper Ward | 2029-S2 | Rewires neon shrines; never sleeps | **What her "very old, very dangerous" data is** |
| Ysmay | the Sand Oracle | Ashen Reach | 2029-S3 | Blind seer, about 130; Imra's mother | **How she saw the Aspirant 100 years ago** |
| Hollis Ember-Hearth | the Hearthkeeper | Skarn | 2030-S1 | Teaches rest as a skill | His lost brother (Morrow) |
| Ilyra | the Loom-Watcher | Meridae | 2030-S2 | Weaves by day, unpicks by night | - |
| the Reliquarian | - | Ossuar | 2030-S3 | Hoards relics of broken vows; afraid | **His real name** |
| Mother Carmine | of the Procession | Ossuar | 2031-S1 | Leads the penitents; tried to ring the Bell 30 years ago | Her daughter (= Velia) |
| Pip Marigold | the Festival Master | Solare | 2031-S2 | Joy is a discipline | - |
| Sancha | the Bellrider | Gilt Plains | 2031-S3 | Rings field bells by hand | - |
| Archivist Calyx | - | Calyx | 2032-S1 | Ghost librarian of every vow ever made | answered: the Reliquarian took it and sold it to Velia (2032-S1, returned 2034-S3) |
| the Chained Saint (Sevrin) | - | Ossuar | 2032-S2 | Last ringer; his impossible vow made the tide | (answered Dec 1: Ennoia's water kept him alive) |
| Nyx Lumen | the Moth Child | Mothwood | 2032-S3 | The Bell's last note, as a child | (answered in 2036-S3) |
| Regent Aurel | - | Ossuar | 2033-S1 | Rules the Hall; fears a second tide | - |
| Tavi Highstring | the Kite Runner | Varan | 2033-S2 | Wins by letting go | - |
| Teva | the Wayfinder | Starwake | 2033-S3 | Sails with no map | - |
| Morrow | the Wrecker | Greywater | 2034-S1 | Wrecks ships, then saves the crews; Hollis's brother | - |
| Storm-Bishop Vorne | - | Ossuar | 2034-S2 | The Regent's general; calls storms | - |
| Duchess Velia | of the Masks | Velmora | 2034-S3 | Hosts the masquerade; Carmine's lost daughter | (answered in bios) |
| Grandmother Jade-Steam | - | Jadecloud | 2035-S1 | One cup of tea a day for 80 years | - |
| Sirr | the Gardener | Sirrah | 2035-S2 | Plants a tree for every true story | - |
| Corvin | the Carver | Ossuar | 2035-S3 | Carves your climb on the Stair's walls | - |
| Rin and Ael | the Saelune Twins | Saelune | 2036-S1 | Keep Kassur's half candle | - |
| the Undertow | - | Ossuar | 2036-S2 | Every dropped vow, wearing your face | - |
| the Aspirant | - | Ossuar | 2036-S3 | You, seen from outside | **Why the first door opened for you** |

## 6. The 18 regions

Inspirations are for notes only. Story text must never name them (the content check bans the words).

| Region | Kind | Feeling | Inspired by (notes only) |
|---|---|---|---|
| Ossuar | rite | solemn, sacred | Southern-European penitent stone cities; brutalist stairs |
| The Ashen Reach | voyage | vast, harsh, patient | Saharan salt caravans |
| **The Lacquer Delta** | bloom | warm, family, food | **Vietnam's Mekong Delta**: floating markets, lacquer, the autumn moon festival, water puppets, the man in the moon |
| The Meridae Isles | voyage | heroic, homesick | Greek islands and the Homeric sea |
| The Coral Verge | bloom | loud, joyful | carnival towns and stilt villages |
| Vesper Ward | bloom | electric, sleepless | neon mountain cities of East Asia |
| Skarn, the Frost Hollow | bloom | cozy | Nordic longhouses |
| The Gilt Plains | voyage | proud, musical | Andalusian white towns, guitars at dusk |
| Solare | bloom | generous, golden | Provence and Tuscany |
| Calyx, the Drowned Library | voyage | curious, sad | the lost great library of antiquity |
| The Mothwood | bloom | eerie but kind | fae forests |
| The Varan Steppe | bloom | free, windy | the Central Asian steppe; kite fighting |
| The Starwake | voyage | brave, guided | Pacific wayfinding; stick charts |
| The Greywater Coast | voyage | hard, stubborn | Cornish wreckers |
| Velmora | bloom | glamorous, playful | the canal city carnival |
| The Jadecloud Terraces | bloom | calm, wise | Chinese tea mountains; moon viewing |
| The Sirrah Oasis | voyage | restful | Persian walled gardens |
| The Saelune Groves | bloom | tender, short-lived | Japanese blossom shrines |

Each region has three **world projects** (small, medium, large) that the player pays for with Embers. Once paid, a project is built for good and shows on the Season page ("You built here").

## 7. The rules every content file must pass (`check_all`)

1. Each year has one Rite, one Voyage and one Bloom.
2. No real place, culture or source is named (a banned-word list: real countries, cities, religions, and the sources: "odyssey", "blasphemous", "arrakis" and others).
3. Theme colors pass contrast checks.
4. Rite seasons keep every element of the tower look (stepped border, light slits, carved relief, iron frame, gold rule). Bloom seasons mix.
5. A season changes LP or CP by at most 25%. Mechanics come from a fixed list of 30.
6. Each season brings one new Legend (Ennoia is the one exception: a guest only).
7. Every season is fully written (chapters of 60+ words, 17 whispers, and so on).
8. Every region and Legend is fully written. Each region has one small, one medium and one large project.

## 8. Built features the story must explain or fit around

From the app's glossary (`locales/en.json` → `glossary`) and the built pages:

| Feature | In the app | Story meaning today |
|---|---|---|
| Champion | a project or skill you work on | **none** |
| Match / Win | one timed work session / a finished one | none (text says "match") |
| LP, Rank (Iron → Challenger), Mark, Division | seasonal standing | **none**; rank emblems are painted masks (Iron = the cracked stone mask) |
| Mastery | lifetime level by hours | none |
| Streak (daily, weekly), Shield | coming back; a shield covers one missed day | partly: "keep your candle", "a missed day is weather" |
| Vow | a weekly goal | yes (world terms) |
| Recall | a 5-minute break after a match | none |
| Break themes (10) | petals, shore, rain, aurora, fireflies, deep, dunes, koi, hearth, snow | **none** |
| Vitality, Care points (CP) | self-care Champion | partly: Skarn and Hollis teach rest |
| Quest, Main Quest, Clash, Busy day, Frozen | tasks and sprints | some mechanics use them |
| Checkup | the weekly review | 2029-S1 adds "one question in the Weekly Checkup" |
| Embers | the reward currency | **none** (fits candles and fire) |
| World projects | rebuild regions with Embers | yes: each region's projects |
| Rewards (claims) | real-life items you claim | none needed |
| The Sanctum | Ennoia's reading: lanterns = what works, koi = setbacks, lotus = next steps; the Keeper prays | yes (added Dec 1) |
| Big Idea Log | long-term goals split into first steps | none |
| Logo | a four-point star in a ring broken at four points, a bead in each break | **none** |
| Codex | the rulebook | none needed |
| Season reset | ranks reset each season; inactive Champions drop | **none** |
| Seasons and tiers | 3 seasons a year, one tier a year | yes |

## 9. Problems found

### 9a. Names that break the new naming rules

| Name | Rule broken |
|---|---|
| Imra **Saltwind**, Tiko **Brightgill**, Tavi **Highstring**, Hollis **Ember-Hearth**, Grandmother **Jade-Steam** | glued English words |
| **Jadecloud**, **Starwake**, **Greywater**, **Mothwood**, **Sunfield** (season name) | glued English words in place names |
| **Nyx** Lumen | Nyx is a major existing character (the night goddess; Hades the game) |
| **Pip** Marigold | "Pip" is a famous character and a nickname used for a hobbit in a banned source |
| **Teva** | a well-known brand |
| others to test by web search in L3 | Vael, Ossuar, Kassur, Juno, Corvin, Aurel, Sevrin, Ysmay, Ilyra, Velia |

### 9b. Mysteries with no written answer (rule 5)

1. Why Hephra is still alive after 300 years.
2. How Ysmay saw the Aspirant coming 100 years ago.
3. Why the first door opened "by itself", and why for you.
4. ~~Who took Calyx's missing record~~ Answered in canon: the Reliquarian took it, sold it to Velia, and asks for it back in 2034-S3.
5. What Juno's "very old, very dangerous" data is.
6. The Reliquarian's real name.
7. Who made Ennoia; whether she is the woman with no name.
8. Who the Pool Keeper is, and what language she prays in.
9. Why Carmine's rope burned her hands when the Bell did not ring. (Implied by Sevrin's "fear in a nice coat", never said.)
10. Why Odalys's compass spins.
11. Who wrote the "small note in old handwriting" under the library shelf (2032-S1) that names Sevrin and leads you under the Stair (2032-S2).
12. Why Hollis's fire has burned for 600 years (flavor, not posed as a mystery; answered anyway in SECRETS).

### 9c. Built features with no story meaning

Champions, matches, LP and ranks (the masks), Mastery, Recall breaks and their 10 scenes, Embers, the logo, the season reset, Big Ideas. L2 gives each one a meaning that does not need the feature to change.
