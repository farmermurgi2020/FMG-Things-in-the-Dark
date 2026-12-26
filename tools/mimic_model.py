# The Mimic's true form as a 3D model (RM-27), built over the approved drawings (tools/mimic_profiles.py: same numbers, in drawing
# pixels: x to its left, y down, side view depth with the front negative) and wearing them as its skin (tools/mimic_paint.py).
# Run: blender -b --factory-startup -P tools/mimic_model.py -- <out.blend> [folder for pictures]
import bpy, bmesh, json, math, os, sys
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mimic_shape import *

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "content", "sprites")
args = sys.argv[sys.argv.index("--") + 1:]
OUT, PICS = args[0], (args[1] if len(args) > 1 else None)
GROUND, HEIGHT = 2200, 2.35          # drawing's ground line; its height in metres (a player is about 1.8)
K = HEIGHT / 2234
TRIS = 7600

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = bpy.data.collections.new("Mimic")
scene.collection.children.link(col)


def P(x, y, d):                      # drawing -> Blender: x right as seen from the front, d depth (front negative), z up
    return Vector((x, d, GROUND - y))


def add(name, bm, to=col):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    to.objects.link(ob)
    return ob


def skin(bm, rings):                 # closes a row of point rings into a solid
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(vs[0])
    for a, b in zip(vs, vs[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(vs[0][::-1]); bm.faces.new(vs[-1])


def loft(table, n=28, steps=60, sq=2.3, mirror=1):
    # rows: y, middle x, half width, depth of its front, depth of its back
    bm = bmesh.new()
    rings = []
    for s in range(steps + 1):
        y = table[0][0] + (table[-1][0] - table[0][0]) * s / steps
        cx, hw, f, b = lerp(table, y)
        hw, half, mid = max(2, hw), max(2, (b - f) / 2), (f + b) / 2
        ring = []
        for i in range(n):
            a = 2 * math.pi * i / n
            c, q = math.cos(a), math.sin(a)
            ring.append(P(mirror * (cx + hw * math.copysign(abs(c) ** (2 / sq), c)), y, mid + half * math.copysign(abs(q) ** (2 / sq), q)))
        rings.append(ring)
    skin(bm, rings)
    return bm


def ball(x, y, d, rx, ry, rd, seg=16):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=1)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(P(x, y, d)) @ Matrix.Diagonal((rx, rd, ry, 1)), verts=bm.verts)
    return bm


def tube(pts, radii, n=10):          # a round tube through points
    bm = bmesh.new()
    pts = [P(*p) for p in pts]
    fine, rr = [], []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(0, i - 1)], pts[i], pts[i + 1], pts[min(len(pts) - 1, i + 2)]
        for k in range(6):
            t = k / 6
            fine.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
            rr.append(radii[i] + (radii[i + 1] - radii[i]) * t)
    fine.append(pts[-1]); rr.append(radii[-1])
    rings = []
    for i, p in enumerate(fine):
        d = (fine[min(i + 1, len(fine) - 1)] - fine[max(i - 1, 0)]).normalized()
        u = d.cross(Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))).normalized()
        w = d.cross(u)
        rings.append([p + (u * math.cos(2 * math.pi * k / n) + w * math.sin(2 * math.pi * k / n)) * rr[i] for k in range(n)])
    skin(bm, rings)
    return bm


