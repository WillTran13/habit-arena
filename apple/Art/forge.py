"""Forge: rank emblems built as real 3D objects in Blender and rendered with Cycles.

Each design is a stack of plates. A plate is a 2D outline (a shapely polygon, holes
allowed) lifted into 3D by a height function, given thickness, and bevelled so its
edges catch the light. Units: the mask is about 2 units tall, y points up, +z faces
the camera.

Needs: bpy (Blender as a Python module), numpy, scipy, shapely, triangle, Pillow.
"""
import math

import bpy
import numpy as np
import shapely
import triangle
from PIL import Image
from scipy.ndimage import gaussian_filter
from shapely import affinity
from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union

NAVY = (10, 15, 28)


# ---------------------------------------------------------------- 2D shapes
def mirror(right):
    """Points from top centre down the right side to bottom centre -> whole outline."""
    left = [(-x, y) for x, y in reversed(right[1:-1])]
    return Polygon(right + left)


def flip(p):
    return affinity.scale(p, xfact=-1, origin=(0, 0))


def pair(p):
    return unary_union([p, flip(p)])


def soften(p, r):
    """Round every corner by radius r (outer and inner)."""
    return p.buffer(r, join_style=1).buffer(-2 * r, join_style=1).buffer(r, join_style=1)


def jag(pts, amp, step, seed):
    """Resample a polyline every `step` and push points sideways: a torn, broken line."""
    line = LineString(pts)
    n = max(2, int(line.length / step))
    rng = np.random.default_rng(seed)
    out = []
    for i in range(n + 1):
        p = line.interpolate(i / n, normalized=True)
        q = line.interpolate(min(1, i / n + 0.01), normalized=True)
        tx, ty = q.x - p.x, q.y - p.y
        L = math.hypot(tx, ty) or 1
        off = 0 if i in (0, n) else rng.normal(0, amp)
        out.append((p.x - ty / L * off, p.y + tx / L * off))
    return out


def gap(pts, w):
    return LineString(pts).buffer(w, cap_style=2, join_style=2)


def spline(pts, n=16):
    """Open Catmull-Rom curve through the points (ends kept)."""
    P = np.array(pts, float)
    P = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(P[-2])
    return [tuple(p) for p in out]


def mirror_cornered(right, corners=(), n=16):
    """Like mirror_curve, but the curve keeps a sharp corner at each index in `corners`."""
    cuts = [0] + sorted(corners) + [len(right) - 1]
    half = []
    for a, b in zip(cuts[:-1], cuts[1:]):
        seg = spline(right[a:b + 1], n) if b - a >= 2 else [right[a], right[b]]
        half += seg if not half else seg[1:]
    left = [(-x, y) for x, y in reversed(half[1:-1])]
    return Polygon(half + left)


def smax(values, k):
    return -smin([-v for v in values], k)


def mirror_curve(right, n=16):
    """A smooth right half (top centre -> bottom centre) and its mirror image.
    The top and bottom stay sharp points."""
    half = spline(right, n)
    left = [(-x, y) for x, y in reversed(half[1:-1])]
    return Polygon(half + left)


# ---------------------------------------------------------------- soft maths
def sabs(v, r):
    return np.sqrt(v * v + r * r) - r


def ramp(v, r):
    """Soft max(v, 0): 0 below zero, v above, a round knee of size r."""
    return 0.5 * (v + np.sqrt(v * v + r * r) - r)


def smin(values, k):
    """Soft minimum of several height fields: flat facets with rounded folds of size ~k."""
    from scipy.special import logsumexp
    return -k * logsumexp(-np.stack(values) / k, axis=0)


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def dist(P, geom):
    return shapely.distance(shapely.points(P), geom)


