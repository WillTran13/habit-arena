# The Still Pool: image prompts (one chat, in order)

> **Redesigned on November 30, 2026 (the statue Ennoia, then called the Iron Saint).** This file still describes the first design (the Well Keeper's stone, storms, the tablet, the altar) in its body. What is built now: SPEC.md section 4x and `apple/STATUS.md`. The tools and the art folders are the same.

**Takeaway:** open one new chat in one image tool. Paste Prompt 0 first: it paints the empty cave,
and it becomes the style reference for everything after it. Then paste Prompts 1 to 13 in order,
in the same chat. Save each picture with its file name. Tell me when the folder is full; I cut,
size and place everything (`docs/STILL_POOL_PIPELINE.md`).

Plan: `docs/STILL_POOL.md`. Revision 2, November 30, 2026.

**Done once (November 30, 2026):** Will made all 15 pictures with these prompts, and the app is
built on them. Keep this file for a new painting later. Three things differ from the table
below: the two backgrounds (0 and 0W) are blended into one `sp_back.jpg`; the third koi and two
of the three stone views are not used; and the places in the app were measured on the painting,
not taken from the sketch (`docs/STILL_POOL_PIPELINE.md`).

---

## Before you start

### Pick one tool for the whole set

| Tool | Use it? | Size | How to paste |
|---|---|---|---|
| **Gemini app, Nano Banana Pro** | **Recommended.** It makes 16:9 and 21:9, up to 4K, and it edits well inside one chat (Prompt 2) | 4K for Prompts 0 and 0W, 2K for the rest, if the app lets you pick; otherwise the largest | The Positive block, then a new line `Avoid:` and the Negative block |
| ChatGPT (images) | Good second choice | Its 16:9 is about 1672 × 941. I upscale it | The same as Gemini |
| Midjourney (web) | Only if you know it well | `--ar 16:9` (or the ratio given), then Upscale | Positive, then ` --no ` and the Negative block. It has no chat memory: add `--sref <link to your Prompt 0 image>` to every follow-up |

Do not switch tools in the middle. A second tool paints a different world.

### The steps

1. Open **one new chat**. Every prompt below goes into this chat, in order.
2. For Prompt 0, **attach** `docs/images/still-pool-guide.png` (a gray sketch with no words,
   drawn by `apple/tools/stillpool/guide.py`). It tells the tool where the pool, the light, the
   steps and the stream go.
   Do **not** attach `still-pool-layout.png`: it has words on it, and the tool would copy them.
3. Paste one prompt as one message: the Positive block, then `Avoid:` and the Negative block.
4. Make 2 to 4 tries of each prompt. Pick the best one with the checks under the prompt.
5. Download the picked image **at full size**. Save it into
   `apple/Art/StillPoolSource/raw/` with the exact name given (for example `p01_keeper.png`).
6. After every 4 follow-ups, or when the style starts to drift, send the **re-anchor message**
   (below) with the Prompt 0 image attached.
7. If the chat breaks or forgets, use the **restart message** (below) in a new chat.
8. When all files are saved, tell me. You don't need to cut, key or resize anything.

### Order and file names

| # | What | Ratio | Save as | Becomes in the app |
|---|---|---|---|---|
| 0 | The empty cave and the still pool (background and style anchor) | 16:9 | `p00_back.png` | `sp_back.jpg` |
| 0W | Optional: the same cave, wider (ultrawide screens) | 21:9 | `p00w_back_wide.png` | `sp_back_wide.jpg` |
| 1 | The Well Keeper, holding the stone | 2:3 | `p01_keeper.png` | `sp_keeper.png` |
| 2 | The Well Keeper, hands empty (an edit of 1) | 2:3 | `p02_keeper_open.png` | `sp_keeper_open.png` |
| 3 | Front column, for the left edge | 9:16 | `p03_column_left.png` | `sp_column_left.png` |
| 4 | Front column stump, for the right edge | 9:16 | `p04_column_right.png` | `sp_column_right.png` |
| 5 | Three rising lanterns | 16:9 | `p05_lanterns.png` | `sp_lantern_round.png`, `sp_lantern_tall.png`, `sp_lantern_small.png` |
| 6 | Three river lanterns | 16:9 | `p06_river.png` | `sp_river_lotus.png`, `sp_river_boat.png`, `sp_idea_lantern.png` |
| 7 | Three underwater storms | 16:9 | `p07_storms.png` | `sp_storm_forming.png`, `sp_storm_full.png`, `sp_storm_breaking.png` |
| 8 | Three koi shadows | 16:9 | `p08_koi.png` | `sp_koi_straight.png`, `sp_koi_left.png`, `sp_koi_right.png` |
| 9 | Three views of the white stone | 16:9 | `p09_stones.png` | `sp_stone.png` |
| 10 | The altar of Big Ideas | 1:1 | `p10_altar.png` | `sp_altar.png` |
| 11 | The Count tablet | 2:3 | `p11_tablet.png` | `sp_tablet.png` |
| 12 | The card's stone (a material swatch) | 1:1 | `p12_card_stone.png` | `sp_card_stone.jpg` |
| 13 | The card's gold corner | 1:1 | `p13_card_corner.png` | `sp_card_corner.png` |

**Why this order:** the Keeper is the hardest and most important piece, so she comes first,
while the style anchor is fresh. Small pieces come last.

---

## The fixed parts

These sentences are part of the prompts below already. They are listed here so you know why they
are there, and so a fix message can use the same words.

| Part | Exact words | Where |
|---|---|---|
| **Reference sentence** (your Rule 2) | Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate … | The first words of every follow-up |
| **Isolation sentence** (Rule 3.1) | centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background. | Every cutout |
| **Row sentence** (Rule 3.3) | arranged in a clean horizontal row with wide empty solid mid-gray (#808080) space between each item, zero overlapping parts. | Every sheet of three |
| **Clean edges** (Rule 3.2) | No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later. | Every cutout |
| **Value split** (added) | Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray. | Every cutout. It keeps the cutout tool from eating into the subject |
| **Negative list** (Rule 3.5) | text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects | Every prompt, word for word |

**The palette, with numbers:** deep navy `#0E1A2E`, ink-black `#05070B`, antique gold `#B08A3E`,
pale silver-blue moonlight `#C9D8EE`. The cutout background is mid-gray `#808080`.

**The names in the style:** your brief names League of Legends and Dune, so the prompts do too.
They describe a look. Every character and object here must be original: if a try shows a known
champion, a known creature, a symbol or a logo, throw it away and try again.

---

## Prompt 0: the empty cave (background and style anchor)

**Purpose:** the app's background (`sp_back.jpg`) and the style every later prompt copies.
**Ratio:** 16:9 widescreen, the largest size (4K if you can pick it).
**Attach:** `docs/images/still-pool-guide.png`.

Positive:
```text
This first image is both the background and the style reference for every image that follows in this chat, so set the style clearly.
Style: League of Legends splash-art concept painting with painterly brushwork: confident visible strokes, soft lost edges in the shadows, crisp painted highlights on edges, rich layered depth.
The architecture has the sacred, monumental scale of Dune: vast, simple, heavy carved stone forms, tall broken columns, ancient and silent.
Mood: calm, quiet and epic, like entering an ancient sanctuary to seek guidance. An original design.
Image: a full-bleed 16:9 widescreen painting of a hidden subterranean cave at night.
A perfectly still black pool lies in the lower center-left of the cave floor like a dark mirror, framed by a low carved stone rim with faint antique gold inlay.
One narrow shaft of pale silver-blue moonlight falls from a jagged crack in the ceiling at the top center and lights a soft oval on the center of the water.
Ancient carved stone steps come down from the upper left to the pool's near-left rim.
Broken monumental columns with faint gold inlay stand on the far side of the pool; one has fallen.
A narrow underground stream leaves the pool's near-right edge and flows toward the bottom edge of the picture, just right of center.
The water is perfectly still, with no ripples.
Leave these places clear and empty, because figures and objects will be added later: the flat stone ledge at the pool's near-left rim, the bank on the left side of the stream, and the floor in the lower-left corner.
The right third of the picture is a plain, very dark cave wall in deep shadow: almost no detail, no light sources, nothing to look at, so that text can be placed over it later.
Camera: a wide establishing shot from a slightly elevated three-quarter view, as if standing halfway down the steps and looking down and across the pool. Natural perspective, no fisheye, level horizon.
Lighting: the only key light is the top-center moonbeam, pale silver-blue (#C9D8EE). It rims the top edges of the stone with cold light and makes the bright oval on the water.
Everything else falls into deep navy (#0E1A2E) and ink-black (#05070B) shadow. Antique gold (#B08A3E) appears only as thin, worn inlay lines in the stone that catch a little moonlight. No warm light sources, no torches, no candles.
Palette: deep navy, ink-black, antique gold inlay and pale silver-blue moonlight only. Low saturation; strong contrast between the moonlit center and the dark edges.
Keep the scene empty: no people, no creatures, no lanterns, no fish, no floating particles, no mist on the water.
The attached gray sketch is only a guide for where the pool, the light, the steps and the stream go: match its layout, not its flat shapes or its gray color.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p00_back.png`

**Check before you go on**
- 16:9. The pool sits lower center-left. The beam comes from the top center.
- The right third is dark and plain: no columns, no light, nothing bright.
- The near-left rim, the stream's left bank and the lower-left floor are empty.
- No people, lanterns, fish, mist, text or symbols. The water is still.
- It looks painted (visible strokes), not like a smooth 3D render or a photo.

**If it goes wrong**
- The cave has no ground (the negative list has "floor" in it): send fix **F7**.
- The right side is too busy or too bright: send fix **F5**.
- It copies the gray sketch's flat shapes: send "Paint it fully as a detailed painting; the sketch was only a layout guide."

**A note on the negative list here.** The list is the same for every prompt, as your brief asks.
In this prompt, "floor, ground plane, cast shadow, fog, mist, outer glow" keep out a flat empty
ground, painted mist and painted glow (the app adds mist and glow). The positive asks for the
steps and the stone rim by name, so the cave keeps its stone. If a try still loses its floor,
fix F7 brings it back without changing the list.

---

## Prompt 0W (optional): the same cave, wider

**Purpose:** a 21:9 background for ultrawide screens. Without it, the app fades the sides to
black and lets the front columns cover the edges, which also looks fine.
**Ratio:** 21:9 (Gemini). ChatGPT may not make 21:9: then skip this one.
**Attach:** your Prompt 0 image.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate a 21:9 ultrawide version of that same image.
Keep the whole first image unchanged in the middle, and paint more of the same cave on the left and on the right.
On the left: more of the steps and the dark cave wall. On the right: more of the same plain, very dark cave wall in deep shadow, with almost no detail.
Do not move, add or change anything that is already in the first image.
Keep the scene empty: no people, no creatures, no lanterns, no fish, no mist.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p00w_back_wide.png`

**Check:** the middle matches Prompt 0 (I measure this with a script); the new sides hold nothing
that draws the eye; the right side is dark. Midjourney: use Pan left and Pan right on your
Prompt 0 image instead.

---

## Prompt 1: the Well Keeper, holding the stone

**Purpose:** the character you click to drop the stone (`sp_keeper.png`).
**Ratio:** portrait 2:3.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate the Well Keeper, the guardian of this sanctuary, as one separate cutout piece.
An original character: a calm, cloaked woman kneeling on one knee at the water's edge, her body turned to the right in a three-quarter view from behind-left, so we see her left shoulder, her back and the side of her hood. She leans slightly forward.
Both arms reach forward at chest height, and her cupped hands, partly covered by long sleeves, hold one smooth white oval stone, ready to let it fall.
A deep navy hooded cloak with worn antique gold embroidery along the hem and the edge of the hood, layered dark robes, a thin gold chain at one wrist.
Her face is mostly hidden in the shadow of the hood; only a hint of a serene profile shows.
The top-center pale silver-blue moonlight rims her hood, her shoulders and the top of the stone; the stone is the brightest point.
Show the whole figure from the top of the hood to the knees and feet, with nothing cut off. Portrait 2:3.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p01_keeper.png`

**Check before you go on**
- The whole figure shows: hood, hands, knees and feet. Nothing touches the picture's edge.
- She faces right. The stone is in her hands and is the brightest point.
- Hands look right: count the fingers you can see.
- The background is one flat gray: no floor line, no shadow under her, no glow around her.
- She is clearly darker than the gray (the cloak) and the stone is clearly lighter.

**If it goes wrong:** a gray floor or shadow under her: fix **F1**. Cut off: fix **F3**. Bad
hands: send "Keep everything, and redraw only her hands: two hands, five fingers each, mostly
covered by the sleeves."

---

## Prompt 2: the Well Keeper, hands empty (an edit of Prompt 1)

**Purpose:** the frame after she lets the stone go (`sp_keeper_open.png`). The app fades from
Prompt 1 to this one as the stone falls, so the two must line up.
**Ratio:** the same as Prompt 1. Send it right after Prompt 1. If the tool redraws the whole
figure, attach `p01_keeper.png` and start the message with "Edit this image:".

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate an edit of the Well Keeper image you just made.
Keep the same figure, the same pose, the same cloak, the same light, the same size and the same framing, exactly.
Change only her hands: they are now empty, open and slightly lowered, palms down, as if she has just let the stone fall into the water. There is no stone anywhere.
Nothing else changes.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p02_keeper_open.png`

**Check:** flip between Prompt 1 and this one. Only the hands may change. A small shift is fine
(my script lines them up); a new pose or a new cloak is not.

---

## Prompt 3: the front column, for the left edge

**Purpose:** a near piece at the window's left edge (`sp_column_left.png`). It moves the most
when you move the pointer, which gives the scene its depth.
**Ratio:** tall portrait 9:16.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate one foreground broken monumental column, a separate cutout piece that will frame the left edge of the scene, much nearer to the camera than the pool.
A very tall fluted column of dark navy-black stone, broken off in a jagged edge near the top, standing on a heavy square base with two worn steps; a few fallen stone pieces lie against the base.
Thin, worn antique gold inlay bands circle the column.
Cold pale silver-blue moonlight rims only its right edge, the side that faces the pool; the rest is in deep shadow.
Seen from the same camera height, close up, so it looks large and heavy. Tall portrait 9:16.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p03_column_left.png`

**Check:** the whole column shows, top break to base; it is much darker than the gray; light
only on its right edge.

---

## Prompt 4: the front stump, for the right edge

**Purpose:** a low, dark piece at the window's right edge (`sp_column_right.png`). It sits behind
the reading card, so it must stay simple and dark.
**Ratio:** tall portrait 9:16 (the stump fills the lower half; empty gray above it is fine).

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate a second foreground piece for the right edge of the scene: a short, heavy broken column stump of dark navy-black stone, about as tall as it is wide, with one fallen column drum leaning against it.
It is almost all in deep shadow: only a thin cold moonlit edge on its left side and one thin, worn antique gold inlay band.
Simple shapes and very little detail, because text will sit in front of it.
Seen from the same camera height, close up. Tall portrait 9:16, the stump in the lower half.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p04_column_right.png`

**Check:** dark and simple; the light is on its left edge only.

---

## Prompt 5: three rising lanterns

**Purpose:** the golden lanterns that rise from the water with the good news. Each shape has a
meaning in the app: **round** = the week's summary, **tall** = a peak focus window,
**small** = a strength to keep.
**Ratio:** 16:9.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate three floating golden paper lanterns, the lanterns that rise from the pool, each a separate piece and each a different shape.
First, a large round lantern. Second, a tall slender lantern. Third, a small squat lantern.
Each has warm gold paper glowing softly from a candle inside, thin dark wooden ribs, an antique gold metal cap and base, and a short loop of cord on top.
The warm glow stays inside the paper; the outside edges stay crisp. The top-center moonlight adds a thin cold rim on their tops.
Seen from the same camera angle, a little from below, as if they float at eye level. Wide 16:9.
Arranged in a clean horizontal row with wide empty solid mid-gray (#808080) space between each item, zero overlapping parts.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p05_lanterns.png`

**Check:** three lanterns, left to right in the order asked; wide gray gaps; no halo around them;
no writing on the paper.

---

## Prompt 6: three river lanterns

**Purpose:** what floats on the stream. **Lotus** = a next step from the Keeper's reading.
**Paper boat** = a step of a Big Idea. **Boat lantern** = the Big Idea itself, moored at the
altar; the app lights it more as its quests get done.
**Ratio:** 16:9.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate three small floating lanterns for the underground stream, each a separate piece.
First, a lotus lantern of folded pale gold paper petals with a short lit candle in its center.
Second, a small folded paper boat carrying a tiny rolled scroll tied with gold cord and a short lit candle.
Third, a larger lantern on a small wooden boat with a curved prow: a tall paper lantern of deep gold paper, unlit, with an antique gold cap.
Seen from the same slightly elevated camera angle, as if they float on the stream, but show nothing under them: no water and no reflection.
The candle flames are small and stay inside the silhouette. Wide 16:9.
Arranged in a clean horizontal row with wide empty solid mid-gray (#808080) space between each item, zero overlapping parts.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p06_river.png`

**Check:** three pieces in this order; nothing under them; the third lantern is unlit.

---

## Prompt 7: three underwater storms

**Purpose:** the storms that turn under the water for what gets in the way. **Forming** = a
pattern to watch. **Full** = a problem. **Breaking** = a problem you are acting on (its fix is a
quest now).
**Ratio:** 16:9. These are seen from directly above on purpose: the app tilts them into the
pool's perspective and turns them slowly.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate three small dark storm clouds that turn slowly under the surface of the black pool, each a separate piece.
Unlike the other pieces, these are seen from directly above, top-down, because the app tilts them into the pool's perspective.
Each is a slow inward spiral of smoky ink-blue, charcoal and deep navy cloud, with a faint cold blue light deep in its core.
First, a storm that is forming: small and loose, thin wisps beginning to turn.
Second, a full storm: dense, dark, tightly coiled and layered.
Third, a storm breaking apart: the spiral loosening into scattered, torn wisps.
No lightning; the app adds it. Wide 16:9.
Arranged in a clean horizontal row with wide empty solid mid-gray (#808080) space between each item, zero overlapping parts.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p07_storms.png`

**Check:** three round spirals seen from above; they don't touch; no lightning; the wisps are
darker than the gray (pale wisps would vanish when cut).

---

## Prompt 8: three koi shadows

**Purpose:** the fish that swim under the water (`sp_koi_*.png`). The app blurs and dims them,
and switches between the three shapes as a fish turns.
**Ratio:** 16:9, seen from directly above.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate three koi fish as dark shadows seen from directly above, top-down, the way koi look deep under black water, each a separate piece.
First, swimming straight. Second, its body curving to the left. Third, its body curving to the right. All three point their heads to the right.
Painted in deep ink-blue and charcoal with faint hints of pale antique gold on the fins and long flowing tails; soft inner shading but clear painterly outlines. Wide 16:9.
Arranged in a clean horizontal row with wide empty solid mid-gray (#808080) space between each item, zero overlapping parts.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p08_koi.png`

**Check:** three fish, heads to the right, the bends in this order, fins whole.

---

## Prompt 9: three views of the white stone

**Purpose:** the stone that falls from her hands (`sp_stone.png`; I pick the best view).
**Ratio:** 16:9.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate three views of the same smooth white oval river stone, each a separate piece: lying flat, tilted, and seen from its edge.
Softly polished, pale and cool, with a thin pale silver-blue moonlight highlight on its top edge. Its shadow side stays a light blue-white, never as dark as the gray background. Wide 16:9.
Arranged in a clean horizontal row with wide empty solid mid-gray (#808080) space between each item, zero overlapping parts.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p09_stones.png`

---

## Prompt 10: the altar of Big Ideas

**Purpose:** where you write a new Big Idea and keep it (`sp_altar.png`).
**Ratio:** square 1:1.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate the altar of Big Ideas as one separate cutout piece: a low, wide ancient stone altar where long-term goals are kept.
A carved block of dark navy-black stone with two worn steps at its foot, thin antique gold inlay along its edges, three sealed blank paper scrolls tied with gold cord lying on top, and a small shallow stone basin at one end. Moss in the carvings. No writing anywhere.
Seen from the same slightly elevated three-quarter camera angle; the top-center moonlight catches its top edges and the scrolls. Square 1:1.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p10_altar.png`

**Check:** low and wide; the scrolls are blank; the steps sit on nothing (no floor plane).

---

## Prompt 11: the Count tablet

**Purpose:** the stele that shows what the app counted (`sp_tablet.png`).
**Ratio:** portrait 2:3.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate the Count tablet as one separate cutout piece: an upright carved stone stele with a rounded top, dark navy-black stone with fine antique gold inlay.
Its face holds neat rows of short carved tally grooves and small round marks, like a ledger of counted days, but nothing that reads as letters, numbers or words. A small carved open eye at the top. Cracks, chips and age.
Seen nearly front-on from the same camera height; the top-center moonlight on its top edge. Portrait 2:3.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p11_tablet.png`

**Check:** no marks that look like letters or Roman numerals; the eye is small.

---

## Prompt 12: the card's stone (a material swatch)

**Purpose:** the surface of the reading card (`sp_card_stone.jpg`). This one is a material, not
an object, so it fills the whole picture instead of sitting on gray. I make it tile.
**Ratio:** square 1:1.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate a square material swatch of the same dark navy-black stone used in the sanctuary, for the background of a reading card.
Unlike the other pieces, this one fills the whole picture edge to edge.
A smooth, polished stone slab seen straight on, with a faint fine grain and two or three hair-thin antique gold veins.
Even, soft light with no bright spots and no vignette; low contrast, so that light text can sit on it.
No objects, no carving, no edges, no perspective. Square 1:1.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p12_card_stone.png`

**Check:** dark, even, calm; the veins are thin; no bright corner.

---

## Prompt 13: the card's gold corner

**Purpose:** the gold corner of the reading card (`sp_card_corner.png`). The app turns it for
the other three corners and draws the thin gold lines between them.
**Ratio:** square 1:1.

Positive:
```text
Using the exact same League of Legends and Dune painterly art style, color palette, camera angle, and top-center pale silver-blue moonbeam lighting established in the first prompt and reference image, generate one ornamental corner piece for that reading card, as a separate cutout piece: an L-shaped antique gold inlay ornament with stepped Art Deco lines and a small crescent moon at the corner point, worn and finely scratched, lit by the top-center moonlight.
Flat front view. The two arms of the L point right and down: this is the top-left corner. Square 1:1.
Centered in frame, full object visible, wide empty margins around all sides, isolated on a flat, unlit, solid mid-gray (#808080) background.
No ground plane, no water surface, no cast floor shadow, no fog, no smoke and no outer light bloom. Every piece has a crisp painterly silhouette edge; the app adds ripples, mist and glow later.
Every part of the subject is clearly darker or lighter than the gray background; no part of the subject is the same mid-gray.
```

Negative:
```text
text, letters, runes that read as words, watermark, logo, signature, user interface, frame, border, modern objects, photograph, plastic 3d render, cartoon, anime, neon colours, blurry, low detail, deformed hands, extra fingers, cropped head, cast shadow, ground plane, floor, fog, mist, outer glow, overlapping objects
```

**Save as:** `raw/p13_card_corner.png`

**Check:** one L shape, arms to the right and down; the gold is brighter than the gray.

---

## Messages for when things go wrong

Send one of these as its own message, then ask for the piece again if needed.

**Re-anchor** (after every 4 follow-ups, with the Prompt 0 image attached):
```text
Before the next piece, look again at the first image, attached here. Keep its exact painterly style, colors, camera and top-center pale silver-blue moonlight for everything that follows.
```

**Restart** (in a new chat, with the Prompt 0 image attached; add `p01_keeper.png` if you are on Prompt 2):
```text
This attached image is the style reference for a series of separate game art pieces. Its style: League of Legends splash-art concept painting with painterly brushwork, Dune-like sacred monumental stone architecture, a palette of deep navy, ink-black, antique gold inlay and pale silver-blue moonlight, and a single top-center moonbeam. I will now ask for separate cutout pieces in exactly this style.
```

| Fix | When | Message |
|---|---|---|
| **F1** | Floor, shadow or gradient in the gray | Keep the object exactly the same, but the background must be one flat, even mid-gray (#808080): no gradient, no vignette, no floor, no shadow. |
| **F2** | Items touch or overlap | Keep the same items, but move them further apart: wide empty gray between them, and none may touch. |
| **F3** | Something is cut off | Show the whole object, with wide empty gray margins on all sides. |
| **F4** | Text, letters or symbols appear | Remove all text, letters, numbers and symbols. Keep everything else. |
| **F5** | Too bright, too colorful or too busy | Make it darker and lower in saturation. Keep the gold thin and worn, and the right third of the cave plain and dark. |
| **F6** | Light from the wrong side | The light must come only from the top center: pale silver-blue moonlight from above. |
| **F7** | The cave has no ground (Prompt 0) | Keep everything, but the cave floor, the steps and the pool's stone rim must be clearly visible as carved stone, lit only on their top edges by the moonlight. |
| **F8** | A glow or halo around a cutout | No glow outside the object: its edges must be crisp against the flat gray. |
| **F9** | A new style creeps in | Same style as the first image: painterly brushwork, not a smooth 3D render, not a photo, not a cartoon. |

---

## Before you send me the folder

- [ ] 14 files (15 with 0W) in `apple/Art/StillPoolSource/raw/`, named exactly as above.
- [ ] Each is the full-size download, not a screenshot.
- [ ] Prompt 0 has a dark, plain right third.
- [ ] Prompts 1 and 2 line up when you flip between them.
- [ ] No picture has text, letters, logos or known characters.

Then tell me. I run the pipeline: cut the pieces off the gray, split the rows, size them,
line up the Keeper's two frames, measure where the pool and the stream really are in your
painting, and show you the scene in the app.
