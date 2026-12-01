# The Still Pool: from the image AI to the app

> **Redesigned on November 30, 2026 (the statue Ennoia, then called the Iron Saint).** This file still describes the first design (the Well Keeper's stone, storms, the tablet, the altar) in its body. What is built now: SPEC.md section 4x and `apple/STATUS.md`. The tools and the art folders are the same.

**Takeaway:** the image AI's 15 pictures sit in one folder. One command cuts every piece off its
gray backdrop, splits the rows of three, sizes each piece, keeps the Keeper's two frames lined up
and blends the wide background. A second tool puts the scene together without the app, to
measure where things are on the painting. Nobody cuts or keys anything by hand.

Plan: `docs/STILL_POOL.md`. Prompts: `docs/STILL_POOL_PROMPTS.md`. Built November 30, 2026.

## Folders

| Folder | Holds | Who writes it | In Git | In the app |
|---|---|---|---|---|
| `apple/Art/StillPoolSource/raw/` | The image AI's files, as downloaded | Will | Yes, in LFS | No |
| `apple/Art/StillPoolSource/manifest.json` | Which raw file becomes which app file, and how | Me | Yes | No |
| `apple/Art/StillPoolSource/built.json` | What the last run made (sizes, scales, where the 16:9 painting sits in the wide one) | `build.py` | Yes | No |
| `apple/Art/StillPool/` | The finished art, `scene.json`, `sprites.json` | `build.py`; me for `scene.json` | Yes, the art in LFS | Yes, as `StillPool/` |
| `apple/build-output/review/sp/` | Check sheets and overlays | the tools | No (ignored) | No |

**File names in `raw/`:** a file is found by its key anywhere in its name (`p01_keeper`), so
`raw:p01_keeper.png` and `p11_tablet.png.jpeg` work as they are. Most of the downloads are JPEG
pictures with a `.png` name; the tools read the content, not the name.

## The manifest

```json
{
  "p00_back":         { "kind": "plate", "out": "sp_back.jpg", "ratio": [16, 9], "wide": "p00w_back_wide" },
  "p01_keeper":       { "kind": "cutout", "out": "sp_keeper.png", "canvas": [840, 1100], "anchor": "bottom", "margin": 20, "pair": "p02_keeper_open" },
  "p05_lanterns":     { "kind": "row", "count": 3, "out": ["sp_lantern_round.png", "sp_lantern_tall.png", "sp_lantern_small.png"],
                        "canvas": [[512, 640], [320, 720], [512, 448]], "anchor": "top", "margin": 16 },
  "p07_storms":       { "kind": "row", "count": 3, "soft": true, "out": ["…"], "canvas": [[768, 768], "…"], "anchor": "center", "margin": 16 },
  "p08_koi":          { "kind": "row", "count": 3, "pick": [0, 1], "rotate": [0, -46, 138], "out": ["sp_koi_straight.png", "sp_koi_left.png"], "…": "…" },
  "p12_card_stone":   { "kind": "swatch", "out": "sp_card_stone.jpg", "size": [1400, 1400] }
}
```

| Key | Meaning |
|---|---|
| `kind` | `plate` (the background), `cutout` (one piece on gray), `row` (three pieces on gray), `swatch` (fills its picture) |
| `canvas` | The output's size in pixels. The piece is scaled to fit it, less the margin |
| `anchor` | The edge the piece is pushed against: `bottom` for what stands or floats, `top` for lanterns (the cord), `center` for storms, koi and the stone, `top-left` for the card's corner |
| `margin` | Clear pixels around the piece: one number, or top, right, bottom, left |
| `pair` | Another cutout that shares this one's crop and scale (the Keeper's two frames) |
| `pick` | Which pieces of a row to keep (the stone: only the flat view; the koi: two of three) |
| `rotate` | Degrees to turn each piece of a row (the koi are turned so their heads point right) |
| `soft` | Smoke: how solid a pixel is follows how far its colour is from the gray (the storms) |
| `wide` | The key of the same picture painted wider (the background) |

## What `build.py` does

### 1. The background (`plate`)

- Crops `p00_back` to exactly 16:9 (2730 × 1535).
- **Finds it inside the wide picture.** The wide picture is tried at 7 scales; at each one the
  16:9 picture is slid over it (near the middle) and the match is measured. Here: scale 1.01,
  the 16:9 picture at x = 464, match 0.99.
- **Blends them:** the wide picture gives the sides; the 16:9 one (sharper) stays in the
  middle, fading into the wide one over 220 px at each side. Under a match of 0.9 the wide
  picture would be left out.
- Writes `sp_back.jpg` (3654 × 1535, JPEG quality 93) and, in `built.json`, where the 16:9
  picture sits in it (`plate_at`). `scene.json`'s `back.rect` comes from that: in plate pixels
  (3840 × 2160) the background reaches from x = −653 to x = 4489.

### 2. Cutting a piece off the gray (`cut`)

AI backdrops are never quite flat, so the tool measures the real gray around each piece.