def line_dist(P, a, b):
    """Signed distance from points P to the line a->b (left side positive)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    n = np.array([-d[1], d[0]]) / np.hypot(*d)
    return (P - a) @ n


# ---------------------------------------------------------------- scene
def reset(res=1024, samples=96):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 8
    sc.render.resolution_x = sc.render.resolution_y = res
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "16"
    sc.view_settings.view_transform = "AgX"
    looks = [i.identifier for i in sc.view_settings.bl_rna.properties["look"].enum_items]
    for name in ("AgX - Punchy", "Punchy"):
        if name in looks:
            sc.view_settings.look = name
            break
    return sc


def camera(scale=2.6, y=0.0):
    sc = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = scale
    ob = bpy.data.objects.new("cam", cam)
    ob.location = (0, y, 10)
    sc.collection.objects.link(ob)
    sc.camera = ob
    return ob


def aim(ob, target=(0, 0, 0)):
    from mathutils import Vector
    d = Vector(target) - ob.location
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def area(name, loc, power, size, size_y=None, color=(1, 1, 1), target=(0, 0, 0)):
    lt = bpy.data.lights.new(name, "AREA")
    lt.energy = power
    lt.color = color
    if size_y:
        lt.shape = "RECTANGLE"
        lt.size, lt.size_y = size, size_y
    else:
        lt.size = size
    ob = bpy.data.objects.new(name, lt)
    ob.location = loc
    bpy.context.scene.collection.objects.link(ob)
    aim(ob, target)
    return ob


def spot(name, loc, power, angle_deg, blend, radius, target=(0, 0, 0), color=(1, 1, 1)):
    lt = bpy.data.lights.new(name, "SPOT")
    lt.energy = power
    lt.spot_size = math.radians(angle_deg)
    lt.spot_blend = blend
    lt.shadow_soft_size = radius
    lt.color = color
    ob = bpy.data.objects.new(name, lt)
    ob.location = loc
    bpy.context.scene.collection.objects.link(ob)
    aim(ob, target)
    return ob


def world(sky=0.03):
    """A dark world, a little brighter overhead (seen only in reflections and as fill)."""
    w = bpy.data.worlds.new("world")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1
    mr.inputs["From Max"].default_value = 1
    nt.links.new(sep.outputs["Y"], mr.inputs["Value"])
    cr = nt.nodes.new("ShaderNodeValToRGB")
    cr.color_ramp.elements[0].position = 0.35
    cr.color_ramp.elements[0].color = (0.002, 0.002, 0.003, 1)
    cr.color_ramp.elements[1].color = (sky, sky * 1.1, sky * 1.4, 1)
    nt.links.new(mr.outputs[0], cr.inputs[0])
    bg = nt.nodes.new("ShaderNodeBackground")
    nt.links.new(cr.outputs[0], bg.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(bg.outputs[0], out.inputs[0])


def studio(key=1.0, rim=1.0, fill=1.0, top=1.0, key_loc=(-3.2, 3.0, 4.2), key_size=(3.2, 2.2), sky=0.12, rim_l=1.0):
    """Product-shot lighting for metal: a big soft key at the upper left, a weaker
    fill on the right, a strip above, two strips behind for edge light, and a dim
    cool world that is brighter overhead. The camera sees nothing of the world."""
    area("key", key_loc, 1100 * key, *key_size)
    area("fill", (3.6, 0.6, 3.6), 260 * fill, 2.4, 3.0, color=(0.82, 0.88, 1.0))
    area("top", (0.0, 4.4, 1.4), 520 * top, 4.0, 0.7)
    area("rimL", (-4.0, 1.2, -1.2), 700 * rim * rim_l, 0.5, 4.0, color=(0.85, 0.9, 1.0))
    area("rimR", (4.0, 0.4, -1.2), 520 * rim, 0.5, 4.0, color=(0.85, 0.9, 1.0))
    w = bpy.data.worlds.new("studio")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1
    mr.inputs["From Max"].default_value = 1
    nt.links.new(sep.outputs["Y"], mr.inputs["Value"])
    cr = nt.nodes.new("ShaderNodeValToRGB")
    cr.color_ramp.elements[0].position = 0.35
    cr.color_ramp.elements[0].color = (0.004, 0.005, 0.009, 1)
    cr.color_ramp.elements[1].position = 1.0
    cr.color_ramp.elements[1].color = (sky, sky * 1.15, sky * 1.6, 1)
    nt.links.new(mr.outputs[0], cr.inputs[0])
    bg = nt.nodes.new("ShaderNodeBackground")
    nt.links.new(cr.outputs[0], bg.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(bg.outputs[0], out.inputs[0])


# ---------------------------------------------------------------- materials
def _mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    return m, nt, nt.nodes["Principled BSDF"]


def clay(tone=0.42):
    m, nt, b = _mat("clay")
    b.inputs["Base Color"].default_value = (tone, tone, tone * 1.02, 1)
    b.inputs["Roughness"].default_value = 0.55
    b.inputs["Metallic"].default_value = 0.0
    return m


class Graph:
    """A small helper for building shader node graphs by hand."""

    def __init__(self, nt):
        self.nt = nt

    def node(self, kind, **props):
        n = self.nt.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def put(self, sock, v):
        if isinstance(v, (int, float)):
            sock.default_value = v
        elif isinstance(v, tuple):
            sock.default_value = (*v, 1) if len(v) == 3 and sock.type == "RGBA" else v
        else:
            self.nt.links.new(v, sock)

    def math(self, op, a, b=None, clamp=False):
        n = self.node("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.put(n.inputs[0], a)
        if b is not None:
            self.put(n.inputs[1], b)
        return n.outputs[0]

    def remap(self, v, lo, hi, out_lo=0.0, out_hi=1.0, smooth=False):
        n = self.node("ShaderNodeMapRange", clamp=True)
        if smooth:
            n.interpolation_type = "SMOOTHSTEP"
        self.put(n.inputs["Value"], v)
        n.inputs["From Min"].default_value = lo
        n.inputs["From Max"].default_value = hi
        n.inputs["To Min"].default_value = out_lo
        n.inputs["To Max"].default_value = out_hi
        return n.outputs[0]

    def lerp(self, t, a, b):
        return self.math("ADD", self.math("MULTIPLY", self.math("SUBTRACT", 1.0, t), a),
                         self.math("MULTIPLY", t, b))

    def mix(self, t, a, b):
        n = self.node("ShaderNodeMix", data_type="RGBA")
        self.put(n.inputs[0], t)
        self.put([s for s in n.inputs if s.name == "A" and s.type == "RGBA"][0], a)
        self.put([s for s in n.inputs if s.name == "B" and s.type == "RGBA"][0], b)
        return [o for o in n.outputs if o.type == "RGBA"][0]

    def noise(self, vec, scale, detail=4.0, rough=0.55):
        n = self.node("ShaderNodeTexNoise")
        self.put(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        return n.outputs["Fac"]


def iron(heat=None, black=(0.030, 0.032, 0.036), bare=(0.50, 0.50, 0.52),
         hammer=0.06, wear=1.0, name="iron"):
    """Blackened forged iron. The black oxide wears off on raised edges (bright, smooth
    bare metal), soot and a little rust collect in the hollows, hammer blows dimple the
    face. `heat` names a point attribute (0..1): heat colours from a thin oxide film."""
    m, nt, b = _mat(name)
    g = Graph(nt)
    P = g.node("ShaderNodeTexCoord").outputs["Object"]
    geo = g.node("ShaderNodeNewGeometry")
    bev = g.node("ShaderNodeBevel", samples=8)
    bev.inputs["Radius"].default_value = 0.010
    dot = g.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    g.put(dot.inputs[0], bev.outputs["Normal"])
    g.put(dot.inputs[1], geo.outputs["Normal"])
    edge = g.remap(g.math("SUBTRACT", 1.0, dot.outputs["Value"]), 0.004, 0.05)
    ao = g.node("ShaderNodeAmbientOcclusion", samples=8)
    ao.inputs["Distance"].default_value = 0.06
    cav = g.remap(ao.outputs["AO"], 0.95, 0.45)
    brk = g.noise(P, 11.0, 6.0, 0.6)
    worn = g.remap(g.math("ADD", g.math("MULTIPLY", g.math("MULTIPLY", edge, g.math("SUBTRACT", 1.0, cav)), 1.5 * wear),
                          g.math("MULTIPLY", g.math("SUBTRACT", brk, 0.5), 0.9)), 0.35, 0.75, smooth=True)
    big = g.noise(P, 2.4, 3.0, 0.5)
    vor = g.node("ShaderNodeTexVoronoi", feature="SMOOTH_F1")
    g.put(vor.inputs["Vector"], P)
    vor.inputs["Scale"].default_value = 15.0
    vor.inputs["Smoothness"].default_value = 1.0
    bump = g.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = hammer
    bump.inputs["Distance"].default_value = 0.02
    g.put(bump.inputs["Height"], vor.outputs["Distance"])
    fine = g.node("ShaderNodeBump")
    fine.inputs["Strength"].default_value = 0.05
    fine.inputs["Distance"].default_value = 0.004
    g.put(fine.inputs["Height"], g.noise(P, 60.0, 4.0, 0.6))
    g.put(fine.inputs["Normal"], bump.outputs["Normal"])

    dark = g.mix(g.remap(big, 0.3, 0.7), tuple(c * 0.75 for c in black), tuple(c * 1.35 for c in black))
    col = g.mix(worn, dark, bare)
    col = g.mix(g.math("MULTIPLY", cav, 0.65), col, (0.022, 0.013, 0.008))
    rough = g.lerp(worn, g.math("ADD", 0.40, g.math("MULTIPLY", g.math("SUBTRACT", big, 0.5), 0.16)), 0.22)
    rough = g.math("ADD", rough, g.math("MULTIPLY", cav, 0.22))
    metal = g.lerp(worn, 0.75, 1.0)
    if heat:
        h = g.node("ShaderNodeAttribute", attribute_name=heat, attribute_type="GEOMETRY").outputs["Fac"]
        col = g.mix(g.remap(h, 0.0, 0.5), col, bare)
        g.put(b.inputs["Thin Film Thickness"], g.remap(h, 0.0, 1.0, 0.0, 105.0))
        b.inputs["Thin Film IOR"].default_value = 2.4
        rough = g.lerp(g.remap(h, 0.0, 0.6), rough, 0.2)
        metal = g.lerp(g.remap(h, 0.0, 0.5), metal, 1.0)
    g.put(b.inputs["Base Color"], col)
    g.put(b.inputs["Roughness"], rough)
    g.put(b.inputs["Metallic"], metal)
    g.put(b.inputs["Normal"], fine.outputs["Normal"])
    return m


def stone(tone=0.30, name="stone"):
    """Pale weathered grey: matte, scratched and pitted, mottled light and dark,
    near black in every crack and groove, a little lighter on worn edges."""
    m, nt, b = _mat(name)
    g = Graph(nt)
    P = g.node("ShaderNodeTexCoord").outputs["Object"]
    geo = g.node("ShaderNodeNewGeometry")
    bev = g.node("ShaderNodeBevel", samples=8)
    bev.inputs["Radius"].default_value = 0.006
    dot = g.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    g.put(dot.inputs[0], bev.outputs["Normal"])
    g.put(dot.inputs[1], geo.outputs["Normal"])
    edge = g.remap(g.math("SUBTRACT", 1.0, dot.outputs["Value"]), 0.004, 0.05)
    ao = g.node("ShaderNodeAmbientOcclusion", samples=12)
    ao.inputs["Distance"].default_value = 0.08
    cav = g.remap(ao.outputs["AO"], 0.97, 0.30)
    big = g.noise(P, 2.6, 6.0, 0.62)
    mid = g.noise(P, 11.0, 6.0, 0.65)
    vor = g.node("ShaderNodeTexVoronoi", feature="F1")
    g.put(vor.inputs["Vector"], P)
    vor.inputs["Scale"].default_value = 38.0
    pit = g.remap(vor.outputs["Distance"], 0.0, 0.2, 1.0, 0.0)
    pit = g.math("MULTIPLY", pit, g.remap(g.noise(P, 7.0, 2.0), 0.52, 0.68))
    mp = g.node("ShaderNodeMapping")
    g.put(mp.inputs["Vector"], P)
    mp.inputs["Scale"].default_value = (1.0, 13.0, 1.0)
    mp.inputs["Rotation"].default_value = (0, 0, 0.35)
    scr = g.remap(g.noise(mp.outputs["Vector"], 15.0, 3.0, 0.5), 0.63, 0.67)
    scr = g.math("MULTIPLY", scr, g.remap(g.noise(P, 5.0, 2.0), 0.48, 0.6))
    for ang, sc_, seed in ((1.25, 17.0, 3.1), (-0.7, 19.0, 7.7)):
        mp2 = g.node("ShaderNodeMapping")
        g.put(mp2.inputs["Vector"], P)
        mp2.inputs["Location"].default_value = (seed, seed * 0.7, 0)
        mp2.inputs["Scale"].default_value = (1.0, 13.0, 1.0)
        mp2.inputs["Rotation"].default_value = (0, 0, ang)
        s2 = g.remap(g.noise(mp2.outputs["Vector"], sc_, 3.0, 0.5), 0.63, 0.67)
        s2 = g.math("MULTIPLY", s2, g.remap(g.noise(mp2.outputs["Vector"], 3.0, 2.0, 0.5), 0.52, 0.62))
        scr = g.math("MAXIMUM", scr, s2)
    h = g.math("ADD", g.math("MULTIPLY", pit, -1.0), g.math("MULTIPLY", scr, -0.8))
    h = g.math("ADD", h, g.math("MULTIPLY", mid, 0.6))
    bump = g.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.5
    bump.inputs["Distance"].default_value = 0.004
    g.put(bump.inputs["Height"], h)
    t = tone
    base = g.mix(g.remap(big, 0.32, 0.68), (t * 0.55, t * 0.55, t * 0.57), (t * 1.3, t * 1.3, t * 1.32))
    base = g.mix(g.math("MULTIPLY", g.remap(mid, 0.45, 0.75), 0.5), base, (t * 0.5, t * 0.5, t * 0.52))
    base = g.mix(g.math("MULTIPLY", scr, 0.7), base, (t * 0.35, t * 0.35, t * 0.36))
    base = g.mix(g.math("MULTIPLY", edge, 0.7), base, (t * 1.7, t * 1.7, t * 1.7))
    base = g.mix(g.math("MULTIPLY", pit, 0.7), base, (t * 0.25, t * 0.25, t * 0.26))
    base = g.mix(cav, base, (0.004, 0.004, 0.005))
    g.put(b.inputs["Base Color"], base)
    g.put(b.inputs["Roughness"], g.math("ADD", 0.50, g.math("MULTIPLY", big, 0.2)))
    b.inputs["Specular IOR Level"].default_value = 0.5
    b.inputs["Metallic"].default_value = 0.0
    g.put(b.inputs["Normal"], bump.outputs["Normal"])
    return m


def bronze(name="bronze"):
    """Dark hammered bronze: a near-black patina broken into small mosaic cells with
    dark seams, warm bronze showing through on raised edges and high points."""
    m, nt, b = _mat(name)
    g = Graph(nt)
    P = g.node("ShaderNodeTexCoord").outputs["Object"]
    geo = g.node("ShaderNodeNewGeometry")
    bev = g.node("ShaderNodeBevel", samples=8)
    bev.inputs["Radius"].default_value = 0.008
    dot = g.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    g.put(dot.inputs[0], bev.outputs["Normal"])
    g.put(dot.inputs[1], geo.outputs["Normal"])
    edge = g.remap(g.math("SUBTRACT", 1.0, dot.outputs["Value"]), 0.004, 0.05)
    ao = g.node("ShaderNodeAmbientOcclusion", samples=10)
    ao.inputs["Distance"].default_value = 0.08
    cav = g.remap(ao.outputs["AO"], 0.97, 0.4)
    cells = g.node("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
    g.put(cells.inputs["Vector"], P)
    cells.inputs["Scale"].default_value = 55.0
    seam = g.remap(cells.outputs["Distance"], 0.0, 0.06, 1.0, 0.0)
    tile = g.node("ShaderNodeTexVoronoi", feature="F1")
    g.put(tile.inputs["Vector"], P)
    tile.inputs["Scale"].default_value = 55.0
    big = g.noise(P, 3.0, 5.0, 0.6)
    hi = g.noise(P, 9.0, 4.0, 0.6)
    shine = g.remap(g.math("ADD", g.math("MULTIPLY", edge, 1.2), g.math("MULTIPLY", g.math("SUBTRACT", hi, 0.45), 1.6)),
                    0.2, 0.8, smooth=True)
    shine = g.math("MULTIPLY", shine, g.math("SUBTRACT", 1.0, cav))
    patina = g.mix(g.remap(big, 0.3, 0.7), (0.030, 0.020, 0.013), (0.075, 0.050, 0.030))
    col = g.mix(shine, patina, (0.62, 0.40, 0.20))
    col = g.mix(g.math("MULTIPLY", seam, 0.8), col, (0.010, 0.007, 0.005))
    col = g.mix(g.math("MULTIPLY", cav, 0.8), col, (0.006, 0.004, 0.003))
    bump = g.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.003
    g.put(bump.inputs["Height"], g.math("ADD", g.math("MULTIPLY", seam, -1.0),
                                       g.math("MULTIPLY", tile.outputs["Distance"], -0.6)))
    g.put(b.inputs["Base Color"], col)
    g.put(b.inputs["Metallic"], g.lerp(shine, 0.55, 1.0))
    g.put(b.inputs["Roughness"], g.lerp(shine, 0.48, 0.24))
    g.put(b.inputs["Normal"], bump.outputs["Normal"])
    return m


def onyx(name="onyx"):
    m, nt, b = _mat(name)
    b.inputs["Base Color"].default_value = (0.004, 0.004, 0.005, 1)
    b.inputs["Roughness"].default_value = 0.06
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Coat Roughness"].default_value = 0.02
    return m


def void(name="void"):
    m, nt, b = _mat(name)
    b.inputs["Base Color"].default_value = (0.0, 0.0, 0.0, 1)
    b.inputs["Roughness"].default_value = 1.0
    b.inputs["Specular IOR Level"].default_value = 0.0
    return m


def ember_glow(center=(0.0, 0.3), reach=0.75, strength=22.0, name="ember"):
    """The fire behind the mask: white-gold at the heart, orange, then deep red."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    g = Graph(nt)
    P = g.node("ShaderNodeTexCoord").outputs["Object"]
    sep = g.node("ShaderNodeSeparateXYZ")
    g.put(sep.inputs[0], P)
    dx = g.math("SUBTRACT", sep.outputs["X"], center[0])
    dy = g.math("SUBTRACT", sep.outputs["Y"], center[1])
    r = g.math("SQRT", g.math("ADD", g.math("MULTIPLY", dx, dx), g.math("MULTIPLY", dy, dy)))
    flick = g.noise(P, 5.0, 3.0, 0.5)
    t = g.math("ADD", g.math("DIVIDE", r, reach), g.math("MULTIPLY", g.math("SUBTRACT", flick, 0.5), 0.35))
    cr = g.node("ShaderNodeValToRGB")
    els = cr.color_ramp.elements
    els[0].position, els[0].color = 0.0, (1.0, 0.72, 0.32, 1)
    els[1].position, els[1].color = 1.0, (0.10, 0.01, 0.0, 1)
    for pos, c in ((0.22, (1.0, 0.42, 0.08, 1)), (0.55, (0.85, 0.13, 0.015, 1))):
        e = els.new(pos)
        e.color = c
    g.put(cr.inputs[0], t)
    em = g.node("ShaderNodeEmission")
    g.put(em.inputs["Color"], cr.outputs["Color"])
    em.inputs["Strength"].default_value = strength
    out = g.node("ShaderNodeOutputMaterial")
    g.put(out.inputs["Surface"], em.outputs[0])
    return m


