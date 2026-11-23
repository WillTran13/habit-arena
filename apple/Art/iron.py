"""Iron: the first rank's mask.

The mask is its own object: a shell that sits on the foundation head (head.py,
shrunk 10%) and hides it. Take the head away and the mask keeps its look; the head
is only the frame its surface follows. It is never rendered.

The outline is angular, not round, and the mask stops short of covering the head:
a peak at the top of the forehead, straight cuts down to the temples, a step at the
cheekbones, a hard jaw and a point at the chin. A raised rim and a cut line run
just inside the edge, a groove rings each eye, and cracks break the symmetry.

From the marble mask: a small black gem with a thin line running up to the peak,
brows that sweep out from the gem over the eyes, a keel down the nose, deep black
eyes, and ridges that flow down the cheeks.

From the stone mask: deep cracks split the shell into plates that no longer line
up, each flattened a little like a shard; chipped edges, hairline cracks,
scratches and pits, pale grey under a hard light from the upper left.

Run:  python3 iron.py OUT_DIR [SIZE]
"""
import sys

import numpy as np

import forge as F
import head as Hd

SCALE = 0.90                     # the head underneath, 10% smaller
LIFT = 0.05                      # how far the shell stands off it
_HEAD = Hd.Head()


def head(P):
    P = np.atleast_2d(P)
    return SCALE * _HEAD(P / SCALE)


def shrink(geom):
    return F.affinity.scale(geom, SCALE, SCALE, origin=(0, 0))


# ---------------------------------------------------------------- the mask's own shape
MASK_RIGHT = [(0.0, 1.00), (0.15, 0.91), (0.30, 0.845), (0.45, 0.79), (0.56, 0.68), (0.63, 0.55),
              (0.655, 0.42), (0.635, 0.30), (0.62, 0.20), (0.55, 0.06), (0.485, -0.10), (0.43, -0.25),
              (0.39, -0.36), (0.30, -0.52), (0.20, -0.65), (0.105, -0.745), (0.0, -0.80)]
MASK = F.soften(F.mirror(MASK_RIGHT), 0.006)
EYE_R = F.soften(F.Polygon([(0.10, 0.25), (0.18, 0.31), (0.30, 0.355), (0.40, 0.37), (0.46, 0.345),
                            (0.475, 0.31), (0.40, 0.28), (0.28, 0.255), (0.17, 0.24)]), 0.01)
EYES = F.pair(EYE_R)


def wing_shape():
    """The brow: a blade that leaves the gem and sweeps out over the eye."""
    upper = F.spline([(0.03, 0.615), (0.15, 0.56), (0.28, 0.525), (0.41, 0.503), (0.53, 0.485),
                      (0.62, 0.462), (0.67, 0.445)], 8)
    lower = F.spline([(0.67, 0.445), (0.58, 0.43), (0.47, 0.415), (0.36, 0.408), (0.25, 0.403),
                      (0.16, 0.408), (0.08, 0.43), (0.04, 0.48)], 8)
    return F.Polygon(upper + lower[1:-1])


GEM = F.mirror_curve([(0.0, 0.655), (0.018, 0.617), (0.024, 0.588), (0.016, 0.566), (0.0, 0.56)], 8)
WINGS = F.pair(wing_shape()).intersection(MASK.buffer(-0.012))
KEEL = F.mirror_curve([(0.0, 0.56), (0.020, 0.53), (0.024, 0.42), (0.027, 0.27), (0.030, 0.13),
                       (0.025, 0.03), (0.0, 0.0)], 8)
CREST = F.unary_union([WINGS, KEEL, GEM.buffer(0.027)])

NOSE = shrink(F.mirror_curve([(0.0, 0.40), (0.045, 0.39), (0.055, 0.25), (0.075, 0.10), (0.15, -0.10),
                              (0.13, -0.15), (0.07, -0.17), (0.0, -0.16)], 8))
COLUMN = shrink(F.mirror_curve([(0.0, 0.0), (0.20, -0.05), (0.25, -0.20), (0.245, -0.42), (0.20, -0.60),
                                (0.11, -0.80), (0.0, -0.905)], 8))
INNER = F.unary_union([CREST, EYES.buffer(0.03), NOSE.buffer(0.02), COLUMN])

