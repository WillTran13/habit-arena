"""Stills and motion for the masks: vector layers drawn once, sculpted layers relit every frame.

An Emblem is a stack of layers, back to front:
  svg       vector art, drawn once (rings, auras, gems that do not move)
  glow      vector light whose strength pulses (the ember behind the eyes)
  spin      vector art that turns slowly round a centre (rays, halos)
  sculpt    a sculpted surface, relit every frame: the key light drifts and a sheen sweeps across
  sparkles  four-point glints that twinkle

A loop runs t from 0 to 1. Stills use one chosen t.
"""

import math
import os
import subprocess
import tempfile

import numpy as np
from PIL import Image

from kit import hex_rgb, svg
from porcelain import light_at, sweep_at

BG = "#0A0F1C"


def rasterize(defs, elements, size):
    with tempfile.TemporaryDirectory() as d:
        src, dst = os.path.join(d, "l.svg"), os.path.join(d, "l.png")
        with open(src, "w") as f:
            f.write(svg(1024, defs, elements))
        subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), src, "-o", dst], check=True)
        return np.asarray(Image.open(dst).convert("RGBA"), dtype=np.float32) / 255.0


def over(dst, src, x0=0, y0=0, opacity=1.0):
    """Lay straight-alpha RGBA src onto opaque RGB dst at a pixel offset."""
    H, W = src.shape[:2]
    X0, Y0 = max(0, x0), max(0, y0)
    X1, Y1 = min(dst.shape[1], x0 + W), min(dst.shape[0], y0 + H)
    if X0 >= X1 or Y0 >= Y1:
        return
    s = src[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]
    a = s[..., 3:4] * opacity
    dst[Y0:Y1, X0:X1] = dst[Y0:Y1, X0:X1] * (1 - a) + s[..., :3] * a


def add(dst, src, opacity=1.0):
    """Add light (a glow) onto dst."""
    dst[:] = np.clip(dst + src[..., :3] * src[..., 3:4] * opacity, 0, 1)


def sparkle_sprite(r):
    n = int(r * 4) | 1
    c = n // 2
    y, x = np.mgrid[0:n, 0:n] - c
    x, y = x / r, y / r
    star = np.maximum(np.exp(-np.abs(x) * 3.2) * np.exp(-(y * 9) ** 2), np.exp(-np.abs(y) * 3.2) * np.exp(-(x * 9) ** 2))
    core = np.exp(-(x * x + y * y) * 9)
    return np.clip(star + core, 0, 1)


class Emblem:
    def __init__(self, A, S):
        self.A, self.S = A, S
        self.layers = []

    def svg(self, elements):
        self.layers.append(["svg", elements, {}])

    def glow(self, elements, pulse=0.3, speed=1.0, phase=0.0, add_light=False):
        self.layers.append(["glow", elements, dict(pulse=pulse, speed=speed, phase=phase, add=add_light)])

    def spin(self, elements, center, turns=0.0, step_deg=None):
        """Turn by `turns` of a full circle over one loop (or by one step_deg, so a pattern repeats)."""
        self.layers.append(["spin", elements, dict(center=center, turns=turns, step=step_deg)])

    def sculpt(self, s, mat, relief=1.0):
        s.prepare(relief)
        self.layers.append(["sculpt", (s, mat), {}])

    def sparkles(self, pts):
        """pts: (x, y, size, phase) in canvas units."""
        self.layers.append(["sparkles", pts, {}])


def render(em, size, t, cache=None):
    cache = {} if cache is None else cache
    k = size / 1024.0
    out = np.zeros((size, size, 3), dtype=np.float32)
    out[:] = np.array(hex_rgb(BG)) / 255.0
    L, sweep = light_at(t), sweep_at(t)
    for i, (kind, payload, kw) in enumerate(em.layers):
        if kind in ("svg", "glow", "spin"):
            key = (i, size)
            if key not in cache:
                cache[key] = rasterize(em.A.defs, payload, size)
            img = cache[key]
            if kind == "svg":
                over(out, img)
            elif kind == "glow":
                w = 1 - kw["pulse"] + kw["pulse"] * (0.5 + 0.5 * math.sin(2 * math.pi * (t * kw["speed"] + kw["phase"])))
                w *= 1 + 0.06 * math.sin(2 * math.pi * t * 7.0 + 1.3) * math.sin(2 * math.pi * t * 3.0)
                if kw["add"]:
                    add(out, img, opacity=w)
                else:
                    over(out, img, opacity=min(1.0, w))
            else:
                ang = (kw["step"] * t) if kw["step"] is not None else 360 * kw["turns"] * t
                pil = Image.fromarray((img * 255).astype(np.uint8), "RGBA")
                cx, cy = kw["center"][0] * k, kw["center"][1] * k
                rot = pil.rotate(-ang, resample=Image.BICUBIC, center=(cx, cy))
                over(out, np.asarray(rot, dtype=np.float32) / 255.0)
        elif kind == "sculpt":
            s, mat = payload
            rgba = s.render(mat, L, sweep)
            over(out, rgba, int(round(s.x0 * s.S)), int(round(s.y0 * s.S)))
        elif kind == "sparkles":
            for (x, y, r, ph) in payload:
                o = max(0.0, math.sin(2 * math.pi * (t + ph))) ** 3
                if o < 0.02:
                    continue
                rr = max(2.0, r * k * (0.7 + 0.3 * o))
                spr = sparkle_sprite(rr)
                n = spr.shape[0]
                px, py = int(x * k) - n // 2, int(y * k) - n // 2
                src = np.dstack([np.ones_like(spr), np.ones_like(spr), np.ones_like(spr), spr * o])
                over(out, src, px, py)
    return out


def still(build, path_, size=1024, ss=2, t=0.22):
    em = build(ss * size / 1024.0)
    img = render(em, size * ss, t)
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB")
    if ss != 1:
        im = im.resize((size, size), Image.LANCZOS)
    im.save(path_)
    return path_


def movie(build, path_, size=720, frames=96, fps=24):
    em = build(size / 1024.0)
    cache = {}
    with tempfile.TemporaryDirectory() as d:
        for f in range(frames):
            img = render(em, size, f / frames, cache)
            Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(d, f"f{f:04d}.png"))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(fps), "-i", os.path.join(d, "f%04d.png"),
                        "-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-pix_fmt", "yuv420p", path_], check=True)
    return path_
