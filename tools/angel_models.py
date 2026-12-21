"""FMG Things in the Dark - RM-8 models A1-A3, built in the live Blender.

Run inside Blender:  exec(open(r"<repo>/tools/angel_models.py").read())
Builds collection FMGTitD_Models with:
  FMGTitD_Statue   (A1) calm Angel, hands over the face
  FMGTitD_Menace   (A2) reaching Angel, face bared, fangs
  FMGTitD_Pedestal (A3) empty pedestal with plaque
Units follow vanilla's IsoObject .blend files: 1 Blender unit = 1 tile, Z up, origin at the floor centre of the tile,
front faces -Y. Sizes were measured from the vanilla Angelic Gravestone (location_community_cemetary_01_11):
block 0.64 x 0.64 x 0.65, figure ~1.65 tall. Change the numbers here and re-run; it rebuilds from scratch.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

COLL = "FMGTitD_Models"
FIG_H = 1.56          # figure height (hem to hood top), tiles (fitted)
PED = (0.66, 0.66)    # pedestal width, height (vanilla sprite: a 0.66 cube)
# Shape numbers fitted to the vanilla gravestone outline in all 4 facings (tools/angel_sprites.py compare / fit).
FIT = {
    'w_out': 1.15, 'w_up': 0.95, 'w_spread': 16.25, 'w_root_y': 0.135, 'w_root_z': 0.78, 'w_tilt': 0.02,
    'r_x': 1.08, 'r_y': 1.08,
}


# ------------------------------------------------------------------ helpers

def material(name, rgb, rough=0.9):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1.0)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
    return m


def new_bm():
    return bmesh.new()


def ring_frame(tangent):
    t = tangent.normalized()
    up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
    a = t.cross(up).normalized()
    b = t.cross(a).normalized()
    return a, b


def tube(bm, pts, radii, segs=8, cap_start=True, cap_end=True, squash=1.0):
    """A tube through pts (Vectors) with a radius per point; rings oriented along the path."""
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == len(pts) - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        a, b = ring_frame(t)
        r = radii[i]
        ring = []
        for s in range(segs):
            ang = 2 * math.pi * s / segs
            ring.append(bm.verts.new(p + a * math.cos(ang) * r + b * math.sin(ang) * r * squash))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for s in range(segs):
            bm.faces.new((r0[s], r0[(s + 1) % segs], r1[(s + 1) % segs], r1[s]))
    if cap_start:
        bm.faces.new(list(reversed(rings[0])))
    if cap_end:
        bm.faces.new(rings[-1])
    return rings


def ellipsoid(bm, centre, radii, rot=Matrix.Identity(3), segs=12, rings=8):
    m = Matrix.Diagonal((*radii, 1.0))
    m = rot.to_4x4() @ m
    m = Matrix.Translation(centre) @ m
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def cone(bm, base, tip, r, segs=6):
    t = tip - base
    a, b = ring_frame(t)
    ring = [bm.verts.new(base + a * math.cos(2 * math.pi * s / segs) * r + b * math.sin(2 * math.pi * s / segs) * r)
            for s in range(segs)]
    apex = bm.verts.new(tip)
    for s in range(segs):
        bm.faces.new((ring[s], ring[(s + 1) % segs], apex))
    bm.faces.new(list(reversed(ring)))


def box(bm, centre, size, rot=Matrix.Identity(3)):
    m = Matrix.Translation(centre) @ rot.to_4x4() @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


def to_object(bm, name, coll, mats, mat_index_fn=None):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    for m in mats:
        me.materials.append(m)
    return ob


# ------------------------------------------------------------------ figure parts

def robe(bm, folds=9):
    """Hem to shoulders: elliptical rings with folds that fade towards the waist."""
    prof = [  # z (fraction of FIG_H), rx, ry
        (0.000, 0.270, 0.240), (0.040, 0.255, 0.225), (0.180, 0.215, 0.185), (0.420, 0.180, 0.145),
        (0.580, 0.155, 0.118), (0.660, 0.165, 0.122), (0.740, 0.185, 0.128), (0.800, 0.195, 0.120),
        (0.830, 0.150, 0.100), (0.850, 0.075, 0.070), (0.860, 0.060, 0.060),
    ]
    segs = 40
    dense = []                                   # extra rings between the profile points, for smooth folds
    for (z0, x0, y0), (z1, x1, y1) in zip(prof, prof[1:]):
        steps = max(1, int((z1 - z0) / 0.05))
        for k in range(steps):
            t = k / steps
            dense.append((z0 + (z1 - z0) * t, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
    dense.append(prof[-1])
    rings = []
    for z, rx, ry in dense:
        fold = 0.22 * max(0.0, 1 - z / 0.70) ** 1.4
        ring = []
        for s in range(segs):
            ang = 2 * math.pi * s / segs
            wave = 0.6 * math.sin(folds * ang + 0.4) + 0.4 * math.sin((folds + 6) * ang + 1.3)
            f = 1 + fold * wave
            hem = 0.012 * math.sin(folds * ang + 0.4) if z == 0.0 else 0.0
            ring.append(bm.verts.new((rx * FIT['r_x'] * f * math.cos(ang), ry * FIT['r_y'] * f * math.sin(ang),
                                      z * FIG_H + hem)))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for s in range(segs):
            bm.faces.new((r0[s], r0[(s + 1) % segs], r1[(s + 1) % segs], r1[s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def cowl(bm, centre, r=(0.13, 0.14, 0.155), open_half_deg=62, peak=0.06, back=0.0):
    """A hood shell, open at the front (-Y) over the face and at the neck, with a peak at the top-back."""
    nu, nv = 24, 12
    grid = []
    for j in range(nv + 1):
        th = math.pi * 0.86 * j / nv                       # 0 = top, down to the neck
        row = []
        for i in range(nu):
            ph = 2 * math.pi * i / nu - math.pi / 2         # i = 0 faces -Y (front)
            x = r[0] * math.sin(th) * math.cos(ph)
            y = r[1] * math.sin(th) * math.sin(ph)
            z = r[2] * math.cos(th)
            k = max(0.0, 1 - th / (math.pi * 0.35))
            y += (peak * 0.7 + back) * k
            z += peak * k
            row.append(bm.verts.new(centre + Vector((x, y, z))))
        grid.append(row)
    for j in range(nv):
        th = math.pi * 0.86 * (j + 0.5) / nv
        for i in range(nu):
            ph = 360.0 * (i + 0.5) / nu
            d = min(ph, 360 - ph)                           # degrees from the front
            if th > math.pi * 0.30 and d < open_half_deg:
                continue
            bm.faces.new((grid[j][i], grid[j][(i + 1) % nu], grid[j + 1][(i + 1) % nu], grid[j + 1][i]))


def head(bm, menacing):
    hz = 0.905 * FIG_H
    if menacing:
        # face out of the hood, tilted up and forward
        ellipsoid(bm, Vector((0, -0.045, hz)), (0.085, 0.095, 0.115), segs=14, rings=10)
        ellipsoid(bm, Vector((0, 0.035, hz + 0.02)), (0.118, 0.12, 0.14), segs=14, rings=10)  # hood pushed back
    else:
        ellipsoid(bm, Vector((0, 0.0, hz - 0.005)), (0.08, 0.09, 0.11), segs=14, rings=10)   # face, set back
        cowl(bm, Vector((0, 0.005, hz + 0.01)))
    # hood drape onto the shoulders
    tube(bm, [Vector((0, 0.03, hz - 0.03)), Vector((0, 0.04, hz - 0.13)), Vector((0, 0.03, 0.80 * FIG_H))],
         [0.12, 0.15, 0.17], segs=14, squash=0.8)


def arm(bm, side, shoulder, elbow, wrist, sleeve=(0.055, 0.05, 0.08)):
    s = Vector((side, 1, 1))
    pts = [shoulder * s if False else Vector((shoulder.x * side, shoulder.y, shoulder.z)),
           Vector((elbow.x * side, elbow.y, elbow.z)),
           Vector((wrist.x * side, wrist.y, wrist.z))]
    mid1 = pts[0].lerp(pts[1], 0.5)
    mid2 = pts[1].lerp(pts[2], 0.6)
    tube(bm, [pts[0], mid1, pts[1], mid2, pts[2]], [sleeve[0], sleeve[0], sleeve[1], sleeve[1] * 1.1, sleeve[2]],
         segs=8)
    return pts[2]


def calm_hands(bm):
    hz = 0.905 * FIG_H
    for side in (-1, 1):
        rot = (Matrix.Rotation(math.radians(-15 * side), 3, 'Y') @ Matrix.Rotation(math.radians(10), 3, 'X'))
        ellipsoid(bm, Vector((0.038 * side, -0.115, hz - 0.01)), (0.032, 0.022, 0.075), rot, segs=8, rings=6)


def claw_hand(bm, wrist, reach):
    palm = wrist + reach * 0.05
    ellipsoid(bm, palm, (0.045, 0.05, 0.025), segs=8, rings=6)
    side = 1 if wrist.x > 0 else -1
    for i, off in enumerate((-0.03, -0.01, 0.01, 0.03)):
        base = palm + Vector((off, -0.035, 0.0))
        k1 = base + Vector((off * 0.4, -0.05, 0.015))
        tip = k1 + Vector((0, -0.03, -0.03))
        tube(bm, [base, k1], [0.011, 0.009], segs=5)
        cone(bm, k1, tip, 0.009, segs=5)
    # thumb
    b = palm + Vector((-0.04 * side, -0.01, -0.01))
    cone(bm, b, b + Vector((-0.02 * side, -0.05, 0.02)), 0.011, segs=5)


def menace_face(bm_stone, bm_dark):
    hz = 0.905 * FIG_H
    fy = -0.135
    # open mouth (dark), brow ridge, cheekbones
    ellipsoid(bm_dark, Vector((0, fy + 0.012, hz - 0.055)), (0.042, 0.02, 0.035), segs=10, rings=6)
    ellipsoid(bm_dark, Vector((-0.032, fy + 0.02, hz + 0.025)), (0.017, 0.012, 0.012), segs=8, rings=5)  # eyes
    ellipsoid(bm_dark, Vector((0.032, fy + 0.02, hz + 0.025)), (0.017, 0.012, 0.012), segs=8, rings=5)
    for side in (-1, 1):
        rot = Matrix.Rotation(math.radians(-22 * side), 3, 'Y')
        box(bm_stone, Vector((0.032 * side, fy + 0.005, hz + 0.048)), (0.042, 0.022, 0.014), rot)  # angry brows
    # fangs
    for x in (-0.028, -0.012, 0.012, 0.028):
        long = 0.03 if abs(x) > 0.02 else 0.02
        cone(bm_stone, Vector((x, fy + 0.002, hz - 0.03)), Vector((x * 0.9, fy - 0.004, hz - 0.03 - long)), 0.006, 5)
        cone(bm_stone, Vector((x, fy + 0.002, hz - 0.085)), Vector((x * 0.9, fy - 0.004, hz - 0.085 + long * 0.7)),
             0.005, 5)


def wing(bm, side, spread_deg, lift, size=1.0):
    """Folded stone wing on the back: a flat feathered outline with thickness, root at the shoulder blade."""
    # outline in (out, up), tiles; feather scallops on the trailing edge
    lead = [(0.00, 0.00), (0.05, 0.22), (0.10, 0.34), (0.17, 0.40), (0.23, 0.37), (0.26, 0.26)]
    trail = []
    n = 7
    for i in range(n + 1):
        t = i / n
        out = 0.26 - 0.20 * t
        up = 0.26 - (0.26 + 0.80) * t
        trail.append((out, up))
        if i < n:
            trail.append((out - 0.035 + 0.01, up - 0.075))  # scallop notch
    tail = [(0.04, -0.82), (0.0, -0.55), (-0.02, -0.25)]
    so, su = size * FIT['w_out'], size * FIT['w_up']
    outline = [(o * so, u * su) for o, u in lead + trail + tail]
    root = Vector((0.06 * side, FIT['w_root_y'], FIT['w_root_z'] * FIG_H + lift))
    ang = math.radians(spread_deg)   # 0 = straight out to the side, 90 = straight back
    out_dir = Vector((math.cos(ang) * side, math.sin(ang), 0.0))
    up_dir = Vector((0, FIT['w_tilt'], 1)).normalized()
    nrm = out_dir.cross(up_dir).normalized()
    th = 0.022
    front, back = [], []
    for o, u in outline:
        p = root + out_dir * o + up_dir * u
        front.append(bm.verts.new(p + nrm * th))
        back.append(bm.verts.new(p - nrm * th))
    f1 = bm.faces.new(front)
    f2 = bm.faces.new(list(reversed(back)))
    k = len(outline)
    for i in range(k):
        bm.faces.new((front[i], back[i], back[(i + 1) % k], front[(i + 1) % k]))
    bmesh.ops.triangulate(bm, faces=[f1, f2])
    # layered feathers on both faces: short coverts at the top, long flight feathers below
    rows = ((0.30, 0.10), (0.18, 0.14), (0.04, 0.18), (-0.14, 0.24), (-0.36, 0.30), (-0.58, 0.26))
    for u_row, length in rows:
        width = 0.26 if u_row > 0.2 else 0.06 + 0.20 * (u_row + 0.82) / 1.02
        n_f = max(2, int(width / 0.04))
        for i in range(n_f):
            o = 0.01 + (width - 0.02) * (i + 0.5) / n_f
            for sgn in (1, -1):
                axis_len = (-up_dir * 0.95 + out_dir * 0.15 * (i / n_f)).normalized()
                axis_w = out_dir
                axis_t = nrm * sgn
                rot = Matrix((axis_w, axis_t, axis_len)).transposed()
                c = root + out_dir * o * so + up_dir * (u_row * su) + axis_len * length * su * 0.45 + nrm * sgn * (th + 0.004)
                ellipsoid(bm, c, (0.034 * so, 0.0035, length * su * 0.55), rot, segs=8, rings=4)


# ------------------------------------------------------------------ the three models

def build_statue(coll, stone):
    bm = new_bm()
    robe(bm)
    head(bm, menacing=False)
    sh = Vector((0.17, 0.0, 0.80 * FIG_H))
    for side in (-1, 1):
        arm(bm, side, sh, Vector((0.15, -0.15, 0.66 * FIG_H)), Vector((0.06, -0.13, 0.86 * FIG_H)),
            sleeve=(0.055, 0.055, 0.075))
        wing(bm, side, spread_deg=FIT['w_spread'], lift=0.0)
    calm_hands(bm)
    return to_object(bm, "FMGTitD_Statue", coll, [stone])


def build_menace(coll, stone, dark):
    bm = new_bm()
    robe(bm)
    head(bm, menacing=True)
    sh = Vector((0.17, 0.0, 0.80 * FIG_H))
    for side in (-1, 1):
        w = arm(bm, side, sh, Vector((0.21, -0.22, 0.79 * FIG_H)), Vector((0.19, -0.44, 0.84 * FIG_H)),
                sleeve=(0.055, 0.05, 0.07))
        claw_hand(bm, w, Vector((0, -1, 0)))
        wing(bm, side, spread_deg=10, lift=0.06, size=1.25)
    bm_dark = new_bm()
    menace_face(bm, bm_dark)
    # merge the dark bits in with material index 1
    me_dark = bpy.data.meshes.new("_tmp_dark")
    bm_dark.to_mesh(me_dark)
    bm_dark.free()
    n_before = len(bm.faces)
    bm.from_mesh(me_dark)
    bpy.data.meshes.remove(me_dark)
    bm.faces.ensure_lookup_table()
    for f in bm.faces[n_before:]:
        f.material_index = 1
    return to_object(bm, "FMGTitD_Menace", coll, [stone, dark])


def build_pedestal(coll, stone, brass):
    w, h = PED
    bm = new_bm()
    box(bm, Vector((0, 0, 0.04)), (w, w, 0.08))                         # plinth
    box(bm, Vector((0, 0, h / 2)), (w - 0.06, w - 0.06, h - 0.10))      # body
    box(bm, Vector((0, 0, h - 0.035)), (w - 0.01, w - 0.01, 0.07))      # cap
    box(bm, Vector((0, 0, h + 0.008)), (w - 0.14, w - 0.14, 0.016))     # worn statue footprint
    n_before = len(bm.faces)
    box(bm, Vector((0, -(w - 0.06) / 2 - 0.006, h * 0.52)), (0.30, 0.012, 0.13))   # plaque, front (-Y)
    bm.faces.ensure_lookup_table()
    for f in bm.faces[n_before:]:
        f.material_index = 1
    return to_object(bm, "FMGTitD_Pedestal", coll, [stone, brass])


def finish(ob):
    me = ob.data
    for p in me.polygons:
        p.use_smooth = True
    if hasattr(me, "set_sharp_from_angle"):
        me.set_sharp_from_angle(angle=math.radians(40))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    # quick UVs so a texture can be tried later (A4)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode='OBJECT')


def build():
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    coll = bpy.data.collections.get(COLL)
    if coll is None:
        coll = bpy.data.collections.new(COLL)
        bpy.context.scene.collection.children.link(coll)
    for ob in list(coll.objects):
        me = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if me and me.users == 0:
            bpy.data.meshes.remove(me)
    stone = material("FMGTitD_Stone", (0.55, 0.54, 0.51))
    dark = material("FMGTitD_Dark", (0.05, 0.05, 0.05))
    brass = material("FMGTitD_Brass", (0.45, 0.36, 0.18), 0.5)
    a1 = build_statue(coll, stone)
    a2 = build_menace(coll, stone, dark)
    a3 = build_pedestal(coll, stone, brass)
    for ob in (a1, a2, a3):
        finish(ob)
    a1.location = (1.2, 0, 0)
    a2.location = (2.4, 0, 0)
    a3.location = (3.6, 0, 0)
    out = {}
    for ob in (a1, a2, a3):
        bpy.context.view_layer.update()
        out[ob.name] = {"dims": [round(v, 3) for v in ob.dimensions], "tris": sum(len(p.vertices) - 2 for p in ob.data.polygons)}
    return out


if __name__ != 'angel_models_lib':
    result = build()
