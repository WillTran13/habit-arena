#!/usr/bin/env python3
"""
The Habit Arena logo: a four-point star (a compass rose) inside a ring broken at the four
compass points, with a bead in each break. Will picked the design on November 23, 2026; this
file draws it as exact geometry so every size comes from one source.

    python3 apple/Art/logo.py              rebuild every logo file in the repo (needs rsvg-convert)
    python3 apple/Art/logo.py --out DIR    the same files under DIR instead, to look first

What it writes: the Mac icon (apple/Art/AppIcon.svg and the AppIcon set, 16 to 1024 px), the
iPhone icon, the logo on the iPhone's first screen (AppLogo), the README logo, GitHub's
social preview card, and the plain one-color marks (apple/Art/logo/). The menu bar draws the
"small" mark in code (MenuBar.swift, MenuBarIcon.drawCrest) with the same numbers as GEO.
The social card uses the Cinzel and Inter fonts; install them first (Cinzel is in
apple/HabitArena/Resources/Fonts) or the PNG falls back to another font.

Two levels of detail:
  full   ring, 4 beads, the star, 4 small diagonal points, 4 diagonal dots (64 px and up)
  small  ring, 4 beads and the star only, with a thicker ring (the menu bar, 16 and 32 px)

Finishes: mono (one color, for templates and docs) and gold (the app icons: gold metal, the
star's points lit half and half like a classic compass rose, a teal gem at the center).
"""
import math
import os
import shutil
import subprocess
import sys

# ── Geometry, in a 1000 box centered on (500, 500) ─────────────────────────────
GEO = {
    "full":  dict(ring=380, thick=60, bead=40, clear=30, tip=302, waist=78,
                  shard=(146, 184, 26, 244), dot=(286, 22), pin=34),
    "small": dict(ring=372, thick=96, bead=60, clear=46, tip=296, waist=112,
                  shard=None, dot=None, pin=0),
}
CARD = [-90, 0, 90, 180]          # north, east, south, west (SVG angles, y down)
DIAG = [-45, 45, 135, 225]


def pol(r, deg, c=500.0):
    a = math.radians(deg)
    return (c + r * math.cos(a), c + r * math.sin(a))


def fmt(pts):
    return " ".join(f"{x:.2f},{y:.2f}" for x, y in pts)


def ring_arcs(g):
    """Four arcs between the beads: a filled band from one gap to the next."""
    R, t = g["ring"], g["thick"]
    half = math.degrees((g["bead"] + g["clear"]) / R)
    ro, ri = R + t / 2, R - t / 2
    out = []
    for a in CARD:
        a0, a1 = a + half, a + 90 - half
        p0, p1 = pol(ro, a0), pol(ro, a1)
        q1, q0 = pol(ri, a1), pol(ri, a0)
        out.append(f"M{p0[0]:.2f} {p0[1]:.2f}A{ro} {ro} 0 0 1 {p1[0]:.2f} {p1[1]:.2f}"
                   f"L{q1[0]:.2f} {q1[1]:.2f}A{ri} {ri} 0 0 0 {q0[0]:.2f} {q0[1]:.2f}Z")
    return out


def beads(g, shape):
    R, b = g["ring"], g["bead"]
    out = []
    for a in CARD:
        x, y = pol(R, a)
        if shape == "diamond":
            d = b * 1.18
            out.append(("poly", [(x, y - d), (x + d, y), (x, y + d), (x - d, y)]))
        else:
            out.append(("circle", (x, y, b)))
    return out


def star_facets(g):
    """Eight triangles. Seen from the center toward each tip, the left half is the lit one."""
    waist = {a % 360: pol(g["waist"], a) for a in DIAG}
    c = (500.0, 500.0)
    lit, dark = [], []
    for a in CARD:
        tip = pol(g["tip"], a)
        lit.append([c, waist[(a - 45) % 360], tip])
        dark.append([c, tip, waist[(a + 45) % 360]])
    return lit, dark


