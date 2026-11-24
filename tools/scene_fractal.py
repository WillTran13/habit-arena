"""
The break scenes' silhouettes, measured (docs/BREAK_RESEARCH.md, section 7). People prefer, and
relax with, silhouettes of mid-range fractal dimension: in Hagerhall et al. 2008 (Perception
37(10)), silhouettes of dimension 1.3 drew the most alpha in the frontal lobes. A smooth line is
1.0; a line that fills the plane is 2.0.

Draws each scene's land, trees and water as the scenes draw them, one flat shade per layer, back
to front, at the break shots' size (1440 by 900 points), and box-counts the edges that stay in
sight: the boxes 2 to 128 points wide that an edge passes through. The dimension is the slope of
log(count) against log(1 / box). It also gives the slope over the larger boxes (16 to 128 points),
where a ridge's bumps and a tree line's tips are.

The ridge lines, trees and crowns are ported from apple/HabitArena/Overlays/BreakScenes.swift
(Ink.ridge, Ink.land, Ink.pines, Ink.crowns and Seeded in BreakScene.swift); SCENES copies the
scenes' draw calls, so keep it in step with them. The port was checked against a break shot: the
snow's hills fall within a pixel of the render. The desert's dunes (their own crest curves) and
the scenes without a skyline (the petals, the shore, the rain window, the koi pond) are not
measured. Needs numpy and Pillow.

Usage: python3 tools/scene_fractal.py
"""
import math
import sys

W, H = 1440, 900
TARGET = 1.3
SIZES = (2, 4, 8, 16, 32, 64, 128)
LARGE = (16, 32, 64, 128)
M64 = 2 ** 64


class Seeded:
    """BreakScene.swift's Seeded: the same numbers for the same seed."""

    def __init__(self, seed):
        self.state = (seed * 0x9E3779B97F4A7C15) % M64

    def next(self):
        self.state = (self.state * 6364136223846793005 + 1442695040888963407) % M64
        return (self.state >> 11) / float(1 << 53)


def ridge(seed, points=180, octaves=5, start=2.0):
    """Ink.ridge: smooth noise over several octaves, each half as wide and 0.62 as tall, in 0 ... 1."""
    g = Seeded(seed)
    vals = [0.0] * points
    amp, freq = 1.0, float(start)
    for _ in range(octaves):
        knots = [g.next() - 0.5 for _ in range(int(freq) + 3)]
        for i in range(points):
            x = i / (points - 1) * freq
            k = int(x)
            f = x - k
            s = f * f * (3 - 2 * f)
            vals[i] += amp * (knots[k] * (1 - s) + knots[k + 1] * s)
        amp *= 0.62
        freq *= 2
    lo, hi = min(vals), max(vals)
    return [(v - lo) / max(1e-9, hi - lo) for v in vals]


def land(d, shade, r, base, height):
    """Ink.land: the land below a ridge line, filled to the bottom."""
    n = len(r)
    d.polygon([(0, H)] + [(W * i / (n - 1), base - height * r[i]) for i in range(n)] + [(W, H)], fill=shade)


def pines(d, shade, r, base, height, tree, seed):
    """Ink.pines: small triangles standing on a ridge, each corner of the foot on the ground."""
    land(d, shade, r, base, height)
    rng = Seeded(seed)
    n = len(r)

    def ground(x):
        k = max(0, min(n - 1, int(math.floor(x / W * (n - 1) + 0.5))))
        return base - height * r[k] + 2

    for _ in range(int(W / (tree * 0.45))):
        u = rng.next()
        j = int(u * (n - 1))
        x, y = W * u, base - height * r[j] + 2
        th = tree * (0.6 + 0.6 * rng.next())
        half = th * 0.22
        d.polygon([(x, y - th), (x + half, max(y, ground(x + half))), (x - half, max(y, ground(x - half)))], fill=shade)


