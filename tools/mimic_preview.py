# Pictures of the Mimic in posed frames, from the files the game will load (make-mimic-probe-body.js --poses).
# Run: blender -b --factory-startup -P tools/mimic_preview.py -- <poses.json> <out folder> <skin.png> [view] [name part]
import bpy, json, sys, os, math
from mathutils import Vector
src, out, skin = sys.argv[sys.argv.index("--") + 1:][:3]
rest = sys.argv[sys.argv.index("--") + 4:]
view, only = (rest + ["game", ""])[0], (rest[1] if len(rest) > 1 else "")
D = json.load(open(src))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
img = bpy.data.images.load(skin)
mt = bpy.data.materials.new("m"); nt = mt.node_tree; nt.nodes.clear()
o, e, t = nt.nodes.new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeTexImage")
t.image = img; nt.nodes.active = t; nt.links.new(t.outputs[0], e.inputs[0]); nt.links.new(e.outputs[0], o.inputs[0]); mt.use_backface_culling = True
poses = [p for p in D["poses"] if only in p["name"]]
cols = max(sum(p["name"].startswith(k) for p in poses) for k in {p["name"].split()[0] for p in poses})
rows = []
for p in poses:
    k = p["name"].split()[0]
    if k not in rows: rows.append(k)
fwd = {"game": Vector((-1, -1, 1)), "side": Vector((-1, 0, .05)), "front": Vector((0, -1, .05))}[view].normalized()
q = fwd.to_track_quat("Z", "Y"); right, up = q @ Vector((1, 0, 0)), q @ Vector((0, 1, 0))
GX, GY = 1.15, 1.35
for p in poses:
    k, i = p["name"].split()
    me = bpy.data.meshes.new(p["name"])
    f = [(a, c, b) for a, b, c in D["f"]]     # the file's depth axis runs the other way than Blender's
    me.from_pydata([(x, z, y) for x, y, z in p["v"]], [], f)
    uv = me.uv_layers.new()
    for l in me.loops: a = D["uv"][l.vertex_index]; uv.data[l.index].uv = (a[0], 1 - a[1])
    me.materials.append(mt)
    ob = bpy.data.objects.new(p["name"], me); sc.collection.objects.link(ob)
    ob.location = right * GX * int(i) - up * GY * rows.index(k)
    for g in range(2):          # the floor, as a cross under it
        c = bpy.data.meshes.new("g"); s = .45; w = .003
        c.from_pydata([(-s, -w, 0), (s, -w, 0), (s, w, 0), (-s, w, 0)] if g else [(-w, -s, 0), (w, -s, 0), (w, s, 0), (-w, s, 0)], [], [(0, 1, 2, 3)])
        b = bpy.data.objects.new("g", c); b.location = ob.location; sc.collection.objects.link(b)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; W, H = GX * cols, GY * len(rows); cam.data.ortho_scale = max(W, H); cam.rotation_mode = "QUATERNION"; cam.rotation_quaternion = q
cam.location = right * (W - GX) / 2 - up * ((H - GY) / 2) + Vector((0, 0, .55)) + fwd * 30
cam.data.clip_end = 100
w = bpy.data.worlds.new("w"); sc.world = w; w.node_tree.nodes["Background"].inputs[0].default_value = (.3, .32, .3, 1) if "Background" in w.node_tree.nodes else (0, 0, 0, 1)
sc.view_settings.view_transform = "Standard"; sc.render.engine = "BLENDER_WORKBENCH"; sh = sc.display.shading; sh.light, sh.color_type, sh.show_backface_culling = "FLAT", "TEXTURE", True
f = 3600 / max(W, H); sc.render.resolution_x, sc.render.resolution_y = int(W * f), int(H * f)
sc.render.filepath = os.path.join(out, "poses_" + view + "_" + (only or "all") + ".png")
bpy.ops.render.render(write_still=True)