# ---- the parts ----------------------------------------------------------------------------------
def parts():
    yield loft(TRUNK, 36, 90, 2.2)
    yield loft(HEAD, 36, 60, 2.15)
    yield loft(NECK, 24, 20, 2.1)
    for m in (1, -1):
        for t in (THIGH, SHIN, UPPER, FORE, HAND):
            yield loft(t, 20, 50, 2.1, m)
        yield tube([(m * x, y, d) for x, y, d in SHOULDER[0]], SHOULDER[1], 14)       # shoulder
        yield ball(m * 304, 955, 44, 31, 46, 32)                                           # elbow
        yield ball(m * 104, 1486, -14, 30, 46, 30)                                         # knee
        yield ball(m * 62, 1010, 56, 60, 92, 58)                                           # hip
        yield ball(m * 122, 410, 116, 52, 86, 30)                                          # shoulder blade
        # foot: heel to ball, turned out a little, and five toes
        yield ball(m * 99, 2166, 22, 29, 40, 34)
        yield tube([(m * 99, 2110, 12), (m * 104, 2142, -30), (m * 112, 2172, -84), (m * 116, 2186, -118)], [27, 28, 25, 17], 14)
        yield ball(m * 116, 2186, -104, 48, 15, 46)
        yield ball(m * 106, 2188, -36, 32, 13, 70)
        for i, (x, l) in enumerate(((78, 158), (98, 164), (116, 160), (134, 152), (150, 140))):
            yield ball(m * x, 2188, -l + 14, (14, 11, 10, 10, 9)[i], 12, 22, 10)
        # fingers hang down, curling a little towards the palm, which looks back; the thumb towards the thigh
        for x0, x1, tip in ((342, 330, 1735), (358, 354, 1772), (374, 380, 1762), (389, 404, 1715)):
            yield tube([(m * x0, 1500, 9), (m * (x0 + (x1 - x0) * .2), 1545, 8), (m * (x0 + (x1 - x0) * .6), 1610, 12), (m * x1, 1688, 25), (m * (x1 + (x1 - x0) * .1), tip, 44)], [10.5, 9.5, 8.6, 7.6, 2.6])
        yield tube([(m * 340, 1450, 4), (m * 312, 1520, 12), (m * 300, 1590, 24), (m * 304, 1655, 38)], [14, 11, 9, 3])
        yield tube([(m * x, y, d) for x, y, d in COLLAR], [10, 12, 13, 13, 13, 13], 8)      # collar
    # backbone
    edge = [(262, 84), (300, 118), (380, 140), (470, 145), (560, 125), (628, 98), (668, 84), (720, 68), (790, 58), (850, 62), (905, 80)]
    for i in range(23):
        y = 258 + i * 29
        yield ball(0, y, lerp(edge, y)[0] - 3, 13, 12, 13, 8)
    # brows and cheek bones
    yield ball(-55, 104, -168, 46, 54, 44)
    yield ball(90, 103, -140, 38, 48, 44)


def voxel(ob, size):
    m = ob.modifiers.new("v", "REMESH"); m.mode = "VOXEL"; m.voxel_size = size; m.adaptivity = 0
    apply(ob)


def apply(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    old = ob.data; ob.data = me; bpy.data.meshes.remove(old)


big = bmesh.new()
for bm in parts():
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    t = bpy.data.meshes.new("t"); bm.to_mesh(t); bm.free(); big.from_mesh(t); bpy.data.meshes.remove(t)
body = add("Mimic_Body", big)
body.data.update()
voxel(body, 4.0)
sm = body.modifiers.new("s", "CORRECTIVE_SMOOTH"); sm.iterations = 6; sm.factor = .5; sm.use_only_smooth = True
apply(body)

# the mouth: open right across the face and far back into both cheeks, as in the side drawing
bm = bmesh.new()
rings = []
def lift(x):                         # the corners pull up into a grin
    return 9 * min(1, abs(x) / 110) ** 2


for i in range(25):
    x = -150 + 12.5 * i
    rings.append([P(x, y - lift(x) * (1.6 if y > 210 else 1), d) for d, y in MOUTH])
skin(bm, rings)
cut = add("cut", bm)
b = body.modifiers.new("b", "BOOLEAN"); b.operation = "DIFFERENCE"; b.object = cut; b.solver = "EXACT"
bpy.context.view_layer.update()
apply(body)

d = body.modifiers.new("d", "DECIMATE"); d.ratio = min(1, TRIS / sum(len(p.vertices) - 2 for p in body.data.polygons)); d.use_collapse_triangulate = True
apply(body)
print("body triangles", len(body.data.polygons))

# ---- teeth, eyes -----------------------------------------------------------------------------------
from mathutils.bvhtree import BVHTree
teeth = bmesh.new()


def tooth(x, y, d, w, h, up):
    n, s = 5, (-1 if up else 1)
    ring = [P(x + w * math.cos(2 * math.pi * k / n), y, d + w * .8 * math.sin(2 * math.pi * k / n)) for k in range(n)]
    mid = [P(x + w * .8 * math.cos(2 * math.pi * k / n), y + s * h * .6, d - 1 + w * .6 * math.sin(2 * math.pi * k / n)) for k in range(n)]
    a, b = [teeth.verts.new(p) for p in ring], [teeth.verts.new(p) for p in mid]
    e = teeth.verts.new(P(x, y + s * h, d - 2))
    for k in range(n):
        q = (k + 1) % n
        teeth.faces.new((a[k], a[q], b[q], b[k])); teeth.faces.new((b[k], b[q], e))


def rim(x, y):                       # the front of the face at this place, from the head's own shape
    cx, hw, f, bk = lerp(HEAD, y)
    c = min(.98, abs(x) / hw)
    return (f + bk) / 2 - (bk - f) / 2 * (1 - c ** 2.15) ** (1 / 2.15)


import random
R = random.Random(4)


def lip(y0, back, inset, low):       # along the lip from one mouth corner round the front to the other: x, depth, y
    pts = []
    for k in range(361):
        a, y = math.pi * k / 360, y0
        for _ in range(4):           # the jaw narrows downwards: the point sits on the ring at its own height
            cx, hw, f, bk = lerp(HEAD, y)
            hw, half, mid = hw - inset, (bk - f) / 2 - inset, (f + bk) / 2
            x, d = -hw * math.copysign(abs(math.cos(a)) ** (2 / 2.15), math.cos(a)), mid - half * math.sin(a) ** (2 / 2.15)
            y = edge(d, low) - lift(x) * (1.6 if low else 1)
        if d < back:
            pts.append((x, d, y))
    return pts


def edge(d, low):                    # height of the upper or lower lip at this depth
    row = MOUTH[:5] if not low else MOUTH[:5:-1]
    for a, b in zip(row, row[1:]):
        if a[0] <= d <= b[0]:
            return a[1] + (b[1] - a[1]) * (d - a[0]) / (b[0] - a[0])
    return row[-1][1]


def along(pts, step):                # evenly spaced
    out, left = [], step / 2
    for a, b in zip(pts, pts[1:]):
        left -= math.dist(a, b)
        if left <= 0:
            out.append(b); left += step
    return out


gums = bmesh.new()
for low, y0, back, inset, step in ((False, 158, -74, 13, 13), (True, 258, -96, 12, 12.5)):
    line = lip(y0, back, inset, low)
    at = {(x, d): y for x, d, y in line}
    keep = along(list(at), step)
    for x, d in keep:
        side = min(1, max(0, (d + 190) / 100))
        tooth(x, at[(x, d)] + (3 if low else -2), d, 5.2 if low else 5.8, (R.uniform(20, 28) if low else R.uniform(19, 27)) * (1 - .3 * side), low)
    g = [(x, y + (3 if low else -1), d + 1) for x, d, y in [(x, d, at[(x, d)]) for x, d in keep[1::3] + keep[-1:]]]
    bm = tube(g, [3] + [8 if low else 7] * (len(g) - 2) + [3], 5)
    t = bpy.data.meshes.new("t"); bm.to_mesh(t); bm.free(); gums.from_mesh(t); bpy.data.meshes.remove(t)
teeth = add("Mimic_Teeth", teeth)
gums = add("Mimic_Gums", gums)
# the dark inside, so nobody looks through the open cheeks
core = add("Mimic_Throat", loft([(y, cx, hw - 30, f + 34, bk - 30) for y, cx, hw, f, bk in [(y, *lerp(HEAD, y)) for y in (140, 170, 200, 230, 255)]] + [(276, 0, 30, -150, -90)], 16, 8, 2.15))
eyes = bmesh.new()
for x, y, rx, ry in ((-55, 107, 31, 41), (90, 104, 23, 34)):
    bm = ball(x, y, rim(x, y) - (5 if x < 0 else 6), rx, ry, 30, 22)
    t = bpy.data.meshes.new("t"); bm.to_mesh(t); bm.free(); eyes.from_mesh(t); bpy.data.meshes.remove(t)
eyes = add("Mimic_Eyes", eyes)
walls = BVHTree.FromPolygons([v.co.copy() for v in cut.data.vertices], [tuple(p.vertices) for p in cut.data.polygons])
for o in (cut,):
    bpy.data.objects.remove(o)

# ---- its skin: every part painted unrolled and wrapped round the body (tools/mimic_paint.py) ------------
import numpy as np, subprocess, tempfile
STRIP = 120 / 2048                   # bottom strip of the picture: eyes and plain colours
bpy.context.view_layer.objects.active = body
for o in col.objects:
    o.select_set(o is body)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=.0025, area_weight=.2, correct_aspect=True, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
me = body.data
uvs = np.array([tuple(l.uv) for l in me.uv_layers.active.data])
lo, hi = uvs.min(0), uvs.max(0)
uvs = (uvs - lo) / (hi - lo).max()
uvs = uvs * [1, 1 - STRIP] * .996 + [.002, STRIP + .001]
for l, q in zip(me.uv_layers.active.data, uvs):
    l.uv = q
tri = np.array([list(p.vertices) for p in me.polygons]); loops = np.array([list(p.loop_indices) for p in me.polygons])


def deep(c):                         # how far under the head's skin
    cx, hw, f, bk = lerp(HEAD, GROUND - c.z)
    return (1 - (abs(c.x / hw) ** 2.15 + abs((c.y - (f + bk) / 2) / ((bk - f) / 2)) ** 2.15) ** (1 / 2.15)) * min(hw, (bk - f) / 2)


def in_mouth(c):
    far = walls.find_nearest(c)[3]
    return 130 < GROUND - c.z < 285 and (far < 2.5 or far < 14 and deep(c) > 5)


inside = np.array([in_mouth(p.center) for p in me.polygons])
co = np.array([(v.co.x, GROUND - v.co.z, v.co.y) for v in me.vertices]); no = np.array([(v.normal.x, -v.normal.z, v.normal.y) for v in me.vertices])
job = os.path.join(tempfile.gettempdir(), "mimic_paint.npz")
np.savez(job, uv=uvs[loops], co=co[tri], no=no[tri], inside=inside)
subprocess.run(["py", os.path.join(ROOT, "tools", "mimic_paint.py"), job] + ([PICS] if PICS else []), check=True)
FLAT = {n: ((700 + i * 60) / 2048, 60 / 2048) for i, n in enumerate(("tooth", "gum", "mouth", "ink"))}
for ob, n in ((teeth, "tooth"), (gums, "gum"), (core, "mouth")):
    for l in ob.data.uv_layers.new(name="UVMap").data:
        l.uv = FLAT[n]
lay = eyes.data.uv_layers.new(name="UVMap")
for p in eyes.data.polygons:         # mimic_paint.py EYES: middle x, y -> middle of its square of 110 pixels
    for li in p.loop_indices:
        q = eyes.data.vertices[eyes.data.loops[li].vertex_index].co
        ex, ey, u = (-55, 107, 60) if q.x < 20 else (90, 104, 180)
        # pupil as drawn; the white goes on round the side of the ball
        rx, ry, rd = (31, 41, 30) if q.x < 20 else (23, 34, 30)
        a, b, c = (q.x - ex) / rx, (GROUND - q.z - ey) / ry, -(q.y - rim(ex, ey) + (5 if q.x < 20 else 6)) / rd
        turn, flat2 = math.degrees(math.atan2(math.hypot(a, b), c)), max(1e-6, math.hypot(a, b))
        far = math.sin(math.radians(turn)) if turn < 40 else .643 + .3 * min(1, (turn - 40) / 65)
        lay.data[li].uv = ((u + a / flat2 * far * rx) / 2048, (60 - b / flat2 * far * ry) / 2048)
for ob in (body, eyes, teeth, gums, core):
    for p in ob.data.polygons:
        p.use_smooth = True

img = bpy.data.images.load(os.path.join(ART, "mimic_skin.png"))
img.pack()


def material(name, back=False):
    mt = bpy.data.materials.new(name)
    nt = mt.node_tree
    nt.nodes.clear()
    out, em = nt.nodes.new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeEmission")
    if back:
        em.inputs[0].default_value = (.006, .0006, .0006, 1)
        nt.links.new(em.outputs[0], out.inputs[0])
        mt.use_backface_culling = True
        return mt
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
    # mostly flat like a drawing, a little of the light so the shape reads
    dif, rgb, ramp, mul = nt.nodes.new("ShaderNodeBsdfDiffuse"), nt.nodes.new("ShaderNodeShaderToRGB"), nt.nodes.new("ShaderNodeMapRange"), nt.nodes.new("ShaderNodeVectorMath")
    ramp.inputs["To Min"].default_value, ramp.inputs["To Max"].default_value = .55, 1.0
    ramp.inputs["From Max"].default_value = .8
    mul.operation = "SCALE"
    dif.inputs[0].default_value = (.8, .8, .8, 1)
    L = nt.links.new
    L(dif.outputs[0], rgb.inputs[0]); L(rgb.outputs[0], ramp.inputs[0]); L(tex.outputs[0], mul.inputs[0]); L(ramp.outputs[0], mul.inputs["Scale"])
    L(mul.outputs[0], em.inputs[0]); L(em.outputs[0], out.inputs[0])
    return mt


ink, paint = material("Mimic_Ink", True), material("Mimic_Skin")
for ob in (body, eyes, teeth, gums, core):
    ob.data.materials.clear(); ob.data.materials.append(paint)
    for p in ob.data.polygons:
        p.material_index = 0
# the ink line round it: a slightly bigger black copy that only shows its inside
line = body.copy(); line.data = body.data.copy(); line.name = "Mimic_Outline"; col.objects.link(line)
dd = line.modifiers.new("d", "DECIMATE"); dd.ratio = .5; apply(line)
bm = bmesh.new(); bm.from_mesh(line.data); bm.normal_update()
moves = [(v, v.normal * (4.6 + 1.6 * math.sin(v.co.z * .05) * math.sin(v.co.x * .07 + 1))) for v in bm.verts]
for v, m in moves:
    v.co += m
bmesh.ops.reverse_faces(bm, faces=bm.faces)
for li in (l for f in bm.faces for l in f.loops):
    li[bm.loops.layers.uv.active].uv = FLAT["ink"]
bm.to_mesh(line.data); bm.free()
line.data.materials.clear(); line.data.materials.append(ink)

for ob in (body, eyes, teeth, gums, core, line):
    ob.data.transform(Matrix.Scale(K, 4))
    ob.data.update()
print("triangles", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in col.objects})
z = [v.co.z for v in body.data.vertices]
print("height %.3f to %.3f m" % (min(z), max(z)))