def crowns(d, shade, r, base, height, crown, seed):
    """Ink.crowns: round crowns on short trunks along a ridge (the land at half the height)."""
    land(d, shade, r, base, height * 0.5)
    rng = Seeded(seed)
    n = len(r)
    for _ in range(int(W / (crown * 0.55))):
        u = rng.next()
        j = int(u * (n - 1))
        top = base - height * 0.5 * r[j]
        rad = crown * (0.5 + 0.7 * rng.next())
        cy = top - rad * (0.3 + 0.9 * rng.next())
        d.ellipse([W * u - rad, cy - rad, W * u + rad, cy + rad], fill=shade)
        d.rectangle([W * u - rad * 0.06, cy, W * u + rad * 0.06, top + 2], fill=shade)


def band(d, shade, top):
    """A flat band from `top` to the bottom (a lake, the ground)."""
    d.rectangle([0, top, W, H], fill=shade)


def _r(seed, octaves, start):
    return ridge(seed, octaves=octaves, start=start)


SHORE = H * 0.68   # AuroraArt's shoreY
# Each scene's layers, back to front, as BreakScenes.swift draws them (sizes in points at 1440 x 900).
SCENES = {
    "aurora": [
        lambda d, k: land(d, k, _r(302, 6, 3), SHORE, H * 0.15),
        lambda d, k: pines(d, k, _r(303, 5, 2), SHORE + 2, H * 0.07, H * 0.05, 305),
        lambda d, k: band(d, k, SHORE),
    ],
    "fireflies": [
        lambda d, k: crowns(d, k, _r(409, 5, 3), H * 0.53, H * 0.18, H * 0.012, 411),
        lambda d, k: crowns(d, k, _r(403, 4, 3), H * 0.62, H * 0.16, H * 0.04, 406),
        lambda d, k: crowns(d, k, _r(404, 4, 2), H * 0.75, H * 0.12, H * 0.065, 407),
        lambda d, k: band(d, k, H * 0.74),
    ],
    "deep": [
        lambda d, k: land(d, k, _r(506, 6, 6), H * 0.9, H * 0.16),
        lambda d, k: land(d, k, _r(505, 5, 3), H * 0.97, H * 0.14),
    ],
    "hearth": [
        lambda d, k: pines(d, k, _r(805, 6, 7), H * 0.63, H * 0.06, H * 0.08, 806),
        lambda d, k: pines(d, k, _r(803, 5, 3), H * 0.66, H * 0.12, H * 0.22, 804),
    ],
    "snow": [
        lambda d, k: land(d, k, _r(902, 5, 2), H * 0.64, H * 0.12),
        lambda d, k: pines(d, k, _r(903, 6, 9), H * 0.70, H * 0.06, H * 0.07, 905),
        lambda d, k: pines(d, k, _r(904, 6, 7), H * 0.84, H * 0.07, H * 0.16, 906),
    ],
}


def visible_edges(layers):
    """The edges between the layers (and the sky) that stay in sight: a 2-D array of booleans."""
    import numpy as np
    from PIL import Image, ImageDraw
    img = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(img)
    for k, layer in enumerate(layers, start=1):
        layer(d, k)
    a = np.asarray(img)
    e = np.zeros(a.shape, dtype=bool)
    e[1:, :] |= a[1:, :] != a[:-1, :]
    e[:, 1:] |= a[:, 1:] != a[:, :-1]
    return e


def box_dimension(edges, sizes=SIZES):
    """The box-counting dimension of the True pixels in `edges` over the given box sizes."""
    import numpy as np
    h, w = edges.shape
    counts = []
    for s in sizes:
        a = edges[: h // s * s, : w // s * s].reshape(h // s, s, w // s, s).any(axis=(1, 3))
        counts.append(max(1, int(a.sum())))
    x = np.log(1 / np.array(sizes, dtype=float))
    y = np.log(np.array(counts, dtype=float))
    return float(np.polyfit(x, y, 1)[0])


def measure(layers):
    """(dimension over 2 to 128 points, dimension over 16 to 128 points) of the layers' edges."""
    e = visible_edges(layers)
    return box_dimension(e), box_dimension(e, LARGE)


def main(argv):
    if len(argv) > 1:
        print(__doc__.strip())
        return 2
    print(f"{'scene':10s} {'dimension':>9s} {'large boxes':>11s}   (silhouettes near {TARGET} drew the most frontal alpha)")
    for name, layers in SCENES.items():
        d, large = measure(layers)
        print(f"{name:10s} {d:9.2f} {large:11.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
