"""Menacing Weeping Angel head (hood down), after the owner's show stills: tight curls pulled back, heavy furrowed
brow, wide blank eyes with bags, gaunt cheekbones, flared nose, a tall screaming mouth with fangs, a long neck.

Built from simple shapes in centimetres (a real head, about 23 cm tall), fused into one carved surface with a voxel
remesh, then cut (eye sockets, mouth) with a boolean and remeshed again. Scaled to the statue (K units per cm).
Frame: x = the statue's right, y = backwards (face looks -Y), z = up; origin = between the eyes, on the face surface.

Run inside Blender (live MCP):  F = {"__name__": "angel_face_lib"}; exec(open(path).read(), F)
  F["build_head"](origin, stone, dark)  -> object FMGTitD_ShowHead
  F["closeups"](outdir, stone, dark)    -> S/E close-up renders + sprite-size versions
"""
import math
import bmesh
import bpy
from mathutils import Matrix, Vector

K = 0.0083            # statue units per cm (head ~0.19 tall on the 1.56 figure)
VOXEL = 0.25          # cm


def _ell(bm, c, r, rot=None, segs=16, rings=10):
    m = Matrix.Translation(Vector(c))
    if rot is not None:
        m = m @ rot.to_4x4()
    m = m @ Matrix.Diagonal((*r, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def _tube(bm, pts, r0, r1=None, segs=10):
    """A chain of capsules through pts, radius r0 -> r1."""
    r1 = r0 if r1 is None else r1
    n = len(pts) - 1
    for i in range(n + 1):
        r = r0 + (r1 - r0) * i / max(n, 1)
        _ell(bm, pts[i], (r, r, r), segs=segs, rings=6)
    for i in range(n):
        a, b = Vector(pts[i]), Vector(pts[i + 1])
        ra, rb = r0 + (r1 - r0) * i / n, r0 + (r1 - r0) * (i + 1) / n
        t = (b - a)
        if t.length < 1e-6:
            continue
        rot = t.to_track_quat('Z', 'Y').to_matrix()
        m = Matrix.Translation((a + b) / 2) @ rot.to_4x4() @ Matrix.Diagonal(((ra + rb) / 2, (ra + rb) / 2, t.length / 2, 1))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=ra / ((ra + rb) / 2), radius2=rb / ((ra + rb) / 2),
                              depth=2.0, matrix=m)


def _cone(bm, base, tip, r, segs=8):
    base, tip = Vector(base), Vector(tip)
    t = tip - base
    rot = t.to_track_quat('Z', 'Y').to_matrix()
    m = Matrix.Translation((base + tip) / 2) @ rot.to_4x4()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=0.0, depth=t.length, matrix=m)


CRAN_C, CRAN_R = Vector((0, 9.0, 3.0)), Vector((7.4, 9.6, 9.2))


def _cranium_point(az, el, out=0.0):
    """Point on the cranium ellipsoid: az 0 = front (-Y), +90 = right (+X); el up from the centre's height."""
    d = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))
    p = CRAN_C + Vector((d.x * CRAN_R.x, d.y * CRAN_R.y, d.z * CRAN_R.z))
    n = Vector((d.x / CRAN_R.x, d.y / CRAN_R.y, d.z / CRAN_R.z)).normalized()
    return p + n * out


