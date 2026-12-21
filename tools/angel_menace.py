"""FMG Things in the Dark - RM-8 menacing poses, run in the live Blender (owner, 2026-12-20).

Same method as the calm pose (tools/angel_arms.py): only the new parts are modelled - a snarling face inside vanilla's
hood and arms in the robe's sleeves ending in claws - rendered with the game camera and laid over vanilla's own figure
(tools/angel_sprites.py menace_sprite). A body-only copy of the fitted statue (tools/angel_models.py) is a hidden
blocker (holdout) so arms behind the body are cut away. Space: the figure on the vanilla block, model space (front -Y).

exec this file with g["S"] = the angel_sprites namespace and g["M"] = the angel_models namespace already set.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

# Arm poses: per side (+1 = the figure's left, x+; -1 = its right), offsets from the shoulder (tiles, model space):
# elbow, wrist, and which way the palm faces ("palm"), fingers curl ("curl" 0-1).
POSES = {
    "lunge": {   # both arms forward and spread, claws open, like a grab-hug at the viewer
        1: {"elbow": (0.12, -0.15, -0.05), "wrist": (0.17, -0.35, -0.01), "palm": (0, -1, -0.3), "curl": 0.6},
        -1: {"elbow": (-0.12, -0.15, -0.03), "wrist": (-0.17, -0.35, 0.01), "palm": (0, -1, -0.3), "curl": 0.6},
    },
    "grab": {    # one arm raised high and out, clawing down; the other reaching forward low (owner's first still)
        1: {"elbow": (0.17, -0.09, 0.12), "wrist": (0.22, -0.20, 0.35), "palm": (0, -1, -0.8), "curl": 0.75},
        -1: {"elbow": (-0.10, -0.18, -0.08), "wrist": (-0.13, -0.40, -0.04), "palm": (0, -1, 0.1), "curl": 0.55},
    },
    "rising": {  # both arms raised wide above the shoulders, claws up
        1: {"elbow": (0.23, -0.04, 0.04), "wrist": (0.31, -0.12, 0.28), "palm": (0, -1, 0.2), "curl": 0.7},
        -1: {"elbow": (-0.23, -0.04, 0.04), "wrist": (-0.31, -0.12, 0.28), "palm": (0, -1, 0.2), "curl": 0.7},
    },
}
SHOULDER = (0.13, 0.08, -0.22)       # from the eyes: sideways, back, down (inside the robe, so no gap)
SLEEVE = {"r": (0.068, 0.056), "to": 0.55, "hang": 0.09}
FORE_R = (0.042, 0.032)
UPPER_R = 0.05
HAND = {"w": 0.09, "l": 0.19, "t": 0.034}
HEAD_SCALE = 1.35        # owner 2026-12-20: the approved head was small for the body


def _frame(t):
    t = t.normalized()
    up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
    x = t.cross(up).normalized()
    return x, t.cross(x).normalized()


def tube(bm, a, b, ra, rb, segs=10, caps=True):
    x, y = _frame(b - a)
    rings = []
    for p, r in ((a, ra), (b, rb)):
        rings.append([bm.verts.new(p + (x * math.cos(2 * math.pi * i / segs) + y * math.sin(2 * math.pi * i / segs)) * r)
                      for i in range(segs)])
    for i in range(segs):
        bm.faces.new((rings[0][i], rings[0][(i + 1) % segs], rings[1][(i + 1) % segs], rings[1][i]))
    if caps:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[1])
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=6, radius=ra, matrix=Matrix.Translation(a))


def blob(bm, c, r, rot=Matrix.Identity(3), segs=10, rings=6):
    m = Matrix.Translation(c) @ rot.to_4x4() @ Matrix.Diagonal((*r, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def cone(bm, base, tip, r, segs=6):
    x, y = _frame(tip - base)
    ring = [bm.verts.new(base + (x * math.cos(2 * math.pi * i / segs) + y * math.sin(2 * math.pi * i / segs)) * r)
            for i in range(segs)]
    apex = bm.verts.new(tip)
    for i in range(segs):
        bm.faces.new((ring[i], ring[(i + 1) % segs], apex))
    bm.faces.new(list(reversed(ring)))


def claw_hand(bm, wrist, along, palm_dir, side, curl):
    """Open clawed hand: fingers spread from the palm, curled towards palm_dir, sharp tips."""
    along = along.normalized()
    n = (Vector(palm_dir) - along * Vector(palm_dir).dot(along)).normalized()    # palm normal
    across = along.cross(n).normalized() * side
    w, l, t = HAND["w"], HAND["l"], HAND["t"]
    pc = wrist + along * l * 0.22
    rot = Matrix((across, n, along)).transposed()
    blob(bm, pc, (w * 0.5, t * 0.55, l * 0.24), rot)
    for i, du in enumerate((-0.38, -0.13, 0.13, 0.38)):
        spread = du * 0.55
        d1 = (along + across * spread).normalized()
        base = pc + across * du * w + along * l * 0.18
        k1 = base + d1 * l * 0.26
        d2 = (d1 + n * curl * 1.1).normalized()
        k2 = k1 + d2 * l * 0.2
        d3 = (d2 + n * curl * 1.2).normalized()
        tip = k2 + d3 * l * 0.17
        tube(bm, base, k1, t * 0.36, t * 0.31, segs=6)
        tube(bm, k1, k2, t * 0.31, t * 0.26, segs=6)
        cone(bm, k2, tip + d3 * l * 0.05, t * 0.3, segs=6)      # long claw
    tb = pc - across * w * 0.45
    tk = tb + (along * 0.6 - across * 0.8).normalized() * l * 0.22
    tube(bm, tb, tk, t * 0.4, t * 0.32, segs=6)
    cone(bm, tk, tk + (along + n * curl).normalized() * l * 0.14, t * 0.3, segs=6)


def arms_mesh(eyes, arms, bm=None):
    """arms: {side: spec dict} (sides left out are not built)."""
    bm = bm or bmesh.new()
    for s, p in arms.items():
        if not isinstance(p, dict):
            continue
        sh = eyes + Vector((s * SHOULDER[0], SHOULDER[1], SHOULDER[2]))
        el = sh + Vector(p["elbow"]) * Vector((1, 1, 1))
        wr = sh + Vector(p["wrist"])
        blob(bm, sh + Vector((0, 0.01, 0.0)), (0.07, 0.07, 0.065))         # shoulder, sunk into the robe
        tube(bm, sh, el, UPPER_R, UPPER_R * 0.9)
        tube(bm, el, wr, *FORE_R)
        # wide sleeve: from the shoulder over the elbow to half the forearm, hanging below the elbow
        tube(bm, sh, el, SLEEVE["r"][0] * 0.9, SLEEVE["r"][0], segs=12)
        tube(bm, el, el.lerp(wr, SLEEVE["to"]), SLEEVE["r"][0], SLEEVE["r"][1], segs=12)
        tube(bm, el, el + Vector((0, 0.01, -SLEEVE["hang"])), SLEEVE["r"][0], SLEEVE["r"][0] * 0.7, segs=12)
        claw_hand(bm, wr, wr - el, p["palm"], s, p["curl"])
    return bm


def face_mesh(eyes):
    """Snarling face in the hood: heavy angry brow, sunken eye sockets, wide open mouth with fangs.
    Returns (stone bmesh, dark bmesh)."""
    st, dk = bmesh.new(), bmesh.new()
    f = Vector((0, -1, 0))
    blob(st, eyes + Vector((0, 0.035, -0.035)), (0.066, 0.05, 0.095), segs=14, rings=10)          # face
    for s in (-1, 1):
        rot = Matrix.Rotation(math.radians(-24 * s), 3, 'Y')
        blob(st, eyes + Vector((0.026 * s, -0.012, 0.022)), (0.03, 0.016, 0.012), rot)            # angry brow
        blob(st, eyes + Vector((0.042 * s, -0.008, -0.032)), (0.02, 0.014, 0.016))               # cheekbone
        blob(dk, eyes + Vector((0.025 * s, -0.004, 0.002)), (0.018, 0.01, 0.013))                # eye socket
        blob(st, eyes + Vector((0.025 * s, -0.012, 0.0)), (0.006, 0.004, 0.005))                 # glaring eye
    blob(st, eyes + Vector((0, -0.024, -0.012)), (0.012, 0.016, 0.02))                           # nose
    blob(dk, eyes + Vector((0, -0.012, -0.075)), (0.036, 0.012, 0.032))                          # open mouth
    for x in (-0.024, -0.009, 0.009, 0.024):
        long = 0.024 if abs(x) > 0.015 else 0.016
        cone(st, eyes + Vector((x, -0.02, -0.046)), eyes + Vector((x * 0.9, -0.024, -0.046 - long)), 0.0055)
        cone(st, eyes + Vector((x, -0.02, -0.104)), eyes + Vector((x * 0.9, -0.024, -0.104 + long * 0.75)), 0.005)
    return st, dk


def show_head(eyes, st, dk):
    """Hood pushed down, a Weeping Angel head as in the show: short curls, furrowed brow, wide glaring eyes,
    gaunt cheeks, a big screaming mouth with fangs. eyes = the point between the eyes (face front)."""
    c = eyes + Vector((0, 0.085, 0.01))
    blob(st, c, (0.074, 0.084, 0.094), segs=16, rings=12)                                   # skull
    for i in range(26):                                                                    # curls on top
        a = 2 * math.pi * i / 13
        ring = 0 if i < 13 else 1
        el = math.radians(38 if ring == 0 else 62)
        p = c + Vector((0.072 * math.cos(a) * math.cos(el), 0.082 * math.sin(a) * math.cos(el) + 0.01,
                        0.09 * math.sin(el) - 0.005))
        if p.y < c.y - 0.06 and ring == 0:
            p.z += 0.012                                                                   # fringe above the brow
        blob(st, p, (0.022, 0.022, 0.018), segs=8, rings=5)
    blob(st, c + Vector((0, 0.01, 0.075)), (0.05, 0.06, 0.03))
    f = Vector((0, -1, 0))
    for s in (-1, 1):
        rot = Matrix.Rotation(math.radians(-20 * s), 3, 'Y')
        blob(st, eyes + Vector((0.026 * s, 0.006, 0.026)), (0.03, 0.016, 0.011), rot)         # furrowed brow
        blob(dk, eyes + Vector((0.026 * s, 0.012, 0.004)), (0.02, 0.012, 0.015))               # eye socket
        blob(st, eyes + Vector((0.026 * s, 0.002, 0.003)), (0.012, 0.009, 0.01))               # wide blank eye
        blob(st, eyes + Vector((0.045 * s, 0.02, -0.035)), (0.018, 0.02, 0.022))               # gaunt cheekbone
    blob(st, eyes + Vector((0, -0.006, -0.018)), (0.012, 0.016, 0.022))                        # nose
    blob(st, eyes + Vector((0, 0.02, -0.075)), (0.04, 0.03, 0.045))                            # jaw (dropped)
    blob(dk, eyes + Vector((0, 0.0, -0.068)), (0.026, 0.016, 0.036))                           # screaming mouth
    for x in (-0.017, -0.006, 0.006, 0.017):
        long = 0.016 if abs(x) > 0.01 else 0.011
        cone(st, eyes + Vector((x, -0.004, -0.036)), eyes + Vector((x, -0.008, -0.036 - long)), 0.0045)
        cone(st, eyes + Vector((x, -0.004, -0.1)), eyes + Vector((x, -0.008, -0.1 + long * 0.8)), 0.004)
    tube(st, c + Vector((0, 0.01, -0.06)), c + Vector((0, 0.02, -0.2)), 0.042, 0.05)          # neck
    hood_collar(eyes, st)


def hood_collar(eyes, st):
    """The hood, pushed down: a thick bunched collar round the neck and a fold lying on the back."""
    c = eyes + Vector((0, 0.085, 0.01))
    for i in range(12):
        a0, a1 = 2 * math.pi * i / 12, 2 * math.pi * (i + 1) / 12
        p0 = c + Vector((0.1 * math.cos(a0), 0.09 * math.sin(a0) + 0.03, -0.19))
        p1 = c + Vector((0.1 * math.cos(a1), 0.09 * math.sin(a1) + 0.03, -0.19))
        tube(st, p0, p1, 0.04, 0.04, segs=8)
    blob(st, c + Vector((0, 0.11, -0.2)), (0.1, 0.05, 0.075))


def _obj(bm, name, mats, dark_from=None):
    old = bpy.data.objects.get(name)
    if old:
        me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        bpy.data.meshes.remove(me)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    for m in mats:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def build(eyes, spec, stone, dark, A=None, F=None):
    """The new parts for one pose (one object): arms (claws, or a hand over the eyes via tools/angel_arms.py) and,
    for spec["head"] == "show", the show head with the hood down."""
    bm = arms_mesh(eyes, spec["arms"])
    eyes_sides = tuple(s for s, p in spec["arms"].items() if p == "eyes")
    if eyes_sides and A is not None:
        A["build"](eyes, sides=eyes_sides, bm=bm)
    head = None
    if spec["head"] == "show" and F is not None:
        # the owner-approved head (tools/angel_face.py), its own object, carried by the parts; the collar joins the parts
        head = F["build_head_meta"](eyes, stone, dark, scale=HEAD_SCALE)
        hb = bmesh.new()                       # the pushed-down hood collar belongs with the head (drawn on top)
        hb.from_mesh(head.data)
        n0 = len(hb.faces)
        hood_collar(eyes, hb)
        hb.faces.ensure_lookup_table()
        for f in hb.faces[n0:]:
            f.material_index = 0
            f.smooth = True
        hb.to_mesh(head.data)
        hb.free()
    elif spec["head"] == "show":
        st, dk = bmesh.new(), bmesh.new()
        show_head(eyes, st, dk)
        me = bpy.data.meshes.new("_tmp")
        st.to_mesh(me)
        st.free()
        bm.from_mesh(me)
        n0 = len(bm.faces)
        dk.to_mesh(me)
        dk.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        bm.faces.ensure_lookup_table()
        for f in bm.faces[n0:]:
            f.material_index = 1
    ob = _obj(bm, "FMGTitD_MenaceParts", [stone, dark])
    if head is not None:
        head.parent = ob
    return ob


def body_blocker(M, stone, with_head=True):
    """Robe, hood and wings of the fitted statue (no arms), standing on the block, as a holdout."""
    name = "FMGTitD_BodyBlocker"
    old = bpy.data.objects.get(name)
    if old:
        me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        bpy.data.meshes.remove(me)
    bm = bmesh.new()
    M["robe"](bm)
    if with_head:
        M["head"](bm, menacing=False)
    for side in (-1, 1):
        M["wing"](bm, side, spread_deg=M["FIT"]["w_spread"], lift=0.0)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(stone)
    ob.is_holdout = True
    ob.scale = (0.8, 0.8, 1.0)      # slimmer than vanilla's figure: hides only what is really behind the body
    return ob
