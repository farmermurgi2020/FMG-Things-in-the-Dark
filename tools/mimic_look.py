# The Mimic in other looks, for the Workbench (RM-27, round 2): renders posed frames of the body the game loads, see-through behind it.
#   POSES='{"Walk":32,"Idle":4}' node tools/make-mimic-probe-body.js --poses <poses.json>
#   py tools/mimic_look_skins.py <folder>                                           the skins: now, shadow, glow (only what shines)
#   blender -b --factory-startup -P tools/mimic_look.py -- <poses.json> <folder>     -> <folder>/<skin>_<pose>_<n>.png and close-ups
#   py tools/mimic_look_sheet.py <folder> <screenshot>                               -> content/sprites/mimic_look_*.png
import bpy, json, sys, os
from mathutils import Vector
src, out = sys.argv[sys.argv.index("--") + 1:][:2]
D = json.load(open(src))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
mt = bpy.data.materials.new("m"); mt.use_nodes = True; nt = mt.node_tree; nt.nodes.clear()
o, e, t = nt.nodes.new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeTexImage")
nt.nodes.active = t; nt.links.new(t.outputs[0], e.inputs[0]); nt.links.new(e.outputs[0], o.inputs[0]); mt.use_backface_culling = True
skins = {k: bpy.data.images.load(os.path.join(out, "skin_" + k + ".png")) for k in (os.environ.get("SKINS") or "shadow,glow,blood,blood2,bloodglow").split(",")}
f = [(a, c, b) for a, b, c in D["f"]]
obs = []
for p in D["poses"]:
    me = bpy.data.meshes.new(p["name"]); me.from_pydata([(x, z, y) for x, y, z in p["v"]], [], f)
    uv = me.uv_layers.new()
    for l in me.loops: a = D["uv"][l.vertex_index]; uv.data[l.index].uv = (a[0], 1 - a[1])
    me.materials.append(mt); ob = bpy.data.objects.new(p["name"], me); sc.collection.objects.link(ob); ob.hide_render = True; obs.append(ob)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.clip_end = 100; cam.rotation_mode = "QUATERNION"
sc.view_settings.view_transform = "Standard"; sc.render.engine = "BLENDER_WORKBENCH"; sc.render.film_transparent = True
sc.render.image_settings.color_mode = "RGBA"
sh = sc.display.shading; sh.light, sh.color_type, sh.show_backface_culling = "FLAT", "TEXTURE", True
def shoot(ob, name, fwd, middle, size, px):
    q = Vector(fwd).normalized().to_track_quat("Z", "Y"); cam.rotation_quaternion = q; cam.location = Vector(middle) + Vector(fwd).normalized() * 30
    cam.data.ortho_scale = size; sc.render.resolution_x = sc.render.resolution_y = px; ob.hide_render = False
    for k, im in skins.items():
        t.image = im; sc.render.filepath = os.path.join(out, "%s_%s.png" % (k, name)); bpy.ops.render.render(write_still=True)
    ob.hide_render = True
top = max(v.co.z for v in obs[0].data.vertices); print("height", top)
GAME = (-1, -1, .8165)             # the game's camera: 30 degrees down
for ob in obs:
    n = ob.name.replace(" ", "_")
    if n.startswith("Walk"): shoot(ob, n, GAME, (0, 0, .5 * top), top * 1.5, 600)
idle = next(o for o in obs if o.name == "Idle 0")
hz = [v.co for v in idle.data.vertices if v.co.z > .86 * top]; c = sum(hz, Vector()) / len(hz)
shoot(idle, "face", (-.35, -1, .12), (c.x, c.y, c.z - .1 * top), top * .5, 900)
shoot(idle, "side", (-1, -.12, .1), (c.x, c.y, c.z - .1 * top), top * .5, 900)
shoot(idle, "full", (-.5, -1, .1), (0, 0, .5 * top), top * 1.15, 1000)
