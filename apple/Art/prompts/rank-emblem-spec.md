# Rank emblem spec: one layout for all ten ranks

Goal: every emblem has the same canvas, the same core ring size and position, and the
same safe margin. Then all ten line up and look the same size at any screen size,
from 32 px in the menu bar to full screen.

Guide image: `rank-emblem-layout.png` (2048 x 2048). Attach it to the generator as a
layout or composition reference when the tool allows it.

## The rules

1. **Canvas:** square, 1:1, 2048 x 2048 (or 1024 x 1024).
2. **Background:** one flat solid color, dark navy #0A0F1C, nothing else. No smoke, sparks,
   particles, stars, light rays or glow on the background. The app adds the shine.
3. **Core ring:** a round ring, centered, 58% of the canvas width across (600 px on 1024).
   It is the same size in every rank. This is what makes them match.
4. **Mask:** inside the ring, centered, about 60% of the ring's height. Front view.
5. **Bottom gem:** on the center line, sitting on the bottom of the ring.
6. **Wings, horns, crown:** optional, may grow past the ring, but stay inside the safe
   area: a 6% margin on every side (64 px on 1024). Nothing touches or crosses the edge.
7. **View:** straight front, no tilt, no perspective, symmetric silhouette.
8. **Light:** key light from the upper left, soft rim light. Same in every rank.
9. **Nothing else:** no text, letters, numbers, runes that read as words, frame, border,
   watermark or second object.
10. **Small size:** the silhouette and the mask's eyes must read at 32 px. Each rank
    needs its own silhouette, not only its own color.

## Growth up the ladder (same ring, more parts)

| Rank | Parts outside the ring |
| --- | --- |
| Iron, Bronze | none or short side plates; the ring is the outline |
| Silver, Gold | short wings at the sides |
| Platinum, Emerald | wings plus a small crest on top |
| Diamond, Master | larger wings, a crown or spikes on top |
| Grandmaster, Challenger | the largest wings and crown, glow inside the emblem only |

## Prompt template

Fill in the brackets. Keep the rest word for word in every rank.

```
A game rank emblem, a single object, seen straight from the front, perfectly centered
and symmetrical, on a flat solid dark navy background (#0A0F1C) with nothing else on it.

Layout (follow the attached layout guide exactly): a square 1:1 image. A round [RING
MATERIAL] ring sits in the center; its outer edge spans 58% of the image width. Inside
the ring, centered, is a [MASK DESCRIPTION] mask, about 60% of the ring's height. A
[GEM] gem sits on the center line at the bottom of the ring. [OUTSIDE PARTS: e.g. "Two
short swept wings at the sides" / "No parts outside the ring"]. Every part stays inside
the image with a clear empty margin of at least 6% on all four sides; nothing touches
or crosses the edge.

Style: hand-painted stylized 3D game icon, crisp bevels with bright edge highlights and
dark gaps between layers, key light from the upper left, soft cool rim light, strong
value contrast, bold readable silhouette at small sizes, highly detailed.

Do not include: smoke, sparks, particles, stars, light rays, glow on the background,
text, letters, numbers, frame, border, watermark, a second object, perspective or tilt,
any part cut off by the edge.
```

### Example: Iron

```
[RING MATERIAL] = weathered dark grey stone with rust-brown edges
[MASK DESCRIPTION] = pale white marble with flowing ridges down the cheeks, dark
                     almond eye holes, cracked
[GEM] = small black onyx
[OUTSIDE PARTS] = No parts outside the ring
```

## After generating

Save the files as `ranks/source/<rank>.png` and run `python3 rank_emblems.py OUT_DIR`.
The script cuts each one out and builds the shine. With this layout, every emblem keeps
the same scale.