def star_outline(g):
    pts = []
    for a in CARD:
        pts.append(pol(g["tip"], a))
        pts.append(pol(g["waist"], a + 45))
    return pts


def shards(g):
    """Four small points on the diagonals, each lit on one half like the star."""
    if not g["shard"]:
        return [], []
    r0, r1, w, r2 = g["shard"]
    lit, dark = [], []
    for a in DIAG:
        ua = math.radians(a)
        u = (math.cos(ua), math.sin(ua))
        v = (-u[1], u[0])
        base = (500 + r0 * u[0], 500 + r0 * u[1])
        mid = (500 + r1 * u[0], 500 + r1 * u[1])
        tip = (500 + r2 * u[0], 500 + r2 * u[1])
        sl = (mid[0] - w * v[0], mid[1] - w * v[1])
        sr = (mid[0] + w * v[0], mid[1] + w * v[1])
        lit.append([base, sl, tip])
        dark.append([base, tip, sr])
    return lit, dark


def dots(g):
    if not g["dot"]:
        return []
    r, s = g["dot"]
    return [pol(r, a) + (s,) for a in DIAG]


# ── SVG writers ───────────────────────────────────────────────────────────────
def mark_mono(detail="full", color="#000", beadshape="circle"):
    g = GEO[detail]
    parts = [f'<path d="{"".join(ring_arcs(g))}"/>']
    for kind, val in beads(g, beadshape):
        parts.append(f'<circle cx="{val[0]:.2f}" cy="{val[1]:.2f}" r="{val[2]}"/>' if kind == "circle"
                     else f'<polygon points="{fmt(val)}"/>')
    parts.append(f'<polygon points="{fmt(star_outline(g))}"/>')
    sl, sd = shards(g)
    for a, b in zip(sl, sd):
        parts.append(f'<polygon points="{fmt([a[0], a[1], a[2], b[2]])}"/>')
    for x, y, s in dots(g):
        parts.append(f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{s}"/>')
    return f'<g fill="{color}">' + "".join(parts) + "</g>"


GOLD_DEFS = """
<linearGradient id="gold" x1="0.15" y1="0.05" x2="0.85" y2="0.95">
  <stop offset="0" stop-color="#FBEFC9"/><stop offset="0.38" stop-color="#E2C78C"/>
  <stop offset="0.7" stop-color="#C8AA6E"/><stop offset="1" stop-color="#8A6A3C"/>
</linearGradient>
<linearGradient id="lit" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#FFF6DC"/><stop offset="1" stop-color="#E4C98E"/>
</linearGradient>
<linearGradient id="shade" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#B8955A"/><stop offset="1" stop-color="#6E5230"/>
</linearGradient>
<radialGradient id="teal" cx="0.38" cy="0.34" r="0.75">
  <stop offset="0" stop-color="#CDFAFA"/><stop offset="0.35" stop-color="#0AC8B9"/>
  <stop offset="0.8" stop-color="#0397AB"/><stop offset="1" stop-color="#005A82"/>
</radialGradient>
<radialGradient id="halo" cx="0.5" cy="0.5" r="0.5">
  <stop offset="0" stop-color="#0AC8B9" stop-opacity="0.30"/>
  <stop offset="0.45" stop-color="#0AC8B9" stop-opacity="0.08"/>
  <stop offset="1" stop-color="#0AC8B9" stop-opacity="0"/>
</radialGradient>
"""


def mark_gold(detail="full", beadshape="circle", halo=True):
    g = GEO[detail]
    p = []
    if halo:
        p.append('<circle cx="500" cy="500" r="330" fill="url(#halo)"/>')
    p.append(f'<path d="{"".join(ring_arcs(g))}" fill="url(#gold)"/>')
    if detail == "full":   # an engraved line just inside the ring
        p.append(f'<circle cx="500" cy="500" r="{g["ring"] - g["thick"] / 2 - 16}" fill="none" '
                 f'stroke="#C8AA6E" stroke-opacity="0.38" stroke-width="5"/>')
    for kind, val in beads(g, beadshape):
        p.append(f'<circle cx="{val[0]:.2f}" cy="{val[1]:.2f}" r="{val[2]}" fill="url(#gold)"/>' if kind == "circle"
                 else f'<polygon points="{fmt(val)}" fill="url(#gold)"/>')
    for x, y, s in dots(g):
        p.append(f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{s}" fill="url(#gold)"/>')
    sl, sd = shards(g)
    for t in sl:
        p.append(f'<polygon points="{fmt(t)}" fill="url(#lit)"/>')
    for t in sd:
        p.append(f'<polygon points="{fmt(t)}" fill="url(#shade)"/>')
    lit, dark = star_facets(g)
    for t in lit:
        p.append(f'<polygon points="{fmt(t)}" fill="url(#lit)"/>')
    for t in dark:
        p.append(f'<polygon points="{fmt(t)}" fill="url(#shade)"/>')
    if g["pin"]:
        p.append(f'<circle cx="500" cy="500" r="{g["pin"] + 9}" fill="url(#gold)"/>')
        p.append(f'<circle cx="500" cy="500" r="{g["pin"]}" fill="url(#teal)"/>')
        p.append(f'<circle cx="{500 - g["pin"] * 0.35:.1f}" cy="{500 - g["pin"] * 0.38:.1f}" r="{g["pin"] * 0.22:.1f}" fill="#FFFFFF" fill-opacity="0.75"/>')
    return "".join(p)


BG_DEFS = """
<radialGradient id="navy" cx="0.5" cy="0.42" r="0.72">
  <stop offset="0" stop-color="#1D2A47"/><stop offset="0.6" stop-color="#0F1628"/><stop offset="1" stop-color="#070B15"/>
</radialGradient>
<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#E9D5A4" stop-opacity="0.55"/><stop offset="0.5" stop-color="#C8AA6E" stop-opacity="0.10"/>
  <stop offset="1" stop-color="#C8AA6E" stop-opacity="0.32"/>
</linearGradient>
<filter id="shadow" x="-20%" y="-20%" width="140%" height="140%">
  <feDropShadow dx="0" dy="14" stdDeviation="18" flood-color="#000" flood-opacity="0.45"/>
</filter>
<filter id="soft" x="-20%" y="-20%" width="140%" height="140%">
  <feDropShadow dx="0" dy="6" stdDeviation="8" flood-color="#000" flood-opacity="0.55"/>
</filter>
"""


def rays(cx, cy, r, n=16, op=0.06, gid="rayfade"):
    """Art deco rays from the mark's center, fading out with distance (a radial gradient)."""
    grad = (f'<radialGradient id="{gid}" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{r}">'
            f'<stop offset="0.15" stop-color="#C8AA6E" stop-opacity="{op}"/>'
            f'<stop offset="1" stop-color="#C8AA6E" stop-opacity="0"/></radialGradient>')
    out = [f"<defs>{grad}</defs>"]
    for i in range(n):
        a0 = math.radians(i * 360 / n - 90 - 2.2)
        a1 = math.radians(i * 360 / n - 90 + 2.2)
        out.append(f'<polygon points="{cx},{cy} {cx + r * math.cos(a0):.1f},{cy + r * math.sin(a0):.1f} '
                   f'{cx + r * math.cos(a1):.1f},{cy + r * math.sin(a1):.1f}" fill="url(#{gid})"/>')
    return "".join(out)


def mac_icon(detail="full", beadshape="circle"):
    """The macOS icon grid: an 824 rounded square centered on a 1024 canvas, with a soft shadow
    (the same template as the earlier icon, which macOS 26 shows without a frame)."""
    k = 0.66 if detail == "full" else 0.72        # the mark's size on the 824 square
    s = 824 * k / 1000
    off = 512 - 500 * s
    clip = '<clipPath id="sq"><rect x="100" y="100" width="824" height="824" rx="185"/></clipPath>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
            f'<defs>{GOLD_DEFS}{BG_DEFS}{clip}</defs>'
            f'<g filter="url(#shadow)"><rect x="100" y="100" width="824" height="824" rx="185" fill="url(#navy)"/></g>'
            f'<g clip-path="url(#sq)">{rays(512, 512, 600, 16, 0.08) if detail == "full" else ""}</g>'
            f'<rect x="101.5" y="101.5" width="821" height="821" rx="183.5" fill="none" stroke="url(#rim)" stroke-width="3"/>'
            f'<g filter="url(#soft)" transform="translate({off:.2f} {off:.2f}) scale({s:.5f})">{mark_gold(detail, beadshape)}</g>'
            f'</svg>')


def ios_icon(beadshape="circle"):
    """iOS: a full square; the system rounds the corners."""
    s = 1024 * 0.62 / 1000
    off = 512 - 500 * s
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
            f'<defs>{GOLD_DEFS}{BG_DEFS}</defs>'
            f'<rect width="1024" height="1024" fill="url(#navy)"/>{rays(512, 512, 760, 16, 0.08)}'
            f'<g filter="url(#soft)" transform="translate({off:.2f} {off:.2f}) scale({s:.5f})">{mark_gold("full", beadshape)}</g>'
            f'</svg>')


def tile_svg():
    """The iPhone icon as a rounded tile with clear corners, for showing inside the app."""
    inner = ios_icon()
    body = inner[inner.index(">") + 1:inner.rindex("</svg>")]
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
            '<defs><clipPath id="tile"><rect width="1024" height="1024" rx="229"/></clipPath></defs>'
            f'<g clip-path="url(#tile)">{body}</g></svg>')


