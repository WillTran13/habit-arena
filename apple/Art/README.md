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
| `forge.py` | 3D in Blender: plates (an outline lifted by a height function, given thickness, bevelled), lights, materials (clay, iron, stone, bronze, onyx), Cycles rendering, bloom |
| `face.py` | A real human face (MediaPipe's canonical face model, `data/`) as a smooth height map |
| `head.py` | The foundation head for the masks: slim face, high cheekbones, hollow cheeks, hard jaw, full-head dome |
| `iron.py` | Earlier Iron experiment (cracked plates on the real face); Iron is being rebuilt on `head.py` |
| `porcelain.py` | Sculpted surfaces: a height map lit like glazed ceramic or polished metal (a studio seen in reflections, glaze glints, hollows, rim light, glaze pooling, crackle, marble veins, jade glow, facets, flutes), with materials laid into each other (gold in cracks) |
| `motion.py` | Stills and motion: vector layers drawn once, sculpted layers relit every frame (the key light drifts, a sheen sweeps across), pulsing glows, turning rays, twinkling glints; MP4 loops through ffmpeg |
| `maskkit.py` | Shared pieces for the masks: curves, metal work, gems, the Ember, face features |
| `masks.py` | The ten rank masks, each a different abstract idea, simpler at Iron and far more intricate by Challenger: Monolith, Pillars, Stillwater, Kintsugi, Owl, Oracle, Facet, Cathedral, Grim, Sovereign |
| `ranks.py` | The earlier shield crests (replaced by `masks.py`) |

Render (needs `rsvg-convert` and the Python packages `shapely`, `numpy`, `scipy` and `Pillow`):

```
python3 apple/Art/ranks.py /tmp/ranks                 # writes one SVG per tier
rsvg-convert -w 1024 -h 1024 /tmp/ranks/gold.svg -o gold.png
python3 apple/Art/sigil.py /tmp/sigil.svg base,rotor,front
python3 apple/Art/masks.py /tmp/masks Iron Gold     # a PNG still per tier named
python3 apple/Art/masks.py /tmp/masks --movie       # stills and MP4 loops for all ten (needs ffmpeg)
python3 apple/Art/head.py /tmp/head 1024           # the foundation head (needs bpy, shapely, triangle)
```

`sigil.py` can write one layer at a time (`base`, `rotor`, `front`, `mask`): the app stacks them,
turns the rotor slowly, and sweeps light over the `mask`.
