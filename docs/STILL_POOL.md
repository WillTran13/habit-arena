# The Still Pool (home of the Well Keeper)

> **Redesigned on November 30, 2026 (the statue Ennoia, then called the Iron Saint).** This file still describes the first design (the Well Keeper's stone, storms, the tablet, the altar) in its body. What is built now: SPEC.md section 4x and `apple/STATUS.md`. The tools and the art folders are the same.

**Takeaway:** the All-Being Insider becomes a place. A hidden cave holds a still black pool. You
click the Well Keeper; she drops a white stone; the water rings while Apple's on-device model
reads your weeks. Then what the app counted comes up out of the water: **golden lanterns** rise
for what works, **storms** turn under the surface for what gets in the way, and **river
lanterns** wait on the stream as next steps. Big Ideas live at an **altar** by the stream; the
count lives on a **tablet**. Every claim still cites the app's own facts.

**The art rule:** painted art comes from an image AI chat (Gemini, ChatGPT or Midjourney), made
from the prompts in `docs/STILL_POOL_PROMPTS.md`. The code never paints scenes or characters. It
loads the PNG layers and adds all motion: ripples, storms and lightning, koi, mist, dust, lantern
sway, parallax. Until the art exists, each layer draws a plain placeholder shape in the same
place, so the page works before the first PNG.

| Document | What it holds |
|---|---|
| `docs/STILL_POOL.md` (this file) | The plan: the five sections of the brief, then sound, access, speed, tests, risks and later ideas |
| `docs/STILL_POOL_PROMPTS.md` | The image chat, ready to paste: Prompt 0 and Prompts 1 to 13, each with Positive and Negative blocks |
| `docs/STILL_POOL_PIPELINE.md` | From the image AI's files to the app: cutting off the gray, splitting rows, sizing, lining up, calibrating, checks |
| `apple/Art/StillPool/scene.json` | Where everything sits, in plate pixels, measured on the real painting |
| `apple/Art/StillPool/sprites.json` | Each cut piece's box on its canvas (made by `build.py`) |
| `docs/images/still-pool-guide.png` | The gray sketch that went with Prompt 0 (no words) |
| `docs/images/still-pool-layout.png` | The same first sketch with every place named (the first guess, not the real places) |
| `docs/images/still-pool-places.jpg` | The real places, drawn over the painting |

## Built: what is in the app now (November 30, 2026)

![The Still Pool in the app](images/still-pool.jpg)

Will made the 15 pictures with the prompts, and the page is built on them. The rest of this file
is the plan it was built from. Where the plan and the app differ, this table is right.

| The plan said | The app does |
|---|---|
| Two backgrounds (16:9 and 21:9) | **One** background, `sp_back.jpg` (3654 × 1535): the 16:9 painting in the middle, blended at its sides into the wider one. Places are still 16:9 plate pixels (3840 × 2160); the background reaches from x = −653 to x = 4489 |
| The Keeper 820 px tall at the near-left rim | 430 px tall on the left ledge, in scale with the stairs and the columns (the cave looks bigger) |
| The tablet on the near floor, the Big Idea lanterns on the stream | The tablet stands on the far rim, left of the moonbeam. The Big Idea lanterns float in the pool by the stream's mouth. River lanterns (lotuses) are on the stream |
| The front column and stump at the window's edges | They stand at fixed places in the cave (x = 60 and x = 3500), nearest to you: they move the most with the pointer, and slide out of view when a card opens |
| The model says each lantern's kind | The app works it out from the facts the lantern cites (the total: summary; a peak fact: peak window; else: strength). The schema did not change |
| Paper boats moored at the altar for planned steps | Paper boats appear only when steps are released: they float from the idea's lantern down the stream |
| A mist shader (`poolMist`) and six rings | Mist is soft patches drawn in code; the ripple shader has four rings and the calm drift |
| A stone swatch that tiles | The stone fills the card once (no tiling), under a 42% dark veil |
| Keys ⌘Return, I, ↑ ↓; a Still Pool menu; right-click; a VoiceOver announcement | Not built. Keys now: Space, ← →, Return, Esc, K, B, T. Every thing is a VoiceOver button |
| New sounds and a cave ambience (Appendix A) | Not built. The page uses the app's sounds: `storyCard` (the drop), `streak` (the reading), `steps` (a release), `select`, `tap`, `sheetClose`, `error` |
| `apple/tools/stillpool/` cut, fit, align, tile, plate, check | One tool, `build.py`, and `overlay.py` (the pipeline doc is up to date) |

**Checked on Will's Mac, with demo data only** (the commands are in Appendix E):

| Check | Result |
|---|---|
| Engine tests (`test`) | 115 pass, with 7 new for the pool's logic |
| Python suites | 47 pass |
| Commands through both engines (`commands`) | Passed |
| Shots (`shots`) | 113 pictures, no FAIL: the pool empty and read, every card, an ultrawide, a small and a narrow window |
| The moving scene (`poolframes`) | 66 frames looked at: the drop, the splash, the koi gathering, the old lanterns sinking, the new ones rising, storms and lightning, a release |
| The real window (`pooltest`) | The art decodes; T, B, K, Esc, the arrows and Return work; clicks open and close cards; a click on the Keeper and Space each gave a live reading from Apple's model in 10 to 11 s; 20% of one CPU core while it moves; the art is let go on leaving |

**Known limits**
- The on-device model is small. Its advice is sometimes weak or odd (one live reading told the demo
  player to rest in the peak window). The app checks the facts each item cites, not whether the
  advice is wise. The next step there is prompt work (Appendix G).
- The reading takes about 10 s on Will's Mac. The Keeper listens during that time.
- Not tested by hand: VoiceOver, Reduce Motion in the real window, a real ultrawide screen (the
  shots cover the shapes).

**Revision 2 (November 30, 2026), from Will's second brief.** What changed:

| Before (revision 1) | Now |
|---|---|
| ComfyUI or Midjourney; one master painting, cut into plates | One image chat: Prompt 0 is the background and the style anchor; every other piece is its own cutout |
| A 21:9 painting, 4032 × 1728 | A 16:9 painting, 3840 × 2160, plus an optional 21:9 version for ultrawide screens |
| Green, magenta and white screens for keying | One flat mid-gray (#808080) backdrop for every cutout, with wide margins |
| Style words without names | The brief's names (League of Legends, Dune) and its exact reference sentence |
| One lantern, one storm | Three lantern shapes (summary, peak, strength), three storm states (forming, full, breaking), three river pieces, three koi |
| A painted 9-slice card | A stone swatch and a gold corner; the card is built from them in code |
| Positions fixed in code | Positions in `scene.json`, measured on the real painting |
| The stone flies to the moonlight | The stone drops straight down from her hands; the rings travel to the moonlight |

**What stays the same:** the app counts, and the model only explains (SPEC section 4x). Each
item must cite the facts it uses; an item that cites no matching fact is dropped and counted.
Readings are saved in the event log exactly as written. Nothing leaves the Mac.

---

## 0. The experience

### One visit

1. **You open the page** (sidebar, or ⌘9). The cave fades in. The pool is still; koi shadows move
   under the water; dust turns slowly in the moonbeam; the stream runs. A quiet cave sound starts.
2. **You point at things.** The pointer becomes a hand over anything you can click, the thing
   brightens, and a short label in plain words appears beside it.
3. **You click the Well Keeper** (or press Space). She lets the stone go. It falls into the water;
   rings spread across the pool; when the first ring reaches the moonlight, the light flares.
4. **The Keeper listens.** While the model reads (about 6 seconds on Will's Mac), soft rings pulse
   from where the stone fell, the koi gather under the moonlight, and the beam breathes faster.
5. **The reading arrives.** The koi scatter. Golden lanterns rise out of the water one by one.
   Storms gather under the surface. River lanterns drift out of the pool onto the stream.
6. **You click a lantern** and a carved stone-and-gold card opens on the right: what works, and
   the facts that show it. **A storm's card** gives the root cause and one fix. **A river
   lantern's card** offers "Release it as a Quest"; the lantern then floats away down the stream.
7. **At the altar** you write a new Big Idea, ask the Keeper to divide it into steps, and release
   the steps you want down the stream as quests.
8. **The tablet** shows the whole count, the focus heat grid and past readings.

### The page's states

| State | When | What you see | What the Keeper's card says |
|---|---|---|---|
| First visit | No reading yet | The empty pool; a hint at the bottom left | "Drop the stone for a reading of your last 4 weeks." |
| Asleep | Apple Intelligence is off, not ready, or not possible on this Mac | The cave dimmer, the Keeper and the stone dull | Why, and how to turn it on (`insider.status.*`). The tablet and the altar still work |
| Shallow | Too little data (fewer than 5 wins in 4 weeks) | Normal; the stone can't drop | "The water is too shallow to read yet." and the app's own note |
| Ready | A reading can be made | The Keeper's rim light breathes | "Drop the stone again" |
| Listening | The model is reading | Pulse rings, gathering koi, a brighter beam | "The stone sinks. The Keeper reads your weeks…" |
| Read | A reading is shown | Lanterns, storms, river lanterns | Her one-line reading, the counts, the dates |
| Failed | The model gave up | The listening stops; one dull ring | "The Keeper could not finish this reading. Try again in a minute." |
| Read-only | Shadow mode on real data | Normal, but no stone drop and no release | The usual words; buttons are off |

### Feature to world

| What the app knows | Where it appears | Asset | Click it to |
|---|---|---|---|
| Make a reading (Consult) | The Keeper lets the white stone fall | `sp_keeper`, `sp_keeper_open`, `sp_stone` | Drop the stone; see the reading's state |
| The week's summary | The **round** golden lantern, the highest one | `sp_lantern_round` | Read the summary and its facts |
| A peak focus window | A **tall** golden lantern | `sp_lantern_tall` | See the window, how to use it, its facts |
| A strength to keep | A **small** golden lantern | `sp_lantern_small` | See what works and why |
| A pattern to watch | A **forming** storm under the water | `sp_storm_forming` | Root cause, one fix, facts |
| A problem (procrastination, a bottleneck) | A **full** storm, with lightning | `sp_storm_full` | Root cause, one fix, "Act on it" (the fix becomes a quest) |
| A problem you act on | The storm **breaks apart**, no lightning | `sp_storm_breaking` | The same card; the fix is already a quest |
| A next step for the next 7 days | A **lotus** lantern on the stream | `sp_river_lotus` | "Release it as a Quest": it floats away |
| A Big Idea | A **boat lantern** moored at the altar; brighter as its quests get done | `sp_idea_lantern` | That idea's card: why, steps, quests |
| A Big Idea's steps | **Paper boats** at the altar | `sp_river_boat` | Pick steps and a Champion; release them as quests |
| Writing a new Big Idea | The **altar** | `sp_altar` | Write it; ask the Keeper to divide it |
| The count, the heat grid, past readings | The **tablet** | `sp_tablet` | Read everything the app counted |
| Calm and life | Koi, mist, dust, the stream | `sp_koi_*`, code | Nothing (they are the place) |

---

## 1. Asset manifest and Xcode setup

### 1.1 The painting and its places

![Where everything sits, on the real painting](images/still-pool-places.jpg)

- **Places are plate pixels:** pixels of the 16:9 painting at 3840 × 2160. `scene.json` holds
  them. They were measured on the real painting (`overlay.py --marks` draws them over it).
- **The background is wider than the plate:** it reaches from x = −653 to x = 4489, so a wide
  window and a view that slides both have painting to show.
- **Reading side:** from x ≈ 2640 the painting is dark and plain. The card opens over it.

| Place | Plate pixels | Notes |
|---|---|---|
| Moon crack | (1810, 50) | The top centre |
| Moonbeam | (1700–1930, 90) down to (1168–1668, 1336) | The painting's own beam; code adds breathing light and dust |
| Moonlight on the water | centre (1418, 1336), radius 250 × 74 | It breathes; it flares when the stone's ring reaches it |
| Pool | 25 points along the water's edge; centre (1440, 1415); tilt 0.3 | Ripples, koi and storms stay inside the outline |
| Well Keeper | foot (668, 1490), 430 tall | On the left ledge, facing the water |
| Where the stone lands | (858, 1500) | It falls from her hands (found in her art by the pipeline) |
| Tablet | foot (1210, 1165), 300 tall | On the far rim, left of the beam |
| Altar | foot (1780, 2030), 330 tall | On the near floor, by the stream's left bank |
| Rising lanterns | (1480, 690), (1960, 830), (930, 940) | The first place is in the beam |
| Lantern heights | round 250, tall 300, small 170 | |
| Storms | (1130, 1470), (1940, 1345), (1600, 1440), each 380 wide | Under the water, away from the moonlight |
| Stream | (1985, 1590) → (2080, 1700) → (2230, 1810) → (2310, 1930) → (2370, 2050) → (2430, 2180) | From the pool's mouth to the bottom edge |
| River lanterns' moorings | 8%, 26% and 44% of the way down the stream; 130 wide | |
| Big Idea lanterns | (1830, 1574), (1640, 1598), (1450, 1608); 170 tall | In the pool, by the stream's mouth |
| Koi | centre (1440, 1420), radius 620 × 150; 3 fish, 190 long | |
| Front column / stump | x = 60, 2330 tall / x = 3500, 1190 tall | Nearest to you |
| Focus point | (1500, 1300) | Sits at 46% of the window's width |
| Card edge / least left / keep left | 2420 / 430 / 480 | How far the view slides for a card; what stays in view on a narrow window |

### 1.2 Any window shape

The painting always fits the window's **height**, so nothing is ever cut at the top or bottom.
What changes is how much of the sides you see, and where the view rests.

| Window | What you see | The card |
|---|---|---|
| Most Mac windows (about 1.3:1 to 1.8:1) | The pool a little left of the middle; the front column at the left edge | On the right, 34% of the width (380 to 440 pt). The view slides left so the pool and the stream stay clear of it |
| Ultrawide (up to 2.4:1) | More cave on both sides; the stump on the right | On the right |
| Wider than the background | The painting in the middle, dark at the sides | On the right |
| Narrower than 820 pt | The Keeper stays in view on the left | A sheet from the bottom, up to 56% of the height; the scene moves up so the pool stays in view |

### 1.3 The files

Every file is in `apple/Art/StillPool/`, made by `apple/tools/stillpool/build.py` from the image
AI's files (`docs/STILL_POOL_PIPELINE.md`). **Canvas** is the file's size. **Drawn** is its size
on the plate. Pieces are stored at about twice their drawn size, so they stay sharp on a Retina
screen. **Depth** is how much a piece moves with the pointer (0.1: with the painting; 1: the most).

| File | From prompt | Canvas (px) | Drawn on the plate | Anchor | Depth |
|---|---|---|---|---|---|
| `sp_back.jpg` | 0 and 0W | 3654 × 1535 | x −653 to 4489, the full height | — | 0.1 |
| `sp_keeper.png` | 1 | 840 × 1100 | 430 tall | her knees (bottom middle) | 0.1 |
| `sp_keeper_open.png` | 2 | 840 × 1100, lined up with `sp_keeper` | 430 tall | the same | 0.1 |
| `sp_stone.png` | 9 (the flat view) | 256 × 160 | 73 wide | centre | 0.1 |
| `sp_column_left.png` | 3 | 880 × 2160 | 2330 tall | its base | 1.0 |
| `sp_column_right.png` | 4 | 1040 × 1080 | 1190 tall | its base | 1.0 |
| `sp_lantern_round.png` | 5 | 512 × 640 | 250 tall | the top of its cord | 0.3 |
| `sp_lantern_tall.png` | 5 | 320 × 720 | 300 tall | the top of its cord | 0.3 |
| `sp_lantern_small.png` | 5 | 512 × 448 | 170 tall | the top of its cord | 0.3 |
| `sp_river_lotus.png` | 6 | 448 × 320 | 130 wide | its waterline | 0.1 |
| `sp_river_boat.png` | 6 | 448 × 320 | 124 wide | its waterline | 0.1 |
| `sp_idea_lantern.png` | 6 | 448 × 512 | 170 tall | its waterline | 0.1 |
| `sp_storm_forming.png`, `sp_storm_full.png`, `sp_storm_breaking.png` | 7 | 768 × 768 | 380 wide, tilted to 35% of its height | centre | 0.1 |
| `sp_koi_straight.png`, `sp_koi_left.png` | 8 | 640 × 384 | 190 long | centre | 0.1 |
| `sp_altar.png` | 10 | 800 × 608 | 330 tall | its foot | 0.1 |
| `sp_tablet.png` | 11 | 448 × 800 | 300 tall | its foot | 0.1 |
| `sp_card_stone.jpg` | 12 | 1400 × 1400 | fills the card | — | the card |
| `sp_card_corner.png` | 13 | 384 × 384 | 74 pt on screen, mirrored for each corner | the corner point | the card |
| `scene.json` | — | — | where everything sits | — | — |
| `sprites.json` | made by `build.py` | — | each piece's box on its canvas, and the stone in her hands | — | — |

- **Not used:** the third koi (two bends say the same turn; the app mirrors one), and two of the
  three views of the stone.
- **Why most things move with the painting (depth 0.1):** the Keeper, the altar, the tablet, the
  storms, the koi and what floats all touch painted stone or water. If they moved apart from the
  painting, they would slide over it. Depth comes from the lanterns (0.3), the dust (0.3), the
  mist (0.2 and 0.8) and the front column and stump (1.0).
- **Size:** 10 MB on disk. About 70 MB decoded while the page is open (the background is 22 MB);
  all of it is let go when you leave the page.

### 1.4 Xcode setup

**Recommended: a folder resource, like the painted break scenes.** `project.yml` copies the
folder into the app as `StillPool/`:

```yaml
      # The Still Pool's painted layers and sprites (StillPool/PoolArt.swift, docs/STILL_POOL.md).
      - path: Art/StillPool
        type: folder
        buildPhase: resources
```

```gitattributes
# .gitattributes: the Still Pool's art lives in Git LFS (the image AI's files too).
apple/Art/StillPool/*.png filter=lfs diff=lfs merge=lfs -text
apple/Art/StillPool/*.jpg filter=lfs diff=lfs merge=lfs -text
apple/Art/StillPoolSource/raw/** filter=lfs diff=lfs merge=lfs -text
```

| Folder | Holds | In the app? |
|---|---|---|
| `apple/Art/StillPoolSource/raw/` | The image AI's files as downloaded (`p00_back.png` …) | No |
| `apple/Art/StillPoolSource/manifest.json` | Which raw file becomes which app file, and how | No |
| `apple/Art/StillPool/` | The finished files above, and `scene.json` | Yes, as `StillPool/` |

**Why a folder and not `Assets.xcassets`:** the painting is 3840 px wide, and the app runs all day.
`NSImage(named:)` keeps catalog images in a cache that the app does not control. The folder lets
the loader decode the art off the main thread and let it all go when you leave the page, the
same way as the break scenes (`PaintBank`). The folder also keeps `scene.json` beside the art,
and a new painting needs no catalog rebuild.

**If you still want `Assets.xcassets`**, the names are the same without the extension, inside a
`StillPool` folder with "Provides Namespace" on:

```text
apple/HabitArena/Assets.xcassets/StillPool/            (Provides Namespace: on)
  sp_back.imageset/            sp_back.jpg            -> NSImage(named: "StillPool/sp_back")
  sp_keeper.imageset/          sp_keeper.png
  sp_keeper_open.imageset/     sp_keeper_open.png
  sp_stone.imageset/  sp_column_left.imageset/  sp_column_right.imageset/
  sp_lantern_round.imageset/  sp_lantern_tall.imageset/  sp_lantern_small.imageset/
  sp_river_lotus.imageset/  sp_river_boat.imageset/  sp_idea_lantern.imageset/
  sp_storm_forming.imageset/  sp_storm_full.imageset/  sp_storm_breaking.imageset/
  sp_koi_straight.imageset/  sp_koi_left.imageset/
  sp_altar.imageset/  sp_tablet.imageset/  sp_card_stone.imageset/  sp_card_corner.imageset/
StillPool/scene.json and StillPool/sprites.json stay plain resource files.
```

Each imageset's `Contents.json` (one 1x image, no recompression):

```json
{
  "images": [{ "filename": "sp_keeper.png", "idiom": "universal", "scale": "1x" }],
  "info": { "author": "xcode", "version": 1 },
  "properties": { "compression-type": "lossless" }
}
```

The app uses the folder. `PoolArt.swift` reads `StillPool/<file>` only; a catalog would need a
second lookup there (`NSImage(named:)`), which is not built.

---

## 2. Two-stage image prompts

The full chat, ready to paste, is in **`docs/STILL_POOL_PROMPTS.md`**. Its shape:

- **Prompt 0, the header.** It sets the style (League of Legends splash-art painting, Dune-like
  monumental stone), the camera (a slightly elevated three-quarter wide view), the light (one
  pale silver-blue moonbeam from the top center) and the palette (deep navy, ink-black, antique
  gold, pale silver-blue, with hex values). It paints the full-bleed 16:9 cave and the empty
  still pool, with no characters and no lanterns, and with three places left empty for the
  Keeper, the altar and the tablet. You attach the gray layout sketch with it. That one image is
  both the background layer and the reference for the rest of the chat.
- **Prompt 0W (optional):** the same cave widened to 21:9 for ultrawide screens.
- **Prompts 1 to 13, the follow-ups.** Each starts with the brief's exact sentence: *"Using the
  exact same League of Legends and Dune painterly art style, color palette, camera angle, and
  top-center pale silver-blue moonbeam lighting established in the first prompt and reference
  image, generate..."* Each cutout then gets the five isolation rules: the flat mid-gray
  (#808080) backdrop with wide margins, no ground, water, shadow, fog, smoke or glow, rows with
  wide gray gaps for sheets of three, one prompt per kind of piece, and a Positive and a
  Negative block. Every Negative block is the brief's list, word for word.
- **The pieces, one prompt each:** the Keeper with the stone; the Keeper with empty hands (an
  edit, so the two line up); the front column; the front stump; three rising lanterns; three
  river lanterns; three storms; three koi; three views of the stone; the altar; the tablet; the
  card's stone swatch; the card's gold corner.
- **Help when it goes wrong:** a re-anchor message (every 4 follow-ups), a restart message for a
  new chat, and nine short fix messages (F1 to F9).

**Two deliberate exceptions, both stated inside the prompts:** the storms and the koi are painted
from directly above (top-down), because the app tilts them into the pool's perspective and turns
them; and the card's stone is a swatch that fills its picture instead of sitting on gray.

**One conflict, flagged:** the required negative list contains "floor, ground plane, cast shadow".
For the cutouts that is exactly right. For Prompt 0, the cave needs a floor, so the positive
names the steps, the rim and the floor's places, and fix F7 restores a lost floor without
changing the list.

---

## 3. Code-only effects

### 3.1 How it is drawn

The page is one SwiftUI `Canvas` inside a `TimelineView` at 30 frames a second, the same way as
the painted break scenes. Metal shaders run through `GraphicsContext` filters
(`PoolShaders.metal`): a distortion shader bends the water, and a color shader makes the mist.

| Choice | Why |
|---|---|
| **SwiftUI Canvas + Metal shaders** (chosen) | One drawing path with the break scenes, which already work. `ImageRenderer` can draw it, so the shot checks can see it. It pauses with one flag. It needs no second scene graph |
| SpriteKit | Good for physics and thousands of particles; we have neither. Its views do not draw in the shot checks, and it would add a second way of drawing the same art |
| Core Animation layers | Not needed: every motion here is a function of time, which Canvas draws directly |

**The painted PNGs never change.** Every motion is a transform, a mask, a blend or a shader over
them.

### 3.2 The layers, back to front

| # | Layer | Source | Depth | Blend | Motion |
|---|---|---|---|---|---|
| 1 | Background | `sp_back.jpg` (or the wide one); placeholder: a dark gradient cave | 0.10 | normal | Parallax only |
| 2 | **Water** (inside the pool outline) | the same painting, drawn again, clipped to the pool | 0.10 | normal | The ripple shader bends this layer only |
| 2a | Koi | `sp_koi_*`, blurred, 26% | 0.10 | multiply | Swim on slow loops; gather and scatter |
| 2b | Storms | `sp_storm_*`, blurred, 78%, with a cold glow and lightning | 0.10 | normal + screen | Turn, breathe, flash |
| 2c | Lantern reflections | code: gold streaks under the rising lanterns | 0.10 | screen | Follow the lanterns; bent by the ripples |
| 2d | Moon on the water | code: an oval and 14 glints | 0.10 | screen | Breathes; flares when a ring reaches it |
| 3 | Ring highlights | code: thin bright ellipses | 0.10 | plus-lighter | Spread with the rings |
| 4 | Stream flow | code: streaks along the stream's path | 0.10 | screen | Move downstream |
| 5 | Low mist over the water | `poolMist` shader in a band | 0.20 | screen | Drifts sideways |
| 6 | River lanterns, paper boats, Big Idea lanterns | sprites | 0.10 | normal | Bob and rock; drift away when released |
| 7 | Altar, tablet | sprites | 0.10 | normal | A glow on hover |
| 8 | The Keeper and the stone | sprites | 0.10 | normal | Breathe; the stone falls; the splash |
| 9 | Rising lanterns | sprites with a halo | 0.25–0.35 | normal + screen | Rise, sway, bob, flicker |
| 10 | Moonbeam and dust | code | 0.30 | screen | Breathe; motes rise |
| 11 | Front column and stump | sprites at the window's edges | 1.00 | normal | Parallax only |
| 12 | Front mist | `poolMist` shader in a band at the bottom | 0.80 | screen | Drifts the other way |
| 13 | Reading-zone shade | code: a dark gradient on the right | — | multiply | Deepens while a card is open |
| 14 | Marks and labels | code | — | normal | Hover ring, label, keyboard focus ring |
| 15 | The card | a SwiftUI view over the Canvas | — | — | Slides in from the right, or up from the bottom |

### 3.3 Each effect

Sizes are plate pixels; the code scales them to the window. Seeds come from each item's id, so
the same storm flashes at the same moments every visit.

**Ripples (`poolRipples`, a distortion shader on layer 2)**
- Up to 6 rings at once. Each ring: a center, a radius (age × 240 px/s), a strength, a fade
  over 4.5 s. The band is 26 px wide; the wave is 0.22 radians per px.
- Strengths: the stone 10 px, a lantern leaving the water 5, a pulse while listening 4, a
  released lantern's wake 3, a moored lantern now and then 1.5.
- Rings are ellipses: squashed to 0.31 (245 / 790), the pool's tilt.
- A calm drift is always on: 2.2 px, two slow sine waves. Its phase is wrapped
  (`Calm.wrap`), so the motion stays smooth late in a long day.

**Moon on the water:** an oval (300 × 70) that breathes between 85% and 100% over 9 s, and 14
glints that twinkle. When the stone's first ring reaches the oval's center, the light flares to
140% for 0.8 s.

**Koi** (`scene.json`: 3)
- Each swims a slow loop inside the koi area (52, 67 and 83 s per loop).
- The shape follows the turn: straight, curving left or curving right, faded between.
- Under-water look: blurred 6 px, 26% opacity, multiplied onto the water; a small tail wag.
- **While listening**, the loops shrink toward the moonlight: the koi gather. **When the reading
  arrives**, they scatter at double speed for 1.5 s.

**Storms**
- The sprite for its state, tilted to 42% of its height (the pool's tilt); it turns at 0.06 to
  0.12 radians a second and breathes ±3% over 6 s.
- Under-water look: blurred 2 px, 78% opacity, a cold blue core glow (#5E8BD6) that pulses.
- **Lightning, drawn in code:** a full storm flashes every 4 to 7 s; a forming storm every 9
  to 14 s, faintly; a breaking storm never. A flash: bright for 80 ms, a second flicker, gone by
  320 ms. The bolt is 5 to 7 jagged lines inside the storm, with a soft flash on the cloud and the
  water around it, at 60% because it is under water.
- **Arrival:** it grows from 20% to full size over 2.6 s with an extra half turn, then flashes.
- **Act on it** (its fix becomes a quest): over 3 s it spins faster, then loosens into the
  breaking state, and the lightning stops.

**Rising lanterns**
- **Rise:** from the water under its resting place up to it, 2.6 s, easing out, with a ring on
  the water where it leaves.
- **Sway:** from the top of its cord, ±4° (round), ±5° (tall), ±3° (small), every 6 to 9 s;
  a bob of ±10 px.
- **Flicker:** brightness 94% to 106%, slow (under 1.2 Hz): a candle, not a strobe.
- **Halo:** a warm radial glow (#FFC86B) that breathes; larger and brighter on hover.
- **Reflection:** a gold streak on the water below it, bent by the ripples.
- **Warm light:** each lantern warms the near rim a little (+2%), so good news lights the cave.
- **Selected:** a small gold ring on the water under it; its sway calms.

**River lanterns, paper boats and Big Idea lanterns**
- **Moored:** a bob of ±4 px and a rock of ±3°; a tiny ring now and then.
- **Released:** it leaves its mooring and follows the stream at 120 to 220 px/s, turning with
  the stream, leaving a small wake; it fades near the bottom edge, gone after about 5 s.
- **A Big Idea lantern** glows from inside by its progress: 35% plus 65% times the share of its
  quests done. Its candle lights with the first quest done.

**The Keeper and the stone**
- She breathes: 0.6% over 5 s, from the knee.
- **Hover:** a cold rim light, made from her own outline, blurred.
- **Asleep:** 40% less color, 25% darker, no breathing light.
- **The drop:** the stone appears in her hands and she fades to the empty-hands frame (0.12 s).
  The stone falls straight down 180 px in 0.55 s, turning a little. The splash: 14 droplets, a
  short crown of light, a ring of strength 10, and a soft trackpad tap.
- **The stone returns** when the reading's arrival ends (or 3 s after a failure): it fades back
  into her hands with a small glint.

**The stream:** three lanes of faint light streaks move downstream (60, 75 and 90 px/s),
masked to the stream; the ripple drift also runs along it, in the direction of the flow.

**Mist (`poolMist`, a color shader in two bands)**
- Value noise in 3 layers, stretched 4 : 1 sideways, color #9FB4D8, screen blend.
- Over the water: y 1180 to 1420, density 8%, drifting right at 12 px/s, depth 0.20.
- At the front: y 1850 to 2160, density 10%, drifting left at 18 px/s, depth 0.80.
- While listening, the band over the water thickens to 12%: the pool breathes out.

**Moonbeam and dust:** the beam is a soft shape from the crack to the water (6% to 16%) that
breathes over 11 s; while listening it brightens by a quarter and breathes every 1.6 s. Thirty
dust motes rise slowly in the beam and twinkle. None while the Keeper sleeps.

**Reading-zone shade:** while a card is open, a gradient darkens the right side up to 45%, so the
card's words stand out on any painting.

### 3.4 Fitting the window and parallax

- **Scale:** `s = window height / 2160 × 1.03` (3% extra hides the edges under parallax).
- **Sideways:** the focus point sits at 42% of the window's width, held so the painting's edges
  never show. If the painting is narrower than the window, it is centered, and the sides fade to
  ink-black under the front column and stump.
- **Parallax:** the pointer's place from the window's center (−1 to 1 on each axis), eased over
  0.6 s. A layer at depth `d` moves by 1.8% of the window's width × `d` sideways and 0.8% of its
  height × `d` up and down, against the pointer.
- **Reduce Motion:** no parallax.

### 3.5 The drop, second by second

| Time | What happens | Sound |
|---|---|---|
| 0.00 | Click (or Space). The model starts reading now, in parallel | — |
| 0.00–0.55 | The stone falls from her hands; she fades to empty hands | — |
| 0.55 | Splash: droplets, a crown of light, the first ring; a trackpad tap | `poolStone` |
| ≈ 2.4 | The first ring reaches the moonlight: it flares | — |
| 1.0 → answer | **Listening:** a soft ring every 2.4 s, the koi gather, the beam breathes faster | `poolListen`, very soft, with each ring |
| answer + 0.0 | The koi scatter | `poolReading` |
| + 0.3 / 0.8 / 1.3 | The round, then the other two lanterns leave the water and rise (2.6 s each) | `lanternRise`, one rising note each |
| + 1.6 / 2.2 / 2.8 | The storms gather and turn in; each flashes once when full | `stormGather`, very low |
| + 3.2 / 3.8 / 4.4 | River lanterns drift out of the pool to their moorings | soft water plinks |
| + 5.0 | The stone returns to her hands; her card shows her words | — |

With Reduce Motion, everything appears at once with a 0.3 s fade.

**Other moments in the world**

| You do | The world does | Sound |
|---|---|---|
| Release a river lantern as a quest | It leaves its mooring and floats down the stream | `riverRelease` |
| Make a storm's fix a quest ("Act on it") | The storm spins, loosens and breaks apart; no more lightning | `riverRelease` |
| Lay a new Big Idea on the altar | Its boat lantern fades in at a mooring with a glint | `ideaLaid` |
| Ask the Keeper to divide an idea | She listens (a pulse); paper boats appear one by one at the altar | `poolListen`, then plinks |
| Release an idea's steps as quests | The chosen boats float down the stream, 0.7 s apart | `riverRelease` for each |
| Mark a Big Idea done | Its lantern lights fully, rises toward the crack and fades out | `ideaRise` |
| Archive a Big Idea | Its lantern dims and sinks | — |
| Undo (in the toast) | The thing comes back where it was | `undo` |
| Pick a past reading on the tablet | Its lanterns and storms come up again | `lanternRise` |

### 3.6 Hover states

| Thing | On hover | Label (en.json) |
|---|---|---|
| The Keeper | A cold rim light; her stone glints | "The Well Keeper: drop the stone (Space)", or "The Well Keeper sleeps" |
| A golden lantern | Halo 30% larger, 15% brighter, sways a little more | Its title, like "Your mornings carry the work" |
| A storm | An instant small flash; its glow rises | Its name, like "Stuck without a next step" |
| A river lantern | It bobs higher; its candle brightens | Its action, like "Plan two morning matches" |
| A Big Idea lantern | Its inner glow rises | The idea's title |
| The altar | Its scrolls catch the light | "The altar: your Big Ideas (B)" |
| The tablet | Its gold lines brighten | "The tablet: what the app counted (T)" |

The pointer is a hand over anything clickable and an arrow elsewhere. Labels never leave the
window and never cover the card. Hover sounds are off by default (see Appendix A).

### 3.7 Keys and native touches

| Key | Action |
|---|---|
| Space | Drop the stone |
| ← → | The previous / next thing: the Keeper, the lanterns, the storms, the river lanterns, the altar, the Big Idea lanterns, the tablet |
| Return | Open the card of the pointed thing |
| Esc | Close the card; with no card, clear the pointer's mark |
| K | The Keeper's card |
| B | The altar (Big Ideas) |
| T | The tablet (the count) |
| 1–5, N, ?, G then a letter | As on every page (start a Champion, new quest, the Codex, go to a page) |

- While you type in a field (the altar), every key is text.
- **VoiceOver:** every thing is a button in the accessibility tree, named by its label.
- **Planned, not built:** ↑ ↓ (jump by kind), ⌘Return (the card's main action), I (a new Big
  Idea), a Still Pool menu, right-click, a trackpad tap when the stone hits the water.

### 3.8 Sound

Now: the app's existing cues (`storyCard` for the drop, `streak` for the reading, `steps` for a
release). Next: new synthesized cues and a cave ambience, built from the instruments that
`ArenaSound` already has. The full design is in Appendix A.

### 3.9 Reduce Motion, energy and snapshots

- **Reduce Motion:** one still frame: lanterns and storms at rest, no ripples, no parallax, no
  drifting mist; the card fades instead of sliding.
- **Energy:** the timeline pauses when the window is not active or the page is hidden; 15 frames a
  second in Low Power Mode. The scene's clock is the wall clock, so it picks up where it would be.
- **Snapshots** (`./build.sh shots`): a still frame, with no shaders, so the shot checks can draw
  it.
- **Art loading never blocks a frame:** a frame only draws art that is already decoded; until
  then it draws the placeholder, and the art fades in when it is ready.

### 3.10 The shaders

```metal
// PoolShaders.metal. Lengths are screen pixels; Swift scales them from plate pixels.

// One ring: center (x, y), radius, strength (0 = none). squash = the pool's height / width.
static float2 poolRing(float2 p, float4 r, float width, float freq, float squash);

// Up to six rings and the calm drift.
[[ stitchable ]] float2 poolRipples(float2 p, float4 r0, float4 r1, float4 r2, float4 r3, float4 r4, float4 r5,
                                    float width, float freq, float squash,
                                    float drift, float driftFreq, float phase, float2 flow);

// Mist: value noise in 3 layers, stretched sideways, moving with time. `band` is the band's
// top and bottom (screen pixels) for its soft edges. Used as a fill (a Shader is a ShapeStyle).
[[ stitchable ]] half4 poolMist(float2 p, float2 band, float time,
                                float density, float speed, half4 tint);
```

`poolRipples` runs on the water layer through `.distortionShader(..., maxSampleOffset:)`.
`poolMist` fills a rectangle that covers only its band (`g.fill(band, with: .style(shader))`),
so it costs little.

---

## 4. Swift data and the FoundationModels schema

### 4.1 Where the data lives

- **The event log stays the source of truth** (CLAUDE.md, principle 3). This is not SwiftData:
  readings, Big Ideas and quests are events, and ArenaCore rebuilds the tables from them.
- **No new events for this page.** It uses what exists:

| The pool reads | From | Written by |
|---|---|---|
| The count (facts, heat grid, dates) | `insiderFacts()` → `pageData["insider_facts"]` | Nobody: counted fresh from the log |
| Readings, newest first | `insiderReadings()` → `pageData["insider_readings"]` | `/api/insider/save` (a Swift-only event; Undo takes it back) |
| Big Ideas | `bigIdeas()` → `pageData["big_ideas"]` | `/api/ideas/add`, `update`, `plan`, `accept` |
| Open quests | `state["open_tasks"]` | `/api/tasks` (a river lantern's release), `/api/ideas/accept` |
| Champions | `model.activeChampions` | — |

### 4.2 What goes in: the facts (unchanged)

`Arena.insiderFacts()` (ArenaCore, `Planning/Insider.swift`) counts the last 4 weeks and keeps at
most 12 facts (`insider.max_facts`). Each fact has an id (F1, F2 …), a code, a tone and the
app's own words with the numbers in them. The model sees each fact with a label from its tone:

| Tone | Label the model sees | Fact codes | Becomes |
|---|---|---|---|
| `info` | summary | `total` (and `not_enough`, which stops a reading) | The summary lantern |
| `good` | strength | `peak_span`, `best_days`, `best_day`, `prime_use` (when half or more of the prime hours were used), `goal_steady` | Peak lanterns (the first four codes) and strength lanterns |
| `watch` | watch | `weak_day`, `done_late`, `idle_off_days`, `late_nights`, `low_energy`, `prime_use` (under half) | Forming storms |
| `threat` | problem | `late_start`, `goal_missed`, `canceled`, `stuck`, `stuck_plain`, `overdue`, `overdue_one`, `deadline_late`, `deadline_tight` | Full storms |

### 4.3 What comes out: the `@Generable` structs

```swift
import FoundationModels

@Generable(description: "Good news that rises from the pool as a golden lantern: the week's summary, a peak focus window, or a strength to keep.")
struct RisingLanternOut {
    @Guide(description: "A short, plain name for the strength.")
    var title: String
    @Guide(description: "One plain sentence: what to keep doing, with a weekday or a time from the facts when they give one.")
    var insight: String
    @Guide(description: "The ids of the strength or summary facts that show it, like F2.")
    var facts: [String]
}

@Generable(description: "A pattern that keeps work from happening: a storm under the water.")
struct UnderwaterStormOut {
    @Guide(description: "A short, plain name for the pattern this player shows.")
    var name: String
    @Guide(description: "The root cause in one plain sentence, from the facts only.")
    var cause: String
    @Guide(description: "One corrective action for this week, with when and how long.")
    var action: String
    @Guide(description: "The ids of the problem or watch facts that show it, like F4.")
    var facts: [String]
}

@Generable(description: "One next step for the next 7 days: a lantern released down the stream.")
struct RiverLanternOut {
    @Guide(description: "One concrete action with how long, in the form 'Do <how many> <length> <Champion> matches'. Never vague.")
    var action: String
    @Guide(description: "The Champion it belongs to, exactly as written in the list, or Any.")
    var champion: String
    @Guide(description: "A weekday and a clock time, like 'Thursday 07:00'. Never 'every day'.")
    var when: String
    @Guide(description: "The id of the fact it answers, like F4.")
    var fact: String
}

@Generable(description: "One first step for a Big Idea, sized as a quest: a paper boat at the altar.")
struct IdeaStepOut {
    @Guide(description: "A short concrete action that starts with a verb and names what is made or done, in the form '<Verb> <a thing for this idea>'.")
    var title: String
    @Guide(description: "small: one 25-minute match. medium: two or three matches. large: more than that.", .anyOf(["small", "medium", "large"]))
    var size: String
    @Guide(description: "The very first physical action, small enough to start in one minute.")
    var firstAction: String
}
```

These live in `apple/HabitArena/Insider/InsiderModel.swift`. A lantern's kind (summary, peak
window, strength) is not asked from the model: the app works it out from the facts the lantern
cites (4.6), so it can never be wrong about the facts.

### 4.4 The reading's shape, with counts from `rules.json`

The counts are not numbers in the code: a `DynamicGenerationSchema` takes them from
`config/rules.json` (`insider`) at run time.

```swift
let r = rules["insider"]
let root = DynamicGenerationSchema(
    name: "StillPoolReading",
    description: "The Well Keeper's reading of the player's last weeks.",
    properties: [
        .init(name: "keeper", description: "The Well Keeper's words: one calm sentence. Plain English. No numbers.",
              schema: DynamicGenerationSchema(type: String.self, guides: [])),
        array(RisingLanternOut.self, "lanterns", "Strengths and the summary, as lanterns rising from the pool.",
              min: nil, max: r["max_lanterns"].int),
        array(UnderwaterStormOut.self, "storms", "Problem patterns, as storms under the water.",
              min: nil, max: r["max_threats"].int),
        array(RiverLanternOut.self, "river", "River lanterns: next steps for the next 7 days.",
              min: r["orders"].int, max: r["orders"].int),
    ])
let schema = try GenerationSchema(root: root, dependencies: [])
// array(...) wraps DynamicGenerationSchema(arrayOf: DynamicGenerationSchema(type: T.self, guides: []),
//                                          minimumElements: min, maximumElements: max)
```

| Part | How many | Rule in `rules.json` |
|---|---|---|
| The Keeper's words | one sentence | — |
| Golden lanterns | 0 to 3 | `insider.max_lanterns` |
| Storms | 0 to 3 | `insider.max_threats` |
| River lanterns | exactly 3 | `insider.orders` |
| Facts cited by one item | at most 3 | `insider.facts_per_threat` |
| Big Idea steps (paper boats) | 3 to 5 | `insider.idea_steps_min`, `insider.idea_steps_max` |
| Facts sent to the model | at most 12 | `insider.max_facts` |

### 4.5 The session

```swift
// Is the model there? (.available, or .unavailable(.appleIntelligenceNotEnabled /
// .deviceNotEligible / .modelNotReady)) -> the Keeper is ready, asleep or waking.
let availability = SystemLanguageModel.default.availability

// One session per reading: a fresh 4,096-token context every time, so readings never mix.
let session = LanguageModelSession { instructions }      // en.json insider.model.instructions
let content = try await session.respond(to: Prompt { prompt }, schema: schema).content
let lanterns = try content.value([RisingLanternOut].self, forProperty: "lanterns")
let storms   = try content.value([UnderwaterStormOut].self, forProperty: "storms")
let river    = try content.value([RiverLanternOut].self, forProperty: "river")
let keeper   = try content.value(String.self, forProperty: "keeper")
```

- **Instructions** (`insider.model.instructions`): you are the Well Keeper of the Still Pool;
  use only the facts given; cite their ids; exactly one lantern is the summary; a peak lantern
  names a time window from the facts; a storm's cause comes from the facts and its fix says when
  and how long; Champion names exactly as listed, or Any; plain English, short sentences, no
  number that is not in the facts. Examples use `<placeholders>`, and the model is told never to
  copy them word for word.
- **Prompt** (`insider.model.prompt`): the active Champions, then the facts, one per line, each
  as `F3 [problem] <the app's words>`.
- **Not built yet:** `prewarm()` when the page opens (a faster first answer), and generation
  options (a lower temperature, a cap on the answer's length). The live check
  (`./build.sh insidershots`) is where to tune them.

**Token budget** (estimates; the live check shows the real sizes):

| Part | About |
|---|---|
| Instructions | 450 tokens |
| Prompt: Champions and 12 labelled facts | 650 |
| Schema with its descriptions | 600 |
| The answer (capped) | 900 |
| **Total** | **≈ 2,600 of 4,096** |

### 4.6 Checks on the answer (the app decides)

| Check | Rule | If it fails |
|---|---|---|
| A lantern cites real facts | its ids exist and their tone is strength or summary | The lantern is dropped and counted |
| A lantern's kind | The app works it out (`StillPool.things`): the first lantern that cites the `total` fact is the summary (round); one that cites `peak_span`, `best_days`, `best_day` or `prime_use` is a peak window (tall); any other is a strength (small) | A second lantern that cites only the total is left out |
| A storm cites real facts | its ids exist and their tone is problem or watch | Dropped and counted |
| A storm's state | `full` if it cites a problem; `forming` if it cites only watch facts; `breaking` if an open quest has its fix's words | — (worked out each time, never stored) |
| A river lantern cites a real fact | any tone | Dropped and counted |
| A Champion's name | must match an active Champion (case ignored) | Becomes "Any" |
| Facts per item | at most `insider.facts_per_threat` | The extra ids are left out |
| Lengths | titles at most `insider.title_chars`, short notes at most `insider.note_chars` | Cut at a word |

The Keeper's card shows how many items were dropped ("2 items that cited no fact were left out.").

### 4.7 How a reading is stored

```json
{
  "oracle": "Your mornings carry the work. Guard them.",
  "lanterns": [{ "title": "A steady month", "insight": "…", "facts": ["F1"] }],
  "storms":   [{ "name": "Stuck without a next step", "cause": "…", "action": "…", "facts": ["F4", "F7"] }],
  "river":    [{ "action": "Do 2 25-minute Deep Learning matches", "champion": "Deep Learning", "when": "Thursday 07:00", "fact": "F2" }]
}
```

- Saved by `/api/insider/save` with the facts, the heat grid, the dates and the dropped count,
  as written (the model's `keeper` words go in as `oracle`, the key past readings already use).
- Storm states, lantern shapes and "released" are **worked out when shown**, from the facts and
  the open quests. They are never stored, so they can't go stale.
- **Older readings** (before November 30) used other keys: `threats` become storms (their
  `counter` is the fix; no cause), `peaks` become peak lanterns, `orders` become river lanterns.

### 4.8 From the data to the world (pure Swift, tested)

`ArenaCore/Planning/StillPool.swift` decides **what** is in the cave (pure, with tests). The app
decides **where** (`PoolStage.swift`, from `scene.json`) and **how it moves** (`PoolScene.swift`).

```swift
public struct PoolThing: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case keeper, lantern, storm, river, idea, altar, tablet }
    public let id: String        // "keeper", "r12-lantern-0", "r12-storm-1", "r12-river-2", "idea-7", "altar", "tablet"
    public let kind: Kind
    public let variant: String   // round | tall | small, or forming | full | breaking, or ""
    public let order: Int        // its place among its kind: the mooring it takes, the order the keys walk
    public let data: JSON        // the reading's item, or the Big Idea, as stored
    public let glow: Double      // a Big Idea's share of quests done (0...1); 1 for the rest
}

public enum StillPool {
    public static func key(_ title: String) -> String      // words for comparing: lower case, single spaces
    public static func parts(_ reading: JSON) -> (lanterns: [JSON], storms: [JSON], river: [JSON])
    public static func things(reading: JSON?, ideas: [JSON], openQuests: Set<String>, places: Places) -> [PoolThing]
    public static func walk(_ things: [PoolThing]) -> [PoolThing]
}
```

- Lanterns: the summary first, then peak windows, then strengths. Storms: full first.
- A storm is **breaking** when an open quest has its fix's words.
- A river lantern is hidden when an open quest has its words (case and spaces ignored). Undo the
  quest and the lantern is back by itself.
- Open Big Ideas take the pool's three moorings; the altar's card lists them all.
- **Clicks** count only where a piece's art is solid: each piece gets a 64 × 64 alpha map when it
  is decoded (`PoolArt.Art.solid`).

### 4.9 Big Ideas become river lanterns

```swift
let plan = DynamicGenerationSchema(name: "IdeaPlan", description: "First steps that move a big idea forward.", properties: [
    array(IdeaStepOut.self, "steps", "First steps, smallest first.",
          min: r["idea_steps_min"].int, max: r["idea_steps_max"].int)
])
```

1. **Write** the idea at the altar (title, why, an optional someday date): `/api/ideas/add`. Its
   boat lantern appears at a mooring.
2. **Ask the Keeper to divide it:** a fresh session reads the idea and the active Champions and
   returns 3 to 5 steps (`IdeaStepOut`). `/api/ideas/plan` saves them; paper boats appear.
3. **Choose:** untick the steps you don't want and pick a Champion.
4. **Release:** `/api/ideas/accept` makes the quests; the chosen boats float down the stream.
5. **Progress:** the idea's lantern grows brighter as its quests get done. Mark the idea done and
   its lantern rises and fades into the crack.

### 4.10 When the model fails

| What went wrong | The Keeper's card says |
|---|---|
| Apple Intelligence off / not possible / still downloading | The matching `insider.status.*` line; the tablet still works |
| The answer could not be read, or anything else | "The Keeper could not finish this reading. Try again in a minute." |
| A Big Idea could not be divided | "The Keeper could not break this idea into steps. Try again in a minute." |

`GenerationError` is listed only for macOS 26 to 27, so the code catches every error in one
place and logs it (`NSLog`); the words stay the same for every cause.

---

## 5. Build order: placeholders first

### 5.1 Files

```text
apple/HabitArenaKit/Sources/ArenaCore/Planning/StillPool.swift   what is in the cave (pure): things, shapes, states, ids, order
apple/HabitArenaKit/Tests/ArenaCoreTests/StillPoolTests.swift     its 7 tests
apple/HabitArena/Insider/InsiderModel.swift                       the FoundationModels schema and the checks
apple/HabitArena/StillPool/
  StillPoolView.swift     the page: full window, the Canvas in a TimelineView, pointer, clicks, keys, the card, VoiceOver buttons
  PoolStage.swift         scene.json -> places (PoolLayout); fitting any window, the view's slide, parallax (PoolStage)
  PoolScene.swift         the drawing, layer by layer, each with a plain shape when its art is missing; PoolMotion (what moves)
  PoolArt.swift           the art: decoded off the main thread, never in a frame; let go on leaving; sprites.json; click maps
  PoolCard.swift          the stone-and-gold card: Keeper, lantern, storm, river lantern, idea, altar, tablet
  PoolParts.swift         parts kept from the old page: a fact line, the heat grid, the count, past readings, the Big Idea Log
  PoolShaders.metal       poolRipples
apple/HabitArena/App/     AppModel (poolKeys, for the self-test poolOpen and poolSpot), Shell (the full-window page, keys),
                          Snapshots (shots, poolframes, the live check), SelfTest (pooltest)
apple/Art/StillPool/                      the art, scene.json, sprites.json
apple/Art/StillPoolSource/                raw/ (the image AI's files), manifest.json, built.json
apple/tools/stillpool/                    build.py, overlay.py; guide.py and guide-layout.json (the first sketch for Prompt 0)
```

### 5.2 What was built, step by step

| Step | Work | State |
|---|---|---|
| 1 | The reading's shape: lanterns, storms with a root cause, river lanterns; counts from `rules.json`; the checks | Done. A live reading: 3 lanterns, 2 storms, 3 river lanterns, nothing dropped |
| 2 | `StillPool.swift` in ArenaCore, with tests | Done |
| 3 | `scene.json`, `PoolStage`, `PoolArt` | Done. The fallback layout in the code is checked by the shots |
| 4 | The scene and every code effect in 3.3; plain shapes when art is missing | Done |
| 5 | Interaction: clicks on solid art, hover labels, the card on the right or from the bottom, keys | Done |
| 6 | The Keeper's flow: the drop, listening, the arrival, a failure, asleep, too little data, read-only | Done |
| 7 | Big Ideas in the world: the altar, lanterns in the pool, paper boats on release | Done |
| 8 | New sounds and a cave ambience | **Not built** (Appendix A is the design) |
| 9 | Words and docs | Done |
| 10 | The art: the pipeline, the 15 pictures, the places measured on the painting | Done |
| 11 | Later ideas (Appendix G) | Only when Will asks |

**The art rule in code:** `PoolArt.ready("sp_back.jpg")` is nil until the file is decoded, or
when it is missing (for example a checkout without Git LFS). Each layer then draws a plain shape
in the same place, so the page still works.

---

## Appendix A: Sound

`ArenaSound` makes every sound in code, from instruments it already has (`Instruments.stone`,
`bell`, `bowl`, `crystal`, `gong`; noise, strikes and wind in `Synth`; `Brook`, `Undersea` and
one-shot echoes in the nature layers). The new sounds use them, in the app's key of D. Levels are
first guesses; Will tunes them in the Sound lab (`docs/SOUND.md`).

| Cue | When | Recipe | Settings group | Level |
|---|---|---|---|---|
| `poolStone` | The stone hits the water | A 3 ms contact click; a water "plip" (a sine falling from 1400 to 520 Hz in 45 ms, gone in 60 ms); then `bowl(D3, ring 3.5 s, felt)` 70 ms later; a cave echo (3 copies, 120 ms apart, each 7 dB quieter) | moments | like `storyCard` |
| `poolListen` | Each pulse ring while she reads | `bowl(A3, ring 2 s)`; the next pulse a D4 | moments | −26 dB, barely there |
| `poolReading` | The reading arrives | `bell(D5, ring 3 s, soft)` over `bowl(D3)` | moments | like `streak` |
| `lanternRise` | Each lantern leaves the water | `crystal`, one rising note per lantern (F♯5, A5, D6), ring 1.2 s, panned to the lantern | moments | −10 dB |
| `stormGather` | Each storm gathers | `gong(55 Hz, ring 4 s)` and a low wind swell (60 to 140 Hz, 1.2 s), panned | moments | −20 dB, felt more than heard |
| `riverRelease` | A lantern or a boat is released | A short bubble burst (like `Brook`, 0.8 s) and a very soft `bell(A5, ring 1.6 s)` | actions | It replaces `questAdded` here, so a release never plays two sounds |
| `ideaLaid` | A new Big Idea on the altar | A low stone tock (`stone`, 220 Hz) and `crystal(D6)` | actions | −12 dB |
| `ideaRise` | A Big Idea is marked done | `bell(D5)` and a slow crystal rise (D6, F♯6, A6, 300 ms apart) | moments | like `streak` |
| `poolHover` | The pointer reaches a thing | `crystal`, very short (D7, E7 or F♯7), at most 4 a second | interface | −30 dB; **off by default** |

**The cave ambience** (a mix like the break scenes' nature layers):

| Layer | Recipe | Level |
|---|---|---|
| Air | Pink noise in a 70 to 160 Hz band, swelling very slowly | −42 dB |
| Deep water | The `Undersea` swell, slower, with no bubbles | −38 dB |
| The stream | `Brook`, panned 40% right, where the stream is | −34 dB |
| Drips | A short high ring (1.6 to 3.2 kHz, gone in 0.2 to 0.35 s) every 3 to 9 s at a random place, each with a cave echo (4 copies, 110 to 150 ms apart) | −30 dB at most |
| While she reads | Two soft bowl partials (D5, A5) | −36 dB |

- It fades in over 2 s when the page opens, and out over 0.8 s when you leave or the app is in
  the background. It is silent while a match runs.
- A new switch in Settings > Sound: "Still Pool ambience" (proposed: on). Every pool cue follows
  its group's switch.
- Lightning makes no sound: it should never startle.

## Appendix B: The card

![A storm's card](images/still-pool-card.jpg)

- **Look:** the stone swatch (`sp_card_stone.jpg`) tiled at half size, a thin gold double line
  inset 7 pt, the gold corner (`sp_card_corner.png`) turned for each corner, a soft shadow.
  Until the art exists: a navy gradient, the same gold lines and small gold diamonds at the
  corners.
- **Where:** right panel, 34% of the width (430 to 520 pt), 28 pt from the top, right and bottom
  edges; as tall as its content, then it scrolls. On narrow windows, a bottom sheet.
- **One card at a time.** Clicking another thing changes the card; clicking empty water or Esc
  closes it.
- **What each card holds:**

| Card | Holds | Main action (⌘Return) |
|---|---|---|
| The Keeper | Her words (or why she sleeps), the counts ("3 golden lanterns rose …"), the dates, the dropped count | Drop the stone |
| Golden lantern | Its kind, its title, the insight, the facts it cites | — |
| Storm | Its name, **Root cause**, **One fix**, the facts it cites | Act on it: the fix becomes a quest |
| River lantern | The action, when, the Champion, the fact it answers | Release it as a Quest |
| Big Idea lantern | The idea, why, someday, its steps and quests, Mark done / Archive / Reopen | Ask the Keeper to divide it, or release the ticked steps |
| Altar | Write a Big Idea; every open idea; done and archived ones | Lay it on the altar |
| Tablet | The heat grid, the whole count, past readings | — |

## Appendix C: Access for everyone

- **VoiceOver:** the scene is one container; every thing in it is a button with its kind and its
  words ("Golden lantern, summary: A steady month"). The card is plain SwiftUI, read normally.
  When a reading arrives, VoiceOver says "The reading is ready: 3 golden lanterns, 2 storms,
  3 river lanterns."
- **Keyboard only:** every action has a key (3.7); a gold focus ring shows where you are; Tab
  moves into the card's buttons; Esc returns to the scene.
- **Reduce Motion:** one still frame; fades instead of slides; no parallax.
- **Increase Contrast:** the card's words on solid near-black, brighter gold lines, labels on
  solid backgrounds.
- **Color is never the only sign:** storms are dark spirals under the water; lanterns glow above
  it; river lanterns sit on the stream. Their shapes and places differ, not only their colors.
- **Sound is never needed:** every sound has something you can see at the same moment.

## Appendix D: Speed, memory and energy

| Budget | Target | How it is checked |
|---|---|---|
| Frame time | Under 8 ms of CPU at 1512 × 982 on Will's Mac (30 fps allows 33 ms) | Instruments: Time Profiler, Animation Hitches |
| Hitches | None when the page opens or when the art arrives | Animation Hitches |
| Memory | About 90 MB while open; back to normal after leaving | Instruments: Allocations |
| Energy | "Low" in Activity Monitor while the page sits idle; nothing while the app is in the background | Activity Monitor > Energy |
| First reading | About 6 s on Will's Mac (the last live check: 6.0 s) | `insidershots` log |
| Shaders | Ripples only over the pool's box; mist only over its two bands | Xcode GPU capture |

## Appendix E: Tests and the brief

### Automatic checks

| Check | What it proves | Command |
|---|---|---|
| `StillPoolTests` (new) | Old keys map; the app fixes wrong lantern kinds; storm states; a river lantern hides when its quest is open and comes back after Undo; ideas fill 3 moorings; ids and order stay the same; an empty reading leaves only the Keeper, the altar and the tablet | `./build.sh test` |
| `InsiderTests`, `InsiderLogTests` | The facts, the saved readings, the Big Idea Log | `./build.sh test` |
| Python suites (47) | `rules.json` and the Codex words (`in_lanterns`) | the usual test run |
| `keycheck.py` | Every word the app shows is in `en.json` | `apple/tools/keycheck.py` |
| Shots | The pool empty, asleep, listening and read; every card; the altar with ideas and boats; five window sizes (1440 × 900; 1100 × 800, bottom sheet; 2560 × 1080; 900 × 1000; 3440 × 1440) | `./build.sh shots` |
| Self-test | Space drops (with a stand-in model), the arrows walk, Return opens, Esc closes, K, B, I and T work, and G then T still goes to Today | `./build.sh selftest` |
| Live | A real reading on Will's Mac: kinds present, all three parts, nothing dropped, under 10 s | `./build.sh insidershots` |
| The moving scene | 66 frames over 16 seconds: the drop, the Keeper listening, a reading arriving, a storm under the pointer, a release; and the Keeper asleep | `./build.sh poolframes` |
| The real window | The art decodes; keys and clicks; a click on the Keeper and Space each bring a live reading; CPU; the art is let go | `./build.sh pooltest` (results in `build-output/pooltest/selftest.txt`) |
| Art | Every file decodes in the app ("pool art: 21 of 21 files"); the cut edges on dark and on white | `./build.sh shots`; `build.py --sheet` |

### The brief, line by line

| The brief asks | Where | How it is checked |
|---|---|---|
| Offload the art; write the prompts, sizes and Swift | 1.3, 2, `STILL_POOL_PROMPTS.md` | This plan |
| Prompt 0 sets the style and paints the empty 16:9 cave | Prompts doc, Prompt 0 | Its checklist |
| Every follow-up starts with the exact sentence | Prompts doc | A script compares every block |
| Flat #808080 backdrop, wide margins, no shadow, mist or glow | Prompts doc, every cutout | `check.py` on the cut files |
| Rows of three with wide gaps | Prompts 5 to 9 | `cut.py` finds exactly three parts |
| Separate prompts for each piece | 14 prompts | The list |
| Positive and Negative blocks, the exact negative words | Every prompt | A script compares every block |
| Theme, palette, composition, the Keeper, the dark right third | Prompt 0, Prompt 1 | Will's review; `check.py` measures the right third |
| Click the Keeper → ripple → on-device analysis | 0, 3.5, 4 | `selftest`, `insidershots` |
| Rising lanterns, card on the right | 0, 3.3, Appendix B | Shots |
| Underwater storms, root cause and one fix | 3.3, 4.3, Appendix B | Shots, live check |
| River lanterns, Big Ideas, a way to record and divide them | 0, 4.9, Appendix B | Shots, demo run |
| 2.5D parallax for any window | 1.2, 3.4 | Shots at five sizes |
| Code effects (ripples, lightning, mist, koi, sway) | 3.3, 3.10 | Shots, a debug view |
| Hover, keys, sound | 3.6, 3.7, Appendix A | `selftest`, the Sound lab |
| Asset manifest and Xcode setup | 1.3, 1.4 | This plan |
| `@Generable` structs and the session | 4.3 to 4.5 | Step 1 builds; live check |
| Placeholder-first build order and files | 5 | Each step's "done when" |

## Appendix F: Risks

| Risk | What it would look like | What we do |
|---|---|---|
| The style drifts during the chat | Later pieces look like another game | The exact reference sentence; re-anchor every 4 prompts; one tool only; retry |
| The pool is not where the defaults say | Ripples spill past the water | I measure the real painting and update `scene.json` (pipeline, step 6) |
| The gray is not flat | A dirty edge on a cutout | The pipeline models the real gray around each piece; fix F1 |
| Pale or soft edges vanish when cut | Thin storm wisps disappear | The value-split sentence; the Mac's own foreground mask as a second opinion |
| The Keeper's two frames don't line up | A jump when the stone drops | Prompt 2 is an edit; `align.py` lines them up; the fade is short and the eye follows the stone |
| The right third is not dark enough | The card is hard to read | The reading-zone shade darkens it under the card |
| A known character or symbol appears | Someone else's art in the app | Every subject is "original"; text and logos are in the negative list; I check every file |
| An ultrawide window shows the edges | Black side bars | Prompt 0W, or the fade behind the front pieces |
| Apple Intelligence is off | No readings | The asleep state; the tablet and the altar still work |
| Vague or copied advice | Weak readings | Placeholders in examples, the checks in 4.6, the live check |
| The page costs energy all day | A warm Mac | 30 fps at most, a pause when inactive, 15 fps in Low Power Mode, art let go on leave |
| The art makes the repo heavy | Slow clones | Git LFS |

## Appendix G: Later ideas (ask first)

None of these is in the SPEC. Each needs Will's yes before it is built.

| Idea | What it adds | Size | Needs |
|---|---|---|---|
| Lanterns rise while the model writes | No wait: each lantern rises the moment it is written and checked | M | `streamResponse`; checks on partial answers |
| Remember releases | A released river lantern stays gone even after its quest is done or renamed | S | A Swift-only event (`pool_release`), added to the parity list |
| A storm dissolves when its fix is done | The storm fades away for good | S | Done quests by title from the engine |
| A sky of past readings | Dim lanterns high in the cave, one per past reading; click to read it | M | — |
| A koi for each Champion | Each koi faintly in its Champion's color; it swims faster after a match | M | — |
| The moon follows the week | The crack's light grows from Monday to Sunday | S | — |
| Light nets on the rim | Moving light from the water on the near stones | M | A third shader |
| The Checkup opens the pool | The weekly Checkup's Reflect step opens the pool with the stone ready | S | — |
| The ambience follows the reading | More storms make the drone lower; more lanterns make it warmer | S | Ambience settings |

## Appendix H: Words (`locales/en.json`)

- **Now:** `nav.insider` "Still Pool"; `insider.title` "The Still Pool"; `insider.subtitle`;
  `insider.oracle_name` "The Well Keeper"; `insider.consulting`; `insider.first_time`;
  `insider.status.*`; `insider.pool.*` (`drop`, `drop_again`, `not_enough`, `summary`,
  `kinds.*`, `labels.*`, `cause`, `fix`, `from_count`, `release`, `released`, `no_lanterns`,
  `close`, `hint`, `hint_short`); the Codex chapter `all-being-insider`, now "The Still Pool and
  the Big Idea Log".
- **To add in steps 5 to 9:** `insider.pool.act` ("Act on it"), `insider.pool.lantern_kinds.*`
  (summary, peak window, strength), `insider.pool.storm_states.*` (forming, full, breaking),
  `insider.pool.idea.*` (lay it on the altar, ask the Keeper to divide it, release N steps, mark
  done), `insider.pool.announce` (VoiceOver), the menu's words, and `sound.pool_ambience`.
- Every word follows the glossary (SPEC section 4r): Champion, quest, match.