def mono_svg(detail="full", color="#000", beadshape="circle", size=1000):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" width="{size}" height="{size}">'
            f'{mark_mono(detail, color, beadshape)}</svg>')


def gold_mark_svg(detail="full", beadshape="circle", size=1000):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" width="{size}" height="{size}">'
            f'<defs>{GOLD_DEFS}</defs>{mark_gold(detail, beadshape, halo=False)}</svg>')


def social_svg():
    """GitHub's social preview card: 1280 x 640, the mark on the left, the name and one line."""
    s = 380 / 1000
    cx, cy = 330, 320
    off_x, off_y = cx - 500 * s, cy - 500 * s
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1280 640" width="1280" height="640">'
            f'<defs>{GOLD_DEFS}'
            '<radialGradient id="card" cx="0.26" cy="0.5" r="0.85">'
            '<stop offset="0" stop-color="#1D2A47"/><stop offset="0.55" stop-color="#0F1628"/><stop offset="1" stop-color="#070B15"/>'
            '</radialGradient>'
            '<linearGradient id="word" x1="0" y1="0" x2="0" y2="1">'
            '<stop offset="0" stop-color="#FBEFC9"/><stop offset="1" stop-color="#C8AA6E"/></linearGradient>'
            '<filter id="soft" x="-20%" y="-20%" width="140%" height="140%">'
            '<feDropShadow dx="0" dy="6" stdDeviation="8" flood-color="#000" flood-opacity="0.55"/></filter>'
            '</defs>'
            f'<rect width="1280" height="640" fill="url(#card)"/>{rays(cx, cy, 900, 24, 0.07)}'
            f'<g filter="url(#soft)" transform="translate({off_x:.2f} {off_y:.2f}) scale({s})">{mark_gold("full")}</g>'
            '<text x="590" y="296" font-family="Cinzel" font-weight="700" font-size="74" letter-spacing="5" fill="url(#word)">Habit Arena</text>'
            '<rect x="592" y="326" width="132" height="3" fill="#C8AA6E" fill-opacity="0.8"/>'
            '<text font-family="Inter" font-size="34" fill="#D6DAE3">'
            '<tspan x="590" y="384">A habit tracker that plays</tspan><tspan x="590" y="428">like a ranked game.</tspan></text>'
            '<text x="590" y="492" font-family="Inter" font-size="24" fill="#8C95A8">Native Mac and iPhone apps, built in Swift.</text>'
            '</svg>')


