"""FMG Things in the Dark - RM-8 calm pose arms (forearms + hands over the eyes), run in the live Blender.

Only the arms are modelled; they are rendered with the game's camera and laid over vanilla's own figure
(tools/angel_sprites.py calm_sprite). Space: the figure on the vanilla block, model space (front -Y), tiles.
EYES = the point between the eyes, found from the vanilla S and E sprites (angel_sprites.triangulate).
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

ARMS = {
    "spread": 0.05,       # half the gap between the two hands' centres
    "hand_up": 0.01,       # hands' centre above the eyes
    "hand_fwd": 0.02,      # hands in front of the face
    "elbow_x": 0.09,       # elbows: sideways, down, forward of the eyes
    "elbow_down": 0.31,
    "elbow_fwd": -0.01,
    "fore_r": (0.038, 0.028),   # forearm radius at elbow, wrist
    "hand_w": 0.075, "hand_l": 0.15, "hand_t": 0.026,
    "sleeve_to": 0.55,           # sleeve covers the forearm this far from the elbow
    "sleeve_r": (0.05, 0.043),   # sleeve radius at the elbow, at its opening
    "sleeve_hang": 0.07,         # how far the sleeve hangs below the elbow
}


def _tube(bm, a, b, ra, rb, segs=10):
    t = (b - a).normalized()
    up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
    x = t.cross(up).normalized()
    y = t.cross(x).normalized()
    rings = []
    for p, r in ((a, ra), (b, rb)):
        rings.append([bm.verts.new(p + (x * math.cos(2 * math.pi * i / segs) + y * math.sin(2 * math.pi * i / segs)) * r)
                      for i in range(segs)])
    for i in range(segs):
        bm.faces.new((rings[0][i], rings[0][(i + 1) % segs], rings[1][(i + 1) % segs], rings[1][i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[1])
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=6, radius=ra, matrix=Matrix.Translation(a))


def _hand(bm, centre, up, side, out, w, l, t):
    """A flat hand pressed to the face: palm + four fingers pointing up and in, thumb along the cheek."""
    m = Matrix((side, out, up)).transposed()          # columns: across, out of the face, along the fingers
    def at(u, v, w_):
        return centre + m @ Vector((u, v, w_))
    palm = Matrix.Translation(at(0, 0, -l * 0.15)) @ m.to_4x4() @ Matrix.Diagonal((w * 0.5, t * 0.5, l * 0.28, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=1.0, matrix=palm)
    for i, du in enumerate((-0.36, -0.12, 0.12, 0.36)):
        length = l * (0.42, 0.50, 0.48, 0.40)[i]
        a = at(du * w, 0, l * 0.08)
        b = at(du * w * 1.1, -t * 0.1, l * 0.08 + length)
        _tube(bm, a, b, t * 0.42, t * 0.34, segs=6)
    a = at(-0.5 * w, 0, -l * 0.25)
    _tube(bm, a, a + m @ Vector((-w * 0.35, -t * 0.2, l * 0.30)), t * 0.45, t * 0.35, segs=6)


def build(eyes, name="FMGTitD_CalmArms", sides=(-1, 1), bm=None):
    old = bpy.data.objects.get(name)
    if old:
        me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        bpy.data.meshes.remove(me)
    A = ARMS
    own = bm is None
    if own:
        bm = bmesh.new()
    for s in sides:
        hand_c = eyes + Vector((s * A["spread"], -A["hand_fwd"], A["hand_up"]))
        elbow = eyes + Vector((s * A["elbow_x"], -A["elbow_fwd"], -A["elbow_down"]))
        wrist = hand_c + Vector((s * 0.004, 0.0, -A["hand_l"] * 0.55))
        _tube(bm, elbow, wrist, *A["fore_r"])
        # the robe's wide sleeve: slid back from the raised forearm, bunched at the elbow, hanging below it
        sl_end = elbow.lerp(wrist, A["sleeve_to"])
        _tube(bm, elbow + Vector((0, 0.005, -0.02)), sl_end, A["sleeve_r"][0], A["sleeve_r"][1], segs=12)
        hang = elbow + Vector((s * 0.01, 0.02, -A["sleeve_hang"]))
        _tube(bm, elbow + Vector((0, 0.0, -0.01)), hang, A["sleeve_r"][0] * 1.05, A["sleeve_r"][0] * 0.75, segs=12)
        up = (hand_c - wrist).normalized()
        out = Vector((0, -1, 0))
        out = (out - up * out.dot(up)).normalized()
        side_v = up.cross(out).normalized() * (-s)
        _hand(bm, hand_c, up, side_v, out, A["hand_w"], A["hand_l"], A["hand_t"])
    if not own:
        return bm
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob
