"""A real human face to build masks on.

The base is MediaPipe's canonical face model (data/canonical_face_model.obj,
Apache License 2.0, https://github.com/google-ai-edge/mediapipe): an average adult
face, 468 points. It is smoothed (subdivided) in Blender and turned into a height
map seen from the front, in mask units: forehead top y = +1, chin y = -1, the nose
tip at z = 0, +z toward the camera.
"""
import os

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree
from scipy.ndimage import distance_transform_edt, map_coordinates

HERE = os.path.dirname(os.path.abspath(__file__))
OBJ = os.path.join(HERE, "data", "canonical_face_model.obj")

# MediaPipe face mesh landmark rings
OVAL = [10, 338, 297, 332, 284, 251, 389, 356, 454, 323, 361, 288, 397, 365, 379, 378, 400, 377,
        152, 148, 176, 149, 150, 136, 172, 58, 132, 93, 234, 127, 162, 21, 54, 103, 67, 109]
EYE_L = [33, 7, 163, 144, 145, 153, 154, 155, 133, 173, 157, 158, 159, 160, 161, 246]
EYE_R = [263, 249, 390, 373, 374, 380, 381, 382, 362, 398, 384, 385, 386, 387, 388, 466]
LIPS_OUT = [61, 146, 91, 181, 84, 17, 314, 405, 321, 375, 291, 409, 270, 269, 267, 0, 37, 39, 40, 185]
LIPS_IN = [78, 95, 88, 178, 87, 14, 317, 402, 318, 324, 308, 415, 310, 311, 312, 13, 82, 81, 80, 191]
NOSE_TIP, TOP, CHIN = 1, 10, 152


def load():
    V, Fc = [], []
    for line in open(OBJ):
        p = line.split()
        if not p:
            continue
        if p[0] == "v":
            V.append([float(a) for a in p[1:4]])
        elif p[0] == "f":
            Fc.append([int(a.split("/")[0]) - 1 for a in p[1:]])
    return np.array(V), Fc


V0, FACES = load()
SCALE = 2.0 / (V0[TOP, 1] - V0[CHIN, 1])
YMID = 0.5 * (V0[TOP, 1] + V0[CHIN, 1])
ZTIP = V0[NOSE_TIP, 2]


def to_mask(v):
    v = np.atleast_2d(v)
    return np.column_stack([v[:, 0] * SCALE, (v[:, 1] - YMID) * SCALE, (v[:, 2] - ZTIP) * SCALE])


VM = to_mask(V0)                     # every landmark in mask units


def ring(idx):
    return [tuple(VM[i, :2]) for i in idx]


class HeightMap:
    """z(x, y) of the smoothed face, sampled on a grid and read back with cubic splines."""

    def __init__(self, step=0.004, levels=3, extent=(1.0, 1.12), slope=0.8):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        me = bpy.data.meshes.new("face")
        me.from_pydata(VM.tolist(), [], FACES)
        ob = bpy.data.objects.new("face", me)
        bpy.context.scene.collection.objects.link(ob)
        sub = ob.modifiers.new("smooth", "SUBSURF")
        sub.levels = levels
        dg = bpy.context.evaluated_depsgraph_get()
        ev = ob.evaluated_get(dg).to_mesh()
        verts = [tuple(v.co) for v in ev.vertices]
        polys = [tuple(p.vertices) for p in ev.polygons]
        tree = BVHTree.FromPolygons(verts, polys)
        ex, ey = extent
        self.xs = np.arange(-ex, ex + 1e-9, step)
        self.ys = np.arange(-ey, ey + 1e-9, step)
        Z = np.full((len(self.ys), len(self.xs)), np.nan)
        from mathutils import Vector
        down = Vector((0, 0, -1))
        for j, y in enumerate(self.ys):
            for i, x in enumerate(self.xs):
                hit = tree.ray_cast(Vector((x, y, 5.0)), down)
                if hit[0] is not None:
                    Z[j, i] = hit[0].z
        miss = np.isnan(Z)
        if miss.any():
            # beyond the face, keep going: the nearest edge height, sloping away
            dist, idx = distance_transform_edt(miss, return_distances=True, return_indices=True)
            Z = Z[tuple(idx)] - slope * dist * step
        self.Z = Z
        self.step = step
        bpy.ops.wm.read_factory_settings(use_empty=True)

    def __call__(self, P):
        P = np.atleast_2d(P)
        ci = (P[:, 0] - self.xs[0]) / self.step
        cj = (P[:, 1] - self.ys[0]) / self.step
        return map_coordinates(self.Z, [cj, ci], order=3, mode="nearest")