def positives(bm):
    _ell(bm, CRAN_C, CRAN_R, segs=24, rings=16)                                   # cranium
    _ell(bm, (0, 4.2, -4.5), (6.0, 5.2, 7.6), segs=24, rings=16)                 # face mass
    _ell(bm, (0, 3.6, -12.0), (4.8, 4.6, 3.9), segs=20, rings=12)                # dropped jaw / long chin
    for s in (-1, 1):
        # furrowed brow: inner ends pulled down and together
        _ell(bm, (2.7 * s, -0.2, 1.5), (3.1, 1.6, 1.1), Matrix.Rotation(math.radians(-17 * s), 3, 'Y'))
        _ell(bm, (0.7 * s, -0.6, 1.0), (0.9, 1.0, 1.4))                          # the knot between the brows
        _ell(bm, (4.7 * s, 0.4, -2.6), (2.0, 1.8, 1.5))                          # high cheekbone
        _ell(bm, (3.2 * s, 1.5, 0.0), (1.25, 1.1, 1.15), segs=14, rings=10)      # wide blank eyeball
        _tube(bm, [(1.9 * s, 0.35, 0.85), (3.2 * s, 0.1, 1.35), (4.5 * s, 0.5, 0.75)], 0.32)        # upper lid, wide
        _tube(bm, [(2.0 * s, 0.5, -1.35), (3.2 * s, 0.25, -1.7), (4.4 * s, 0.6, -1.25)], 0.3)     # lower lid
        _tube(bm, [(2.2 * s, 0.3, -2.35), (3.3 * s, 0.25, -2.75), (4.4 * s, 0.8, -2.3)], 0.3)     # bag under the eye
        _tube(bm, [(1.9 * s, -2.1, -5.4), (2.9 * s, -1.6, -7.6), (3.7 * s, -0.6, -10.2)], 0.62, 0.45)  # snarl fold
        _ell(bm, (1.55 * s, -1.6, -5.35), (1.05, 1.0, 0.85))                     # flared nostril wing
        _ell(bm, (6.9 * s, 7.6, -1.2), (0.9, 2.0, 2.6))                          # ear (mostly under the curls)
        _tube(bm, [(4.6 * s, 10.5, -5.0), (3.2 * s, 7.0, -14.0), (1.4 * s, 3.5, -21.0)], 0.95, 1.1)  # neck tendon
    _tube(bm, [(0, -1.0, 0.2), (0, -2.1, -2.6), (0, -3.3, -5.0)], 0.95, 1.15)    # nose bridge to tip
    _ell(bm, (0, -3.2, -5.2), (1.15, 1.0, 0.95))                                 # nose tip
    # lips round the screaming mouth (an upright oval ring)
    ring = []
    for i in range(17):
        a = 2 * math.pi * i / 16
        ring.append((3.2 * math.sin(a), -1.45 + 0.45 * abs(math.sin(a)), -9.6 + 4.1 * math.cos(a)))
    _tube(bm, ring, 0.6, segs=8)
    _tube(bm, [(0, 8.5, -6.0), (0, 9.5, -15.0), (0, 10.0, -25.0)], 4.3, 5.4, segs=20)   # long neck
    # tight curls, pulled back off the face; a fuller row along the hairline
    for row, el in enumerate(range(-20, 91, 11)):
        n = max(5, int(26 * math.cos(math.radians(el)) + 0.5))
        for j in range(n):
            az = 2 * math.pi * (j + 0.5 * (row % 2)) / n
            front = math.cos(az)                   # 1 = over the face
            hairline = 22 + 18 * max(front, 0) ** 2   # the hair starts higher above the face
            if el < hairline - 32 * (1 - max(front, 0)) - 8:
                continue
            if el < -12 and front > -0.2:
                continue
            p = _cranium_point(az, math.radians(el), 0.15)
            r = 1.45 if el < hairline + 8 and front > 0.3 else 1.25
            nrm = (p - CRAN_C).normalized()
            _ell(bm, p, (r, r, r * 0.55), nrm.to_track_quat('Z', 'Y').to_matrix(), segs=10, rings=7)
            # each curl gets a small inner turn so it reads as a curl, not a bead
            _ell(bm, p + nrm * 0.45 + Vector((0.3, 0, 0.25)), (0.55, 0.55, 0.35), segs=8, rings=5)
    _ell(bm, (0, 13.5, 6.0), (4.2, 3.8, 3.4))                                    # the curls gathered at the back


def cutters(bm):
    for s in (-1, 1):
        _ell(bm, (3.2 * s, 0.4, -0.05), (1.75, 1.3, 1.35))                       # eye socket around the eyeball
        _ell(bm, (5.2 * s, -1.6, -6.6), (1.5, 1.8, 2.6))                         # hollow cheek
        _ell(bm, (1.3 * s, -3.4, -5.7), (0.42, 0.9, 0.36))                       # nostril
    _ell(bm, (0, -0.2, -9.6), (2.8, 3.4, 3.75), segs=20, rings=14)               # the open mouth
    _ell(bm, (0, -2.0, 3.4), (0.28, 1.2, 1.6))                                   # the frown crease between the brows
    for z in (4.6, 5.9):                                                         # forehead furrows
        _tube(bm, [(-3.4, -0.6, z - 0.4), (0, -1.6, z), (3.4, -0.6, z - 0.4)], 0.22, segs=6)


