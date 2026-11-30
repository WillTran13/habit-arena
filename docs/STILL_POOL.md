# The Still Pool (home of the Well Keeper)

The All-Being Insider becomes a place: a hidden cave with a still black pool. You click the Well
Keeper, she drops a white stone, and what the app counted rises from the water. Strengths rise as
golden lanterns. Problems turn as small storms under the surface. Next steps float on the
stream as river lanterns. Planned November 30, 2026, from Will's brief.

**The rule:** painted art comes from an image AI (ComfyUI with Flux, or Midjourney). The code
only places the PNG layers and adds motion: ripples, storm glow, lightning, koi shadows, mist,
dust, lantern sway, parallax. Until the art exists, the app draws plain coloured shapes in the
same places, so everything works before the first PNG.

**What stays the same:** the app counts, and the model only explains (SPEC section 4x). Every
number you read comes from the app's count. Each item must cite the facts it uses, and an item
that cites no matching fact is dropped. Readings are saved in the event log exactly as written.

---

## 1. Asset manifest and Xcode setup

### Where the files go

| What | Where |
|---|---|
| The image AI's raw output, as made | `apple/Art/StillPoolSource/` |
| App art, cut and keyed | `apple/Art/StillPool/`, copied into the app as the folder `StillPool/` (project.yml, like `BreakPaint/`) |
| Crops for layers stored smaller than the painting | `apple/Art/StillPool/place.json` (`tools/breakpaint/place.py`) |

**Why a folder and not `Assets.xcassets`:** the paintings are 4032 px wide. An asset catalog
recompresses them and keeps its own cache. The app runs all day, so it loads big art itself,
off the main thread, and lets it go when you leave the page. This is the same method as the
painted break scenes (`PaintBank`). Small UI images could live in the catalog, but keeping all of
the Still Pool's art in one folder keeps it simple.

### The frame

