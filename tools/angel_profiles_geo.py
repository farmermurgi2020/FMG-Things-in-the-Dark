"""FMG Things in the Dark - level profile views (front, back, both sides) of every Angel sprite, step 1 of 2.

The sprites are iso views from 30 degrees up, one from each corner of the figure. The rough body they were fitted to
(angel_models.py) and the arms, heads and kneeling robe drawn into them are rebuilt here per pose; for each pixel of a
level view this writes which pixel of each of the four sprites shows the same spot. angel_profiles.py paints them.

  blender -b --factory-startup -P tools/angel_profiles_geo.py -- <pose> <outdir> [px per tile]
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
pose, outdir = sys.argv[sys.argv.index("--") + 1:][:2]
rest = sys.argv[sys.argv.index("--") + 3:]
PPT = int(rest[0]) if rest else 480                 # pixels per tile
SIZE = int(PPT * 1024 / 480)                        # square picture
GROUND = SIZE - int(PPT * 0.05)                     # row the figure stands on


def lib(name):
    g = {"__name__": name + "_lib", "__file__": os.path.join(HERE, name + ".py")}
    with open(g["__file__"], encoding="utf-8") as f:
        exec(compile(f.read(), g["__file__"], "exec"), g)
    return g


S, M, A, F, KN = (lib(n) for n in ("angel_sprites", "angel_models", "angel_arms", "angel_face", "angel_kneel"))
with open(os.path.join(HERE, "angel_menace.py"), encoding="utf-8") as f:
    MN = {"__name__": "angel_menace_lib", "S": S, "M": M}
    exec(compile(f.read(), "angel_menace.py", "exec"), MN)

verts, faces, drawn, axis, front_only = [], [], [], [], []


def add(me, dz, part=False, front=False):
    """drawn: where the point was when the sprites were made; verts: where it is on the figure."""
    n = len(verts)
    if part and not front:                           # one of the modelled palms is inside out
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
    me.calc_loop_triangles()
    at = [Vector((v.co.x, v.co.y, v.co.z + dz)) for v in me.vertices]
    drawn.extend(at)
    verts.extend(v + PART_SHIFT if part else v for v in at)
    axis.extend([PART_X if part else BODY_X] * len(at))
    front_only.extend([front] * len(at))
    faces.extend(tuple(n + i for i in t.vertices) for t in me.loop_triangles)


def add_bm(bm, dz=0.0, turn=True):
    if turn:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("part")
    bm.to_mesh(me)
    bm.free()
    add(me, dz)


with open(os.path.join(HERE, "angel_body.py"), encoding="utf-8") as f:
    B = {"__name__": "angel_body_lib", "M": M}
    exec(compile(f.read(), "angel_body.py", "exec"), B)
wing, robe, hooded_head = B["wing"], B["robe"], B["hooded_head"]
BODY_X, PART_X, PART_SHIFT = B["BODY_X"], B["PART_X"], B["PART_SHIFT"]

spec, lean, hip, kneel = None, 0.0, S["HIP_Z"], False
if pose == "pedestal":
    bm = bmesh.new()
    w, h = M["PED"]
    M["box"](bm, Vector((0, 0, h / 2)), (w, w, h))
    add_bm(bm)
else:
    if pose != "calm":
        spec = S["SPRITE_POSES"][pose]
        lean, kneel = spec["lean"], bool(spec.get("kneel3d"))
    eyes = S["triangulate"](S["EYES_PX"])
    down = -S["PED_TOP_Z"]                           # the parts are placed on the figure as it stood on its block
    bm = bmesh.new()
    (M["robe"] if kneel else robe)(bm)               # the kneeling sprites were made from the first robe
    if spec is None or spec["head"] == "hood":
        hooded_head(bm)
    add_bm(bm)
    bm = bmesh.new()
    for side in (-1, 1):
        wing(bm, side)
    add_bm(bm, turn=False)
    if kneel:
        axis = [PART_X + (BODY_X - PART_X) * min(1.0, max(0.0, (v.z - KN["HIP_STAND"]) / 0.05)) for v in verts]
    if spec is None:
        add(A["build"](eyes).data, down, part=True)
    else:
        stone, dark = M["material"]("s", (.5, .5, .5)), M["material"]("d", (.05, .05, .05))
        add(MN["build"](eyes, spec, stone, dark, A, F).data, down, part=True)
        head = bpy.data.objects.get("FMGTitD_ShowHead")
        if spec["head"] == "show" and head:
            add(head.data, down, part=True, front=True)      # from behind the sprites only show it under vanilla's hood

if kneel:
    # the robe drapes over the legs; everything above the waist comes down as one piece
    hip = KN["HIP_KNEEL"]
    verts = [KN["kneel_point"](v) for v in verts]
    drawn = [KN["kneel_point"](v) for v in drawn]


def leaned(v):
    """The same lean as the sprites', but a real turn about the hips (eased in, so the robe doesn't crease)."""
    k = min(1.0, max(0.0, (v.z - hip + 0.1) / 0.2))
    r = Matrix.Rotation(math.radians(lean) * k * k * (3 - 2 * k), 3, 'X')
    p = Vector((v.x, v.y, v.z - hip))
    p = r @ p
    return Vector((p.x, p.y, p.z + hip))


still = verts                                       # as the sprites were projected
posed = [leaned(v) for v in verts] if lean else verts


def normals(vs):
    n = np.zeros((len(vs), 3))
    p, f = np.array([tuple(v) for v in vs]), np.array(faces)
    fn = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    for k in range(3):
        np.add.at(n, f[:, k], fn)
    return p, f, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


ps, fa, ns = normals(still)
pp, _, npd = normals(posed)
bvh_still = BVHTree.FromPolygons(still, faces)
bvh_posed = BVHTree.FromPolygons(posed, faces)

FACE = "SENW"
to_cam = {f: Matrix.Rotation(math.radians(S["FACING_TURN"][f]), 3, 'Z').transposed() @ S["_D"] for f in FACE}
right = {f: Matrix.Rotation(math.radians(S["FACING_TURN"][f]), 3, 'Z').transposed() @ S["_R"] for f in FACE}
upv = {f: Matrix.Rotation(math.radians(S["FACING_TURN"][f]), 3, 'Z').transposed() @ S["_U"] for f in FACE}
PX = S["PX_PER_TILE"]


def sprite_px(p, f):
    """Points as they stood -> pixel in the finished sprite: the game's camera, then the sprite's own 2D lean."""
    x = np.array(axis) + p @ np.array(right[f]) * PX
    y = 224 - p @ np.array(upv[f]) * PX
    if lean and (f in "SE" or pose == "reach"):          # reach is the only one whose back views lean too
        th = math.radians(lean)
        fwd = Vector((0, -1, 0))
        fx, fy = fwd.dot(right[f]) * PX, -fwd.dot(upv[f]) * PX
        yo = y.copy()
        for _ in range(40):
            h = np.maximum(0, (224 - yo) / 78.4 - hip)
            yo = 0.5 * yo + 0.5 * (y + fy * h * math.sin(th) + 78.4 * h * (1 - math.cos(th)))
        h = np.maximum(0, (224 - yo) / 78.4 - hip)
        wide = 1 + 0.22 * (1 - np.clip((224 - yo) / 78.4 / hip, 0, 1))      # the lean step also spread the hem
        x, y = 64 + (x - 64) * wide + fx * h * math.sin(th), yo
    if f in "NW":
        x = np.where(front_only, -999.0, x)
    return x, y


where = {f: np.stack(sprite_px(np.array([tuple(v) for v in drawn]), f), 1) for f in FACE}


os.makedirs(outdir, exist_ok=True)
np.savez(os.path.join(outdir, f"{pose}_mesh.npz"), faces=fa, **where)

VIEWS = {  # looking direction, the picture's right; left / right = the figure's own
    "front": ((0, 1, 0), (1, 0, 0)), "back": ((0, -1, 0), (-1, 0, 0)),
    "left": ((-1, 0, 0), (0, 1, 0)), "right": ((1, 0, 0), (0, -1, 0)),
}
for view, (look, rgt) in VIEWS.items():
    look, rgt = Vector(look), Vector(rgt)
    lo = pp @ np.array(rgt)
    c0, c1 = int(SIZE / 2 + lo.min() * PPT) - 1, int(SIZE / 2 + lo.max() * PPT) + 2
    r0, r1 = int(GROUND - pp[:, 2].max() * PPT) - 1, int(GROUND - pp[:, 2].min() * PPT) + 2
    if c0 < 0 or c1 > SIZE or r0 < 0 or r1 > SIZE:
        print("DOES NOT FIT", pose, view, c0, c1, r0, r1)
    rows, cols, fi, hits = [], [], [], []
    for r in range(max(r0, 0), min(r1, SIZE)):
        z = (GROUND - r - 0.5) / PPT
        for c in range(max(c0, 0), min(c1, SIZE)):
            loc, _, i, _ = bvh_posed.ray_cast(rgt * ((c + 0.5 - SIZE / 2) / PPT) - look * 5 + Vector((0, 0, z)), look)
            if i is not None:
                rows.append(r), cols.append(c), fi.append(i), hits.append(tuple(loc))
    fi, hits = np.array(fi), np.array(hits)
    a, b, c = (pp[fa[fi, k]] for k in range(3))
    v0, v1, v2 = b - a, c - a, hits - a
    d00, d01, d11 = (v0 * v0).sum(1), (v0 * v1).sum(1), (v1 * v1).sum(1)
    d20, d21 = (v2 * v0).sum(1), (v2 * v1).sum(1)
    den = np.maximum(d00 * d11 - d01 * d01, 1e-18)
    u, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
    bc = np.clip(np.stack([1 - u - w, u, w], 1), 0, 1)
    bc /= bc.sum(1, keepdims=True)
    mix = lambda t: (t[fa[fi]] * bc[..., None]).sum(1)
    P, N, NP = mix(ps), mix(ns), mix(npd)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    NP /= np.maximum(np.linalg.norm(NP, axis=1, keepdims=True), 1e-9)
    if pose == "pedestal":                           # hard edges
        q = np.abs(hits / np.array([.33, .33, 10]))
        N = NP = np.tile(-np.array(look), (len(fi), 1))
    out = {"rows": np.array(rows), "cols": np.array(cols), "normal": NP, "pos": P, "size": SIZE,
           "depth": hits @ np.array(look)}
    for f in FACE:
        d = to_cam[f]
        x, y = mix(where[f]).T
        facing = N @ np.array(d)
        seen = np.zeros(len(fi), bool)
        for k in np.where(facing > 0.02)[0]:
            seen[k] = bvh_still.ray_cast(Vector(P[k]) + Vector(N[k]) * 0.012 + d * 0.012, d)[2] is None
        out.update({f"x{f}": x, f"y{f}": y, f"facing{f}": facing, f"seen{f}": seen})
    np.savez(os.path.join(outdir, f"{pose}_{view}.npz"), **out)
    print("GEO", pose, view, len(fi), flush=True)
