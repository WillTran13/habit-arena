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
| `ranks.py` | The ten rank emblems, Iron to Challenger |

Render (needs `rsvg-convert` and the Python package `shapely`):

```
python3 apple/Art/ranks.py /tmp/ranks                 # writes one SVG per tier
rsvg-convert -w 1024 -h 1024 /tmp/ranks/gold.svg -o gold.png
python3 apple/Art/sigil.py /tmp/sigil.svg base,rotor,front
```

`sigil.py` can write one layer at a time (`base`, `rotor`, `front`, `mask`): the app stacks them,
turns the rotor slowly, and sweeps light over the `mask`.
