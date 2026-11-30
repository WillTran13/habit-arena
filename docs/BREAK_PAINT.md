# Painted break scenes (break-scenes-v2)

Built on November 24, 2026, at Will's request: his painted art for the ten break themes, cut into
layers and moved in the app. The drawn scenes (`BreakScenes.swift`) stay as the fallback: a theme
whose art is missing from the app shows its drawn scene.

## Where things are

| What | Where |
|---|---|
| Source art (ComfyUI plates and sprite sheets, as Will made them) | `apple/Art/BreakPaintSource/` (Git LFS) |
| Masks the front and light layers are cut with (from the first references' layer cuts, grey) | `apple/Art/BreakPaintSource/masks/<theme>/` (Git LFS) |
| App art: plates, front layers, sprites | `apple/Art/BreakPaint/<theme>/` (Git LFS), copied into the app as `BreakPaint/` |
| The renderer | `apple/HabitArena/Overlays/PaintedScenes.swift` |
| The distortions (sway, jellyfish, swim, aurora folds, water) | `apple/HabitArena/Overlays/PaintShaders.metal` |
| Tools that make the app art | `apple/tools/breakpaint/` (`build_assets.py`, `fronts.py`, `lights.py`, `place.py`, `thumbs.py`) |

Git LFS: on the Mac, run `brew install git-lfs && git lfs install` once. Without it, git shows the
art as changed (it compares the files with their LFS pointers); the app still builds.

## How a scene is made

1. **Plates and sprites** (`build_assets.py <sources> <out>`): plates are resized to 2624 x 1632.
   Sprite sheets on a green or magenta screen are keyed (`key.py`): alpha from how far a pixel is
   from the screen colour, the screen's colour unmixed from the edges, edges pulled in 1 to 2 pixels
   and filled from the nearest solid pixel (no green or pink fringe). Light art on black (aurora,
   jellyfish, flames, glows, fog, moon) gets alpha from its brightness. Sheets are cut into sprites
   by connected parts.
2. **Front layers** (`fronts.py <BreakPaintSource> <BreakPaint>`): what stands in front of the
   moving art (the aurora's trees and land, the deep's near rocks, the koi pond's pads and rocks,
   the petals' hedges and bushes, the dunes). The masks (`BreakPaintSource/masks/`) are the alpha
   of the first painted references' layer cuts, which line up with the new plates. Where the new
   painting differs, `fronts.py` mends them, each mend with its reason: shapes over open water or
   the pond floor taken out (an old weed and three pieces in the deep, three shapes over the koi
   pond's stones; anything passing behind them vanished for no reason), a post in the dunes' sky
   and a notch in a brink, the petals' hedges taken from the plate itself from the far shore down
   (the old cut began 20 to 56 px below their tops: the trees stood in the water), and the
   aurora's trees and ridges against the sky taken from the plate's colour (the old cuts' edges
   strayed a few pixels, which showed as dark halos and pale seams when the aurora lit the sky).
3. **Light layers** (`lights.py <BreakPaintSource> <BreakPaint>`): what glows or twinkles on its
   own, cut from the plates: the Milky Way's detail, the sun's path on the sea, the aurora's lit
   peaks, the koi pond's caustic net; and where light may fall: the sky between the campfire's
   trees (its stars) and the petals' lake (`water.png`: its glints and rings).
   Each scene's folder holds all the art it draws (the koi pond's floating petals and the
   aurora's mist are copies), so a scene never loads another's. A front or light layer that
   holds under three quarters of the painting is stored cropped to what it holds, with a clear
   margin of 4 px, and its place in the painting goes in the scene's `place.json` (`place.py`);
   the renderer draws it there (`Painter.at`).
4. **Motion** (`PaintedScenes.swift`): each scene draws its layers back to front in a Canvas, 30
   frames a second. Coordinates are pixels of the 2624 x 1632 painting; the painting fills the
   screen and a wider or taller screen crops its edges.

## What moves

| Theme | Motion |
|---|---|
| Petals | Four trees sway on the hedges' islands, their feet hidden in the leaves; the branch rocks from its root; petals turn, flip and fall at two depths, and catch the low sun as they face it. The wind is the one the chimes ring with (`PetalWind`). The sun glows behind the hills; pollen rises; the lake glints, and rings spread where petals touch it, only on the water; two birds glide home now and then. |
| Shore | A wave slides up the sand every 10 seconds, the one the sound breaks with; the two paintings ease into each other with it; clouds drift; the sun blooms; its path shimmers and glints; three gulls glide far off now and then. |
| Rain | The city's lights breathe and drift; car lights glide far below; rain falls beyond the glass; beads gather and dry, drops run, more of both as the shower grows (`RainShower`); mist gathers low on each pane; a lamp behind you shows faintly in the glass. |
| Aurora | Two curtains fold, drift and brighten in turn, with a fine quicker shimmer along the folds, behind the trees; the second turns pinker now and then; the peaks catch their light; their reflection ripples on the lake, below the mirrored mountains and trees (they hide that sky in the water as in the air); mist drifts on the water; stars twinkle, a few with a soft flare. |
| Fireflies | Fireflies wander and blink, their blinks travelling across the meadow; some are close and out of focus; now and then one rises over the trees at the meadow's sides, only to their tops (never into the open sky over the low hills, where it would read as a star), and fades; mist drifts; the near grass sways; the moon's halo breathes. |
| Deep | Light rays breathe; the surface ripples; three jellyfish pulse (the bell squeezes, the arms trail a wave) and drift; plankton glints near them; kelp sways behind the rocks; a far school of fish crosses; bubbles rise with the sound (`DeepBubbles`); specks sink. |
| Dunes | The Milky Way glows and dims; bright stars flare softly; the moon's halo breathes; now and then a slow shooting star, at no set time; veils and streaks of sand blow over the dunes. |
| Koi | Three koi swim slow figure-eights head first, gliding and stroking, their bodies waving head to tail; the two big ones keep to their own halves of the pond and rise and sink (nearer, bigger, their shadows farther); the small one, black and white, swims deeper; all three steer around the two rocks above the water (their paths bend away near a rock; November 30, 2026); shadows on the floor; caustics move on the floor; the lotus glow; fallen petals drift across; rings spread where a big koi touches the surface with its nose; the pads float above the koi and the rings. |
| Hearth | The firelight flickers; four painted flames melt into each other and lick upward; the air shimmers above them; smoke climbs; embers climb; logs pop with the sound (`FirePops`); stars between the trees. |
| Snow | Clouds drift; smoke climbs from the chimney; the window's light rises and falls like a fire inside and spills on the snow; stars twinkle; snow falls at two depths; the ground sparkles; veils of snow lift off the far hills; the pines sway and shed snow with the sound (`BranchSnow`). |

The whole view breathes too: a 1 to 2.2% zoom over 97 seconds. On a screen turned on its side, the
dunes, fireflies, shore and deep keep their moon, sun or jellyfish in view.

## Memory and speed

- A scene's art (30 to 90 MB decoded) is decoded off the main thread while the break screen fades
  in, outside the lock, so a frame never waits on another file. Only the last three scenes' art is
  held, and all of it is let go when the break screen closes (`PaintBank.purge`): the app runs all
  day. A break that closes while its art still loads leaves none of it behind (the purge stops the
  loading, and art decoded across it is not kept).
- A distortion (sway, swim, flame, ripple) runs on its sprite's rectangle and as far as it can move
  a pixel, not on the whole screen.
- Cropped layers (`place.json`) hold less: decoded, the aurora went from 126 to 88 MB, the petals
  from 72 to 44, the dunes, shore, campfire and deep 11 to 17 MB less each. Drawn, the scenes
  match the uncropped ones to within 2 levels of 255.
- Settings > Break screen shows all ten scenes as small previews. Those draw `thumb.jpg` (576 x 360,
  made by `tools/breakpaint/thumbs.py` from the breakshots) instead of the scene; ten scenes' art
  at once would be over a gigabyte (they ask for it, `BreakScene(picture: true)`, and any view up
  to 400 x 260 gets it anyway). Run `thumbs.py` again after changing a scene.
- The card that offers a break (520 x 280) shows the living petals, Will's choice. Their art (some
  45 MB) is let go when the card closes without a break starting (Later, Skip); it used to stay
  until the next break ended.
- Shaders count in Float. The scene clock reaches 86,400 s at the end of a UTC day (4 PM in
  California), where Float steps by up to 0.03: motion would stutter in the afternoon. Every
  shader phase is wrapped to a few whole turns first (`Calm.wrap`), so it never shows.
- Drops on the rain's glass come and go with the shower; each fades over a small band of its
  strength (`RainPaint.gate`), so none pops in or out.

The rules of `docs/BREAK_RESEARCH.md` hold: slow motion, soft edges, no flashes. Every loop fades
in and out, so nothing pops.

## How to check it

- `./build.sh breakshots`: each scene at three moments, a portrait screen, its Settings preview
  (`preview-*`), and PASS lines: each theme's painted art and preview picture are in the app; the
  koi swim forward all day (their pace keeps its sign every quarter second); the shaders' wrapped
  phases read as unwrapped (largest change 1.5e-10).
- From the sources and masks alone, `build_assets.py`, then `fronts.py`, then `lights.py` remake
  every plate, sprite and layer the app ships, pixel for pixel (checked November 24: all 102 files, and the place.json books);
  `thumbs.py` makes the previews from the breakshots.
- `./build.sh breakframes`: 6 seconds of each scene at 24 frames a second, small, in
  `build-output/breakframes/`, and each scene at 30 moments over 15 minutes (`sweep-*`). For the
  light at every breath: link the sweep pictures as `break-<theme>-<n>.png` in a folder and run
  `tools/scene_light.py` on it (November 24: all ten under 85%, 73.9 to 84.3% at their brightest;
  rain 70.6%). Also the koi for 40 seconds (`koi40-*`), to see that they swim head first. `ffmpeg -framerate 24 -i frames-deep-%03d.png deep.mp4` makes a
  video. November 24, evening: the change from frame to frame stays within 1.06 to 1.83 times
  its mean in every scene (no jumps, no flashes).