# ---------------------------------------------------------------- cracks
# Breaks cut right through and split the shell into plates; slits are branches that
# run out from a break and stop inside a plate.
BREAKS = [
    F.jag([(-0.33, 0.87), (-0.29, 0.74), (-0.33, 0.62), (-0.28, 0.52), (-0.30, 0.36)], 0.011, 0.028, 1),
    F.jag([(-0.47, 0.32), (-0.55, 0.29), (-0.62, 0.24), (-0.69, 0.22)], 0.009, 0.028, 2),
    F.jag([(-0.25, 0.245), (-0.29, 0.12), (-0.34, 0.0), (-0.40, -0.13), (-0.53, -0.22)], 0.011, 0.028, 3),
    F.jag([(0.47, 0.31), (0.49, 0.18), (0.44, 0.05), (0.47, -0.08), (0.57, -0.18)], 0.011, 0.028, 4),
    F.jag([(-0.42, -0.42), (-0.26, -0.47), (-0.13, -0.54), (0.0, -0.50), (0.12, -0.57), (0.24, -0.53),
           (0.41, -0.47)], 0.011, 0.028, 5),
    F.jag([(0.42, 0.835), (0.33, 0.72), (0.36, 0.62), (0.30, 0.52), (0.30, 0.36)], 0.011, 0.028, 6),
]
SLITS = [
    F.jag([(-0.34, 0.0), (-0.28, -0.13), (-0.23, -0.25)], 0.007, 0.02, 20),
    F.jag([(-0.29, 0.74), (-0.19, 0.79), (-0.12, 0.90)], 0.007, 0.02, 21),
    F.jag([(-0.33, 0.62), (-0.43, 0.65), (-0.50, 0.60)], 0.007, 0.02, 22),
    F.jag([(0.49, 0.18), (0.56, 0.21), (0.61, 0.14)], 0.006, 0.02, 23),
    F.jag([(0.44, 0.05), (0.35, 0.07), (0.30, -0.03)], 0.006, 0.02, 24),
    F.jag([(0.12, -0.57), (0.10, -0.66), (0.04, -0.72)], 0.006, 0.02, 25),
    F.jag([(-0.40, -0.13), (-0.46, -0.04), (-0.51, 0.04)], 0.006, 0.02, 26),
    F.jag([(0.33, 0.72), (0.43, 0.75), (0.49, 0.70)], 0.006, 0.02, 27),
    F.jag([(-0.13, -0.54), (-0.16, -0.63), (-0.11, -0.70)], 0.006, 0.02, 28),
    F.jag([(-0.09, 0.25), (-0.02, 0.20), (0.07, 0.16)], 0.005, 0.02, 29),
]
CHIPS = [F.Polygon(F.jag([(-0.40, 0.86), (-0.33, 0.78), (-0.24, 0.90)], 0.007, 0.02, 31)),
         F.Polygon(F.jag([(0.50, -0.07), (0.44, -0.13), (0.48, -0.20)], 0.005, 0.02, 32))]


# ---------------------------------------------------------------- the surface
BANDS, AMP, STEP = 3, 0.022, 0.012


def fin(u):
    """One ridge across its width: rises, rounds over, then drops off its outer edge
    into a narrow dark groove."""
    blade = np.sin(0.5 * np.pi * u) ** 0.6 * (1 - F.smoothstep(0.84, 1.0, u))
    groove = np.exp(-(np.minimum(u, 1 - u) / 0.05) ** 2)
    return blade - 0.45 * groove


def ridges(P, de):
    """Ridges on the cheeks, flowing from the eyes, nose and mouth to the edge."""
    y = P[:, 1]
    d_in = np.maximum(F.dist(P, INNER), 0.0)
    t = d_in / (d_in + de + 1e-6) * BANDS
    calm = F.smoothstep(0.30, 0.40, y)                            # nothing above the cheekbones
    calm = np.maximum(calm, 1 - F.smoothstep(-0.72, -0.62, y))    # nor on the chin
    live = (1 - calm) * F.smoothstep(0.05, 0.08, de)              # nor on the rim
    return (-STEP * t + AMP * fin(t % 1.0)) * live


def surface(P):
    x, y = P[:, 0], P[:, 1]
    de = F.dist(P, MASK.exterior)
    z = head(P) + LIFT + ridges(P, de)
    z += 0.010 * F.smoothstep(0.010, 0.018, de) * (1 - F.smoothstep(0.036, 0.044, de))   # raised rim
    z -= 0.006 * np.exp(-((de - 0.052) / 0.0045) ** 2)                                     # cut line inside it
    d_eye = F.dist(P, EYES)
    z -= 0.06 * np.maximum(F.ramp(0.07 - d_eye, 0.015), 0) / 0.07                          # deep sockets
    z -= 0.006 * np.exp(-((d_eye - 0.05) / 0.0045) ** 2)                                   # a groove round each eye
    line = np.exp(-(x / 0.005) ** 2) * F.smoothstep(0.65, 0.69, y) * (1 - F.smoothstep(0.95, 0.99, y))
    return z - 0.010 * line                                                                # gem to peak