1. **Leave out the outermost 8 pixels:** an AI picture often has a line or a frame there (the
   card's corner had one).
2. **Model the backdrop:** a smooth curved surface is fitted to the picture's border, for each
   colour. That is "the gray" at every pixel, slow gradients included.
3. **Measure each pixel's distance** from that gray, as a colour difference (CIE Lab).
4. **Find the backdrop:** pixels closer than 5 that connect to the picture's edge. A gray part
   inside the piece does not connect to the edge, so it stays.
5. **Enclosed backdrop:** a patch that is very close to the gray (under 3.2, on average under
   2), at least 220 pixels large and shut in by the piece, is backdrop too: the inside of a
   lantern's cord loop.
6. **The edge:** within 3.5 px of the backdrop, a pixel's alpha rises from clear at 5 to solid
   at 15. Then the edge is pulled in by about a pixel and smoothed.
7. **No gray in the edge:** each edge pixel takes the colour of the nearest solid pixel inside
   the piece.

**Smoke (`soft`):** the storms have no hard edge. Alpha rises from 2.5 to 16 everywhere, and the
gray is taken out of each pixel's colour by its alpha.

### 3. Rows of three

- The pieces are split at the widest empty gaps between them, left to right, so the order in the
  prompt is the order of the files. Loose bits (a storm's torn wisps) stay with their piece.
- If the gaps do not give the count in the manifest, the tool stops and says so (fix F2 in the
  prompts).

### 4. Sizing

- Trim to the piece, turn it if the manifest says so, scale it to fit its canvas less the
  margins (Lanczos, on colour already multiplied by alpha, so no dark or gray fringe appears),
  and push it against its anchor.
- **The Keeper's two frames** share one crop (the box around both) and one scale, so they stay
  lined up to the pixel. The image AI kept the figure identical between the two pictures, so no
  search was needed.

### 5. `sprites.json`

For every cut piece: its canvas size and the box the piece takes on it. The app places and
sizes pieces by that box, not by the canvas. For the Keeper it also holds **the stone's box**:
the bright part that is in her hands in one frame and gone in the other. The stone falls from
there.

## Measuring the painting (`overlay.py`)

The painting does not have to match the first sketch. Its places are measured on it:

1. A grid picture of the painting shows plate pixels; I read the pool's edge, the moonlight, the
   beam and the stream from it, and write them into `scene.json`.
2. `overlay.py --marks` puts the scene together the way the app does (every piece at its place)
   and draws the measured outlines over it.
3. I fix what sits wrong and draw again. `--size` tries another window; `--left` and `--card`
   show the view with a card open.

The Keeper's size came from this step: at 430 plate pixels she is in scale with the stairs and
the columns. At the first plan's 820 she was as wide as the staircase.

## Commands

```bash
python3 apple/tools/stillpool/build.py apple/Art/StillPoolSource apple/Art/StillPool
python3 apple/tools/stillpool/build.py apple/Art/StillPoolSource apple/Art/StillPool --only p01_keeper
python3 apple/tools/stillpool/build.py apple/Art/StillPoolSource apple/Art/StillPool --sheet apple/build-output/review/sp/sheet.jpg
python3 apple/tools/stillpool/overlay.py apple/Art/StillPool apple/build-output/review/sp/places.jpg --marks
python3 apple/tools/stillpool/overlay.py apple/Art/StillPool out.jpg --size 1700x720
python3 apple/tools/stillpool/overlay.py apple/Art/StillPool out.jpg --left 430 --card
```

`build.py` never writes into `raw/`. It can run again at any time; each output is made again
from its raw file (about 20 seconds for everything). `--sheet` draws every cut piece on the
cave's dark blue and on white, to check the edges by eye.

## Checks

| Check | How | Result on November 30 |
|---|---|---|
| The edges | `--sheet`, and a closer look at the Keeper, a lantern's loop, the boats, the corner | Clean; one frame line at the top of the corner's picture found and left out |
| The rows | `build.py` stops when a row does not give its count | Each row gave three |
| The Keeper's frames | Flip between them; the stone's box in `sprites.json` | Lined up; the stone found at (671–804, 345–412) on her canvas |
| The places | `overlay.py --marks` | The outlines sit on the painting |
| In the app | `./build.sh shots`: "pool art: 21 of 21 files", "pool layout: PASS, fallback decodes: PASS" | Pass |

## A new painting later

1. Put the new files in `raw/` (move the old ones out first), with the same keys in their names.
2. Run `build.py`, then look at the sheet.
3. Measure the new painting's places into `scene.json` with `overlay.py --marks`, and copy the
   same numbers into the fallback in `PoolStage.swift` (the shots check that it still decodes).
4. `./build.sh shots`, `poolframes` and `pooltest`.

## When something goes wrong

| What you see | Why | Fix |
|---|---|---|
| A thin gray line around a piece | The backdrop was not flat near the piece | Fix F1 in the prompts, and make the piece again |
| "found 2 pieces, expected 3" | Two pieces touch | Fix F2 |
| A piece is cut at its canvas's edge | The picture cut it off | Fix F3 |
| A pale part of a piece is missing | It was almost the same gray as the backdrop | Make the piece again (the value-split sentence in the prompt) |
| A hole in a piece | An enclosed part was exactly backdrop gray | Raise `HOLE`'s limits in `build.py` for that run, or make the piece again |
| The Keeper jumps when the stone drops | Prompt 2 changed her pose | Redo Prompt 2 as an edit with `p01` attached |
| The wide picture is left out ("does not match") | The outpainting changed the middle | The app still works with the 16:9 picture; redo Prompt 0W |

## Git LFS

The art and the raw files are stored in Git LFS (`.gitattributes`). On the Mac, once:
`brew install git-lfs && git lfs install`. Without it, git shows the art as changed (it compares
the files with their LFS pointers); the app still builds.
