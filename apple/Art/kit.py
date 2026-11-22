"""A small kit for layered vector art: geometry, the app's color math, and SVG helpers.

Every piece is planned on one scale so its proportions agree: radii step by the square
root of the golden ratio from a base radius (scale(k) = R * phi ** (-k / 2)), and angles
follow hex symmetry (multiples of 30 degrees).
"""

import math
import random

PHI = (1 + 5 ** 0.5) / 2


def scale(base, k):
    """The k-th step down (or up, for negative k) of the art's radius scale."""
    return base * PHI ** (-k / 2)


def polar(c, r, deg):
    """A point at radius r and angle deg (0 = right, 90 = down, -90 = up)."""
    a = math.radians(deg)
    return (c[0] + r * math.cos(a), c[1] + r * math.sin(a))


def fmt(p):
    return f"{p[0]:.2f},{p[1]:.2f}"


def poly(points, close=True):
    d = "M" + " L".join(fmt(p) for p in points)
    return d + (" Z" if close else "")


def ring_path(c, r_out, r_in, steps=180):
    """An annulus as one even-odd path."""
    outer = [polar(c, r_out, i * 360 / steps) for i in range(steps)]
    inner = [polar(c, r_in, i * 360 / steps) for i in range(steps)]
    return poly(outer) + " " + poly(inner)


def circle(c, r, **attrs):
    return el("circle", cx=f"{c[0]:.2f}", cy=f"{c[1]:.2f}", r=f"{r:.2f}", **attrs)


def path(d, **attrs):
    return el("path", d=d, **attrs)


def el(tag, body=None, **attrs):
    a = " ".join(f'{k.rstrip("_").replace("_", "-")}="{v}"' for k, v in attrs.items() if v is not None)
    return f"<{tag} {a}>{body}</{tag}>" if body is not None else f"<{tag} {a}/>"


def group(children, **attrs):
    return el("g", "".join(children), **attrs)


# --- Gradients and filters -------------------------------------------------------------

def linear(id_, stops, x1=0, y1=0, x2=1, y2=1, units=None):
    s = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
    u = f' gradientUnits="{units}"' if units else ""
    return f'<linearGradient id="{id_}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"{u}>{s}</linearGradient>'


def radial(id_, stops, cx=0.5, cy=0.5, r=0.5, fx=None, fy=None, units=None):
    s = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
    f = (f' fx="{fx}" fy="{fy}"' if fx is not None else "")
    u = f' gradientUnits="{units}"' if units else ""
    return f'<radialGradient id="{id_}" cx="{cx}" cy="{cy}" r="{r}"{f}{u}>{s}</radialGradient>'


def glow_filter(id_, blur, strength=1.0):
    """The shape, plus a soft blurred copy of itself under it."""
    return (f'<filter id="{id_}" x="-50%" y="-50%" width="200%" height="200%">'
            f'<feGaussianBlur in="SourceGraphic" stdDeviation="{blur}" result="b"/>'
            f'<feComponentTransfer in="b" result="bb"><feFuncA type="linear" slope="{strength}"/></feComponentTransfer>'
            f'<feMerge><feMergeNode in="bb"/><feMergeNode in="SourceGraphic"/></feMerge></filter>')


def blur_filter(id_, blur):
    return (f'<filter id="{id_}" x="-50%" y="-50%" width="200%" height="200%">'
            f'<feGaussianBlur stdDeviation="{blur}"/></filter>')


def grain_filter(id_, freq=0.85, opacity=0.18, seed=3):
    """Fine grain (sand, enamel) laid over the shape's own pixels."""
    return (f'<filter id="{id_}" x="0" y="0" width="100%" height="100%">'
            f'<feTurbulence type="fractalNoise" baseFrequency="{freq}" numOctaves="2" seed="{seed}" result="n"/>'
            f'<feColorMatrix in="n" type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 {opacity} 0" result="g"/>'
            f'<feComposite in="g" in2="SourceAlpha" operator="in" result="gi"/>'
            f'<feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="gi"/></feMerge></filter>')


def svg(size, defs, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">'
            f'<defs>{"".join(defs)}</defs>{"".join(body)}</svg>')


# --- The app's color math (Magic.of in Color+Hex.swift, so the art matches the UI) -----

def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _srgb(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def rgb_hex(rgb):
    return "#" + "".join(f"{max(0, min(255, round(v))):02X}" for v in rgb)


def oklch(h):
    r, g, b = (_lin(v / 255) for v in hex_rgb(h))
    l_ = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m_ = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s_ = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    L = 0.2104542553 * l_ + 0.793617785 * m_ - 0.0040720468 * s_
    A = 1.9779984951 * l_ - 2.428592205 * m_ + 0.4505937099 * s_
    B = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.808675766 * s_
    return L, math.hypot(A, B), math.atan2(B, A)


def _to_rgb(L, C, h):
    A, B = C * math.cos(h), C * math.sin(h)
    l_ = (L + 0.3963377774 * A + 0.2158037573 * B) ** 3
    m_ = (L - 0.1055613458 * A - 0.0638541728 * B) ** 3
    s_ = (L - 0.0894841775 * A - 1.291485548 * B) ** 3
    return [4.0767416621 * l_ - 3.3077115913 * m_ + 0.2309699292 * s_,
            -1.2684380046 * l_ + 2.6097574011 * m_ - 0.3413193965 * s_,
            -0.0041960863 * l_ - 0.7034186147 * m_ + 1.707614701 * s_]


def fit(L, C, h):
    def ok(v):
        return all(-0.0005 <= x <= 1.0005 for x in v)
    lo, hi = 0.0, C
    if ok(_to_rgb(L, C, h)):
        lo = C
    else:
        for _ in range(24):
            mid = (lo + hi) / 2
            if ok(_to_rgb(L, mid, h)):
                lo = mid
            else:
                hi = mid
    return rgb_hex([max(0, min(1, _srgb(max(0, x)))) * 255 for x in _to_rgb(L, lo, h)])


def magic(h):
    """deep, mid, bright, pale: the same four colors Magic.of gives the app, plus two extra
    steps for art (abyss: almost black in the hue; spark: near white in the hue)."""
    _, C, hue = oklch(h)
    c = max(C, 0.1)
    return {
        "abyss": fit(0.2, min(c, 0.07), hue),
        "deep": fit(0.36, min(c, 0.11), hue),
        "mid": fit(0.58, c, hue),
        "bright": fit(0.74, max(c, 0.13), hue),
        "pale": fit(0.94, 0.05, hue),
        "spark": fit(0.985, 0.02, hue),
    }


GOLD = {"spark": "#FFF8E2", "hi": "#F3E0AE", "light": "#E9D5A4", "mid": "#C8AA6E", "low": "#8A6E3F", "dark": "#4E3A1C", "ink": "#2A1D0B"}
NAVY = {"top": "#1A2440", "mid": "#111929", "abyss": "#0A0F1C", "ink": "#060A14"}


def rng(seed):
    return random.Random(seed)
