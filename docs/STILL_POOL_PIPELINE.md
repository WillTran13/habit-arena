# The Still Pool: from the image AI to the app

**Takeaway:** Will saves the image AI's files into one folder. One command cuts every piece off
its gray backdrop, splits the rows of three, sizes each piece, lines up the Keeper's two frames
and checks everything. Then I measure where things really are in the painting, write that into
`scene.json`, and show the scene in the app. Will never cuts or keys anything by hand.

Plan: `docs/STILL_POOL.md`. Prompts: `docs/STILL_POOL_PROMPTS.md`. Revision 2, November 30, 2026.

## Folders

| Folder | Holds | Who writes it | In Git | In the app |
|---|---|---|---|---|
| `apple/Art/StillPoolSource/raw/` | The image AI's files, as downloaded (`p00_back.png` …) | Will | Yes, in LFS | No |
| `apple/Art/StillPoolSource/manifest.json` | Which raw file becomes which app file, and how | Me | Yes | No |
| `apple/Art/StillPoolSource/masks/` | The Mac's own foreground masks (a second opinion) | `./build.sh cutmasks` | Yes, in LFS | No |
| `apple/Art/StillPool/` | The finished art and `scene.json` | `build.py`, and me for `scene.json` | Yes, the art in LFS | Yes, as `StillPool/` |
| `apple/build-output/review/` | Overlays and before/after pictures | the tools | No (ignored) | No |

## The manifest

One list says what each raw file becomes. The tools read it; nothing else is hard-coded.

```json
{
  "p00_back.png":       { "kind": "plate", "out": "sp_back.jpg", "size": [3840, 2160] },
  "p00w_back_wide.png": { "kind": "plate", "out": "sp_back_wide.jpg", "size": [5040, 2160], "optional": true },
  "p01_keeper.png":     { "kind": "cutout", "out": "sp_keeper.png", "canvas": [1000, 1100], "height": 1052, "anchor": "bottom", "margin": 24 },
  "p02_keeper_open.png":{ "kind": "pair", "with": "p01_keeper.png", "out": "sp_keeper_open.png" },
  "p03_column_left.png":{ "kind": "cutout", "out": "sp_column_left.png", "canvas": [1200, 2160], "height": 2136, "anchor": "bottom", "margin": [24, 24, 0, 24] },
  "p04_column_right.png":{ "kind": "cutout", "out": "sp_column_right.png", "canvas": [1000, 2160], "height": 1188, "anchor": "bottom", "margin": [24, 24, 0, 24] },
  "p05_lanterns.png":   { "kind": "row", "count": 3, "out": ["sp_lantern_round.png", "sp_lantern_tall.png", "sp_lantern_small.png"],
                          "canvas": [[512, 560], [400, 720], [448, 448]], "anchor": "top", "margin": 24 },
  "p06_river.png":      { "kind": "row", "count": 3, "out": ["sp_river_lotus.png", "sp_river_boat.png", "sp_idea_lantern.png"],
                          "canvas": [[384, 288], [384, 288], [448, 512]], "anchor": "bottom", "margin": 16 },
  "p07_storms.png":     { "kind": "row", "count": 3, "soft": true, "out": ["sp_storm_forming.png", "sp_storm_full.png", "sp_storm_breaking.png"],
                          "canvas": [1024, 1024], "anchor": "center", "margin": 32 },
  "p08_koi.png":        { "kind": "row", "count": 3, "out": ["sp_koi_straight.png", "sp_koi_left.png", "sp_koi_right.png"],
                          "canvas": [512, 256], "anchor": "center", "margin": 16 },
  "p09_stones.png":     { "kind": "row", "count": 3, "pick": 0, "out": ["sp_stone.png"], "canvas": [200, 150], "anchor": "center", "margin": 12 },
  "p10_altar.png":      { "kind": "cutout", "out": "sp_altar.png", "canvas": [720, 640], "anchor": "bottom", "margin": 24 },
  "p11_tablet.png":     { "kind": "cutout", "out": "sp_tablet.png", "canvas": [560, 760], "anchor": "bottom", "margin": 24 },
  "p12_card_stone.png": { "kind": "tile", "out": "sp_card_stone.jpg", "size": [1024, 1024] },
  "p13_card_corner.png":{ "kind": "cutout", "out": "sp_card_corner.png", "canvas": [256, 256], "anchor": "top-left", "margin": 8 }
}
```