- **The painting is 4032 × 1728 px (21:9).** All positions below are in these pixels ("frame
  pixels"). The scene fills the page by height, so a narrower window crops the sides.
- **Focus point: x = 1750.** On a narrow window or in split screen, the view slides so that this
  point sits at 40% of the visible width. The pool, the Keeper and the moonlight stay in view.
- **Safe area for key things:** x 900 to 2650, y 150 to 1620. Nothing that matters goes outside it.
- **The reading zone:** x 2700 to 4032 stays dark and plain. The reading card opens over it, on the
  right third of the window.
- **Edge margin:** 64 px on every side holds nothing important, because parallax moves the layers
  up to 48 px.

### Where things sit (frame pixels)

| Thing | Where | Size |
|---|---|---|
| Moon crack in the ceiling | centre (1850, 60) | ~500 wide |
| Moonlight lands on the water | (1800, 1130) | — |
| Pool (an ellipse) | centre (1800, 1150), radius 820 × 250 | — |
| Well Keeper, kneeling at the near-left rim | feet at (1080, 1330), facing right | ~900 tall |
| Stone in the Keeper's hand | (1290, 1020) | ~110 wide |
| Stream mouth, leaving the pool | (2380, 1300), flowing to (2500, 1728) | ~220 wide |
| Big Idea altar, beside the stream mouth | foot at (2560, 1300) | ~520 tall |
| Count tablet, set in the left cave wall | centre (620, 700) | ~430 × 560 |
| Stone steps | from the top left (300, 500) down to the rim (1100, 1250) | — |

### The files

**Plates.** The painting is cut into layers, back to front. All are 4032 × 1728 unless stored
cropped (place.json).

| File | Content | Alpha | Made from |
|---|---|---|---|
| `sp_back.jpg` | Far cave wall, the ceiling, the moon crack, distant columns, and dark water where the pool is | Opaque | Master painting, with the Keeper and the near stones painted out |
| `sp_water.png` | The pool surface only: black mirror water, the moon's reflection, faint gold glints | Pool shape | Cut from the master with the pool mask |
| `sp_mid.png` | The pool rim, the steps, the broken columns, the stream banks | Where water and the back show through | Cut from the master |
| `sp_front.png` | Near framing: rocks and column bases at the left and bottom, hanging rock at the top | Mostly clear; the right third clear | Cut from the master; stored cropped |
| `sp_light.png` | The moonlight shaft and the dust in it, on black | From brightness | Generated on black |

**Sprites.** Generated on their own, each on a flat screen colour, then keyed with
`tools/breakpaint/key.py`.

| File | Content | Pixel size (final) | Screen |
|---|---|---|---|
| `sp_keeper.png` | The Well Keeper kneeling, facing right, both hands near her chest, **no stone** | 1000 × 1100 | Green #00FF00 |
| `sp_stone.png` | A smooth white river stone | 256 × 192 | Green |
| `sp_lantern.png` | A glowing paper lantern, gold and warm (the glow halo is code) | 512 × 640 | Magenta #FF00FF |
| `sp_river_lantern.png` | A small floating lantern: a lotus boat with a candle | 512 × 384 | Magenta |
| `sp_storm.png` | A dark storm cloud swirl seen from above | 1024 × 640 | White (alpha from darkness) |
| `sp_altar.png` | A low stone altar with sealed scrolls and three unlit lanterns | 640 × 720 | Green |
| `sp_tablet.png` | A carved stone tablet with gold inlay lines and **no letters** | 560 × 740 | Green |
| `sp_card.png` | The reading card: a stone slab with a carved gold border | 1200 × 1800, border 140 px | Opaque |
| `thumb.jpg` | The whole scene, small, for the page preview | 1008 × 432 | — |

**Made in code, never painted:** ripples, the storm glow and lightning, koi shadows, mist, dust,
the lantern glow and sway, the stone's fall and splash, hover glows, and the river's flow.

**Keying notes**
- Green suits the Keeper, the stone, the altar and the tablet (no green in them).
- Magenta suits the lanterns, because gold and warm light sit close to green in the key.
- The storm is a soft, smoky shape, and soft shapes key badly on a colour. So it is painted dark on
  white, and alpha is taken from how dark each pixel is.
- Ask for **no glow, no shadow on the ground and no mist** around sprites: code adds them, and
  painted glows leave a fringe when keyed.

**Sizes from the image AI.** Generate near these sizes, then upscale (4× ESRGAN or similar)
and downscale to the final size:

| Model | Plate size | Sprite size |
|---|---|---|
| Flux | 1792 × 768 | 1024 × 1024 |
| SDXL | 1536 × 640 | 1024 × 1024 |
| Midjourney | `--ar 21:9` | `--ar 1:1` or `4:5` |

---

## 2. Prompts for the image AI

**Shared style.** Add this to every prompt:
```
painterly fantasy splash art, sacred monumental scale like an ancient desert temple, carved dark stone with antique gold inlay, deep navy and ink-black palette, pale silver-blue moonlight, cinematic rim light, calm, quiet and epic, highly detailed, layered depth
```

**Why the style words name no game or film:** a style named after a game or film pulls in that
work's characters and logos. These words ask for the look itself: painterly splash art, warm rim
light, monumental carved stone. Add your own words if a result drifts.

**Negative prompt for all:**
```
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head
```

### 2.1 The master painting (all the plates are cut from this)
```
A hidden subterranean sanctuary cave at night, seen from a little above, wide view. A perfectly still black pool fills the centre-left of the cave floor, like a dark mirror. One narrow shaft of pale silver-blue moonlight falls from a crack high in the ceiling and lights a soft circle on the centre of the water. Ancient carved stone steps come down from the upper left to the pool's rim. Broken monumental columns with faint antique gold inlay stand around the pool, some fallen. A narrow stream leaves the pool's near right edge and flows away toward the bottom of the picture. Low mist lies on the water. Faint koi shadows under the surface. A cloaked figure kneels at the near left edge of the pool. The right third of the picture is deep shadow: a plain dark cave wall with no detail and no light. Painterly fantasy splash art, sacred monumental scale like an ancient desert temple, carved dark stone with antique gold inlay, deep navy and ink-black palette, pale silver-blue moonlight, cinematic rim light, calm, quiet and epic, highly detailed, layered depth.
```
Make 4 to 8 of these and pick one. Every cut below comes from the one you pick.

### 2.2 The back plate (`sp_back.jpg`): the master with the Keeper removed
Inpaint over the Keeper and the near rim stones (mask them), with this prompt:
```
empty carved stone floor and dark still water continuing behind, same cave, same light, nothing standing here
```

### 2.3 The moonlight shaft (`sp_light.png`)
```
A single narrow shaft of pale silver-blue moonlight falling diagonally from the top centre to the lower centre, fine glowing dust drifting inside it, soft volumetric edges, on a pure black background, nothing else in the picture
```
Size: the plate size. Alpha is taken from brightness.

### 2.4 The Well Keeper (`sp_keeper.png`)
```
Full body of a cloaked woman kneeling on one knee in side view, facing right, a calm keeper of a sacred pool. A deep navy hooded cloak with antique gold embroidery along the edges, layered robes, a thin gold chain with a small round pendant. Her face is half in shadow under the hood, serene, eyes lowered. Both hands held together near her chest, cupped as if holding a small stone, but the hands are empty. Pale moonlight rim light on the hood and shoulders. Isolated on a flat pure green #00FF00 background, no ground, no shadow on the ground, no glow, no mist. Painterly fantasy splash art, highly detailed fabric and hands.
```

### 2.5 The stone (`sp_stone.png`)
```
A single smooth white river stone, oval, softly polished, faint silver-blue moonlight on its top edge, painterly, isolated on a flat pure green #00FF00 background, no shadow
```

### 2.6 The rising lantern (`sp_lantern.png`)
```
A single traditional paper lantern, tall and rounded, warm gold paper with thin dark wooden ribs and an antique gold cap and base, glowing softly from a candle inside, a short loop of cord on top, painterly fantasy splash art, front view, isolated on a flat pure magenta #FF00FF background, no glow halo outside the lantern, no shadow
```

### 2.7 The river lantern (`sp_river_lantern.png`)
```
A small floating lantern shaped like a lotus flower made of folded gold paper, a short candle burning in its centre, sitting on a thin round wooden float, seen from slightly above, painterly fantasy splash art, isolated on a flat pure magenta #FF00FF background, no water, no reflection, no glow halo
```

### 2.8 The storm (`sp_storm.png`)
```
A small dark storm cloud seen from directly above, swirling inward in a slow spiral, smoky deep ink-blue and charcoal, soft feathered edges, painted on a pure white background, no lightning, no other objects
```
Alpha is taken from darkness: white becomes clear. Lightning and glow are code.

### 2.9 The Big Idea altar (`sp_altar.png`)
```
A low ancient stone altar beside running water, carved dark stone with antique gold inlay, three sealed paper scrolls tied with gold cord resting on top, three small unlit lotus lanterns lined up at its foot, moss in the carvings, painterly fantasy splash art, three-quarter view, isolated on a flat pure green #00FF00 background, no ground, no shadow
```

### 2.10 The Count tablet (`sp_tablet.png`)
```
An upright carved stone tablet set into a cave wall, rounded top, dark stone with fine antique gold inlay lines in rows like a ledger but with no letters or symbols that read as writing, a small carved eye at the top, cracks and age, painterly fantasy splash art, front view, isolated on a flat pure green #00FF00 background
```

### 2.11 The reading card (`sp_card.png`)
```
A flat rectangular slab of smooth dark navy-black stone seen straight on, filling the whole picture, with a carved border of antique gold inlay about one tenth of the width, art deco stepped corners, a small engraved crescent moon at the top centre of the border, the inner field plain and dark with a faint stone grain, even soft lighting, no text, no letters, no perspective
```
Size: 1200 × 1800. The border must be even on all sides, so the card can stretch (9-slice).

---

## 3. Effects in code

The page is one SwiftUI `Canvas` in a `TimelineView` at 30 frames a second, like the painted
break scenes. Metal shaders run through `GraphicsContext` distortion filters
(`PoolShaders.metal`). Back to front:

| Layer | Source | Motion (code) |
|---|---|---|
| 1. Back | `sp_back.jpg` | Parallax 0.2 (moves the least) |
| 2. Under the water | code | **Koi shadows**: 3 dark, soft fish shapes on slow looping paths inside the pool ellipse. **Storms**: `sp_storm.png` (or a placeholder of dark blurred ellipses), turning slowly, with a cold blue glow that pulses; **lightning**: short jagged lines drawn in code, flashing every 4 to 9 s, dimmed by the water (40%) |
| 3. Water | `sp_water.png` | Parallax 0.35. **Ripple shader** `poolRipples`: up to 4 rings at once, each moving outward at 220 px/s, fading over 4 s; a calm drift ripple always on. The moonlight's circle breathes (±6% every 9 s). Glints twinkle on the reflection |
| 4. Rising lanterns | `sp_lantern.png` | Rise from the water, then hold at a height and sway (±4°, 6–9 s); a warm halo from a radial gradient that breathes; a dim reflection on the water |
| 5. Mid | `sp_mid.png` | Parallax 0.5 |
| 6. Stream and river lanterns | code + `sp_river_lantern.png` | The stream's flow: light streaks moving along a fixed path. River lanterns bob as they float; released ones drift along the path and fade at the edge |
| 7. Keeper, stone, altar, tablet | sprites | The Keeper breathes (a 0.6% scale over 5 s). **The stone falls** along a short arc (0.7 s), then the splash: a ring burst and 12 droplets, and a ripple in the shader |
| 8. Moonlight | `sp_light.png` | Screen blend, breathing; dust motes drift slowly upward inside the shaft |
| 9. Front | `sp_front.png` | Parallax 0.8 (moves the most) |
| 10. Mist | code | 3 bands of soft fog drifting sideways at different speeds, low over the water and at the front |

- **Parallax:** pointer position over the page, eased over 0.6 s; at most 48 px at the front.
  Off with Reduce Motion.
- **Hover:** an object under the pointer brightens, its halo grows, and the pointer becomes a hand. A
  label in plain words appears next to it ("Problem: Stuck without a next step").
- **Reduce Motion:** one still frame. Lanterns and storms stand where they would rest; there are no
  ripples, no parallax and no drifting mist.
- **Energy:** the timeline pauses when the page is hidden or the window is not visible.

**Keys on this page**

| Key | Action |
|---|---|
| Space | Drop the stone (Consult) |
| ← → | Move between the things in the pool |
| Return | Open the selected thing |
| Esc | Close the card |
| B | Go to the Big Idea altar |
| T | Read the Count tablet |

**Sound** (now: the app's existing cues)

| Moment | Cue |
|---|---|
| Stone drops | `storyCard` |
| Reading arrives | `streak` |
| Quest made from a lantern | `questAdded` |
| Ideas released as quests | `steps` |

**Sound** (later: new synthesized cues to design in `ArenaSound`)
- A stone plip with a low bowl-bell bloom.
- A soft paper-and-chime rise for lanterns.
- A distant low rumble for storms, very quiet.
- A cave ambience: slow drips, a faint stream, a low air tone. It plays only while the page is open.

---

## 4. Swift data and FoundationModels schema

### Facts (unchanged)
`Arena.insiderFacts()` (ArenaCore, `Planning/Insider.swift`): up to 12 facts from the last 4 weeks,
each with an id, a tone (good, watch, threat, info) and plain words. Each fact goes to the model
labelled strength, watch, problem or summary.

### What the model returns (guided generation)
```swift
@Generable(description: "A strength or a summary the player can build on.")
struct RisingLanternOut {
    @Guide(description: "A short, plain name for the strength.") var title: String
    @Guide(description: "One plain sentence: what to keep doing and why it works.") var insight: String
    @Guide(description: "The ids of the strength or summary facts that show it, like F2.") var facts: [String]
}

@Generable(description: "A pattern that keeps work from happening.")
struct UnderwaterStormOut {
    @Guide(description: "A short, plain name for the pattern.") var name: String
    @Guide(description: "The root cause in one plain sentence, from the facts.") var cause: String
    @Guide(description: "One corrective action for this week, with when and how long.") var action: String
    @Guide(description: "The ids of the problem or watch facts that show it, like F4.") var facts: [String]
}

@Generable(description: "One next step, released down the stream as a quest.")
struct RiverLanternOut {
    @Guide(description: "One concrete action with how long.") var action: String
    @Guide(description: "The Champion it belongs to, exactly as written in the list, or Any.") var champion: String
    @Guide(description: "A weekday and a clock time, like 'Thursday 07:00'.") var when: String
    @Guide(description: "The id of the fact it answers, like F4.") var fact: String
}

@Generable(description: "One first step for a Big Idea, sized as a quest.")
struct IdeaStepOut { var title: String; var size: String /* small, medium, large */; var firstAction: String }
```

The **counts come from `rules.json` at run time** through a `DynamicGenerationSchema`, not from
numbers in the code:

| Section | Count | Rule |
|---|---|---|
| Keeper's words | one sentence | — |
| Rising lanterns | at most `insider.max_lanterns` | — |
| Storms | at most `insider.max_threats` | — |
| River lanterns | exactly `insider.orders` | — |
| Big Idea steps | `idea_steps_min` to `idea_steps_max` | — |

```swift
let session = LanguageModelSession { instructions }          // en.json insider.model.instructions
let schema = try GenerationSchema(root: readingRoot, dependencies: [])
let content = try await session.respond(to: Prompt { prompt }, schema: schema).content
let storms = try content.value([UnderwaterStormOut].self, forProperty: "storms")
```

**Checks after the answer:**
- A lantern must cite a strength or summary fact.
- A storm must cite a problem or watch fact.
- A river lantern must cite any real fact.
- Anything else is dropped and counted.
- Champion names must match the list, or become "Any".

### How a reading becomes the world (`PoolWorld`, pure Swift)
- `PoolWorld.build(reading:, ideas:)` returns lanterns, storms and river lanterns, each with:
  - a stable id
  - a resting place in frame pixels
  - a timing offset (so they don't move in step)
  - the facts it cites, with the app's own words and numbers
- Rising lanterns rest in an arc above the moonlit centre of the pool. Storms sit in the water,
  away from the moonlight. River lanterns line the stream: next steps first, then each open Big
  Idea's steps.
- Older readings use the earlier keys: `threats` become storms, with the counter-move as the
  action; `peaks` become lanterns; `orders` become river lanterns.

### Big Ideas in the world
- **The altar opens the card:**
  - capture a new idea
  - see your open ideas
  - for each idea: "Ask the Keeper" (Big Idea steps), untick the steps you don't want, pick a
    Champion, and **Release** them
- Release turns the steps into quests (`/api/ideas/accept`), and their lanterns float down the
  stream.
- Each open idea shows a lantern moored at the altar. Its brightness is the share of its quests
  done.

---

## 5. Build order: placeholders first

### Files
```
apple/HabitArena/StillPool/
  StillPoolView.swift      the page: the Canvas, parallax, hover, hit-testing, keys, the card overlay
  PoolScene.swift          the drawing: layers back to front, placeholders when art is missing
  PoolArt.swift            loads StillPool/<file> off the main thread; place.json; purge on leave
  PoolWorld.swift          reading + ideas -> world objects with stable places (pure)
  PoolCard.swift           the stone-and-gold reading card: lantern, storm, river lantern, altar, tablet
  PoolShaders.metal        poolRipples (ring ripples) and poolDrift (the calm surface)
apple/HabitArena/Insider/InsiderModel.swift   schema: lanterns, storms, river lanterns (dynamic counts)
apple/Art/StillPool/                         the app art (empty until the PNGs come)
```

### Steps (one commit each)

| Step | Work | Done when |
|---|---|---|
| 1 | Schema: lanterns, storms with a root cause, river lanterns; the checks; the reading keys | The app builds; `insidershots` gives a reading in the new shape |
| 2 | `PoolWorld` (pure) | Lanterns, storms and river lanterns have stable places; old readings still map |
| 3 | The scene with placeholders: dark gradient cave, a navy ellipse pool, grey column shapes, a hooded silhouette, gold circle lanterns, blurred dark storm ellipses, and the code effects (ripple shader, koi shadows, lightning, mist, dust, parallax) | The page runs full window; shots show the placeholder scene |
| 4 | Interaction: click the Keeper (the stone falls, the splash, the reading); click a lantern, storm, river lantern, altar or tablet to open the card; hover labels; keys | Every former Insider action works in the world |
| 5 | Big Ideas: capture, ask, release from the altar card; river lanterns drift away on release | Ideas become quests from the pool |
| 6 | Words, sound cues, Reduce Motion, energy pause; the Checkup and Codex renamed | The checks pass; shots and a live run |
| 7 | Art drop-in (after the PNGs exist): run `key.py`, `place.py` and `thumbs.py` on `StillPoolSource/`; copy to `apple/Art/StillPool/` | The painted scene replaces the placeholders with no code change |

**The art rule in code:** `PoolArt.get("sp_back.jpg")` returns nil until the file exists, and
each layer then draws its placeholder shape. The scene's coordinates are frame pixels, so the
painted layers drop into the same places.