def emitter(color=(1.0, 0.32, 0.05), strength=30.0, name="ember"):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (*color, 1)
    em.inputs["Strength"].default_value = strength
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


# ---------------------------------------------------------------- geometry
def triangulate(poly, max_area):
    verts, segs, holes = [], [], []

    def ring(coords):
        pts = list(coords)[:-1]
        s = len(verts)
        verts.extend(pts)
        segs.extend((s + i, s + (i + 1) % len(pts)) for i in range(len(pts)))

    geoms = getattr(poly, "geoms", [poly])
    for g in geoms:
        ring(g.exterior.coords)
        for r in g.interiors:
            ring(r.coords)
            holes.append(Polygon(r).representative_point().coords[0])
    data = {"vertices": np.array(verts), "segments": np.array(segs)}
    if holes:
        data["holes"] = np.array(holes)
    out = triangle.triangulate(data, f"pq28a{max_area:.8f}")
    return out["vertices"], out["triangles"]


def plate(name, poly, zfun, thickness, bevel, mat, max_area=0.0002, seg=0.008,
          attrs=None, bevel_angle=40, bevel_segments=3, even=True):
    """A plate of iron (or clay): outline -> mesh -> height -> thickness -> bevel."""
    poly = poly.segmentize(seg)
    V2, T = triangulate(poly, max_area)
    z = zfun(V2)
    V = np.column_stack([V2, z])
    me = bpy.data.meshes.new(name)
    me.from_pydata(V.tolist(), [], T.tolist())
    me.update()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    for key, fn in (attrs or {}).items():
        a = me.attributes.new(key, "FLOAT", "POINT")
        a.data.foreach_set("value", np.asarray(fn(V2), np.float32))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if mat:
        me.materials.append(mat)
    s = ob.modifiers.new("solid", "SOLIDIFY")
    s.thickness = thickness
    s.offset = -1
    s.use_even_offset = even
    s.use_quality_normals = True
    if bevel:
        b = ob.modifiers.new("bevel", "BEVEL")
        b.limit_method = "ANGLE"
        b.angle_limit = math.radians(bevel_angle)
        b.width = bevel
        b.segments = bevel_segments
        b.use_clamp_overlap = True
        b.harden_normals = True
    return ob


