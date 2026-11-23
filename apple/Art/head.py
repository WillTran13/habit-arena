"""Head: the foundation every mask is built on.

A long, slim face with high cheekbones, hollow cheeks, a sharp jaw and a small chin,
inside a full-head shell. It starts from a real face (face.py), so the eyes, nose
and mouth keep human proportions, and is then reshaped:
  - the sides of the face are pulled in (more toward the jaw), the centre is kept;
  - a skull dome rises above the brow;
  - the cheekbones are raised, the cheeks below them hollowed, the temples too;
  - the jaw turns back along a hard edge from the jaw corner to the chin;
  - the edge of the shell rolls away so the head reads as round.

Run:  python3 head.py OUT_DIR [SIZE]     (clay and bronze previews)
"""
import sys

import numpy as np
from scipy.interpolate import CubicSpline
from scipy.ndimage import map_coordinates

import face
import forge as F

# ---------------------------------------------------------------- silhouette (front view)
RIGHT = [(0.0, 1.24), (0.31, 1.19), (0.56, 1.04), (0.72, 0.80), (0.78, 0.55), (0.755, 0.36),
         (0.71, 0.20), (0.64, 0.06), (0.57, -0.10), (0.505, -0.27), (0.460, -0.42),
         (0.36, -0.60), (0.245, -0.75), (0.14, -0.86), (0.055, -0.90), (0.0, -0.905)]
GONION = RIGHT.index((0.460, -0.42))
SY = 0.90                                       # the real face, a little shorter
OUTLINE = F.mirror_cornered(RIGHT, corners=(GONION,), n=10)
JAW = RIGHT[GONION:GONION + 4]                 # jaw corner -> chin


# ---------------------------------------------------------------- reshaping the real face
_W = CubicSpline([-1.1, -0.6, -0.3, 0.0, 0.35, 0.7, 1.1], [0.55, 0.57, 0.61, 0.73, 0.90, 0.94, 0.94],
                 bc_type="clamped")


def wfac(y):
    """How much the sides of the face are pulled in at height y (1 = not at all).
    A smooth curve: a kinked one leaves creases across the cheeks."""
    return _W(np.clip(y, -1.1, 1.1))


def side(ax):
    return F.smoothstep(0.12, 0.58, ax)


def narrow(y):
    """Below the nose the whole lower face, mouth included, is a little narrower."""
    return 1 + 0.18 * F.smoothstep(-0.02, -0.32, y)


def to_canon(P):
    x, y = P[:, 0], P[:, 1] / SY
    m = narrow(y)
    k = m * (1 + (1 / (wfac(y) * m) - 1) * side(np.abs(x)))
    return np.column_stack([x * k, y])


def from_canon(P):
    xc, yc = P[:, 0], P[:, 1]
    m = narrow(yc)
    x = xc.copy()
    for _ in range(16):
        x = xc / (m * (1 + (1 / (wfac(yc) * m) - 1) * side(np.abs(x))))
    return np.column_stack([x, yc * SY])


def mapped(ring, sx=1.0, sy=1.0):
    P = np.array(ring)
    c = P.mean(0)
    P = c + (P - c) * (sx, sy)
    return [tuple(p) for p in from_canon(P)]


def closed(points, n=6):
    pts = list(points) + list(points[:3])
    curve = F.spline(pts, n)
    return F.Polygon(curve[n:n + n * len(points)])


EYE_L = closed(mapped(face.ring(face.EYE_L), 1.35, 2.4))
EYES = F.unary_union([EYE_L, F.flip(EYE_L)])
MOUTH_LINE = closed(mapped(face.ring(face.LIPS_IN), 1.0, 1.0))
_lower = [78, 95, 88, 178, 87, 14, 317, 402, 318, 324, 308]      # inner lip, left corner -> right
_upper = [78, 191, 80, 81, 82, 13, 312, 311, 310, 415, 308]
MOUTH_MID = F.spline([tuple(p) for p in from_canon(
    np.array([(face.VM[i, :2] + face.VM[j, :2]) / 2 for i, j in zip(_lower, _upper)]))], 6)

SKULL = dict(c=(0.0, 0.50, -0.936), r=(0.82, 0.80, 0.681))