# ---- light, cameras --------------------------------------------------------------------------------
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN")); sun.data.energy = 2.6; sun.rotation_euler = (.75, .15, -.5); scene.collection.objects.link(sun)
w = bpy.data.worlds.new("World"); scene.world = w
w.node_tree.nodes["Background"].inputs[0].default_value = (.33, .33, .33, 1) if "Background" in w.node_tree.nodes else (0, 0, 0, 1)
scene.view_settings.view_transform = "Standard"
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = 16
cams = {"front": (0, -8, 1.17), "side": (-8, 0, 1.17), "back": (0, 8, 1.17), "three": (-5, -6.5, 2.6), "threeback": (5.2, 6, 2.6), "game": (-5.6, -5.6, 5.6)}
for n, loc in cams.items():
    c = bpy.data.objects.new("Cam_" + n, bpy.data.cameras.new(n)); c.data.type = "ORTHO"; c.data.ortho_scale = 2.55
    c.location = loc; c.rotation_euler = (Vector((0, 0, 1.17)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); scene.collection.objects.link(c)
head = bpy.data.objects.new("Cam_head", bpy.data.cameras.new("head")); head.data.type = "ORTHO"; head.data.ortho_scale = .62
head.location = (-2.5, -5, 2.6); head.rotation_euler = (Vector((0, -.08, 2.12)) - head.location).to_track_quat("-Z", "Y").to_euler(); scene.collection.objects.link(head)
# close-ups of the places the owner marked: chest and waist, knees, back from above
for n, loc, at, size in (("chest", (-5, -4.2, 1.9), (-.08, 0, 1.45), .95), ("knees", (-3, -5, 1.6), (0, 0, .75), .6), ("behind", (3.2, 3.6, 4.2), (.05, .05, 1.75), .95), ("cheek", (-5, -1.2, 2.2), (0, -.08, 2.12), .5)):
    c = bpy.data.objects.new("Cam_" + n, bpy.data.cameras.new(n)); c.data.type = "ORTHO"; c.data.ortho_scale = size
    c.location = loc; c.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); scene.collection.objects.link(c)
CLOSE = ["head", "chest", "knees", "behind", "cheek"]
scene.camera = bpy.data.objects["Cam_three"]
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
if PICS:
    scene.render.resolution_x, scene.render.resolution_y = 520, 1000
    for n in list(cams) + CLOSE:
        scene.camera = bpy.data.objects["Cam_" + n]
        if n in CLOSE:
            scene.render.resolution_x = 1000
        scene.render.filepath = os.path.join(PICS, "mimic3d_" + n + ".png")
        bpy.ops.render.render(write_still=True)