def teeth(bm):
    """Rows of sharp teeth inside the lips: long fangs at the corners, top and bottom."""
    for row, (z, dz) in enumerate(((-6.4, -1.0), (-13.0, 1.0))):
        for i in range(7):
            x = -2.0 + 4.0 * i / 6
            fang = abs(abs(x) - 1.7) < 0.4
            ln = (2.4 if fang else 1.1) * (1.0 if row == 0 else 0.85)
            y = -0.2 + 0.45 * (x / 2.0) ** 2
            _cone(bm, (x, y, z), (x * 0.92, y - 0.1, z + dz * ln), 0.36 if fang else 0.3)


def _mesh_obj(name, bm, mat=None):
    old = bpy.data.objects.get(name)
    if old:
        me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if me.users == 0:
            bpy.data.meshes.remove(me)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if mat:
        me.materials.append(mat)
    return ob


def _apply(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    if old.users == 0:
        bpy.data.meshes.remove(old)


def _remesh(ob, smooth=0):
    m = ob.modifiers.new("remesh", 'REMESH')
    m.mode = 'VOXEL'
    m.voxel_size = VOXEL
    if smooth:
        s = ob.modifiers.new("smooth", 'SMOOTH')
        s.factor, s.iterations = 0.6, smooth
    _apply(ob)


def build_head(origin, stone, dark, name="FMGTitD_ShowHead"):
    """The head in cm, carved, then scaled by K and placed with its eyes point at origin (statue units)."""
    bm = bmesh.new()
    positives(bm)
    head = _mesh_obj(name, bm)
    _remesh(head)
    cb = bmesh.new()
    cutters(cb)
    cut = _mesh_obj("_FMGTitD_HeadCut", cb)
    _remesh(cut)
    b = head.modifiers.new("cut", 'BOOLEAN')
    b.operation, b.solver, b.object = 'DIFFERENCE', 'EXACT', cut
    _apply(head)
    bpy.data.objects.remove(cut, do_unlink=True)
    _remesh(head, smooth=2)
    for p in head.data.polygons:
        p.use_smooth = True
    head.data.materials.append(stone)
    head.data.materials.append(dark)
    # teeth (too fine for the voxels) and the dark throat, joined in
    tb = bmesh.new()
    teeth(tb)
    n_teeth = len(tb.faces)
    _ell(tb, (0, 1.4, -9.6), (2.7, 1.7, 3.6))                                    # the throat, in shadow
    for s in (-1, 1):
        _ell(tb, (3.2 * s, 2.0, -0.05), (1.55, 0.9, 1.25))                       # shadow deep in the eye socket
    tb.faces.ensure_lookup_table()
    for i, f in enumerate(tb.faces):
        f.material_index = 0 if i < n_teeth else 1
        f.smooth = i >= n_teeth
    bm = bmesh.new()
    bm.from_mesh(head.data)
    me = bpy.data.meshes.new("_tmp")
    tb.to_mesh(me)
    tb.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    bm.to_mesh(head.data)
    bm.free()
    head.scale = (K, K, K)
    head.location = origin
    return head


EYES_Z = 1.375          # eyes above the ground on the vanilla figure (triangulated)


# ---- close-ups for approval -------------------------------------------------------------------------------

def closeups(outdir, stone, dark, S):
    """S = the loaded tools/angel_sprites.py namespace (camera direction, light). Renders the head alone, in the game
    camera's direction, facing S and E: a large close-up and the size it has on the 2x sprite (shown blown up)."""
    import os
    import numpy as np
    scene = bpy.context.scene
    head = build_head_meta(Vector((0, 0, EYES_Z)), stone, dark)
    S["look_setup"](scene)
    sun = bpy.data.objects["FMGTitD_Sun"]
    sun.data.energy, sun.data.angle = 2.2, math.radians(70)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    cam = bpy.data.objects.new("_FMGTitD_FaceCam", bpy.data.cameras.new("_FMGTitD_FaceCam"))
    scene.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    d = S["_D"]
    hidden = [o for o in scene.objects if o.type == 'MESH' and o is not head and not o.hide_render]
    for o in hidden:
        o.hide_render = True
    old_cam, rx, ry, pct = scene.camera, scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage
    scene.camera = cam
    centre = Vector((0, 5.0, -3.5)) * K + Vector((0, 0, EYES_Z))
    out = {}
    try:
        for facing in ("S", "E"):
            turn = math.radians(S["FACING_TURN"][facing])
            head.rotation_euler = (0, 0, turn)
            c = Matrix.Rotation(turn, 3, 'Z') @ (centre - Vector((0, 0, EYES_Z))) + Vector((0, 0, EYES_Z))
            cam.location = c + d * 5
            cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
            for tag, scale, res in (("big", 0.36, 720), ("px", 0.36, int(round(0.36 * S["PX_PER_TILE"])))):
                cam.data.ortho_scale = scale
                scene.render.resolution_x = scene.render.resolution_y = res
                scene.render.resolution_percentage = 100
                p = os.path.join(outdir, f"face_{tag}_{facing}.png")
                S["render_to"](scene, p)
                img = S["load_rgba"](p)
                v = S["vanilla"](facing)
                lit = (v[..., 3] > 0.9) & (v[..., :3].mean(-1) > 0.35)
                lit[:40] = False
                lit[140:] = False
                S["save_rgba"](S["colour_match"](img, v, img[..., 3] > 0.02, lit), p)
                out[f"{tag}_{facing}"] = p
    finally:
        scene.camera = old_cam
        scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = rx, ry, pct
        for o in hidden:
            o.hide_render = False
        bpy.data.objects.remove(cam, do_unlink=True)
        head.rotation_euler = (0, 0, 0)
        head.hide_render = True
        head.hide_viewport = True
    return out


# ---- metaball version (2026-12-20, round 2): shapes blend like carved stone ----------------------------------
MB_SCALE = 1 / 0.574        # a lone metaball's surface sits at 0.574 x its radius (threshold 0.6, stiffness 2)


def _E(mb, c, ax, rot=None, neg=False, stiff=4.0):
    """An ellipsoid whose surface (alone) has semi-axes ax. Higher stiffness = sharper, less blending."""
    e = mb.elements.new(type='ELLIPSOID')
    e.co = Vector(c)
    e.radius = 1 / math.sqrt(1 - (0.6 / stiff) ** (1 / 3))
    e.size_x, e.size_y, e.size_z = ax
    e.stiffness = stiff
    e.use_negative = neg
    if rot is not None:
        e.rotation = rot.to_quaternion()
    return e


def _chain(mb, pts, r0, r1=None, step=0.5, neg=False, stiff=4.0):
    r1 = r0 if r1 is None else r1
    total = sum((Vector(pts[i + 1]) - Vector(pts[i])).length for i in range(len(pts) - 1))
    n = max(2, int(total / (step * min(r0, r1)) + 1))
    for k in range(n + 1):
        f = k / n * total
        for i in range(len(pts) - 1):
            a, b = Vector(pts[i]), Vector(pts[i + 1])
            L = (b - a).length
            if f <= L + 1e-6:
                p = a.lerp(b, f / L)
                break
            f -= L
        r = r0 + (r1 - r0) * k / n
        _E(mb, p, (r, r, r), neg=neg, stiff=stiff)


def meta_head(mb):
    Ry = lambda d: Matrix.Rotation(math.radians(d), 3, 'Y')
    _E(mb, CRAN_C, CRAN_R)                                                       # cranium
    _E(mb, (0, 4.4, -4.6), (6.1, 5.4, 7.4))                                      # face mass
    _E(mb, (0, 3.8, -12.0), (4.7, 4.5, 3.8))                                     # dropped jaw / long chin
    _E(mb, (0, 9.0, -16.0), (4.4, 4.6, 9.0))                                     # long neck
    for s in (-1, 1):
        _E(mb, (2.4 * s, 0.5, 2.0), (2.3, 1.3, 0.95), Ry(-18 * s), stiff=2.5)               # heavy furrowed brow
        _E(mb, (4.5 * s, 1.3, -2.9), (1.7, 1.4, 1.2), stiff=2.0)                            # high cheekbone
        _E(mb, (3.1 * s, -0.1, 0.15), (1.8, 1.4, 1.65), neg=True, stiff=3.0)                 # eye socket
        _E(mb, (3.1 * s, 0.6, 0.0), (1.4, 1.3, 1.35), stiff=12.0)                          # wide blank eyeball
        _E(mb, (3.3 * s, 0.45, -2.45), (1.6, 0.65, 0.5), stiff=2.5)                         # bag under the eye
        _E(mb, (5.0 * s, -1.0, -6.9), (1.5, 1.7, 2.4), neg=True)                 # hollow cheek
        _E(mb, (2.9 * s, -0.4, -7.2), (0.35, 0.6, 2.0), Ry(-20 * s), neg=True)   # snarl crease beside the mouth
        _E(mb, (1.4 * s, -0.9, -5.1), (0.9, 0.85, 0.75), stiff=2.5)                         # flared nostril wing
        _E(mb, (6.8 * s, 7.6, -1.4), (0.9, 1.9, 2.5))                            # ear (mostly under the curls)
        _E(mb, (2.9 * s, 6.2, -17.0), (0.9, 1.0, 5.0), Matrix.Rotation(math.radians(18 * s), 3, 'Y'), stiff=2.0)   # neck tendon
    _chain(mb, [(0, -0.6, -0.3), (0, -1.6, -2.8), (0, -2.3, -4.8)], 0.75, 0.95, stiff=2.5)  # nose bridge to tip
    _E(mb, (0, -2.2, -5.0), (1.05, 0.95, 0.9), stiff=2.5)                                   # nose tip
    # lips round the screaming mouth (an upright oval), then the mouth itself carved out
    ring = [(3.1 * math.sin(2 * math.pi * i / 16), -0.4 + 0.6 * abs(math.sin(2 * math.pi * i / 16)),
             -9.7 + 4.0 * math.cos(2 * math.pi * i / 16)) for i in range(17)]
    _chain(mb, ring, 0.5, step=0.6, stiff=5.0)
    _E(mb, (0, 0.6, -9.7), (2.6, 3.4, 3.6), neg=True, stiff=4.0)
    for z in (4.8, 6.1):                                                         # forehead furrows
        _chain(mb, [(-3.2, -0.4, z - 0.5), (0, -1.1, z), (3.2, -0.4, z - 0.5)], 0.3, neg=True)
    # tight curls, pulled back off the face; a fuller row along the hairline
    import random
    rnd = random.Random(11)
    for row, el in enumerate(range(-20, 91, 8)):
        n = max(5, int(34 * math.cos(math.radians(el)) + 0.5))
        for j in range(n):
            az = 2 * math.pi * (j + 0.5 * (row % 2)) / n
            front = math.cos(az)
            hairline = 22 + 18 * max(front, 0) ** 2
            if el < hairline - 32 * (1 - max(front, 0)) - 8:
                continue
            if el < -12 and front > -0.2:
                continue
            az += rnd.uniform(-0.25, 0.25) / max(n, 1) * 2 * math.pi
            p = _cranium_point(az, math.radians(el + rnd.uniform(-2.5, 2.5)), rnd.uniform(-0.1, 0.35))
            r = (1.2 if el < hairline + 8 and front > 0.3 else 1.05) * rnd.uniform(0.8, 1.2)
            nrm = (p - CRAN_C).normalized()
            _E(mb, p, (r, r, r * 0.6), nrm.to_track_quat('Z', 'Y').to_matrix(), stiff=12.0)
    


NECK_PIVOT = Vector((0, 9.0, -20.0))     # cm: where the neck meets the collar; a scaled head grows up from here


def build_head_meta(origin, stone, dark, name="FMGTitD_ShowHead", res=0.16, scale=1.0):
    mb = bpy.data.metaballs.new("_FMGTitD_HeadMeta")
    mb.resolution = mb.render_resolution = res
    mb.threshold = 0.6
    mob = bpy.data.objects.new("_FMGTitD_HeadMeta", mb)
    bpy.context.scene.collection.objects.link(mob)
    meta_head(mb)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(mob.evaluated_get(dg))
    bpy.data.objects.remove(mob, do_unlink=True)
    bpy.data.metaballs.remove(mb)
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    for f in bm.faces:
        f.smooth = True
    tb = bmesh.new()
    teeth(tb)
    n_teeth = len(tb.faces)
    _ell(tb, (0, 2.6, -9.7), (2.6, 1.8, 3.4))                                    # the throat, in shadow
    tb.faces.ensure_lookup_table()
    for i, f in enumerate(tb.faces):
        f.material_index = 0 if i < n_teeth else 1
        f.smooth = i >= n_teeth
    tmp = bpy.data.meshes.new("_tmp")
    tb.to_mesh(tmp)
    tb.free()
    bm.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
    # bake scale and place into the mesh: the stone shader works in object coordinates (statue units)
    bm.transform(Matrix.Translation(Vector(origin)) @ Matrix.Scale(K, 4) @ Matrix.Translation(NECK_PIVOT)
                 @ Matrix.Scale(scale, 4) @ Matrix.Translation(-NECK_PIVOT))
    head = _mesh_obj(name, bm)
    head.data.materials.append(stone)
    head.data.materials.append(dark)
    return head