# ---------------------------------------------------------------- the surface
class Head:
    """z(x, y) of the foundation head, computed once on a grid."""

    def __init__(self, step=0.004):
        import time
        t = time.time()
        self.hm = face.HeightMap(slope=2.5)
        self.step = step
        self.xs = np.arange(-0.90, 0.90 + 1e-9, step)
        self.ys = np.arange(-0.96, 1.30 + 1e-9, step)
        X, Y = np.meshgrid(self.xs, self.ys)
        P = np.column_stack([X.ravel(), Y.ravel()])
        self.Z = self.compute(P).reshape(X.shape)
        self.close_mouth(X, Y)
        print(f"head surface: {time.time() - t:.1f} s")

    def compute(self, P):
        x, y = P[:, 0], P[:, 1]
        ax = np.abs(x)
        Q = np.column_stack([ax, y])

        zf = self.hm(to_canon(P))                                  # the reshaped real face
        (_, cy, cz), (a, b, c) = SKULL["c"], SKULL["r"]
        e = 1 - (x / a) ** 2 - ((y - cy) / b) ** 2
        zs = cz + c * np.sqrt(np.clip(e, 0, 1))                    # the skull dome
        t = F.smoothstep(0.56, 0.88, y + 0.25 * (x / 0.85) ** 2)    # face below, dome above, along a
        z = (1 - t) * zf + t * zs                                  # hairline curve: no seam

        d = F.dist(Q, F.LineString([(0.40, 0.10), (0.66, 0.23)]))
        taper = F.smoothstep(0.30, 0.48, ax)
        z += 0.035 * taper * np.exp(-(d / 0.065) ** 2)             # high cheekbones, rising to the temples
        a0, a1 = np.array([0.50, 0.0]), np.array([0.31, -0.38])       # under the cheekbone -> mouth corner
        u = np.clip(((Q - a0) @ (a1 - a0)) / ((a1 - a0) @ (a1 - a0)), 0, 1)
        d = np.linalg.norm(Q - (a0 + u[:, None] * (a1 - a0)), axis=1)
        ends = np.sin(np.pi * np.clip(u * 0.85 + 0.12, 0, 1)) ** 0.7
        z -= 0.09 * ends * np.exp(-(d / 0.09) ** 2)                 # sunken cheeks: a slanting trough
        dx, dy = ax - 0.66, y - 0.45
        z -= 0.03 * np.exp(-((dx / 0.10) ** 2 + (dy / 0.15) ** 2))     # temples
        dj = F.dist(Q, F.LineString(JAW))
        z -= 0.9 * np.maximum(F.ramp(0.055 - dj, 0.015), 0)         # the jaw turns back on a firm edge
        z += 0.010 * np.exp(-((dj - 0.06) / 0.02) ** 2)             # with a ridge along the bone
        z += 0.025 * np.exp(-((x / 0.13) ** 2 + ((y + 0.775) / 0.09) ** 2))  # a firm chin
        de = F.dist(P, OUTLINE.exterior)
        z -= 0.18 * (1 - F.smoothstep(0.0, 0.07, de)) ** 2           # the shell rolls away at its rim
        return z

    def close_mouth(self, X, Y):
        """The real face's lips are parted. Fill the gap so the lips meet, then cut a
        fine line where they touch."""
        from scipy.ndimage import gaussian_filter
        P = np.column_stack([X.ravel(), Y.ravel()])
        d = F.dist(P, MOUTH_LINE).reshape(X.shape)
        soft = gaussian_filter(self.Z, 0.018 / self.step)
        w = 1 - F.smoothstep(0.0, 0.03, d)
        Z = (1 - w) * self.Z + w * np.maximum(soft, self.Z)
        line = F.dist(P, F.LineString(MOUTH_MID)).reshape(X.shape)
        self.Z = Z - 0.012 * np.exp(-(line / 0.0045) ** 2) * (1 - F.smoothstep(0.0, 0.02, d))

    def __call__(self, P):
        P = np.atleast_2d(P)
        ci = (P[:, 0] - self.xs[0]) / self.step
        cj = (P[:, 1] - self.ys[0]) / self.step
        return map_coordinates(self.Z, [cj, ci], order=3, mode="nearest")


def foundation(head, mat, size_hint=1024):
    area = 1.2e-5 if size_hint >= 1024 else 2.2e-5
    F.plate("head", OUTLINE.difference(EYES), head, 0.06, 0.006, mat, max_area=area, seg=0.006, even=False)
    F.plate("void", OUTLINE.buffer(-0.06), lambda P: np.full(len(P), -1.6), 0.02, 0, F.void(), max_area=0.01)


def scene(res, samples, exposure, warm=False, turn=0.0):
    import math
    sc = F.reset(res, samples)
    sc.view_settings.exposure = exposure
    cam = F.camera(2.6, 0.17)
    a = math.radians(turn)
    cam.location = (10 * math.sin(a), 0.17, 10 * math.cos(a))
    cam.rotation_euler = (0, a, 0)
    key = (1.0, 0.86, 0.68) if warm else (1.0, 1.0, 1.0)
    F.area("key", (-3.4, 1.9, 1.9), 1250, 1.0, 1.0, color=key)
    F.area("fill", (2.8, 0.2, 3.2), 10, 2.0, 2.0, color=(0.75, 0.82, 1.0))
    F.area("rim", (3.4, 1.2, -1.6), 420, 0.6, 3.6, color=(1.0, 0.9, 0.75) if warm else (0.86, 0.92, 1.0))
    F.area("rimL", (-3.4, 1.6, -1.4), 260, 0.6, 3.6, color=(1.0, 0.9, 0.75) if warm else (0.86, 0.92, 1.0))
    F.area("top", (0.0, 4.4, 0.8), 70, 3.0, 0.8, color=key)
    F.world(0.02)
    return sc


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/head"
    res = int(sys.argv[2]) if len(sys.argv) > 2 else 768
    head = Head()
    for name, turn in (("front", 0.0),):
        scene(res, 96 if res >= 1024 else 64, -1.3, turn=turn)
        foundation(head, F.clay(0.40), res)
        F.render(f"{out}/head-{name}.png", bloom=0.0)
