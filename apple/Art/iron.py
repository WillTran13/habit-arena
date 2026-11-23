"""Iron: a cracked mask on a real human face.

Proportions come from a real face (face.py: MediaPipe's canonical face model), so
the eyes, nose, mouth and chin sit where they do on a person.

From the marble mask: a small dark gem in the forehead with a thin line above it,
brows that sweep out from the gem over the eyes, a keel down the nose bridge, deep
black eyes, and layered ridges that flow down the cheeks.

From the stone mask: the surface is split by deep cracks into plates that no longer
line up; each plate is flattened a little, like a shard. Chipped edges, hairline
cracks, scratches and pits, pale grey under a hard light from the upper left.

Run:  python3 iron.py OUT_DIR [SIZE]
"""
import sys

import numpy as np

import face
import forge as F

HM = face.HeightMap()


def scaled(ring, sx, sy, about=None):
    P = np.array(ring)
    c = P.mean(0) if about is None else np.array(about)
    return [tuple(c + (p - c) * (sx, sy)) for p in P]


def closed_curve(points, n=6):
    pts = list(points) + list(points[:3])
    curve = F.spline(pts, n)
    k = n * (len(points))
    return F.Polygon(curve[n:n + k])


# ---------------------------------------------------------------- shapes
OUTLINE = closed_curve(scaled(face.ring(face.OVAL), 0.955, 0.985, about=(0, 0)), 8)
EYE_L = closed_curve(scaled(face.ring(face.EYE_L), 1.30, 2.10), 6)
EYES = F.unary_union([EYE_L, F.flip(EYE_L)])
MOUTH = closed_curve(scaled(face.ring(face.LIPS_IN), 1.0, 1.6), 6)
LIPS = closed_curve(face.ring(face.LIPS_OUT), 6)
NOSE = F.mirror_curve([(0.0, 0.42), (0.05, 0.40), (0.07, 0.20), (0.10, 0.03), (0.17, -0.08),
                       (0.16, -0.16), (0.09, -0.19), (0.0, -0.17)], 8)


def wing_shape():
    """The brow: a blade that leaves the gem and sweeps out over the eye."""
    upper = F.spline([(0.03, 0.665), (0.14, 0.590), (0.28, 0.545), (0.43, 0.525), (0.58, 0.500),
                      (0.66, 0.470)], 8)
    lower = F.spline([(0.66, 0.470), (0.56, 0.462), (0.42, 0.458), (0.28, 0.452), (0.16, 0.452),
                      (0.08, 0.470), (0.035, 0.53)], 8)
    return F.Polygon(upper + lower[1:-1])


WINGS = F.pair(wing_shape())
KEEL = F.mirror_curve([(0.0, 0.60), (0.026, 0.57), (0.030, 0.42), (0.034, 0.25), (0.040, 0.08),
                       (0.030, 0.00), (0.0, -0.025)], 8)
GEM = F.mirror_curve([(0.0, 0.705), (0.019, 0.664), (0.025, 0.632), (0.016, 0.612), (0.0, 0.606)], 8)
CREST = F.unary_union([WINGS, KEEL, GEM.buffer(0.03)])

# Cracks. Breaks cut through and split the mask into plates; slits are branches
# that run out from a break and stop inside a plate.
BREAKS = [
    F.jag([(-0.50, 0.93), (-0.44, 0.74), (-0.49, 0.60), (-0.43, 0.50), (-0.40, 0.40)], 0.012, 0.03, 1),
    F.jag([(-0.53, 0.37), (-0.62, 0.33), (-0.75, 0.24), (-0.87, 0.20)], 0.010, 0.03, 2),
    F.jag([(-0.32, 0.31), (-0.38, 0.15), (-0.46, -0.02), (-0.58, -0.22), (-0.78, -0.40)], 0.012, 0.03, 3),
    F.jag([(0.50, 0.33), (0.53, 0.18), (0.47, 0.0), (0.55, -0.20), (0.76, -0.42)], 0.012, 0.03, 4),
    F.jag([(-0.66, -0.62), (-0.42, -0.64), (-0.25, -0.73), (-0.08, -0.70), (0.08, -0.79), (0.25, -0.74),
           (0.45, -0.80), (0.62, -0.70)], 0.012, 0.03, 5),
    F.jag([(-0.46, -0.02), (-0.35, -0.20), (-0.26, -0.33), (-0.19, -0.41)], 0.010, 0.03, 6),
]
SLITS = [
    F.jag([(-0.44, 0.74), (-0.32, 0.80), (-0.24, 0.93)], 0.008, 0.02, 21),
    F.jag([(-0.49, 0.60), (-0.62, 0.64), (-0.70, 0.56)], 0.008, 0.02, 22),
    F.jag([(0.53, 0.18), (0.63, 0.22), (0.71, 0.14)], 0.007, 0.02, 23),
    F.jag([(0.47, 0.0), (0.35, 0.02), (0.28, -0.10)], 0.007, 0.02, 24),
    F.jag([(0.08, -0.79), (0.06, -0.88), (-0.02, -0.95)], 0.007, 0.02, 25),
    F.jag([(0.44, 0.97), (0.36, 0.80), (0.40, 0.66)], 0.008, 0.02, 26),
    F.jag([(-0.58, -0.22), (-0.66, -0.12), (-0.73, -0.02)], 0.007, 0.02, 27),
    F.jag([(-0.13, 0.30), (-0.04, 0.22), (0.07, 0.14)], 0.006, 0.02, 28),
    F.jag([(0.25, -0.74), (0.22, -0.61), (0.27, -0.52)], 0.007, 0.02, 29),
]
CHIPS = [F.Polygon(F.jag([(-0.53, 0.99), (-0.47, 0.86), (-0.37, 0.99)], 0.008, 0.02, 31)),
         F.Polygon(F.jag([(0.86, 0.06), (0.79, 0.02), (0.83, -0.07)], 0.006, 0.02, 32))]


