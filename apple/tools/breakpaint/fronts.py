# The front layers: what stands in front of the moving art, cut from each scene's plate.
# The masks are the alpha of layers cut from the first painted references (masks/, taken from
# apple/Art/BreakScenes/<scene>/cut), which line up with the new plates. Where the new painting
# differs, a mask is mended here, and each mend says what it fixes.
# usage: python3 fronts.py <BreakPaintSource folder> <BreakPaint folder>
import sys, os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import place   # layers that hold part of the painting are stored cropped (place.json)

SRC = os.path.join(sys.argv[1], 'masks', ''); NEW = os.path.join(sys.argv[2], '')
W, H = 2624, 1632


def alpha(scene, names):
    """The masks (0 ... 1) at the plates' size; several are joined."""
    a = None
    for n in names:
        x = np.asarray(Image.open(SRC + scene + '/' + n).convert('L').resize((W, H), Image.LANCZOS)) / 255.
        a = x if a is None else np.maximum(a, x)
    return a


def rgb(scene, plate='plate.jpg'):
    return np.asarray(Image.open(NEW + scene + '/' + plate).convert('RGB')).astype(np.float32) / 255


def lum(scene, plate='plate.jpg'):
    return rgb(scene, plate).mean(2)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def from_plate(a, m, grow, until):
    """The layer taken from the plate (`m`: 1 in front ... 0 behind) within `grow` px of the old
    cut, easing back to the old cut between the rows in `until`."""
    near = ndi.binary_dilation(a > 0.5, iterations=grow)
    w = smooth(until[0], until[1], np.arange(H, dtype=np.float32))[:, None]
    return (1 - w) * near * m + w * a


def drop(a, seeds):
    """Takes out the separate pieces under these points: shapes from the first references that
    the new painting does not have (anything moving behind them would vanish in thin air)."""
    lab, _ = ndi.label(a > 8 / 255)
    for x, y in seeds:
        k = lab[y, x]
        assert k > 0 and (lab == k).sum() < 20000, (x, y)   # a small piece, never the layer itself
        a[lab == k] = 0
    return a


def front(scene, a, out, plate='plate.jpg'):
    p = np.asarray(Image.open(NEW + scene + '/' + plate).convert('RGB')).copy()
    p[a == 0] = 0   # nothing to keep where it is clear: smaller files
    place.save(np.dstack([p, (a * 255).astype(np.uint8)]), NEW + scene + '/' + out)


# Aurora: the land (mountains, far trees, the lake) in front of the curtains; the near trees and
# rocks in front of everything; where the lake is, for the reflection. Against the sky both are
# taken from the plate itself: the old cuts' edges strayed a few pixels from the new trees and
# ridges, so with the aurora lit behind them they wore dark halos and pale seams (the painting's
# unlit sky drawn over the lit sky). The sky is teal and blue; the land is grey (green minus red
# under 0.09), the near trees nearly black (blue minus red under 0.08). Below the ridges, the old
# cuts as they were.
p = rgb('aurora')
a = alpha('aurora', ['20_land_mountains_lake.png'])
front('aurora', from_plate(a, 1 - smooth(0.09, 0.14, p[..., 1] - p[..., 0]), grow=8, until=(975, 995)), 'land.png')
a = alpha('aurora', ['30_near_trees_rocks.png'])
front('aurora', from_plate(a, 1 - smooth(0.08, 0.14, p[..., 2] - p[..., 0]), grow=10, until=(860, 900)), 'near.png')
a = alpha('aurora', ['25_lake_with_reflection.png'])
place.save(np.dstack([np.full(a.shape + (3,), 255, np.uint8), (a * 255).astype(np.uint8)]), NEW + 'aurora/lake_mask.png')

# Deep: the near rocks and coral (the first reference's layer, already cleaned of pieces over open
# water and fitted to the new rocks' edges: masks/deep/near_cleaned.png). Three blades of an old
# weed still stood over the water above the left rocks (only the dark rock stays in that box),
# and three small pieces floated there.
a = alpha('deep', ['near_cleaned.png'])
L = lum('deep')
box = (slice(1396, 1446), slice(660, 722))
a[box] = np.where(L[box] > 0.1, 0, a[box])
front('deep', drop(a, [(815, 1415), (880, 1412), (756, 1419)]), 'near.png')

# Koi: the lily pads, lotus, rocks and leaves the koi pass under. Three shapes lay over stones
# on the pond floor, where a koi would vanish for no reason.
a = alpha('koi', ['20_lilypads_lotus.png', '30_near_rocks_leaves.png'])
front('koi', drop(a, [(2129, 997), (2004, 1168), (1137, 1547)]), 'pads.png')

# Dunes: the land. A thin post stood up into the sky, and a notch was cut into a dune's brink
# (the stars would show through it): the post goes, the notch is filled from its sides.
a = alpha('dunes', ['20_land_dunes.png'])
a[938:983, 1276:1295] = 0
for y in range(976, 1022):
    a[y, 1424:1440] = max(a[y, 1421], a[y, 1442])
front('dunes', a, 'land.png')

# Petals: the hedges on the lake and the dark bushes in front. The old cut began 20 to 56 px
# below the hedges' tops, so a tree behind them stood in the water and the lake's glints showed
# on the leaves. From the far shore (row 1263) to row 1440 the front is taken from the plate
# itself: the hedges and bushes (dark, a few large pieces; the lake there is lighter), with a
# soft edge where the leaves meet the water. Below, the old cut.
a = alpha('petals', ['30_hedges.png'])
L = lum('petals')
band = slice(1263, 1440)
core = L[band] < 0.33
lab, n = ndi.label(core)
sizes = ndi.sum(np.ones_like(L[band]), lab, range(1, n + 1))
core = np.isin(lab, 1 + np.where(sizes >= 2000)[0])
near = ndi.binary_dilation(core, iterations=3)
a[:1263] = 0
a[band] = near * (1 - smooth(0.34, 0.42, L[band]))
front('petals', a, 'hedges.png')
