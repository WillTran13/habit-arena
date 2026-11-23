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
| `iron.py` | Earlier Iron experiment in Blender (cracked plates on the real face); replaced by the two below |
| `iron_design.py` | The Iron mask as line art on the foundation face: the ControlNet guide and the cut-out shape |
| `iron_finish.py` | From a ComfyUI render to the emblem: cut out on the design's outline, eye holes opened, fit check |
| `rank_emblems.py` | The rank emblems in use. Takes Will's ten paintings (`ranks/source/`, made to `prompts/rank-emblem-spec.md`), removes the flat navy background by colour, keeps gem glows as light, and lines every emblem up on its core ring (same ring size and centre, 56% of the canvas). Writes `ranks/<rank>.png` (1024, transparent), the Mac app's pictures (`HabitArena/Resources/Assets.xcassets/Rank*`: emblem, small emblem, gloss map, glow map), the glint table (`HabitArena/Art/RankEmblemData.swift`) and the shine loop videos. The app draws them in `Crest` (`HabitArena/Art/GameArt.swift`) |
| `iron_icon.py` | Iron as a rank icon: a circle with a crest, wings, guards and bottom points fixed around it, and an abstract visor; draws the ControlNet guides (line art and depth) and finishes the render. Rules: `prompts/mask-design-language.md` |
| `porcelain.py` | Sculpted surfaces: a height map lit like glazed ceramic or polished metal (a studio seen in reflections, glaze glints, hollows, rim light, glaze pooling, crackle, marble veins, jade glow, facets, flutes), with materials laid into each other (gold in cracks) |
| `motion.py` | Stills and motion: vector layers drawn once, sculpted layers relit every frame (the key light drifts, a sheen sweeps across), pulsing glows, turning rays, twinkling glints; MP4 loops through ffmpeg |
| `maskkit.py` | Shared pieces for the masks: curves, metal work, gems, the Ember, face features |
| `masks.py` | The ten rank masks, each a different abstract idea, simpler at Iron and far more intricate by Challenger: Monolith, Pillars, Stillwater, Kintsugi, Owl, Oracle, Facet, Cathedral, Grim, Sovereign |
| `ranks.py` | The earlier shield crests (replaced by `masks.py`) |
| `logo.py` | The app's logo (November 23, 2026): a four-point star in a ring broken at the compass points, drawn as exact geometry in two levels of detail. Writes the Mac icon (`AppIcon.svg` and the AppIcon set, 16 to 1024 px), the iPhone icon, the iPhone's `AppLogo` picture, `docs/images/logo.png`, GitHub's social preview card, and the one-color marks in `logo/`. The menu bar (`MenuBarIcon.drawCrest`) and the sidebar (`LogoMark`) draw it in code with the same numbers |

Render (needs `rsvg-convert` and the Python packages `shapely`, `numpy`, `scipy` and `Pillow`):

```
python3 apple/Art/ranks.py /tmp/ranks                 # writes one SVG per tier
rsvg-convert -w 1024 -h 1024 /tmp/ranks/gold.svg -o gold.png
python3 apple/Art/sigil.py /tmp/sigil.svg base,rotor,front
python3 apple/Art/masks.py /tmp/masks Iron Gold     # a PNG still per tier named
python3 apple/Art/masks.py /tmp/masks --movie       # stills and MP4 loops for all ten (needs ffmpeg)
python3 apple/Art/head.py /tmp/head 1024           # the foundation head (needs bpy, shapely, triangle)
python3 apple/Art/logo.py                         # every logo file, in place (needs rsvg-convert)
```

`sigil.py` can write one layer at a time (`base`, `rotor`, `front`, `mask`): the app stacks them,
turns the rotor slowly, and sweeps light over the `mask`.

## AI tools

Two MCP tools help with the art. Neither replaces the 3D: Blender stays the source of
the shape, the light and the animation.

| Tool | Runs on | Use it for | Limits |
|---|---|---|---|
| Hugging Face MCP (`hf-mcp-server` in `/.mcp.json`; sign in on first use) | Hugging Face's servers | Fast concept images to choose a direction (Z-Image Turbo and Qwen-Image, both Apache 2.0); finding models; background removal | Free account: limited GPU time per day. Images go in as base64 text, so it is not practical for editing our renders. |
| ComfyUI MCP (set up in the Claude app on the Mac) | The Mac (Apple GPU, 32 GB) | Finishing Blender renders: ControlNet keeps the exact shape (depth or edges taken from the render) while a diffusion model paints richer surface detail; img2img; upscaling | No models installed yet. Needs about 10 GB: an SDXL checkpoint (for example Juggernaut XL v9, CreativeML OpenRAIL-M), ControlNet Union SDXL (xinsir, Apache 2.0) and a 4x upscaler. |

The foundation: `reference/foundation-face.png` (approved; prompt in
`prompts/foundation-face.md`). Every mask is designed on this face.

The rule for the final art: the emblem is the mask alone. Once a mask is made, the
foundation face comes out, and nothing of it may show. So a mask has to stand on its
own: its eye holes and cracks show darkness, never eyes or skin, and its edges show
the thickness of the shell.

Pipeline:
1. Concepts from Hugging Face; pick one.
2. Build it in 3D (`forge.py`, `head.py`, the mask files): stills and the light-sweep loop.
3. Finish the stills in ComfyUI (ControlNet plus a light img2img pass), then upscale.
4. Keep animation in Blender: AI frames change from frame to frame and flicker.

Rules: prompts never name existing characters, games or brands; check each result for
likeness to existing work; note the model and its license for anything that ships.