def shard(P, k, dz=0.0, tilt=(0.0, 0.0)):
    """The shell, flattened a share k toward its best-fit plane, then shifted."""
    z = surface(P)
    if k:
        A = np.column_stack([P, np.ones(len(P))])
        coef, *_ = np.linalg.lstsq(A, z, rcond=None)
        z = (1 - k) * z + k * (A @ coef)
    c = P.mean(0)
    return z + dz + tilt[0] * (P[:, 0] - c[0]) + tilt[1] * (P[:, 1] - c[1])


# ---------------------------------------------------------------- build
def cut_all(shape):
    for c in CHIPS:
        shape = shape.difference(c)
    shape = shape.difference(F.unary_union([F.gap(c, 0.007) for c in BREAKS]))
    return shape.difference(F.unary_union([F.gap(c, 0.002) for c in SLITS]))


def parts_of(shape, min_area=0.0012):
    parts = sorted(getattr(shape, "geoms", [shape]), key=lambda p: -p.area)
    return [p for p in parts if p.area > min_area]


def build(size_hint=1024):
    rng = np.random.default_rng(9)
    mat = F.stone(0.28)
    area = 0.9e-5 if size_hint >= 1024 else 1.6e-5
    for i, part in enumerate(parts_of(cut_all(MASK.difference(EYES)))):
        dz = 0.0 if i == 0 else rng.uniform(-0.024, 0.004)
        tilt = (0, 0) if i == 0 else tuple(rng.uniform(-0.04, 0.04, 2))
        k = 0.0 if i == 0 else 0.3 * min(1.0, 0.06 / part.area)

        def zf(P, dz=dz, tilt=tilt, k=k):
            return shard(P, k, dz, tilt)
        F.plate(f"piece{i}", part, zf, 0.05, 0.008, mat, max_area=area, seg=0.005, even=False)

    crest = CREST.difference(GEM.buffer(0.015)).difference(EYES.buffer(0.006))
    for j, part in enumerate(parts_of(cut_all(crest), 0.0004)):
        def cz(P, j=j):
            d = F.dist(P, CREST.exterior)
            prof = np.sqrt(np.clip(d / 0.02, 0, 1))
            return head(P) + LIFT + 0.028 + 0.011 * prof - (0.01 if j else 0.0)
        F.plate(f"crest{j}", part, cz, 0.045, 0.006, mat, max_area=area, seg=0.005, even=False)

    def gz(P):
        d = F.dist(P, GEM.exterior)
        return head(P) + LIFT + 0.024 + 0.015 * np.sqrt(np.clip(d / 0.018, 0, 1))
    F.plate("gem", GEM, gz, 0.03, 0.002, F.onyx(), max_area=area, seg=0.004)
    # behind the shell only darkness: what shows through the eyes and cracks
    F.plate("void", MASK.buffer(-0.05), lambda P: np.full(len(P), -1.6), 0.02, 0, F.void(), max_area=0.01)


def scene(res, samples, exposure):
    """Hard light from the upper left that falls off toward the lower right, a cool
    edge light behind the right side, nearly no fill."""
    sc = F.reset(res, samples)
    sc.view_settings.exposure = exposure
    F.camera(2.25, 0.10)
    F.spot("key", (-2.8, 2.6, 2.4), 2600, 45, 1.0, 0.3, target=(-0.10, 0.30, 0))
    F.area("rim", (3.6, 1.0, -1.4), 420, 0.6, 3.2, color=(0.86, 0.92, 1.0))
    F.area("rimL", (-3.8, 2.4, -1.0), 140, 0.6, 3.0, color=(0.86, 0.92, 1.0))
    F.area("top", (0.0, 4.2, 1.0), 50, 3.0, 0.8)
    F.world(0.012)
    return sc


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/iron"
    res = int(sys.argv[2]) if len(sys.argv) > 2 else 768
    scene(res, 96 if res >= 1024 else 64, -0.9)
    build(res)
    F.render(f"{out}/iron.png")