LOGO_IMAGESET = """{
  "images" : [
    { "filename" : "app-logo.png", "idiom" : "universal", "scale" : "1x" },
    { "filename" : "app-logo@2x.png", "idiom" : "universal", "scale" : "2x" },
    { "filename" : "app-logo@3x.png", "idiom" : "universal", "scale" : "3x" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
"""

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MAC_SET = "apple/HabitArena/Resources/Assets.xcassets/AppIcon.appiconset"
# The Xcode iPhone app is archived (archive/iphone-lite); its icons stay up to date there.
LITE_SET = "archive/iphone-lite/HabitArenaLite/Assets.xcassets/AppIcon.appiconset"
LITE_LOGO = "archive/iphone-lite/HabitArenaLite/Assets.xcassets/AppLogo.imageset"


def render(svg_path, png_path, w, h=None, opaque=False):
    h = h or w
    subprocess.run(["rsvg-convert", "-w", str(w), "-h", str(h), svg_path, "-o", png_path], check=True)
    if opaque:   # iOS app icons must not have an alpha channel
        from PIL import Image
        Image.open(png_path).convert("RGB").save(png_path)


def build(root):
    """Every logo file, at its place under root (the repo by default)."""
    def path(rel):
        p = os.path.join(root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        return p

    svgs = {
        "apple/Art/AppIcon.svg": mac_icon("full"),
        "apple/Art/logo/mac-icon-small.svg": mac_icon("small"),
        "apple/Art/logo/ios-icon.svg": ios_icon(),
        "apple/Art/logo/app-logo-tile.svg": tile_svg(),
        "apple/Art/logo/mark-gold.svg": gold_mark_svg("full"),
        "apple/Art/logo/mark-mono.svg": mono_svg("full"),
        "apple/Art/logo/mark-mono-small.svg": mono_svg("small"),
        "apple/Art/logo/social-preview.svg": social_svg(),
    }
    for rel, text in svgs.items():
        with open(path(rel), "w") as f:
            f.write(text + "\n")
    with open(path(f"{LITE_LOGO}/Contents.json"), "w") as f:
        f.write(LOGO_IMAGESET)
    if not shutil.which("rsvg-convert"):
        print("SVGs written. For the PNGs, install rsvg-convert (brew install librsvg) and run again.")
        return
    mac = path("apple/Art/AppIcon.svg")
    small = path("apple/Art/logo/mac-icon-small.svg")
    for size in (1024, 512, 256, 128, 64):
        render(mac, path(f"{MAC_SET}/icon_{size}.png"), size)
    for size in (32, 16):    # the small drawing: no diagonal points or dots, a thicker ring
        render(small, path(f"{MAC_SET}/icon_{size}.png"), size)
    render(path("apple/Art/logo/ios-icon.svg"), path(f"{LITE_SET}/AppIcon-1024.png"), 1024, opaque=True)
    for scale, name in ((1, "app-logo.png"), (2, "app-logo@2x.png"), (3, "app-logo@3x.png")):
        render(path("apple/Art/logo/app-logo-tile.svg"), path(f"{LITE_LOGO}/{name}"), 88 * scale)
    render(mac, path("docs/images/logo.png"), 256)
    render(path("apple/Art/logo/social-preview.svg"), path("docs/images/social-preview.png"), 1280, 640, opaque=True)
    print("wrote every logo file under", root)


if __name__ == "__main__":
    args = sys.argv[1:]
    build(os.path.abspath(args[args.index("--out") + 1]) if "--out" in args else ROOT)