# ---------------------------------------------------------------- the surface
BANDS, AMP, STEP = 5, 0.018, 0.010


def fin(u):
    """One ridge across its width: rises, rounds over, then drops off its outer edge
    into a narrow dark groove."""
    blade = np.sin(0.5 * np.pi * u) ** 0.6 * (1 - F.smoothstep(0.84, 1.0, u))
    groove = np.exp(-(np.minimum(u, 1 - u) / 0.05) ** 2)
    return blade - 0.45 * groove


INNER = F.unary_union([EYES.buffer(0.035), NOSE.buffer(0.03), LIPS.buffer(0.05), CREST])


def ridges(P):
    """Layered ridges on the cheeks, flowing from the eyes, nose and mouth to the rim."""
    y = P[:, 1]
    d_in = np.maximum(F.dist(P, INNER), 0.0)
    d_out = F.dist(P, OUTLINE.exterior)
    t = d_in / (d_in + d_out + 1e-6) * BANDS
    calm = 1 - F.smoothstep(0.30, 0.18, y)                       # only below the eyes
    calm = np.maximum(calm, 1 - F.smoothstep(-0.92, -0.80, y))    # and not on the chin tip
    rim = F.smoothstep(0.010, 0.035, d_out)
    live = (1 - calm) * rim
    return (-STEP * t + AMP * fin(t % 1.0)) * live


def details(P):
    x, y = P[:, 0], P[:, 1]
    z = ridges(P)
    line = np.exp(-(x / 0.0055) ** 2) * F.smoothstep(0.71, 0.76, y) * (1 - F.smoothstep(0.95, 1.0, y))
    z -= 0.012 * line                                                  # the thin line above the gem
    return z


def shard(P, k, dz=0.0, tilt=(0.0, 0.0)):
    """The face, flattened a share k toward its best-fit plane, then shifted."""
    z = HM(P)
    A = np.column_stack([P, np.ones(len(P))])
    coef, *_ = np.linalg.lstsq(A, z, rcond=None)
    plane = A @ coef
    c = P.mean(0)
    return (1 - k) * z + k * plane + dz + tilt[0] * (P[:, 0] - c[0]) + tilt[1] * (P[:, 1] - c[1])


# ---------------------------------------------------------------- build
def cut_all(shape, breaks=True):
    for c in CHIPS:
        shape = shape.difference(c)
    if breaks:
        shape = shape.difference(F.unary_union([F.gap(c, 0.0075) for c in BREAKS]))
    shape = shape.difference(F.unary_union([F.gap(c, 0.0022) for c in SLITS]))
    return shape


def parts_of(shape, min_area=0.0015):
    parts = sorted(getattr(shape, "geoms", [shape]), key=lambda p: -p.area)
    return [p for p in parts if p.area > min_area]


def build(size_hint=1024):
    rng = np.random.default_rng(9)
    mat = F.stone(0.32)
    area = 1.0e-5 if size_hint >= 1024 else 2.0e-5
    body = OUTLINE.difference(EYES).difference(MOUTH)
    for i, part in enumerate(parts_of(cut_all(body))):
        dz = 0.0 if i == 0 else rng.uniform(-0.03, 0.004)
        tilt = (0, 0) if i == 0 else tuple(rng.uniform(-0.05, 0.05, 2))
        k = 0.22 if i == 0 else 0.32

        def zf(P, dz=dz, tilt=tilt, k=k):
            return shard(P, k, dz, tilt) + details(P)
        F.plate(f"piece{i}", part, zf, 0.06, 0.008, mat, max_area=area, seg=0.005)

    crest = CREST.difference(GEM.buffer(0.016)).difference(EYES.buffer(0.006))
    for j, part in enumerate(parts_of(cut_all(crest), 0.0005)):
        def cz(P, j=j):
            d = F.dist(P, CREST.exterior)
            prof = np.sqrt(np.clip(d / 0.03, 0, 1))
            return HM(P) + 0.022 + 0.010 * prof - (0.01 if j else 0.0)
        F.plate(f"crest{j}", part, cz, 0.05, 0.007, mat, max_area=area, seg=0.005)

    def gz(P):
        d = F.dist(P, GEM.exterior)
        return HM(P) + 0.026 + 0.016 * np.sqrt(np.clip(d / 0.02, 0, 1))
    F.plate("gem", GEM, gz, 0.03, 0.002, F.onyx(), max_area=area, seg=0.004)

    back = OUTLINE.buffer(-0.03)
    F.plate("void", back, lambda P: np.full(len(P), -1.3), 0.02, 0, F.void(), max_area=0.01)


def scene(res, samples, exposure):
    """Hard light from the upper left that falls off toward the lower right, a cool
    edge light behind the right side, nearly no fill: the mood of the references."""
    sc = F.reset(res, samples)
    sc.view_settings.exposure = exposure
    F.camera(2.5, 0.0)
    F.spot("key", (-2.2, 3.4, 3.2), 2600, 58, 0.9, 0.35, target=(0.25, -0.35, 0))
    F.area("rim", (3.6, 1.0, -1.4), 520, 0.6, 3.2, color=(0.86, 0.92, 1.0))
    F.area("rimL", (-3.8, 2.4, -1.0), 160, 0.6, 3.0, color=(0.86, 0.92, 1.0))
    F.area("top", (0.0, 4.2, 1.0), 120, 3.0, 0.8)
    F.world(0.02)
    return sc


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/iron"
    res = int(sys.argv[2]) if len(sys.argv) > 2 else 768
    scene(res, 96 if res >= 1024 else 64, 0.0)
    build(res)
    F.render(f"{out}/iron.png")
