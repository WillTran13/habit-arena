# Light layers for the painted break scenes: what can glow or twinkle on its own, cut from the
# plates (and the koi pond's caustic net from the first references), and where light may fall.
# Additive art: colour with alpha from brightness.
# usage: python3 lights.py <BreakPaintSource folder> <BreakPaint folder>   (after fronts.py)
import sys, os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import place   # layers that hold part of the painting are stored cropped (place.json)
SRC = os.path.join(sys.argv[1], 'masks', ''); NEW = os.path.join(sys.argv[2], '')
W, H = 2624, 1632

def load(p): return np.asarray(Image.open(p).convert('RGB')).astype(np.float32) / 255

def save_light(rgb, a, path):
    """Light art: straight colour and alpha, so normal 'plus' drawing adds rgb * a."""
    a = np.clip(a, 0, 1)
    c = np.where(a[..., None] > 1e-3, np.clip(rgb, 0, 1), 0)
    place.save((np.dstack([c, a]) * 255).round().astype(np.uint8), path)

# Dunes: the Milky Way's bright detail (the plate minus its blur), sky only.
p = load(NEW + 'dunes/plate.jpg'); L = p.mean(2)
detail = np.clip((L - ndi.gaussian_filter(L, 40)) * 4, 0, 1)
band = np.clip((ndi.gaussian_filter(L, 30) - 0.18) * 3, 0, 1)
sky = np.zeros_like(L); sky[:880] = 1; sky = ndi.gaussian_filter(sky, 25)
save_light(p * 1.6, np.clip(detail * 0.8 + band * 0.35, 0, 1) * sky, NEW + 'dunes/milkyway.png')

# Shore: the sun's path on the water, its sparkles (what is brighter than its surroundings).
p = load(NEW + 'shore/plate_a.jpg'); L = p.mean(2)
sp = np.clip((L - ndi.gaussian_filter(L, 6)) * 6, 0, 1)
m = np.zeros_like(L); m[860:1180, 1850:2450] = 1; m = ndi.gaussian_filter(m, 25)
save_light(np.ones_like(p) * np.array([1, 0.93, 0.8]), sp * m, NEW + 'shore/glitter.png')

# Koi: the caustic net of light on the pond floor (masks/koi: its brightest channel).
L = np.asarray(Image.open(SRC + 'koi/50_light_caustic_net.png').convert('L').resize((W, H), Image.LANCZOS)).astype(np.float32) / 255
save_light(np.ones((H, W, 3)) * np.array([0.85, 1, 0.95]), np.clip(L * 2.2, 0, 1), NEW + 'koi/caustics.png')

# Aurora: the snow on the mountains, lit by the aurora (bright pixels of the land layer).
p = load(NEW + 'aurora/plate.jpg'); L = p.mean(2)
land = place.load(NEW + 'aurora/land.png')[..., 3] / 255.
snow = np.clip((L - 0.3) * 4, 0, 1) * land
snow[1010:] = 0
save_light(np.ones_like(p) * np.array([0.6, 1, 0.8]), ndi.gaussian_filter(snow, 1.5), NEW + 'aurora/peaks.png')

# Campfire: where the sky shows between the trees (stars may twinkle only there).
p = load(NEW + 'hearth/plate_dark.jpg'); L = p.mean(2)
sd = np.sqrt(np.maximum(ndi.gaussian_filter(L * L, 3) - ndi.gaussian_filter(L, 3) ** 2, 0))
m = ((p[..., 2] - p[..., 0]) > 0.05) & (sd < 0.012) & (L > 0.095)
m[420:] = False
m = ndi.binary_opening(m, iterations=3); m = ndi.binary_erosion(m, iterations=6)
a = ndi.gaussian_filter(m.astype(np.float32), 4)
place.save(np.dstack([np.full(a.shape + (3,), 255, np.uint8), (a * 255).astype(np.uint8)]), NEW + 'hearth/sky.png')

# Petals: where the lake shows (the far strip, between the hedges, in front of them), so its
# glints and the rings of falling petals stay on the water: not the hedges (hedges.png, from
# fronts.py), not the dark bushes.
p = load(NEW + 'petals/plate.jpg'); L = p.mean(2)
front = place.load(NEW + 'petals/hedges.png')[..., 3] / 255.
t = np.clip((L - 0.21) / 0.05, 0, 1)
water = (1 - front) * t * t * (3 - 2 * t)
water[:1264] = 0
m = ndi.binary_erosion(water > 0.5, iterations=4)
a = ndi.gaussian_filter(m.astype(np.float32), 2)
place.save(np.dstack([np.full(a.shape + (3,), 255, np.uint8), (a * 255).round().astype(np.uint8)]), NEW + 'petals/water.png')
