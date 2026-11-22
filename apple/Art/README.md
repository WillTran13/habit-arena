# Art

Layered vector art for the Mac app, written as code so it can be rebuilt and changed.
Each piece is planned in six layers: atmosphere, hidden geometry (a golden-ratio radius
scale and hex angles), the main abstract form, ornament, light, and motion (the app animates
the layers).

| File | What it makes |
|---|---|
| `kit.py` | Geometry, SVG helpers, and the app's colour math (`Magic.of`), so the art matches the UI |
| `metal.py` | Light, metal ramps, bevelled frames, faceted shapes along a spine (feathers, horns, crown points, leaves), gems, beads |
| `sigil.py` | Champion sigils (the Deep Learning one is the first; motifs by icon family) |
| `porcelain.py` | Sculpted porcelain: a face as a height map, lit like glazed ceramic (glaze glints, hollows, rim light, glaze pooling, crackle, marble veins, jade glow, chiselled facets, column flutes) |
| `maskkit.py` | Shared pieces for the masks: curves, metal work, gems, the Ember, half-face seams and expressions (laugh, cry, serene, fierce) |
| `masks.py` | The ten rank masks, each a different shape. Iron to Diamond are half faces (laugh keeps the left, cry the right; the missing half is the tier's abstraction); Master, Grandmaster and Challenger are full faces |
| `ranks.py` | The earlier shield crests (replaced by `masks.py`) |

Render (needs `rsvg-convert` and the Python packages `shapely`, `numpy`, `scipy` and `Pillow`):

```
python3 apple/Art/ranks.py /tmp/ranks                 # writes one SVG per tier
rsvg-convert -w 1024 -h 1024 /tmp/ranks/gold.svg -o gold.png
python3 apple/Art/sigil.py /tmp/sigil.svg base,rotor,front
python3 apple/Art/masks.py /tmp/masks Iron Gold     # one SVG per tier named
```

`sigil.py` can write one layer at a time (`base`, `rotor`, `front`, `mask`): the app stacks them,
turns the rotor slowly, and sweeps light over the `mask`.
