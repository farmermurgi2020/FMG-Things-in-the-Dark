"""FMG Things in the Dark - the Weeping Angel's poses as 3D models, built from our own sprites (nothing of anybody else's
model). A detailed body is carved from the measured shapes (angel_body.py), painted with the four sprites, then reduced
to a light game version with the detail baked into its texture.

  blender -b --factory-startup -P tools/angel_model3d.py -- <pose> <out folder> [triangles]
Poses: calm, reach, lunge, kneel, grab, rising (arms, heads and leans as in angel_sprites.SPRITE_POSES).
Units: 1 = 1 tile, Z up, front -Y, origin at the floor centre.
"""
import math
import os
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
SPR = os.path.join(os.path.dirname(HERE), "content", "sprites")
args = sys.argv[sys.argv.index("--") + 1:]
POSE, DIR = args[:2]
NAME = "FMGTitD_Angel" + POSE.capitalize()
OUT, TEX = os.path.join(DIR, NAME + ".blend"), os.path.join(DIR, NAME + ".png")
os.makedirs(DIR, exist_ok=True)
TRIS = int(args[2]) if len(args) > 2 else 6000
T0 = time.time()


def say(*a):
    print(f"MODEL {time.time() - T0:5.1f}s", *a, flush=True)


def lib(name, **have):
    g = {"__name__": name + "_lib", **have}
    with open(os.path.join(HERE, name + ".py"), encoding="utf-8") as f:
        exec(compile(f.read(), name + ".py", "exec"), g)
    return g


bpy.ops.wm.read_factory_settings(use_empty=True)
S, M, A = lib("angel_sprites"), lib("angel_models"), lib("angel_arms")
B = lib("angel_body", M=M)
F, KN = lib("angel_face"), lib("angel_kneel")
MN = lib("angel_menace", S=S, M=M)
SPEC = S["SPRITE_POSES"].get(POSE, {"head": "hood", "lean": 0, "arms": {-1: "eyes", 1: "eyes"}})
KNEEL = bool(SPEC.get("kneel3d"))
DROP = KN["DROP"] if KNEEL else 0.0
HIP = KN["HIP_KNEEL"] if KNEEL else S["HIP_Z"]
LEAN = math.radians(SPEC["lean"])
scene = bpy.context.scene
curve = B["curve"]
EYES = S["triangulate"](S["EYES_PX"]) + Vector((0, 0, -S["PED_TOP_Z"])) + B["PART_SHIFT"]
MIDDLE = Vector((0.028, 0, 0))                # the sprites hold the hands a little to one side; here they come to the middle
EYES = EYES + MIDDLE


# ------------------------------------------------------------------ helpers
def obj(bm, name, turn=True):
    if turn:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


def apply(ob, kind, **kw):
    m = ob.modifiers.new("m", kind)
    for k, v in kw.items():
        setattr(m, k, v)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)
    return ob


def join(obs, name):
    bm = bmesh.new()
    for o in obs:
        bm.from_mesh(o.data)
        bpy.data.objects.remove(o, do_unlink=True)
    return obj(bm, name, turn=False)


