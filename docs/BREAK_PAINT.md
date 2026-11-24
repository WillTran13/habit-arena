# Painted break scenes (break-scenes-v2)

Built on November 24, 2026, at Will's request: his painted art for the ten break themes, cut into
layers and moved in the app. The drawn scenes (`BreakScenes.swift`) stay as the fallback: a theme
whose art is missing from the app shows its drawn scene.

## Where things are

| What | Where |
|---|---|
| Source art (ComfyUI plates and sprite sheets, as Will made them) | `apple/Art/BreakPaintSource/` (Git LFS) |
| App art: plates, front layers, sprites | `apple/Art/BreakPaint/<theme>/` (Git LFS), copied into the app as `BreakPaint/` |
| The renderer | `apple/HabitArena/Overlays/PaintedScenes.swift` |
| The distortions (sway, jellyfish, swim, aurora folds, water) | `apple/HabitArena/Overlays/PaintShaders.metal` |
| Tools that make the app art | `apple/tools/breakpaint/` |

Git LFS: on the Mac, run `brew install git-lfs && git lfs install` once. Without it, git shows the
art as changed (it compares the files with their LFS pointers); the app still builds.

## How a scene is made

1. **Plates and sprites** (`build_assets.py <sources> <out>`): plates are resized to 2624 x 1632.
   Sprite sheets on a green or magenta screen are keyed (`key.py`): alpha from how far a pixel is
   from the screen colour, the screen's colour unmixed from the edges, edges pulled in 1 to 2 pixels
   and filled from the nearest solid pixel (no green or pink fringe). Light art on black (aurora,
   jellyfish, flames, glows, fog, moon) gets alpha from its brightness. Sheets are cut into sprites
   by connected parts.
2. **Front layers** (`fronts.py <BreakScenes> <BreakPaint>`): what stands in front of the moving
   art (the aurora's trees and land, the deep's near rocks, the koi pond's pads and rocks, the
   petals' hedges, the dunes). The masks come from the layer cuts of the first painted references
   (`apple/Art/BreakScenes/<theme>/cut`), which line up with the new plates.
3. **Motion** (`PaintedScenes.swift`): each scene draws its layers back to front in a Canvas, 30
   frames a second. Coordinates are pixels of the 2624 x 1632 painting; the painting fills the
   screen and a wider or taller screen crops its edges.

## What moves

| Theme | Motion |
|---|---|
| Petals | Four trees sway; the branch rocks from its root; petals turn, flip and fall at two depths. The wind is the one the chimes ring with (`PetalWind`). |
| Shore | A wave slides up the sand every 10 seconds, the one the sound breaks with; the two paintings ease into each other with it; clouds drift; the sun's path glitters. |
| Rain | The city's lights breathe; rain falls beyond the glass; beads gather and dry, drops run, more of both as the shower grows (`RainShower`). |
| Aurora | Two curtains fold and drift and brighten in turn, behind the trees; their reflection ripples on the lake; stars twinkle. |
| Fireflies | Fireflies wander and blink, some close and out of focus; mist drifts; the near grass sways; the moon's halo breathes. |
| Deep | Light rays breathe; three jellyfish pulse (the bell squeezes, the arms trail a wave) and drift; kelp sways behind the rocks; bubbles rise with the sound (`DeepBubbles`); specks sink. |
| Dunes | The moon's glow breathes; stars twinkle; veils and streaks of sand blow over the dunes. |
| Koi | Three koi swim slow figure-eights, their bodies waving head to tail, the small one deeper; shadows on the floor; the floor shimmers through the water; rings spread; the pads float above. |
| Hearth | The firelight flickers; four painted flames melt into each other and lick upward; embers climb; logs pop with the sound (`FirePops`). |
| Snow | Clouds drift; smoke climbs from the chimney; the window glows; snow falls at two depths; the pines sway and shed snow with the sound (`BranchSnow`). |

The rules of `docs/BREAK_RESEARCH.md` hold: slow motion, soft edges, no flashes. Every loop fades
in and out, so nothing pops.

## How to check it

- `./build.sh breakshots`: each scene at three moments, a portrait screen, and a PASS line per theme
  that its painted art is in the app.
- `./build.sh breakframes`: 6 seconds of each scene at 24 frames a second, small, in
  `build-output/breakframes/`. `ffmpeg -framerate 24 -i frames-deep-%03d.png deep.mp4` makes a
  video. November 24: the change from frame to frame stays within 1.2 to 2.9 times its mean in
  every scene (no jumps, no flashes).