def dome(name, center, r, h, mat, normal=(0, 0, 1)):
    """A rivet head: a squashed half sphere sitting on a surface."""
    from mathutils import Vector
    me = bpy.data.meshes.new(name)
    rings, segs = 6, 20
    verts, faces = [(0, 0, h)], []
    for i in range(1, rings + 1):
        a = (math.pi / 2) * i / rings
        rr, zz = r * math.sin(a), h * math.cos(a)
        for j in range(segs):
            t = 2 * math.pi * j / segs
            verts.append((rr * math.cos(t), rr * math.sin(t), zz))
    for j in range(segs):
        faces.append((0, 1 + j, 1 + (j + 1) % segs))
    for i in range(rings - 1):
        a0, a1 = 1 + i * segs, 1 + (i + 1) * segs
        for j in range(segs):
            faces.append((a0 + j, a1 + j, a1 + (j + 1) % segs, a0 + (j + 1) % segs))
    me.from_pydata(verts, [], faces)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = center
    ob.rotation_euler = Vector(normal).to_track_quat("Z", "Y").to_euler()
    if mat:
        me.materials.append(mat)
    return ob


def surface_normal(zfun, x, y, e=1e-3):
    P = np.array([[x - e, y], [x + e, y], [x, y - e], [x, y + e]])
    z = zfun(P)
    n = np.array([-(z[1] - z[0]) / (2 * e), -(z[3] - z[2]) / (2 * e), 1.0])
    return tuple(n / np.linalg.norm(n))


# ---------------------------------------------------------------- output
def render(path, bloom=0.0, bg=NAVY):
    sc = bpy.context.scene
    raw = path.replace(".png", "-raw.png")
    sc.render.filepath = raw
    bpy.ops.render.render(write_still=True)
    im = np.asarray(Image.open(raw))
    im = im.astype(np.float32) / (65535.0 if im.dtype == np.uint16 else 255.0)
    finish(im, path, bloom, bg)


def finish(im, path, bloom=0.0, bg=NAVY):
    rgb, a = im[..., :3], im[..., 3:4]
    base = np.array(bg, np.float32) / 255.0
    out = rgb * a + base * (1 - a)
    if bloom:
        lum = out.max(axis=2, keepdims=True)
        bright = out * np.clip((lum - 0.62) / 0.38, 0, 1)
        H = out.shape[0]
        glow = sum(w * np.stack([gaussian_filter(bright[..., c], H * s) for c in range(3)], -1)
                   for w, s in ((0.55, 0.004), (0.35, 0.012), (0.25, 0.035)))
        out = 1 - (1 - out) * (1 - np.clip(glow * bloom, 0, 1))
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path)
