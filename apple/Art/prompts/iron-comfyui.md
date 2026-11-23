# Iron mask (ComfyUI)

How the Iron emblem is made:
1. `iron_design.py` draws the mask as line art on the foundation face
   (`reference/foundation-face.png`): outline, eye holes, gem, brow blades, keel, mouth,
   cheek ridges, cracks. Output `iron/iron-lines.png`.
2. ComfyUI paints the material on those lines (below).
3. RealESRGAN x4 upscales the render.
4. `iron_finish.py` cuts the mask out with the design's own outline and opens the eye holes:
   no face, no background. Output: `iron/iron-emblem-A.png`, `iron/iron-emblem-B.png`
   (1024 x 1024, transparent), plus a fit check on the face.

## Settings
- Model: Juggernaut XL v9 (RunDiffusion, CreativeML OpenRAIL-M)
- ControlNet: Union SDXL ProMax (xinsir, Apache 2.0), lineart from `iron-lines.png`, no preprocessing
- 896 x 1152, 28 steps, CFG 5.5, dpmpp_2m, karras
- A "Carved face": seed 303, strength 0.85, end 0.75
- B "Framed plates": seed 202, strength 0.95, end 0.9
- Upscale: RealESRGAN_x4plus (BSD-3)

## Prompt (A and B)
studio product photograph of a single ceremonial face mask carved from pale grey weathered limestone, floating alone in total darkness, seen straight from the front, perfectly centered. The mask covers a face from the lower forehead to a pointed chin; the top edge dips into a deep V between two sharp peaks above the brows. A small polished black onyx teardrop gem is set at the tip of the V. Raised stone brow blades sweep outward from the gem. Two hollow almond-shaped eye openings cut completely through the stone, empty, you see straight through them into black void. A sharp narrow keel runs down the sculpted nose. A closed carved mouth. Three raised curved ridges run down each hollow cheek like layered folds toward the chin. A raised rim with an engraved line follows the angular outer edge. The upper left peak is broken off; deep black cracks split the left side into slightly offset plates, chipped edges, fine scratches, small pits. Bright hard key light from the upper left, deep soft shadows, thin cool rim light on the right edge. Pure black background, highly detailed, sharp focus, 8k

## Negative
closed eyes, carved eyes, eyeballs, eyelids, pupils, person, human, skin, hair, head, ears, neck, body, hood, cloth, colorful, paint, gold, text, watermark, logo, frame, border, multiple masks, cartoon, illustration, blurry, low quality, deformed

## Notes
- The model carves the eyes shut even when told not to; the finishing step opens them.
- The stone comes out darker than "pale grey"; the cheek ridges were dropped in both.
- Strength 0.95 keeps more of the design lines (B's frames); 0.85 lets the face become more
  lifelike (A).