`height` is the piece's height inside its canvas; without it, the piece fills the canvas less its
margin. `anchor` is the edge the piece is pushed against: `bottom` for things that stand or
float (their foot or waterline is a fixed line), `top` for lanterns (the cord's top is the sway's
pivot), `center` for storms, koi and the stone. A margin is one number, or top, right, bottom,
left.

## The steps

### 1. Intake

- Every name in the manifest is there (0W may be missing). Names that are close but wrong are
  reported with the right name.
- Each file is a real image, not a screenshot: at least 1500 px on its long side.
- Color: anything that is not sRGB (Display P3, for example) is converted to sRGB first.
- If a tool already removed the background (a transparent PNG), its alpha is kept and step 3 is
  skipped for that file.

### 2. The backgrounds

- **`sp_back.jpg`:** crop `p00_back.png` to exactly 16:9 (centered), then make it 3840 × 2160. If
  it is smaller, it is upscaled first with a 4× upscale model in ComfyUI on Will's Mac, then
  reduced to size (Lanczos). Saved as sRGB JPEG, quality 92.
- **`sp_back_wide.jpg` (optional):** made 5040 × 2160 the same way. The script finds where the
  16:9 painting sits inside it (it matches the two pictures) and writes that offset into
  `scene.json` (`wide_offset_x`; 600 if it is centered). If the middle differs too much from
  `sp_back.jpg` (a match under 0.9), the wide file is set aside and the app uses the fade.

### 3. Cutting a piece off the gray (`cut.py`)

AI backdrops are never quite flat, so the script measures the real gray around each piece:

1. **Model the backdrop.** Take a 24 px ring along the picture's edges and fit a smooth surface
   to it (a curved plane per color channel). This is "the gray" at every pixel, gradients and
   vignettes included.
2. **Measure the distance** of every pixel from that gray, as a color difference (CIE ΔE).
3. **Find the backdrop:** pixels within ΔE 4 that connect to the picture's edge. A gray-looking
   part inside the subject does not connect to the edge, so it stays.
4. **Soft edges:** near the backdrop, alpha rises from clear at ΔE 4 to solid at ΔE 14.
5. **Take the gray out of the edges:** because the backdrop's color is known, an edge pixel's
   own color can be recovered: `color = (seen − (1 − alpha) × gray) / alpha`. No gray halo.
6. **Clean the edge:** pull the alpha in by 1 px where it is noisy; edge colors that overshoot
   take the nearest solid pixel's color.
7. **Second opinion on the Mac (optional):** `./build.sh cutmasks` asks macOS for each picture's
   foreground mask (`VNGenerateForegroundInstanceMaskRequest`, Vision). Where both exist, the
   cut keeps only what the mask also calls subject (plus 4 px), which removes stray specks. For
   soft storm wisps the mask alone can be used.

### 4. Splitting a row of three

- Parts are the connected solid areas (alpha over 0.5). Specks under 0.5% of the picture are
  dropped. A small loose bit (a cord, a flame) within 40 px of a big part joins it.
- There must be exactly three parts (the count in the manifest). They are sorted left to right,
  so the order in the prompt is the order of the files.
- If there are two (two items touch) or four, the script stops and names the file. The fix is
  F2 in the prompts doc.

### 5. Sizing a piece (`fit.py`)

- Trim to the solid area, scale to the manifest's height (or to fit the canvas less its margin)
  with Lanczos, and push it against its anchor edge.
- Saved as PNG, RGBA, sRGB.

### 6. The Keeper's two frames (`align.py`)

- Both are cut, then `p02` is moved (and scaled within ±2%) until its outline best covers
  `p01`'s outline. Both are written on the same canvas with the same anchor.
- The script reports how much differs **outside the hands**: under 3% of the figure is fine.
  More means Prompt 2 changed the pose; redo Prompt 2 as an edit with `p01` attached.

### 7. The card's stone (`tile.py`)

- Take the middle 80%, then make it tile: shift it by half its size and blend the seams with a
  soft cross from a mirrored copy.
