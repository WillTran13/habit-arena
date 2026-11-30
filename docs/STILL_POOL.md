# The Still Pool (home of the Well Keeper)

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
| `apple/Art/StillPool/scene.json` | Where everything sits, in pixels of the painting (the defaults now; measured on the real painting later) |
| `docs/images/still-pool-guide.png` | The gray sketch to attach to Prompt 0 (no words) |
| `docs/images/still-pool-layout.png` | The same sketch with every place named |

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

![Where everything sits](images/still-pool-layout.png)

- **The background is 3840 × 2160 px (16:9).** All places below are in its pixels ("plate
  pixels"). `scene.json` holds them; after Prompt 0 is painted, I measure them again on the real
  painting, so the art never has to match these numbers exactly.
- **Edge margin:** 96 px at every edge holds nothing important. The painting is drawn 3% larger
  than the window, so parallax never shows an edge.
- **Reading zone:** x from 2560 to 3840 (the right third) stays dark and plain. The card opens
  over it, so its words are easy to read.
- **Safe area:** x 96 to 2520, y 40 to 2064. Everything you can click lives inside it.

| Place | Plate pixels | Notes |
|---|---|---|
| Moon crack | a jagged line from (1500, 46) to (2020, 84) | The top center |
| Moonbeam | from the crack down to (1410–2030, 1300) | Drawn in code over the painting's own light |
| Moonlight on the water | center (1720, 1290), radius 300 × 70 | It breathes; it flares when a ring reaches it |
| Pool | ellipse center (1700, 1300), radius 790 × 245; outline in `scene.json` | Ripples, koi and storms stay inside the outline |
| Steps | from (80, 640) down to (980, 1460) | The Keeper kneels at their foot |
| Well Keeper | knee on the rim at (880, 1500), 820 px tall, box 480–1290 × 680–1500 | Faces right, toward the pool |
| Stone in her hands → where it lands | (1250, 1180) → (1270, 1360) | A straight drop of 180 px |
| Rising lanterns' resting places | summary (1760, 520), then (2240, 660) and (1300, 470) | In and near the beam, clear of the Keeper |
| Storm places (under the water) | (1560, 1440), (2220, 1220), (2000, 1460), each 380 wide | Away from the moonlight and the stone's landing |
| Stream | (2290, 1480) → (2350, 1700) → (2410, 1930) → (2450, 2200), 230 to 340 wide | From the pool's near-right edge to the bottom edge |
| River lanterns' moorings | 10%, 24% and 38% of the way down the stream | Next steps from the reading |
| Big Idea lanterns' moorings | (2320, 1800), (2350, 1890), (2380, 1980) | Beside the altar, on the stream |
| Altar | foot at (1990, 1960), 420 tall | The left bank of the stream |
| Tablet | foot at (520, 2010), 460 tall | The near floor, lower left |
| Koi area | ellipse (1700, 1300), radius 660 × 190 | Inside the pool |
| Focus point | (1500, 1200) | What a narrow window keeps in view |
| Front column / stump | the window's left edge / right edge | Not in the painting: they stand at the window's edges |

### 1.2 Any window shape

The painting always fits the window's **height**, so nothing is ever cut at the top or bottom.
What changes is how much of the sides you see.

| Window | Background | What fits where | The card |
|---|---|---|---|
| 16:10 to 16:9 (most Mac windows) | `sp_back.jpg` | The full height; the sides cropped a little around the focus point | On the right, in the reading zone: 34% of the width, 430 to 520 pt |
| Wider than 1.9:1 (21:9 ultrawide) | `sp_back_wide.jpg` if it exists | The full height of the wide painting | On the right |
| Wider still (32:9), or no wide painting | `sp_back.jpg` in the middle | The sides fade to ink-black; the front column and stump stand at the window's edges and hide the seams | On the right |
| Narrower than 4:3 (split screen, tall) | `sp_back.jpg` | The full height; the view slides so the focus point sits at the middle | A sheet from the bottom: full width, up to 55% of the height; the scene slides up so the pool stays in view |
| Smaller than 900 × 600 pt | `sp_back.jpg` | As above; hover labels hidden | Bottom sheet |

The front column and stump always stand at the window's edges, at the window's height. They
frame every shape, and they move the most with parallax.

### 1.3 The files

Every file goes in `apple/Art/StillPool/`. **Canvas** is the file's size. **Drawn** is its size on
the 3840 × 2160 painting (small pieces are stored at about twice their drawn size, so they stay
sharp on Retina screens). **Margin** is the clear space around the piece inside its canvas.
**Depth** is how much it moves with parallax (0 = not at all, 1 = the most).

| File | Prompt | Canvas (px) | Drawn on the painting | Alpha | Margin | Anchor | Depth |
|---|---|---|---|---|---|---|---|
| `sp_back.jpg` | 0 | 3840 × 2160 | the whole painting | no | 96 px edge zone | — | 0.10 |
| `sp_back_wide.jpg` | 0W | 5040 × 2160 | the 16:9 painting sits at x = 600 inside it | no | 96 px edge zone | — | 0.10 |
| `sp_keeper.png` | 1 | 1000 × 1100 | 820 tall | yes | 24 | the knee on the rim (bottom center) | 0.10 |
| `sp_keeper_open.png` | 2 | 1000 × 1100, lined up with `sp_keeper` | 820 tall | yes | 24 | the same | 0.10 |
| `sp_stone.png` | 9 | 200 × 150 | 90 wide | yes | 12 | center | 0.10 |
| `sp_column_left.png` | 3 | 1200 × 2160 | the window's height | yes | 0 at the bottom, 24 elsewhere | the window's bottom-left corner | 1.00 |
| `sp_column_right.png` | 4 | 1000 × 2160 (the stump in the lower 55%) | the window's height | yes | 0 at the bottom, 24 elsewhere | the window's bottom-right corner | 1.00 |
| `sp_lantern_round.png` | 5 | 512 × 560 | 240 tall | yes | 24 | the top of its cord (it sways from there) | 0.30 |
| `sp_lantern_tall.png` | 5 | 400 × 720 | 300 tall | yes | 24 | the top of its cord | 0.35 |
| `sp_lantern_small.png` | 5 | 448 × 448 | 170 tall | yes | 24 | the top of its cord | 0.25 |
| `sp_river_lotus.png` | 6 | 384 × 288 | 150 wide | yes | 16 | its waterline, center | 0.10 |
| `sp_river_boat.png` | 6 | 384 × 288 | 160 wide | yes | 16 | its waterline, center | 0.10 |
| `sp_idea_lantern.png` | 6 | 448 × 512 | 220 tall | yes | 16 | its waterline, center | 0.10 |
| `sp_storm_forming.png` | 7 | 1024 × 1024 | 380 wide, tilted to 42% of its height | yes, soft | 32 | center | 0.10 |
| `sp_storm_full.png` | 7 | 1024 × 1024 | the same | yes, soft | 32 | center | 0.10 |
| `sp_storm_breaking.png` | 7 | 1024 × 1024 | the same | yes, soft | 32 | center | 0.10 |
| `sp_koi_straight.png` | 8 | 512 × 256 | 150 long | yes | 16 | center | 0.10 |
| `sp_koi_left.png` | 8 | 512 × 256 | 150 long | yes | 16 | center | 0.10 |
| `sp_koi_right.png` | 8 | 512 × 256 | 150 long | yes | 16 | center | 0.10 |
| `sp_altar.png` | 10 | 720 × 640 | 420 tall | yes | 24 | its foot (bottom center) | 0.10 |
| `sp_tablet.png` | 11 | 560 × 760 | 460 tall | yes | 24 | its foot (bottom center) | 0.10 |
| `sp_card_stone.jpg` | 12 | 1024 × 1024, tiles seamlessly | the card's surface, at half size | no | — | — | the card |
| `sp_card_corner.png` | 13 | 256 × 256 | 64 pt on screen, turned for each corner | yes | 8 | the corner point | the card |
| `scene.json` | — | — | where everything sits | — | — | — | — |
| `thumb.jpg` | made by the pipeline | 960 × 540 | a preview (Codex chapter, Settings) | no | — | — | — |

**Why most things sit at depth 0.10, like the painting:** the Keeper, the altar, the tablet,
the storms, the koi and the river lanterns all touch the painted stone or water. If they moved
apart from the painting, they would slide over it. Depth comes from what floats or stands near
you: the lanterns (0.25 to 0.35), the dust (0.30), the low mist (0.20 over the water, 0.80 at
the front) and the front column and stump (1.00).

**Memory while the page is open:** about 90 MB decoded (the 16:9 painting is 33 MB; the 21:9
one, 44 MB, loads only on a wide window, instead of the 16:9 one). All of it is let go when you
leave the page. On disk: about 30 MB, kept in Git LFS.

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
# .gitattributes: the Still Pool's art lives in Git LFS (the raw AI files too).
apple/Art/StillPool/*.png filter=lfs diff=lfs merge=lfs -text
apple/Art/StillPool/*.jpg filter=lfs diff=lfs merge=lfs -text
apple/Art/StillPoolSource/**/*.png filter=lfs diff=lfs merge=lfs -text
apple/Art/StillPoolSource/**/*.jpg filter=lfs diff=lfs merge=lfs -text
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
  sp_back_wide.imageset/       sp_back_wide.jpg
  sp_keeper.imageset/          sp_keeper.png
  sp_keeper_open.imageset/     sp_keeper_open.png
  sp_stone.imageset/  sp_column_left.imageset/  sp_column_right.imageset/
  sp_lantern_round.imageset/  sp_lantern_tall.imageset/  sp_lantern_small.imageset/
  sp_river_lotus.imageset/  sp_river_boat.imageset/  sp_idea_lantern.imageset/
  sp_storm_forming.imageset/  sp_storm_full.imageset/  sp_storm_breaking.imageset/
  sp_koi_straight.imageset/  sp_koi_left.imageset/  sp_koi_right.imageset/
  sp_altar.imageset/  sp_tablet.imageset/  sp_card_stone.imageset/  sp_card_corner.imageset/
StillPool/scene.json stays a plain resource file.
```

Each imageset's `Contents.json` (one 1x image, no recompression):

```json
{
  "images": [{ "filename": "sp_keeper.png", "idiom": "universal", "scale": "1x" }],
  "info": { "author": "xcode", "version": 1 },
  "properties": { "compression-type": "lossless" }
}
```

The loader (`PoolArt.swift`) looks in the folder first, then in the catalog, so either way works
with no other code change.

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

### 3.7 Keys, menus and native touches

| Key | Action |
|---|---|
| Space | Drop the stone |
| ← → | The previous / next thing: the Keeper, the lanterns, the storms, the river lanterns, the altar, the Big Idea lanterns, the tablet |
| ↑ ↓ | Jump to the previous / next kind of thing |
| Return | Open the card of the highlighted thing |
| ⌘Return | The card's main action: drop again, release, act on it, release the steps |
| Esc | Close the card; with no card, clear the highlight |
| K | The Keeper's card |
| B | The altar (Big Ideas) |
| I | A new Big Idea: the altar, with the cursor in the title field |
| T | The tablet (the count) |
| 1–5, N, ?, G then a letter | As on every page (start a Champion, new quest, the Codex, go to a page) |

- **Menu:** a "Still Pool" menu lists these actions with their keys, so they can be found. It is
  live only while the page is open.
- **Right-click** on a thing: Open, the card's main action, and "Copy the words".
- **Trackpad:** a soft haptic tap when the stone hits the water (Force Touch trackpads only).
- **VoiceOver:** every thing is a button in the accessibility tree (Appendix C).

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
    @Guide(description: "summary: the week in one line (only one lantern is the summary). peak: a time window when focus is best. strength: a habit that works.",
           .anyOf(["summary", "peak", "strength"]))
    var kind: String
    @Guide(description: "A short, plain name, at most 6 words.")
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

These live in `apple/HabitArena/Insider/InsiderModel.swift`. New in revision 2: the lantern's
`kind`.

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
        array(RisingLanternOut.self, "lanterns", "Golden lanterns, the summary first.",
              min: 1, max: r["max_lanterns"].int),
        array(UnderwaterStormOut.self, "storms", "Storms under the water.",
              min: 0, max: r["max_threats"].int),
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
| Golden lanterns | 1 (the summary) to 3 | `insider.max_lanterns` |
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
session.prewarm()                                        // when the page opens and the Keeper is ready
let options = GenerationOptions(temperature: 0.4, maximumResponseTokens: 900)
let content = try await session.respond(to: Prompt { prompt }, schema: schema, options: options).content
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
- **Prewarm:** when the page opens with the Keeper ready, the app makes the session and calls
  `prewarm()`, so the first drop answers sooner. The session is used once, then dropped.
- **Temperature 0.4:** calm and grounded, with a little variety between readings. To tune with
  `./build.sh insidershots`.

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
| A lantern's kind | `summary` must cite the `total` fact; `peak` must cite `peak_span`, `best_days`, `best_day` or `prime_use`; only the first summary stays a summary | The app changes the kind to `strength` |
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
  "lanterns": [{ "kind": "summary", "title": "A steady month", "insight": "…", "facts": ["F1"] }],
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

A new pure file in ArenaCore, `Planning/StillPool.swift`, decides **what** is in the cave. The app
decides **where** (from `scene.json`) and **how it moves**.

```swift
public enum PoolKind: String, Sendable { case keeper, lantern, storm, river, idea, step, altar, tablet }
public enum LanternShape: String, Sendable { case round, tall, small }    // summary, peak, strength
public enum StormState: String, Sendable { case forming, full, breaking }

public struct PoolThing: Identifiable, Equatable, Sendable {
    public let id: String        // "keeper", "r12-lantern-0", "r12-storm-1", "r12-river-2", "idea-7", "idea-7-step-3", "altar", "tablet"
    public let kind: PoolKind
    public let variant: String   // a LanternShape, a StormState, "lotus" or "boat", or ""
    public let order: Int        // its place among its kind: the rise and the arrow keys follow it
    public let label: String     // the hover label
    public let data: JSON        // the reading's item, or the Big Idea, as stored
    public let facts: [JSON]     // the facts it cites, in the app's own words
    public let glow: Double      // a Big Idea's share of quests done (0...1); 1 for the rest
}

public enum StillPool {
    /// Everything in the cave. The same input always gives the same things, ids and order.
    public static func things(reading: JSON?, facts: JSON, ideas: [JSON],
                              openQuestTitles: Set<String>, rules: JSON, moorings: Int) -> [PoolThing]
    /// The order the arrow keys walk.
    public static func walk(_ things: [PoolThing]) -> [PoolThing]
    /// A reading's lanterns, storms and river lanterns, with the older keys mapped.
    public static func parts(_ reading: JSON) -> (lanterns: [JSON], storms: [JSON], river: [JSON])
}
```

- Lanterns: the summary first, then peaks, then strengths. Storms: full first.
- A river lantern is hidden when an open quest has the same words (case and spaces ignored). Undo
  the quest and the lantern comes back by itself.
- Open Big Ideas fill the altar's moorings (3, from `scene.json`); the altar's card lists them all.
- An idea's planned steps that are not quests yet sit as paper boats at its mooring.
- **The app's side** (`PoolStage.swift`): `scene.json` gives the places; `PoolStage.frame(thing, at: t)`
  gives where a thing is drawn at time `t`. A click counts only where the sprite is solid: each
  sprite gets a 64 × 64 alpha mask when it loads.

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
apple/HabitArenaKit/Tests/ArenaCoreTests/StillPoolTests.swift     its tests, written first
apple/HabitArena/Insider/InsiderModel.swift                       the FoundationModels schema, the checks, prewarm
apple/HabitArena/StillPool/
  StillPoolView.swift     the page: full window, the Canvas in a TimelineView, pointer, clicks, keys, the card, VoiceOver
  PoolStage.swift         scene.json -> places; fitting any window; parallax; where each thing is at time t; alpha hit-testing
  PoolScene.swift         the drawing, layer by layer, each layer with its placeholder shape
  PoolMotion.swift        what moves: rings, the drop, arrivals, releases, the koi gathering
  PoolArt.swift           the art: decoded off the main thread, never in a frame; let go on leave; folder or catalog
  PoolCard.swift          the stone-and-gold card: Keeper, lantern, storm, river lantern, idea, altar, tablet
  PoolParts.swift         parts kept from the old page: a fact line, the heat grid, the count, past readings, the Big Idea Log
  PoolShaders.metal       poolRipples, poolMist
apple/HabitArena/App/                     AppModel (poolKeys), Shell (the full-window page, keys), Snapshots (pool shots),
                                          HabitArenaApp (the Still Pool menu)
apple/HabitArenaKit/Sources/ArenaSound/   the new cues and the cave ambience (Appendix A)
apple/Art/StillPool/                      scene.json now; the art later
apple/Art/StillPoolSource/                raw/ (the image AI's files), manifest.json
apple/tools/stillpool/                    guide.py (done); cut, fit, align, tile, plate, overlay, check, build (pipeline)
```

### 5.2 What exists now

| Piece | State |
|---|---|
| The schema: lanterns, storms with a root cause, river lanterns, counts from `rules.json`, tone checks | Written, **not built yet** (step 1 adds the lantern kinds) |
| `en.json`: the Keeper's instructions, the Codex chapter, the pool's words | Written |
| `rules.json` `max_lanterns`; the Codex value `in_lanterns` in both engines; `test_horizon` | Written; the Python test passes |
| `StillPool/` page files (`PoolArt`, `PoolWorld`, `PoolShaders`, `PoolScene`, `PoolCard`, `StillPoolView`, `PoolParts`) | Written for revision 1, **not built**. Steps 2 to 5 change them: places from `scene.json` (16:9), the depth model, art that never blocks a frame, the three shapes and states, the mist shader, the bottom sheet, the Keeper's two frames, the straight drop |
| The full-window page in `Shell` and `poolKeys` in `AppModel` | Written, not built |
| `scene.json`, `guide.py`, the guide and layout images | **Done** (this revision) |

None of the code is committed yet; it is committed step by step, each time it builds and passes.

### 5.3 Steps (one commit each)

| Step | Size | Work | Placeholders | Done when | Checks |
|---|---|---|---|---|---|
| 1 | S | The schema: lantern kinds, at least one lantern, options, prewarm | — | The app builds; the live check gives a reading with kinds | app build, `insidershots`, Swift and Python tests |
| 2 | M | `StillPool.swift` in ArenaCore, **tests first** | — | `StillPoolTests` pass (Appendix E) | `test` |
| 3 | M | `PoolStage` + `scene.json` + `PoolArt` that never blocks | — | Every place comes from `scene.json`; five window shapes fit as in 1.2 | shots at five sizes |
| 4 | L | The scene with **placeholders** and every code effect in 3.3 | a dark gradient cave, a navy pool ellipse, gray step and column shapes, a hooded silhouette, gold rounded lanterns, dark blurred storm discs, gold lotus shapes, dark bars at the edges | The page runs full window at 30 fps; a debug switch shows every effect at once | shots, Activity Monitor, a Reduce Motion frame |
| 5 | L | Interaction: hit-testing, hover labels, the card (right panel and bottom sheet), keys, right-click, VoiceOver | — | Everything the old Insider page did works in the world | `selftest`, shots of every card |
| 6 | M | The Keeper's flow: the drop, listening, the arrival, failure, asleep, shallow, read-only | — | A live reading on Will's Mac plays the whole sequence | `insidershots`, shots of each state |
| 7 | M | Big Ideas in the world: write, divide, boats, release, done, archive | — | Ideas become quests from the pool; Undo brings things back | shots, a demo run |
| 8 | M | Sound: the new cues and the cave ambience; a Sound setting | — | Will likes them in the Sound lab | sound render tests, Will's ears |
| 9 | S | Words and docs: the nav name, the Codex chapter, the Checkup hint, SPEC 4x, STATUS, CHECKS, the menu | — | `keycheck` passes; the docs match the app | `keycheck`, Python suites |
| 10 | M | The art: the pipeline tools, then the real files, calibration, review | replaced by the paintings | The painted scene, with no code change beyond `scene.json` | `check.py`, shots before and after, Will's review |
| 11 | — | Later ideas (Appendix G), only when Will asks | | | |

- **Step 10 does not wait.** Will can make the art at any time; the pipeline tools can come right
  after step 4, and the art drops in when it is ready.
- **Every step:** build on the Mac, run the Swift tests and the 47 Python suites (and commands
  parity when ArenaCore changes), take shots, read the whole diff, commit with the attribution
  lines. Never push. Never touch Will's real data; every run uses the demo copy.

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
| Art | Every file there, the right size, no gray fringe, nothing cut off, the right third dark | `apple/tools/stillpool/check.py` |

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
