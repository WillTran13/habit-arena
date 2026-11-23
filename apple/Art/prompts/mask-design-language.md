# Mask design language (learned from game rank helmets)

The rank names are only a naming scheme. Iron is not iron, Grandmaster is not a material.
Each rank is a mask with its own look; what carries over from the rank helmets is how they
are *built*.

## What the rank helmets do

1. **The base is a circle, not a face.** The helmet is a round dome. Every other part
   attaches to the circle in a fixed place, like numbers on a clock:
   - 12 o'clock: the crest (a gem, a fin, a small ornament)
   - 10 and 2: wings or horns that sweep up and out
   - 8 and 4: guards that hang down the sides
   - 6: the bottom points (one center point, often two smaller side points)
   The whole emblem fits a square. That is why it reads as an icon at any size.
2. **One vertical axis.** Crest, gem, the split of the visor, the bottom point: all on
   the center line. Perfect left-right symmetry in the silhouette.
3. **The eyes are not eyes.** The visor is one abstract dark shape (a T, a V, a keyhole).
   It sits where the design needs it, at the center of the circle, not where eyes are on
   a face. It is the darkest value in the icon.
4. **Layers.** From back to front: wings and guards, the dome, the face plates, the trim,
   the gem. Each plate has a bevel with a bright edge on top and a dark gap below it.
   Plates overlap like petals.
5. **One focal point.** A gem or crystal on the axis, above the visor. It is the only
   saturated or glossy thing, so the eye goes there first.
6. **Value first, detail second.** At 32 px only three things survive: the silhouette,
   the dark visor, the bright edges. Fine detail (scratches, veins, cracks) is a reward for
   the large size and must never change the silhouette.
7. **Progression by parts, not by noise.** Low ranks: a dome, a small crest, short side
   plates. High ranks: more layers, bigger wings, more points, glow. Every rank keeps the
   same skeleton, so the ladder reads as one family.

## Our masks

- Same skeleton as above, but the dome is a **mask's face plate**: a circle that narrows to
  a chin point. No face anatomy: no nose, no mouth, no eyeballs. A keel down the center
  replaces the nose.
- Eyes: one abstract visor shape cut through the plate. The cut-out step makes sure the
  eye holes show only darkness.
- A crest on top: two horns with a V notch between them; the gem sits in the V.
- Final art is the mask alone, cut out on its own outline, transparent background.

## Iron

Will's two pictures: a cracked pale stone mask and a white marble mask with a black gem,
a keel and layered cheek ridges. So: pale grey marble and weathered stone, a black onyx
gem, a keel, ridged cheek plates, cracks on the left side and a broken left horn tip.
Simplest rank: short horns, one wing and one guard per side, two bottom spikes.

Guides (`iron_icon.py design`): the line art and a depth map, both drawn from the circle.

### Prompt
A game rank emblem: an ornate ceremonial mask shaped like a round armored helm, carved from
pale grey marble and weathered stone with fine dark veins, seen straight from the front,
perfectly symmetrical, centered, isolated on a pure black background. The core is a round
domed face plate. Two short stone horns rise from the top with a deep V notch between them,
and a polished black onyx teardrop gem sits in the V as the single focal point. Layered stone
plates are fixed around the round core: swept wing plates rise at the upper sides, guard
plates hang at the lower sides, two short spikes at the bottom, and the face plate narrows to
a sharp point at the chin. The eyes are one abstract dark chevron visor across the middle of
the dome: two narrow angled slits, pitch black inside. A raised keel runs from the gem down
the center to the chin point. Curved ridged plates overlap down each cheek like armor petals,
with dark gaps between them. A raised rim with an engraved line runs around the dome. Deep
cracks split the left horn and the left plates, with chipped edges and small pits. Every plate
has a crisp beveled edge that catches a bright highlight, with dark recesses between the
layers. Stylized 3D game icon, hand-crafted, clean bold shapes readable at small size, strong
value contrast, key light from the upper left, soft cool rim light, highly detailed, sharp focus

### Negative
human face, skin, eyes, eyeballs, eyelids, nose, lips, mouth, teeth, hair, person, animal,
cat, demon, fur, metal, rust, gold, bronze, color, blue, red, text, watermark, logo, frame,
border, background scene, room, multiple objects, blurry, low quality

### Settings
Juggernaut XL v9; ControlNet Union SDXL ProMax twice: depth (strength 0.55, until 55%) and
line art (strength 0.8, until 85%); 1024 x 1024, 28 steps, CFG 5.5, dpmpp_2m karras; then
RealESRGAN x4 and `iron_icon.py finish`.

### Rules for every prompt
- Never name a game, a character or a brand. Describe the shapes instead.
- Name the parts in the order of the skeleton: core, crest and gem, side plates, bottom,
  visor, keel, cheek plates, cracks, then light.
- Say what must be dark (the visor) and what must be bright (the bevels).