- Level it dark and calm (a mean lightness of about 10 out of 100, low contrast), so the card's
  ivory words keep a contrast of at least 7 : 1. Saved as a 1024 × 1024 JPEG.

### 8. Measuring the painting (`overlay.py`, by me)

The painting will not match the default places exactly, so I measure it:

1. I look at `sp_back.jpg` and write the real places into `scene.json`: the pool's outline (24
   points along the water's edge), the moonlight oval, the crack, the beam, the stream's path
   and widths, the Keeper's knee spot on the rim, the floor spots for the altar and the tablet,
   and the places for storms and lanterns (clear of anything painted).
2. `overlay.py` draws those places on the painting (`build-output/review/still-pool-overlay.png`).
3. I fix what sits wrong and draw again, two or three rounds, until every outline sits on the
   painting.

### 9. Checks (`check.py`)

| Check | Pass when |
|---|---|
| Names and sizes | Every manifest file exists with its exact name and canvas size |
| Alpha | Every cutout has alpha; no solid pixel touches the canvas edge (except the columns' bottoms) |
| Gray fringe | The half-clear edge pixels are not gray: their mean is more than ΔE 6 from #808080 |
| The rows | Each row gave exactly three parts, in a believable order (the round lantern is the widest for its height, the tall one the narrowest) |
| The Keeper's frames | Lined up within 3% outside the hands |
| The reading zone | In `sp_back.jpg`, the right third's mean lightness is at most 12, and under 2% of it is brighter than 30 |
| The tile | The seams differ less than the stone's own grain |
| Totals | Files on disk about 30 MB; decoded about 90 MB |

### 10. The preview and the review

- `thumb.jpg` (960 × 540): the background with the Keeper, the altar, the tablet and one of each
  lantern placed, for the Codex chapter and Settings.
- `./build.sh shots` draws the page with the art; `review/` gets before-and-after pictures for
  Will.

### 11. Commit

- The art goes in through Git LFS (`.gitattributes` in `docs/STILL_POOL.md`, section 1.4). LFS
  must be installed where the commit is made: `brew install git-lfs && git lfs install` on the
  Mac.
- One commit for the raw files and one for the finished art and `scene.json`, so a new painting
  can replace the old one cleanly.

## One command

```bash
python3 apple/tools/stillpool/build.py apple/Art/StillPoolSource apple/Art/StillPool
python3 apple/tools/stillpool/build.py apple/Art/StillPoolSource apple/Art/StillPool --only p01_keeper.png
python3 apple/tools/stillpool/overlay.py apple/Art/StillPool apple/build-output/review/still-pool-overlay.png
python3 apple/tools/stillpool/check.py apple/Art/StillPool
```

`build.py` runs steps 1 to 7 and 9 to 10. It never writes into `raw/`. It can run again at any
time; each output is made again from its raw file.

## When something goes wrong

| What you see | Why | Fix |
|---|---|---|
| A thin gray line around a piece | The backdrop was darker or lighter near the piece | Already handled by the backdrop model; if it stays, fix F1 and make the piece again |
| "Found 2 parts, expected 3" | Two items touch | Fix F2 |
| "A solid pixel touches the edge" | The piece was cut off | Fix F3 |
| Pale parts of a piece are missing | They were almost the same gray | The Mac's mask (`cutmasks`); or make the piece again (the value-split sentence) |
| The storms look like flat discs | The cut lost the soft wisps | Use the Mac's mask for storms; or ask for darker wisps |
| The Keeper jumps when the stone drops | Prompt 2 changed the pose | Redo Prompt 2 as an edit with `p01` attached |
| The card's stone shows a seam | Strong veins crossed the seam | Make Prompt 12 again with fainter veins |
| The painting's pool is far from the defaults | Normal | Step 8 measures it; nothing else changes |

## Tools on Will's Mac

| Tool | Used for | There? |
|---|---|---|
| Python 3 with NumPy, Pillow and SciPy | Every step | Yes (NumPy 2.2, Pillow 12.3, SciPy 1.15) |
| ComfyUI with a 4× upscale model | Step 2, when a picture is too small | Yes (through the ComfyUI connection) |
| macOS Vision | Step 3.7, the second opinion | Yes (macOS 14 or later), through a new `cutmasks` job in `build.sh` |
| Git LFS | Step 11 | To check before the first art commit |