def tube(bm, pts, radii, segs=28, steps=10, wrinkle=0.0, waves=5, squash=None):
    """A closed tube through the points, smooth in between, with cloth wrinkles across it."""
    path = curve([tuple(p) + (r,) for p, r in zip(pts, radii)], steps)
    rings, side = [], None
    for i, q in enumerate(path):
        t = Vector(path[min(i + 1, len(path) - 1)][:3] - path[max(i - 1, 0)][:3]).normalized()
        side = (side - t * side.dot(t)).normalized() if side else t.orthogonal().normalized()
        up = t.cross(side)
        k = i / (len(path) - 1)
        ring = []
        for s in range(segs):
            a = 2 * math.pi * s / segs
            w = 2 * math.pi * waves * k + 2.6 * math.sin(a + 3 * k) + 0.9 * math.sin(2 * a + 1)
            w = wrinkle * (1 - 2 * abs(math.sin(w / 2)) ** 0.7) * (0.55 + 0.45 * math.sin(a * 1.0 + 7 * k + 0.6))
            ring.append(bm.verts.new(Vector(q[:3]) + (side * math.cos(a) + up * math.sin(a)) * (q[3] + w)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for s in range(segs):
            bm.faces.new((a[s], a[(s + 1) % segs], b[(s + 1) % segs], b[s]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ the parts
PROFILE = [  # height, half width, half depth above the measured skirt
    (0.78, 0.172, 0.140), (0.88, 0.160, 0.128), (1.00, 0.176, 0.134), (1.12, 0.190, 0.138), (1.20, 0.184, 0.132),
    (1.26, 0.155, 0.118), (1.31, 0.110, 0.098), (1.36, 0.070, 0.070),
]
SKIRT = [(z, w / math.sqrt(2) * 1.06, w / math.sqrt(2) * 0.94) for z, w in zip(B["ROBE_Z"], B["ROBE_W"])]


def robe():
    rows = curve(SKIRT + PROFILE, 11)
    segs = 300
    a = np.arange(segs) / segs * 2 * math.pi
    bm = bmesh.new()
    rings = []
    for z, rx, ry in rows:
        # deep pleats at the hem that die out at the waist: round backs, sharp valleys, uneven widths
        deep = 0.050 * (1 - smooth(0.0, 0.86, z)) ** 1.1 + 0.004
        q = 7.5 * a + 0.55 * np.sin(2 * a + 0.4) + 0.35 * np.sin(3 * a + 1.9) + 0.25 * z * np.sin(a)
        fold = np.abs(np.sin(q)) ** 0.65 - 0.72 + 0.16 * np.sin(23 * a + 2 * np.sin(3 * a))
        r = 1 + deep / rx * fold * (0.75 + 0.25 * np.sin(2 * a + 1))
        rings.append([bm.verts.new((rx * k * math.cos(t), ry * k * math.sin(t), z)) for t, k in zip(a, r)])
    skin(bm, rings)
    return obj(bm, "robe")


def skin(bm, rings, closed=True):
    n = len(rings[0])
    for p, q in zip(rings, rings[1:]):
        for s in range(n):
            bm.faces.new((p[s], p[(s + 1) % n], q[(s + 1) % n], q[s]))
    if closed:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])


def mantle():
    """The short cape over the shoulders: its edge is the ragged line across vanilla's waist, longer at the sides."""
    rows = np.array(curve(PROFILE, 10))
    segs, bm, rings = 240, bmesh.new(), []
    for k in np.linspace(0, 1, 50):
        ring = []
        for s in range(segs):
            t = 2 * math.pi * s / segs
            low = 0.905 - 0.075 * abs(math.cos(t)) ** 1.5 + 0.012 * math.sin(9 * t + 1) + 0.006 * math.sin(17 * t)
            z = low + (1.33 - low) * k
            rx, ry = np.interp(z, rows[:, 0], rows[:, 1]), np.interp(z, rows[:, 0], rows[:, 2])
            out = 0.013 + 0.016 * (1 - k) ** 2 + 0.006 * (1 - k) * math.sin(11 * t + 2 * math.sin(2 * t))
            hang = abs(math.sin(5.5 * t + 0.7 * math.sin(3 * t + 1) + 0.9 * k * math.cos(t))) ** 0.6 - 0.65
            fine_ = math.sin(19 * t + 2 * math.sin(2 * t) + 3 * k)
            out += (0.019 * hang + 0.0035 * fine_) * (1 - k) ** 0.6       # folds hanging from the throat and shoulders
            ring.append(bm.verts.new(((rx + out) * math.cos(t), (ry + out) * math.sin(t), z)))
        rings.append(ring)
    skin(bm, rings)
    return obj(bm, "mantle")


ROWS = [(0.40, 4, 0.055), (0.50, 5, 0.065), (0.63, 5, 0.080), (0.82, 5, 0.110), (1.10, 5, 0.100)]


def feathers(u, v):
    """Height of overlapping feathers at (across, down) on the wing, 0..1. Rows: where the tips end, how many, how round.
    A row lies on top of the one below; every feather rises to its tip and has a groove down the middle."""
    h, taken = np.zeros_like(u), np.zeros(u.shape, bool)
    top = 0.30
    for r, (tip, n, bow) in enumerate(ROWS):
        c = u * n + 0.5 * (r % 2)
        f = (c - np.floor(c)) * 2 - 1                          # -1..1 across one feather
        end = tip - bow * np.abs(f) ** 2.2 - 0.10 * (u - 0.5) + 0.018 * np.sin(5.1 * np.floor(c) + 2 * r)
        here = (v < end) & ~taken
        start = top - 0.10
        rise = np.clip((v - start) / np.maximum(end - start, 1e-3), 0, 1)
        shape = 0.30 + 0.70 * rise - 0.28 * np.exp(-(f / 0.09) ** 2) * rise - 0.40 * np.abs(f) ** 5 + 0.05 * np.sin(26 * v + 9 * np.abs(f))
        h[here] = shape[here]
        taken |= here
        top = tip
    return h * smooth(0.12, 0.42, v)                            # the shoulder of the wing is smooth in the sprites


def wing(side):
    xyz = lambda e: ((e[0] + e[1]) / 2, (e[0] - e[1]) / 2, e[2])
    rows = np.array(curve([xyz(i) + xyz(o) + (b,) for i, o, b in B["WING"]], 24))
    nj, nu = len(rows), 90
    down = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff((rows[:, :3] + rows[:, 3:6]) / 2, axis=0), axis=1))])
    down /= down[-1]
    U, V = np.meshgrid(np.linspace(0, 1, nu + 1), down)
    P = rows[:, None, :3] * (1 - U[..., None]) + rows[:, None, 3:6] * U[..., None]
    P[..., 1] += 4 * U * (1 - U) * rows[:, 6:7]
    end = np.sqrt(np.clip((np.minimum(np.arange(nj), nj - 1 - np.arange(nj)) + 0.6) / 10, 0, 1))[:, None]
    rim = np.clip(np.sin(math.pi * U), 0, 1) ** 0.45
    H = feathers(U, V)
    lead = np.exp(-((U - 0.94) / 0.05) ** 2) * (1 - smooth(0.45, 0.75, V))      # the thick bone along the outer edge
    bm, sheets = bmesh.new(), []
    for face in (1, -1):
        Q = P.copy()
        Q[..., 1] += face * rim * end * (0.013 + 0.010 * U + 0.013 * H + 0.010 * lead)
        sheets.append([[bm.verts.new((x * side, y, z)) for x, y, z in row] for row in Q])
    k, w = sheets
    for g, flip in ((k, side > 0), (w, side < 0)):
        for a, b in zip(g, g[1:]):
            for i in range(nu):
                q = (a[i], a[i + 1], b[i + 1], b[i])
                bm.faces.new(q if flip else q[::-1])
    edge = [(j, 0) for j in range(nj)] + [(nj - 1, i) for i in range(1, nu + 1)] \
        + [(j, nu) for j in range(nj - 2, -1, -1)] + [(0, i) for i in range(nu - 1, 0, -1)]
    for (a, b), (c, d) in zip(edge, edge[1:] + edge[:1]):
        bm.faces.new((k[a][b], k[c][d], w[c][d], w[a][b]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    ob = obj(bm, "wing")
    return ob


def hood():
    """The hood as a shell: crown, a brim that comes to a point over the face, and a drape onto the shoulders."""
    c, (hx, hy, hz) = Vector(B["HOOD_C"]), B["HOOD_SIZE"]
    nu, nv = 160, 90
    bm, grid = bmesh.new(), []
    for j in range(nv + 1):
        k = j / nv
        th = math.pi * 0.62 * min(1, k / 0.72)
        fall = max(0.0, (k - 0.72) / 0.28)
        row = []
        for i in range(nu):
            ph = 2 * math.pi * i / nu - math.pi / 2
            chest = max(0.0, -math.sin(ph)) ** 1.5              # in front it lies flat under the cape
            wide = math.sin(th) * (1 + 0.42 * fall ** 1.3 * (1 - chest) - 0.38 * fall * chest) * (1 + 0.025 * fall * math.sin(7 * ph + 1))
            x, y = hx * wide * math.cos(ph), hy * wide * math.sin(ph)
            z = hz * math.cos(th) + 0.02 * max(0.0, 1 - th / (math.pi * 0.35)) - 0.125 * fall
            f = max(0.0, -y) / hy
            if fall == 0:
                y -= 0.085 * f * min(1.0, max(0.0, (z + 0.07) / 0.12)) * max(0.0, 1 - abs(x) / 0.16)
            row.append(bm.verts.new(c + Vector((x, y, z))))
        grid.append(row)
    for j in range(nv):
        k = (j + 0.5) / nv
        for i in range(nu):
            d = 360 * (i + 0.5) / nu
            half = 54 - 53 * smooth(0.68, 0.90, k)              # the opening closes towards the throat
            d = min(d, 360 - d) / half
            if d < 1 and k > 0.35 + 0.25 * (1 - math.sqrt(1 - d * d)):
                continue
            bm.faces.new((grid[j][i], grid[j][(i + 1) % nu], grid[j + 1][(i + 1) % nu], grid[j + 1][i]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    ob = obj(bm, "hood")
    ob = apply(ob, 'SMOOTH', iterations=6, factor=0.5)
    return apply(ob, 'SOLIDIFY', thickness=0.018, offset=-1)


def face():
    c = Vector((EYES.x * 0.7, -0.045, 1.365))
    bm = bmesh.new()
    M["ellipsoid"](bm, c, (0.066, 0.080, 0.100), segs=40, rings=28)
    M["ellipsoid"](bm, c + Vector((0, -0.055, -0.050)), (0.040, 0.034, 0.048), segs=30, rings=20)      # jaw
    M["ellipsoid"](bm, c + Vector((0, -0.083, -0.012)), (0.011, 0.014, 0.026), segs=20, rings=14)      # nose
    tube(bm, [c + Vector((0, 0.02, -0.05)), Vector((0, 0.0, 1.22))], [0.048, 0.055])
    ob = obj(bm, "face")
    return apply(apply(ob, 'REMESH', mode='VOXEL', voxel_size=0.005), 'SMOOTH', iterations=8)


def hand_shape(bm, wrist, s):
    """One hand laid over the eyes, seen from its back: fingers up and a little fanned, the thumb on the outer side
    (s = +1 the Angel's left hand, thumb to +X; -1 its right hand, thumb to -X)."""
    at = lambda x, y, z: wrist + Vector((s * x, y, z))
    tube(bm, [at(0, 0, -0.03), at(0, -0.002, 0.01)], [0.024, 0.025], segs=20)
    for x, r in ((-0.026, 0.0165), (-0.009, 0.0175), (0.009, 0.0175), (0.025, 0.0165)):       # palm
        tube(bm, [at(x * 0.55, 0, 0.0), at(x * 0.95, -0.004, 0.035), at(x * 1.12, -0.002, 0.066)], [r, r, r * 0.8], segs=16)
    for x, fan, long in ((-0.0345, -0.004, 0.060), (-0.0115, -0.001, 0.075), (0.0115, 0.002, 0.080), (0.0345, 0.005, 0.070)):
        a, b, c = at(x, -0.003, 0.064), at(x + fan * 0.5, -0.007, 0.064 + long * 0.5), at(x + fan, 0.004, 0.064 + long)
        tube(bm, [a, b, c], [0.0112, 0.0104, 0.0086], segs=16)
        for q, r in ((a, 0.0118), (b, 0.0108), (c, 0.0086)):                                   # knuckles, round tip
            M["ellipsoid"](bm, q, (r, r, r), segs=16, rings=10)
    a, b, c = at(0.026, 0.002, 0.012), at(0.052, -0.004, 0.036), at(0.064, 0.002, 0.066)          # thumb
    tube(bm, [a, b, c], [0.0165, 0.0125, 0.0088], segs=16)
    for q, r in ((b, 0.0130), (c, 0.0088)):
        M["ellipsoid"](bm, q, (r, r, r), segs=16, rings=10)


def claw(bm, wrist, along, palm, s, curl):
    """An open clawed hand: spread fingers that hook towards the palm and end in long points; thumb on the inner side."""
    along = along.normalized()
    n = (Vector(palm) - along * Vector(palm).dot(along)).normalized()
    across = along.cross(n).normalized() * s                    # towards the little finger
    at = lambda x, y, z: wrist + across * x + n * y + along * z
    tube(bm, [at(0, 0, -0.03), at(0, 0, 0.012)], [0.024, 0.026], segs=20)
    for x, r in ((-0.026, 0.0165), (-0.009, 0.0175), (0.009, 0.0175), (0.025, 0.0160)):
        tube(bm, [at(x * 0.55, 0, 0.0), at(x * 0.95, -0.004, 0.035), at(x * 1.15, 0, 0.066)], [r, r, r * 0.8], segs=16)
    for x, fan, long in ((-0.036, -0.26, 1.0), (-0.0125, -0.08, 1.12), (0.0125, 0.10, 1.08), (0.036, 0.30, 0.90)):
        d = (along + across * fan).normalized()
        a = at(x, 0, 0.064)
        b = a + d * 0.046 * long - n * 0.004
        d = (d + n * curl * 0.9).normalized()
        c = b + d * 0.036 * long
        d = (d + n * curl * 1.1).normalized()
        e = c + d * 0.040 * long
        tube(bm, [a, b, c, e], [0.0112, 0.0102, 0.0085, 0.0014], segs=16)
        for q, r in ((a, 0.0118), (b, 0.0114), (c, 0.0092)):
            M["ellipsoid"](bm, q, (r, r, r), segs=16, rings=10)
    a, b = at(-0.024, 0.004, 0.012), at(-0.058, 0.010, 0.040)
    c = b + (along * 0.8 - across * 0.45 + n * curl * 0.5).normalized() * 0.034
    e = c + (along * 0.8 + n * curl).normalized() * 0.030
    tube(bm, [a, b, c, e], [0.0165, 0.0125, 0.0092, 0.0014], segs=16)
    for q, r in ((b, 0.0130), (c, 0.0098)):
        M["ellipsoid"](bm, q, (r, r, r), segs=16, rings=10)


def arms():
    sleeves, hands = bmesh.new(), []
    P = A["ARMS"]
    for s, pose in SPEC["arms"].items():
        hb = bmesh.new()
        if pose == "eyes":
            hand = EYES + Vector((s * 0.053, -0.040, P["hand_up"]))
            elbow = EYES + Vector((s * (P["elbow_x"] + 0.012), 0.012, -P["elbow_down"]))
            wrist = hand + Vector((s * 0.004, 0, -P["hand_l"] * 0.55))
            shoulder = Vector((s * 0.155, 0.01, 1.20))
            mid = shoulder.lerp(elbow, 0.55) + Vector((s * 0.022, -0.004, -0.01))
            low_end = elbow + Vector((s * 0.010, 0.045, -0.125))
            tube(hb, [elbow, elbow.lerp(wrist, 0.5), wrist + Vector((0, 0, 0.004))], [0.036, 0.031, 0.0235])
            hand_shape(hb, wrist, s)
        else:
            q = MN["SHOULDER"]
            shoulder = EYES + Vector((s * q[0], q[1], q[2]))
            elbow, wrist = shoulder + Vector(pose["elbow"]), shoulder + Vector(pose["wrist"])
            mid = shoulder.lerp(elbow, 0.55) + Vector((0, 0, 0.012))
            low_end = elbow.lerp(wrist, 0.18) + Vector((0, 0.012, -0.125))
            d = (wrist - elbow).normalized()
            tube(hb, [elbow, elbow.lerp(wrist, 0.5), wrist + d * 0.004], [0.036, 0.031, 0.0235])
            claw(hb, wrist, d, pose["palm"], s, pose["curl"])
        # upper arm, bend and forearm in one sleeve that opens towards the wrist
        tube(sleeves, [shoulder, mid, elbow, elbow.lerp(wrist, 0.30), elbow.lerp(wrist, 0.62)],
             [0.060, 0.060, 0.054, 0.048, 0.057], steps=18, wrinkle=0.0055, waves=5)
        # the loose cloth hanging from the forearm
        tube(sleeves, [elbow.lerp(wrist, 0.35) + Vector((0, 0.022 if pose == "eyes" else 0, 0)),
                       elbow + Vector((s * 0.006, 0.012, -0.03)), low_end], [0.034, 0.046, 0.012], wrinkle=0.004, waves=2)
        hands.append(apply(apply(obj(hb, "hand"), 'REMESH', mode='VOXEL', voxel_size=0.0024), 'SMOOTH', iterations=3))
    a = apply(apply(obj(sleeves, "sleeves"), 'REMESH', mode='VOXEL', voxel_size=0.005), 'SMOOTH', iterations=5)
    return a, hands


def show_head():
    """The approved screaming head with the hood pushed down round the neck."""
    stone, dark = M["material"]("s", (.5, .5, .5)), M["material"]("d", (.05, .05, .05))
    h = F["build_head_meta"](EYES, stone, dark, scale=MN["HEAD_SCALE"])
    h.parent = None
    bm = bmesh.new()
    MN["hood_collar"](EYES, bm)
    collar = apply(apply(obj(bm, "collar"), 'REMESH', mode='VOXEL', voxel_size=0.005), 'SMOOTH', iterations=10)
    return h, collar


def kneel(ob, cloth):
    """Robe: draped over one raised and one lowered knee. Everything above the waist: moved down in one piece."""
    me = ob.data
    c = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", c)
    c = c.reshape(-1, 3)
    if not cloth:
        c[:, 2] -= DROP
    else:
        segs = 300
        rows = len(c) // segs
        new = np.array([tuple(KN["kneel_point"](Vector(v))) for v in c])
        push = (np.hypot(new[:, 0], new[:, 1]) - np.hypot(c[:, 0], c[:, 1])).reshape(rows, segs)
        blur = lambda q, times: [q := 0.5 * q + 0.25 * (np.roll(q, 1, 1) + np.roll(q, -1, 1)) for _ in range(times)][-1]
        legs = push
        push = np.maximum(blur(push, 500), 0.92 * legs)            # the cloth falls from knee and foot like a tent
        push = blur(push, 45)
        for _ in range(8):
            push[1:-1] = 0.5 * push[1:-1] + 0.25 * (push[:-2] + push[2:])
        z = new[:, 2].reshape(rows, segs)
        side = (c[:, 0] / np.maximum(np.hypot(c[:, 0], c[:, 1]), 1e-6)).reshape(rows, segs)
        pleat = np.abs(np.sin(24 * side + 1.2 * np.sin(9 * side) + 1.5 * z)) ** 0.6 - 0.65
        push = push + 0.030 * pleat * smooth(0.03, 0.16, push) * (1 - smooth(0.30, 0.50, z))      # and hangs in pleats
        r = np.maximum(np.hypot(c[:, 0], c[:, 1]), 1e-6)
        k = (r + push.ravel()) / r
        c = np.stack([c[:, 0] * k, c[:, 1] * k, new[:, 2]], 1)
    me.vertices.foreach_set("co", c.ravel())
    me.update()
    return ob


sl, hands = arms()
body, fine = [robe(), mantle(), wing(-1), wing(1), sl], list(hands)          # fine: kept as pieces of their own
if SPEC["head"] == "hood":
    body += [hood(), face()]
else:
    head, collar = show_head()
    body.append(collar)
    fine.append(head)
if KNEEL:
    for o in body + fine:
        kneel(o, o is body[0])
bvh_of = lambda o: BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get())
sleeve_bvh, wing_bvh = bvh_of(sl), [bvh_of(o) for o in body[2:4]]
mouth = []                                                      # the dark throat of the screaming head
if SPEC["head"] == "show":
    mouth = [tuple(head.data.vertices[i].co) for p in head.data.polygons if p.material_index == 1 for i in p.vertices]
high = join(body, NAME + "_Detailed")
apply(high, 'REMESH', mode='VOXEL', voxel_size=0.0040)
apply(high, 'SMOOTH', iterations=2, factor=0.5)

# only what can be seen: drop loose bits
bm = bmesh.new()
bm.from_mesh(high.data)
left, best = set(bm.verts), []
while left:
    v = left.pop()
    isle, todo = [v], [v]
    while todo:
        for e in todo.pop().link_edges:
            for w in e.verts:
                if w in left:
                    left.discard(w)
                    isle.append(w)
                    todo.append(w)
    best.append(isle)
best.sort(key=len, reverse=True)
say("pieces", [len(b) for b in best[:8]])
bmesh.ops.delete(bm, geom=[v for b in best[1:] for v in b], context='VERTS')
bm.to_mesh(high.data)
bm.free()
bm = bmesh.new()                                                 # fresh, or new points take the deleted ones' numbers
for o in [high] + fine:
    bm.from_mesh(o.data)
spans, first = [], sum(len(b) for b in best[:1])                 # which points belong to which piece
spans.append((0, first))
for o in fine:
    spans.append((first, first + len(o.data.vertices)))
    first += len(o.data.vertices)
    bpy.data.objects.remove(o, do_unlink=True)
for f in bm.faces:
    f.material_index = 0
bm.to_mesh(high.data)
bm.free()
me = high.data
for p in me.polygons:
    p.use_smooth = True
n = len(me.vertices)
say("detailed", n, "points", len(me.polygons), "faces")

# ------------------------------------------------------------------ paint every point from the four sprites
P, N = np.empty(n * 3), np.empty(n * 3)
me.vertices.foreach_get("co", P)
me.vertices.foreach_get("normal", N)
P, N = P.reshape(-1, 3), N.reshape(-1, 3)
E = np.empty(len(me.edges) * 2, int)
me.edges.foreach_get("vertices", E)
E = E.reshape(-1, 2)
deg = np.bincount(E.ravel(), minlength=n)


def around(x):
    """Mean of each point's neighbours."""
    return np.stack([(np.bincount(E[:, 0], x[E[:, 1], k], n) + np.bincount(E[:, 1], x[E[:, 0], k], n)) / deg
                     for k in range(x.shape[1])], 1)


piece = np.zeros(n, int)
for k, (a, b) in enumerate(spans):
    piece[a:b] = k
hand = (piece > 0) & (piece <= len(hands))
bare = piece > len(hands)                                        # the screaming head
arm = hand.copy()
for i in np.where((piece == 0) & (P[:, 2] > 0.55))[0]:
    arm[i] = sleeve_bvh.find_nearest(Vector(P[i]), 0.006)[0] is not None
moved = arm | bare                                               # drawn around the tile's middle in the sprites
bvh = BVHTree.FromPolygons([Vector(p) for p in P], [tuple(p.vertices) for p in me.polygons])
col, tot = np.zeros((n, 3)), np.zeros(n)
for f in "SENW":
    im = S["load_rgba"](os.path.join(SPR, f"{'' if POSE == 'calm' else 'pose_'}{POSE}_{f}.png")).astype(float)
    turn = Matrix.Rotation(math.radians(S["FACING_TURN"][f]), 3, 'Z').transposed()
    d, r, u = turn @ S["_D"], turn @ S["_R"], turn @ S["_U"]
    q = P - np.array(B["PART_SHIFT"] + MIDDLE) * moved[:, None]
    axis = np.where(moved, B["PART_X"], B["BODY_X"])
    if KNEEL:
        axis = np.where(P[:, 2] < HIP, B["PART_X"], axis)
    x = axis + q @ np.array(r) * S["PX_PER_TILE"]
    y = 224 - q @ np.array(u) * S["PX_PER_TILE"]
    if LEAN and (f in "SE" or POSE == "reach"):                    # the sprites' own 2D lean and spread hem
        fx_, fy_ = Vector((0, -1, 0)).dot(r) * S["PX_PER_TILE"], -Vector((0, -1, 0)).dot(u) * S["PX_PER_TILE"]
        yo = y.copy()
        for _ in range(40):
            h = np.maximum(0, (224 - yo) / 78.4 - HIP)
            yo = 0.5 * yo + 0.5 * (y + fy_ * h * math.sin(LEAN) + 78.4 * h * (1 - math.cos(LEAN)))
        h = np.maximum(0, (224 - yo) / 78.4 - HIP)
        x = 64 + (x - 64) * (1 + 0.22 * (1 - np.clip((224 - yo) / 78.4 / HIP, 0, 1))) + fx_ * h * math.sin(LEAN)
        y = yo
    x, y = x - 0.5, y - 0.5
    solid = im[..., 3] > 0.9
    core = solid.copy()
    for ax in (0, 1):
        for sh in (1, -1):
            core &= np.roll(solid, sh, ax)                      # not the outermost pixel: background shines through it
    x0, y0 = np.clip(np.floor(x).astype(int), 0, 126), np.clip(np.floor(y).astype(int), 0, 254)
    fx, fy = np.clip(x - x0, 0, 1), np.clip(y - y0, 0, 1)
    c, w = np.zeros((n, 3)), np.zeros(n)
    for dx, dy, k in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)), (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
        ok = k * core[y0 + dy, x0 + dx]
        c += im[y0 + dy, x0 + dx, :3] * ok[:, None]
        w += ok
    c /= np.maximum(w, 1e-6)[:, None]
    look = N @ np.array(d)
    trust = w * np.clip(look, 0, 1) ** 4
    if f in "NW":
        trust[bare] = 0
        if POSE == "calm":
            trust[arm] = 0                                      # the back views still show vanilla's folded arms
    else:
        zz = P[:, 2] + DROP
        trust[(~moved) & (P[:, 1] < 0.075) & (zz > 0.86) & (zz < 1.24)] = 0        # and the chest shows them too
    for i in np.where(trust > 0.01)[0]:
        if bvh.ray_cast(Vector(P[i]) + Vector(N[i]) * 0.012 + d * 0.012, d)[2] is not None:
            trust[i] = 0
        elif P[i][1] > 0.06 and N[i][1] < 0 and any(            # wing next to something in front of it: its edge smears
                bvh.ray_cast(Vector(P[i]) + Vector(N[i]) * 0.012 + d * 0.012 + o, d)[2] is not None
                for o in (r * 0.03, r * -0.03, u * 0.03, u * -0.03)):
            trust[i] = 0
    col += c * trust[:, None]
    tot += trust
known = tot > 0.02
col[known] /= tot[known][:, None]
say(f"painted from the sprites: {known.mean():.0%}")

# the new hands and the head don't line up with the sprites' few finger pixels: they get the sleeves' lit stone, even all over
cloth = col[arm & ~hand & known]
clean = hand | bare
col[clean] = cloth[cloth.mean(1) > np.median(cloth.mean(1))].mean(0)
known |= clean
# the shadow under vanilla's folded arms falls on the new sleeves: not theirs, so it is filled in from around it
known &= ~(arm & ~hand & (col.mean(1) < 0.82 * np.median(cloth.mean(1))))

# where no sprite shows a spot: the colour of the nearest stone, coarser and coarser, then smoothed in
fills = []
for shift in (0.0, 0.31, 0.57, 0.83):                              # four shifted grids, averaged, so no blocks show
    part, todo = col.copy(), ~known
    for size in (0.02, 0.04, 0.08, 0.16, 0.32, 3):
        key = np.floor((P + 5) / size + shift).astype(np.int64)
        key = key[:, 0] * 4_000_000 + key[:, 1] * 2000 + key[:, 2]
        uq, inv = np.unique(key, return_inverse=True)
        m = np.bincount(inv, known, len(uq))
        for k in range(3):
            s = np.bincount(inv, col[:, k] * known, len(uq))
            take = todo & (m[inv] > 3)
            part[take, k] = (s / np.maximum(m, 1))[inv][take]
        todo &= ~(m[inv] > 3)
    fills.append(part)
fills = np.mean(fills, 0)
col[~known] = fills[~known]
for _ in range(150):
    col[~known] = around(col)[~known]
# what no sprite shows is mostly tucked away (inside the hood, behind the hands): darker the less sky it sees
rays = [Vector((math.cos(a) * r, math.sin(a) * r, z)) for r, z, m in ((0.95, 0.3, 6), (0.6, 0.8, 4)) for a in
        (2 * math.pi * (i + 0.5) / m for i in range(m))] + [Vector((0, 0, 1))]
sky = np.ones(n)
for i in np.where(~known | bare)[0]:
    o = Vector(P[i]) + Vector(N[i]) * 0.008
    free = [bvh.ray_cast(o, d, 0.5)[2] is None for d in rays if d.dot(N[i]) > 0.1]
    sky[i] = sum(free) / len(free) if free else 1
for _ in range(6):
    sky = around(sky[:, None])[:, 0]
col *= (0.38 + 0.62 * np.clip(sky * 1.5, 0, 1))[:, None]
# relief: valleys darker, ridges lighter, so feathers, pleats and fingers read without extra triangles
flat = P.copy()
bump = np.zeros(n)
for it in range(46):
    flat = around(flat)
    if it == 45:                                                  # finer mesh, so it takes longer to flatten a finger or nose
        bump += np.clip(((P - flat) * N).sum(1) / 0.004, -1, 1) * clean
    if it in (2, 11):
        bump += np.clip(((P - flat) * N).sum(1) / (0.0022 if it == 2 else 0.007), -1, 1)
col *= np.clip(1 + 0.17 * bump, 0.45, 1.25)[:, None]
sun = np.array([-0.35, -1.0, 1.3]) / 1.677                         # the light the sprites were drawn in, for what they don't show
col *= np.where(clean, 0.62 + 0.50 * np.clip(N @ sun, 0, 1), 1)[:, None]
if mouth:
    from mathutils.kdtree import KDTree
    kd = KDTree(len(mouth))
    for i, c in enumerate(mouth):
        kd.insert(c, i)
    kd.balance()
    for i in np.where(bare)[0]:
        if kd.find(P[i])[2] < 0.0012:
            col[i] = (0.10, 0.09, 0.085)
col = np.clip(col, 0, 1)
if LEAN:                                                          # painted standing straight, now it leans
    k = smooth(-0.10, 0.10, P[:, 2] - HIP) * LEAN
    y, z = P[:, 1].copy(), P[:, 2] - HIP
    P[:, 1], P[:, 2] = y * np.cos(k) - z * np.sin(k), y * np.sin(k) + z * np.cos(k) + HIP
    me.vertices.foreach_set("co", P.ravel())
    me.update()
at = me.color_attributes.new("stone", 'FLOAT_COLOR', 'POINT')
lin = np.where(col <= 0.04045, col / 12.92, ((col + 0.055) / 1.055) ** 2.4)
at.data.foreach_set("color", np.hstack([lin, np.ones((n, 1))]).astype(np.float32).ravel())
say("coloured")


def material(name, image=None, emit=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if image:
        src = nt.nodes.new("ShaderNodeTexImage")
        src.image = image
        nt.nodes.active = src
    else:
        src = nt.nodes.new("ShaderNodeVertexColor")
        src.layer_name = "stone"
    sh = nt.nodes.new("ShaderNodeEmission" if emit else "ShaderNodeBsdfPrincipled")
    if not emit:
        sh.inputs["Roughness"].default_value = 0.95
    nt.links.new(src.outputs["Color"], sh.inputs[0])
    nt.links.new(sh.outputs[0], out.inputs["Surface"])
    return m


# ------------------------------------------------------------------ the light game version
# every piece is reduced on its own, so head and hands keep their detail and the body pays for it
polys = [tuple(p.vertices) for p in me.polygons]
share = [None] + [430] * len(hands) + [1500] * (len(spans) - 1 - len(hands))
share[0] = TRIS - sum(share[1:])
lows = []
for (a, b), want in zip(spans, share):
    part = bpy.data.meshes.new("low")
    fs = [tuple(i - a for i in q) for q in polys if a <= q[0] < b]
    part.from_pydata(P[a:b].tolist(), [], fs)
    part.polygons.foreach_set("use_smooth", [True] * len(fs))
    o = bpy.data.objects.new("low", part)
    scene.collection.objects.link(o)
    lows.append(apply(o, 'DECIMATE', ratio=want / sum(len(q) - 2 for q in fs)))
low = join(lows, NAME + "_Game")
apply(low, 'TRIANGULATE')
for a in list(low.data.color_attributes):
    low.data.color_attributes.remove(a)
say("game version", len(low.data.polygons), "triangles")
bpy.context.view_layer.objects.active = low
low.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.004)
bpy.ops.object.mode_set(mode='OBJECT')

img = bpy.data.images.new(NAME, 1024, 1024)
high.data.materials.clear()
high.data.materials.append(material("bake_from", emit=True))
low.data.materials.clear()
low.data.materials.append(material(NAME + "_Game", img))
scene.render.engine = 'CYCLES'
scene.cycles.samples = 4
high.select_set(True)
bpy.context.view_layer.objects.active = low
bpy.ops.object.bake(type='EMIT', use_selected_to_active=True, cage_extrusion=0.02, max_ray_distance=0.05, margin=8)
img.filepath_raw, img.file_format = TEX, 'PNG'
img.save()
img.pack()
say("texture baked")
high.data.materials.clear()
high.data.materials.append(material(NAME + "_Detailed"))
high.hide_render = low.hide_render = False
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)

# ------------------------------------------------------------------ proof pictures next to the .blend
scene.render.engine = 'BLENDER_WORKBENCH'
sh = scene.display.shading
scene.display.render_aa = '8'
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.type, cam.data.ortho_scale = 'ORTHO', 1.9
scene.render.resolution_x, scene.render.resolution_y = 620, 900
scene.view_settings.view_transform = 'Standard'
scene.render.film_transparent = True
shots = {"front": (0, -1, 0.12), "right": (-1, 0, 0.12), "back": (0, 1, 0.12), "S": (1, -1, 0.816), "quarter": (-0.6, -1, 0.15)}
for ob, tag in ((high, "detailed"), (low, "game")):
    high.hide_render, low.hide_render = ob is not high, ob is not low
    for look in ("clay", "stone"):
        sh.light = 'STUDIO' if look == 'clay' else 'FLAT'
        sh.color_type = 'SINGLE' if look == "clay" else ('VERTEX' if ob is high else 'TEXTURE')
        sh.show_cavity = look == "clay"
        for name, d in shots.items():
            if look == "clay" and (tag == "game" or name in "S"):
                continue
            d = Vector(d).normalized()
            cam.location = Vector((0, 0, 0.84)) + d * 6
            cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
            scene.render.filepath = os.path.join(os.path.dirname(OUT), "proof", f"{POSE}_{tag}_{look}_{name}.png")
            bpy.ops.render.render(write_still=True)
say("done")
