# The Mimic and a player as posable figures in one Blender file, with one action per clip (from mimic_moves.js).
# First set BLENDER_USER_EXTENSIONS to an empty folder: with factory settings Blender deletes the packages of your installed add-ons otherwise
# (it did, 2026-12-28). Run: blender -b --factory-startup -P tools/mimic_actions.py -- <moves.json> <mimic skin.png> <game media folder> <out.blend or -> [sheet folder] [name part] [views] [pictures per clip]
import bpy, json, sys, os
from mathutils import Matrix, Quaternion, Vector
A = sys.argv[sys.argv.index("--") + 1:]
SRC, SKIN, MEDIA, OUT = A[:4]
SHEET, PART, VIEWS, MANY = (A[4:] + ["", "", "game,side", "10"][len(A[4:]):])[:4]
D = json.load(open(SRC)); SC = 1.8 / .981
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene; sc.name = "Mimic moves"
P = lambda v: Vector((v[0], v[2], v[1])) * SC          # the file's axes to Blender's
Q = lambda q: Quaternion((q[0], -q[1], -q[3], -q[2]))
col = {n: bpy.data.collections.new(n) for n in ("Mimic", "Player", "Weapons", "Stage")}
for c in col.values(): sc.collection.children.link(c)

def material(name, png):
    m = bpy.data.materials.new(name); nt = m.node_tree; nt.nodes.clear()
    o, e, t = (nt.nodes.new("ShaderNode" + k) for k in ("OutputMaterial", "Emission", "TexImage"))
    t.image = bpy.data.images.load(png); nt.nodes.active = t
    nt.links.new(t.outputs[0], e.inputs[0]); nt.links.new(e.outputs[0], o.inputs[0]); m.use_backface_culling = True
    return m
def mesh(name, d, mat, where, rig, weights):
    me = bpy.data.meshes.new(name); me.from_pydata([P(v) for v in d["v"]], [], [(a, c, b) for a, b, c in d["f"]])
    uv = me.uv_layers.new(name="UV")
    for l in me.loops: a = d["uv"][l.vertex_index]; uv.data[l.index].uv = (a[0], 1 - a[1])
    me.materials.append(mat); me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me); where.objects.link(ob)
    for b, w in weights.items():
        g = ob.vertex_groups.new(name=b)
        for i, x in w: g.add([i], x, "REPLACE")
    ob.parent = rig; m = ob.modifiers.new("Skeleton", "ARMATURE"); m.object = rig; ob.hide_select = True
    return ob
def rig(name, d, where, extra=()):
    ar = bpy.data.armatures.new(name); ob = bpy.data.objects.new(name, ar); where.objects.link(ob)
    bpy.context.view_layer.objects.active = ob; bpy.ops.object.mode_set(mode="EDIT")
    J = {n: P(v) for n, v in d["joints"].items()}; kids = {}
    for c, p in d["parents"].items(): kids.setdefault(p, []).append(c)
    main = ("Spine", "Spine1", "Neck", "Head", "Forearm", "Hand", "Finger1", "Calf", "Foot", "Toe0", "UpperArm", "Prop1", "Prop2")
    for n, h in J.items():
        b = ar.edit_bones.new(n); b.head = h
        k = [c for c in kids.get(n, []) if c.split("_")[-1] in main and (J[c] - h).length > .02]
        par = d["parents"].get(n)
        b.tail = J[k[0]] if k else h + ((h - J[par]).normalized() * .1 if par and (h - J[par]).length > .01 and "Head" not in n else Vector((0, 0, .18)))
        if n == "Bip01_BackPack": b.tail = h + Vector((0, -.12, -.06))
    for n in extra: b = ar.edit_bones.new(n); b.head = (0, 0, 0); b.tail = (0, 0, .3)
    for c, p in d["parents"].items(): ar.edit_bones[c].parent = ar.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT"); ar.display_type = "STICK"; ob.show_in_front = True
    for b in ob.pose.bones: b.rotation_mode = "QUATERNION"
    return ob
rm, rp = rig("Mimic_Rig", D["mimic"], col["Mimic"]), rig("Player_Rig", D["player"], col["Player"], ["Weapon_" + n for n in D["weapons"]])
mesh("Mimic", D["mimic"], material("Mimic", SKIN), col["Mimic"], rm, D["mimic"]["w"])
mesh("Player", D["player"], material("Player", os.path.join(MEDIA, "textures/Body/MaleBody01.png")), col["Player"], rp, D["player"]["w"])
for n, png in (("Bat", "2handed/BaseballBat.png"), ("Hammer", "1handed/ClubHammer.png"), ("Knife", "1handed/HuntingKnife.png")):
    w = D["weapons"][n]; mesh("Weapon_" + n, w, material(n, os.path.join(MEDIA, "textures/weapons", png)), col["Weapons"], rp, {"Weapon_" + n: [(i, 1) for i in range(len(w["v"]))]})
bag = D["player"]["bag"]; dark = bpy.data.materials.new("Mouth"); nt = dark.node_tree; nt.nodes.clear()
im = bpy.data.images.new("Mouth", 4, 4); im.pixels = [.05, .004, .006, 1] * 16; im.pack()
o, e, t = (nt.nodes.new("ShaderNode" + k) for k in ("OutputMaterial", "Emission", "TexImage")); t.image = im; nt.nodes.active = t; nt.links.new(t.outputs[0], e.inputs[0]); nt.links.new(e.outputs[0], o.inputs[0]); dark.diffuse_color = (.1, .008, .01, 1)
mesh("Player_mouth", {"v": bag["v"], "f": bag["f"], "uv": [(.5, .5)] * len(bag["v"])}, dark, col["Player"], rp, bag["w"])
rs = rig("Squeeze_Rig", D["squeeze"], col["Mimic"]); mesh("Mimic_thin", D["squeeze"], bpy.data.materials["Mimic"], col["Mimic"], rs, D["squeeze"]["w"]); rs.rotation_euler = (0, 0, 3.141592653589793); rs.location = (0, D["offset"] * SC, 0); rs.show_in_front = False
# the Mimic faces the player: turned round, a step towards their head
rm.rotation_euler = (0, 0, 3.141592653589793); rm.location = (0, D["offset"] * SC, 0)

worst = 0
for c in D["clips"]:
    who, ob = {"mimic": (D["mimic"], rm), "player": (D["player"], rp), "squeeze": (D["squeeze"], rs)}[c["who"]]
    act = bpy.data.actions.new(c["name"]); act.use_fake_user = True; act.use_frame_range = True
    ob.animation_data_create().action = act
    n = len(c["frames"]); act.frame_start, act.frame_end = 0, n - 1; act.use_cyclic = c["loop"]
    J = {b: P(v) for b, v in who["joints"].items()}; J.update({"Weapon_" + w: Vector() for w in D["weapons"]})
    keys = {b: ([], [], []) for b in c["frames"][0]}
    for f in c["frames"]:
        if c.get("full"):       # every bone with place and size
            whole = {b: Matrix.LocRotScale(P(v[4:7]), Q(v[:4]) @ ob.data.bones[b].matrix_local.to_quaternion(), Vector((v[7],) * 3)) for b, v in f.items()}
            for b in f:
                par = who["parents"].get(b); rest = ob.data.bones[b].matrix_local; way = whole[b] if not par else (ob.data.bones[par].matrix_local.inverted() @ rest).inverted() @ (whole[par].inverted() @ whole[b])
                if not par: way = rest.inverted() @ whole[b]
                l, k, s = way.decompose()
                if keys[b][0] and keys[b][0][-1].dot(k) < 0: k.negate()
                keys[b][0].append(k); keys[b][1].append(l); keys[b][2].append(s)
            continue
        for b, v in f.items():
            q = Q(v[:4]); par = who["parents"].get(b); local = (Q(f[par][:4]).inverted() @ q) if par else q
            r = ob.data.bones[b].matrix_local.to_quaternion(); k = r.inverted() @ local @ r
            if keys[b][0] and keys[b][0][-1].dot(k) < 0: k.negate()
            keys[b][0].append(k)
            if len(v) > 4: keys[b][1].append(r.inverted() @ (P(v[4:]) - J[b]))
    for b, (rot, loc, big) in keys.items():
        for prop, vals, size in (("rotation_quaternion", rot, 4), ("location", loc, 3), ("scale", big, 3)):
            if not vals: continue
            for i in range(size):
                fc = act.fcurve_ensure_for_datablock(ob, f'pose.bones["{b}"].{prop}', index=i, group_name=b)
                fc.keyframe_points.add(n); fc.keyframe_points.foreach_set("co", [x for t in range(n) for x in (t, vals[t][i])]); fc.update()
    if c["who"] == "player":     # only the weapon of this clip has a size, so no other one can ever hang in the air
        for w in D["weapons"]:
            for i in range(3):
                fc = act.fcurve_ensure_for_datablock(ob, f'pose.bones["Weapon_{w}"].scale', index=i, group_name="Weapon_" + w)
                fc.keyframe_points.add(1); fc.keyframe_points[0].co = (0, 1 if c["weapon"] == "Weapon_" + w else 0); fc.update()
    if c["name"].endswith("_Change"):     # one body goes, the other one is there: by the size of the hips
        first = c["who"] == "player"
        for i in range(3):
            fc = act.fcurve_ensure_for_datablock(ob, 'pose.bones["Bip01_Pelvis"].scale', index=i, group_name="Bip01_Pelvis")
            fc.keyframe_points.add(2)
            for k, (t, v) in zip(fc.keyframe_points, ((0, first), (D["swap"], not first))): k.co = (t, float(v)); k.interpolation = "CONSTANT"
            fc.update()
    if c["name"] in D["crawl"]["swap"]:     # the other way round: the Mimic goes, the copy gets up in its place
        first = c["who"] == "mimic"
        for i in range(3):
            fc = act.fcurve_ensure_for_datablock(ob, 'pose.bones["Bip01_Pelvis"].scale', index=i, group_name="Bip01_Pelvis")
            fc.keyframe_points.add(2)
            for k, (t, v) in zip(fc.keyframe_points, ((0, first), (D["crawl"]["swap"][c["name"]], not first))): k.co = (t, float(v)); k.interpolation = "CONSTANT"
            fc.update()
    if c.get("until") or c.get("from"):     # the thin body takes over from the normal one
        for b in (D["squeeze"]["joints"] if c.get("from") else ["Bip01_Pelvis"]):
            for i in range(3):
                fc = act.fcurve_ensure_for_datablock(ob, f'pose.bones["{b}"].scale', index=i, group_name=b)
                while len(fc.keyframe_points): fc.keyframe_points.remove(fc.keyframe_points[0], fast=True)
                when = ((0, 0), (c["from"], 1), (c["gone"], 0)) if c.get("from") else ((0, 1), (c["until"], 0)); fc.keyframe_points.add(len(when))
                for k, (t, v) in zip(fc.keyframe_points, when): k.co = (t, float(v)); k.interpolation = "CONSTANT"
                fc.update()
    if c.get("travel"):          # only to see it here: in the game the mod moves the Mimic itself
        fc = act.fcurve_ensure_for_datablock(ob, "location", index=1, group_name="Way (the mod does this)")
        fc.keyframe_points.add(n); fc.keyframe_points.foreach_set("co", [x for t in range(n) for x in (t, (D["offset"] + c["travel"][t]) * SC)]); fc.update()

# what plays together
PAIRS = [tuple(p) for p in D["pairs"]]
PAIRS += [(c["name"], "", "") for c in D["clips"] if c["who"] == "mimic" and not any(p[0] == c["name"] for p in PAIRS)]
UI = '''# The clips: 3D view, press N, tab "Mimic". Picking a clip in the Action Editor sets the other figure as well.
import bpy
PAIRS = %r
HOME = %r
def show(i, keep=None):
    a, p, w = PAIRS[i]; O = bpy.data.objects; sc = bpy.context.scene
    for rig, act in (("Mimic_Rig", a), ("Player_Rig", p), ("Squeeze_Rig", "Squeeze_Ending_New" if a == "Mimic_Ending_New" else "")):
        o = O[rig]; o.animation_data_create()
        for b in o.pose.bones: b.location = (0, 0, 0); b.rotation_quaternion = (1, 0, 0, 0); b.scale = (1, 1, 1)
        if o.animation_data.action != bpy.data.actions.get(act): o.animation_data.action = bpy.data.actions.get(act)
        if act: o.animation_data.action_slot = bpy.data.actions[act].slots[0]
    O["Mimic_Rig"].location = (0, HOME, 0)
    both = "Change" in a or "_Far" in a          # the copy stands where the Mimic stands
    O["Player_Rig"].location = (0, HOME if both else 0, 0); O["Player_Rig"].rotation_euler = (0, 0, 3.141592653589793 if both else 0)
    for o in O:
        if o.name in ("Player", "Player_mouth", "Player_Rig"): o.hide_viewport = o.hide_render = not p
        if o.name.startswith("Weapon_"): o.hide_viewport = o.hide_render = o.name != "Weapon_" + w
        if o.name in ("Mimic_thin", "Squeeze_Rig"): o.hide_viewport = o.hide_render = a != "Mimic_Ending_New"
        if o.name.startswith("Wall_"): o.hide_viewport = o.hide_render = o.name[5:] not in a
        if o.name.startswith("Stage_"): o.hide_viewport = o.hide_render = o.name[6:] not in a
        if "clips" in o: o.hide_viewport = o.hide_render = not any(n in a for n in o["clips"].split())
        if o.name == "Door": o.hide_viewport = o.hide_render = "Knock" not in a and "StrikeHead" not in a and ("HeadDoor" not in a or "Off" in a)
    act = bpy.data.actions[a]; loop = act.use_cyclic
    sc.frame_start, sc.frame_end = 0, int(act.frame_end) - (1 if loop else 0)
    if p and not loop: sc.frame_end = int(max(act.frame_end, bpy.data.actions[p].frame_end))
    sc.frame_set(0); sc["fmg_clip"] = i
def follow():
    try:
        now = bpy.context.scene.get("fmg_clip", 0); a, p, w = PAIRS[now]
        get = lambda r: getattr(getattr(bpy.data.objects[r].animation_data, "action", None), "name", "")
        m, h = get("Mimic_Rig"), get("Player_Rig"); hit = []
        if m and m != a: hit = sorted((x[2] != w, i) for i, x in enumerate(PAIRS) if x[0] == m)
        elif h and h != p: hit = sorted((x[0] != a, i) for i, x in enumerate(PAIRS) if x[1] == h)
        if hit: show(hit[0][1])
    except (KeyError, AttributeError, ReferenceError, IndexError): return 1.0 if "Mimic_Rig" in bpy.data.objects else None
    return .2
class FMG_OT_clip(bpy.types.Operator):
    bl_idname = "fmg.mimic_clip"; bl_label = "Show this clip"; i: bpy.props.IntProperty()
    def execute(self, c): show(self.i); return {"FINISHED"}
class FMG_PT_clips(bpy.types.Panel):
    bl_label = "Clips"; bl_idname = "FMG_PT_clips"; bl_space_type = "VIEW_3D"; bl_region_type = "UI"; bl_category = "Mimic"
    def draw(self, c):
        l = self.layout; l.operator("screen.animation_play", text="Play / stop", icon="PLAY"); now = c.scene.get("fmg_clip", -1)
        new = lambda x: "Crawl" in x[0]
        for title, test in (("New, to approve", new), ("Two-handed weapon", lambda x: x[2] == "Bat"), ("One-handed, blunt", lambda x: x[2] == "Hammer"), ("One-handed, blade", lambda x: x[2] == "Knife"), ("Empty hands", lambda x: x[1] and not x[2] and "Change" not in x[0] and "Crawl" not in x[0] and "Ending" not in x[0]), ("Mimic alone", lambda x: not new(x) and (not x[1] or "Change" in x[0] or "Ending" in x[0]))):
            b = l.box(); b.label(text=title)
            mine = [(i, x[0]) for i, x in enumerate(PAIRS) if test(x)]
            if title in ("Mimic alone", "New, to approve"):
                for i, n in mine: b.operator("fmg.mimic_clip", text=n.replace("Mimic_", "").replace("_", " "), depress=i == now).i = i
                continue
            for part, has in (("1 Land", lambda n: "Land_" in n), ("2 Hold", lambda n: "Land_" not in n and "Thrown" not in n and "Lose_" not in n), ("3 Kick-off", lambda n: "Thrown" in n), ("4 Lose, then Ending", lambda n: "Lose_" in n)):
                b.label(text=part); r = b.row(align=True)          # its left hand, right hand, both
                for i, n in mine:
                    if has(n): r.operator("fmg.mimic_clip", text=n.split("_")[-1].replace("Hands", "").replace("Hand", ""), depress=i == now).i = i
for k in (FMG_OT_clip, FMG_PT_clips):
    try: bpy.utils.unregister_class(getattr(bpy.types, k.__name__))
    except Exception: pass
    bpy.utils.register_class(k)
if not bpy.app.background: bpy.app.timers.register(follow, first_interval=.5)
''' % (PAIRS, D["offset"] * SC)
t = bpy.data.texts.new("Mimic_clip_buttons.py"); t.write(UI); t.use_module = True
G = {"__name__": "clips"}; exec(UI, G)

# floor with tile lines (one tile = 1/1.5 units), the light, the camera
T = SC / 1.5
fl = bpy.data.meshes.new("Floor"); fl.from_pydata([(-3 * T, -3 * T, -.004), (3 * T, -3 * T, -.004), (3 * T, 3 * T, -.004), (-3 * T, 3 * T, -.004)], [], [(0, 1, 2, 3)])
fm = bpy.data.materials.new("Floor"); fm.diffuse_color = (.16, .17, .15, 1); fl.materials.append(fm); fo = bpy.data.objects.new("Floor", fl); col["Stage"].objects.link(fo); fo.hide_select = True
dw, dh, dy = .42, 2.05, (D["offset"] - D["door"]) * SC      # a plain door, only there for the knock
do = bpy.data.meshes.new("Door"); do.from_pydata([(x * dw, dy + y, z) for x in (-1, 1) for y in (0, .05) for z in (0, dh)], [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4)])
for n, h in D.get("fences", {}).items():       # a rail or a wire fence, only there for these moves
    y0 = D["offset"] * SC; h *= SC; bars = [(-T, T, h - .04, h)] + ([(-T, T, h * .5, h * .5 + .03)] if h < 1.5 else []) + [(x * T / (2 if h < 1.5 else 8) - .012, x * T / (2 if h < 1.5 else 8) + .012, 0, h) for x in (range(-2, 3) if h < 1.5 else range(-8, 9))]
    v, fa = [], []
    for a, b, lo, hi in bars:
        k = len(v); v += [(x, y0 + y, z) for x in (a, b) for y in (-.012, .012) for z in (lo, hi)]; fa += [tuple(k + i for i in q) for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4))]
    me = bpy.data.meshes.new(n); me.from_pydata(v, [], fa); m = bpy.data.materials.new(n); m.diffuse_color = (.42, .4, .36, 1); me.materials.append(m); fob = bpy.data.objects.new("Stage_" + n, me); col["Stage"].objects.link(fob); fob.hide_select = True
for n, (h, f) in D.get("walls", {}).items():       # a wall with a roof behind it, a fence on its edge
    y0 = D["offset"] * SC; h *= SC; f *= SC; v, fa = [], []; far = y0 + 2.4 * T; tint = []
    def box(x0, x1, a, b, lo, hi, m):
        k = len(v); v.extend((x, y, z) for x in (x0, x1) for y in (a, b) for z in (lo, hi)); fa.extend(tuple(k + i for i in q) for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4))); tint.extend([m] * 6)
    rows = 6 if h < 4 else 12
    for r in range(rows): box(-1.2 * T, 1.2 * T, y0, y0 + .06, h * r / rows, h * (r + 1) / rows, r % 2)
    box(-1.2 * T, 1.2 * T, y0 + .06, far, h - .06, h, 2)
    if f:
        for i in range(9): box(-1.2 * T + i * .3 * T - .012, -1.2 * T + i * .3 * T + .012, y0 - .012, y0 + .012, h, h + f, 3)
        box(-1.2 * T, 1.2 * T, y0 - .02, y0 + .02, h + f - .04, h + f, 3)
    me = bpy.data.meshes.new(n); me.from_pydata(v, [], fa)
    for i, c in enumerate(((.33, .2, .16), (.38, .24, .19), (.2, .22, .24), (.5, .48, .42))): m = bpy.data.materials.new(f"{n}_{i}"); m.diffuse_color = (*c, 1); me.materials.append(m)
    me.polygons.foreach_set("material_index", tint); wo = bpy.data.objects.new("Wall_" + n, me); col["Stage"].objects.link(wo); wo.hide_select = True
W = D.get("window")
if W:                                               # an upstairs window as the game draws it: wall with a hole, trim, glass that breaks, boards
    y0 = D["offset"] * SC; F, lo, hi, half, tr = (W[k] * SC for k in ("floor", "SILL", "TOP", "HALF", "TRIM")); far = y0 + 2.4 * T; top = F * 2
    def solid(name, boxes):
        v, fa, tint = [], [], []
        for x0, x1, a, b, z0, z1, m in boxes:
            k = len(v); v += [(x, y, z) for x in (x0, x1) for y in (a, b) for z in (z0, z1)]; fa += [tuple(k + i for i in q) for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4))]; tint += [m] * 6
        me = bpy.data.meshes.new(name); me.from_pydata(v, [], fa)
        for i, c in enumerate(((.33, .2, .16), (.38, .24, .19), (.2, .22, .24), (.5, .48, .42), (.45, .62, .7), (.45, .32, .18), (.03, .03, .04))): m = bpy.data.materials.new(f"{name}_{i}"); m.diffuse_color = (*c, 1); me.materials.append(m)
        me.polygons.foreach_set("material_index", tint); o = bpy.data.objects.new("Wall_" + name, me); col["Stage"].objects.link(o); o.hide_select = True; return o
    w = 1.2 * T; rows = [(-w, w, y0, y0 + .06, F * r / 6, F * (r + 1) / 6, r % 2) for r in range(6)]
    solid("Climb_Window", rows + [(-w, w, y0, y0 + .06, F, F + lo, 0), (-w, -half, y0, y0 + .06, F + lo, F + hi, 1), (half, w, y0, y0 + .06, F + lo, F + hi, 1), (-w, w, y0, y0 + .06, F + hi, top, 0), (-w, w, y0 + .06, far, F - .06, F, 2),
        (-half - tr, half + tr, y0 - .04, y0, F + hi, F + hi + tr, 3), (-half - tr, half + tr, y0 - .04, y0, F + lo - tr, F + lo, 3), (-half - tr, -half, y0 - .04, y0, F + lo, F + hi, 3), (half, half + tr, y0 - .04, y0, F + lo, F + hi, 3)])
    pane = solid("Climb_Window_", [(-half, half, y0 + .02, y0 + .03, F + lo, F + hi, 4)]); pane.name = "Wall_Climb_Windo"
    act = bpy.data.actions.new("Glass"); act.use_fake_user = True; pane.animation_data_create().action = act
    for i in range(3):
        fc = act.fcurve_ensure_for_datablock(pane, "scale", index=i); fc.keyframe_points.add(2)
        for k, (t, s) in zip(fc.keyframe_points, ((0, 1), (W["glass"], 0))): k.co = (t, s); k.interpolation = "CONSTANT"
        fc.update()
    solid("Climb_WindowBoards", [(-half - .1, half + .1, y0 - .07, y0 - .04, F + lo + (hi - lo) * (.12 + .26 * i), F + lo + (hi - lo) * (.12 + .26 * i) + .16, 5) for i in range(3)])
    # sideways: a long wall with a hole in the ground before it. Its left is Blender's -x
    def long(name, high, x0, x1): return [(x0, x1, y0, y0 + .06, high * r / 8, high * (r + 1) / 8, r % 2) for r in range(8)]
    for n in ("SideWays", "LeapSide", "LeapUp"): solid("Climb_" + n, long(n, 3.4 * SC, -2.2 * SC, .8 * SC))
    g = W["gap"]; gx = -g["dx"] * SC; F2 = F * g["floors"]; a, b = -2.4 * SC, .8 * SC
    solid("Climb_OverGap", long("OverGap", F2, a, b) + [(a, b, y0, y0 + .06, F2, F2 + lo, 0), (a, gx - half, y0, y0 + .06, F2 + lo, F2 + hi, 1), (gx + half, b, y0, y0 + .06, F2 + lo, F2 + hi, 1), (a, b, y0, y0 + .06, F2 + hi, F2 + F, 0), (a, b, y0 + .06, far, F2 - .06, F2, 2),
        (gx - half - tr, gx + half + tr, y0 - .04, y0, F2 + hi, F2 + hi + tr, 3), (gx - half - tr, gx + half + tr, y0 - .04, y0, F2 + lo - tr, F2 + lo, 3), (gx - half - tr, gx - half, y0 - .04, y0, F2 + lo, F2 + hi, 3), (gx + half, gx + half + tr, y0 - .04, y0, F2 + lo, F2 + hi, 3),
        (a, -.55 * SC, y0 - 2.4 * T, y0, 0, .01, 3), (a + .06, -.55 * SC - .06, y0 - 2.4 * T + .06, y0, .01, .014, 6)])
    gp = solid("Climb_OverGap_", [(gx - half, gx + half, y0 + .02, y0 + .03, F2 + lo, F2 + hi, 4)]); gp.name = "Wall_Climb_OverGa"
    ga = bpy.data.actions.new("Glass_gap"); ga.use_fake_user = True; gp.animation_data_create().action = ga
    for i in range(3):
        fc = ga.fcurve_ensure_for_datablock(gp, "scale", index=i); fc.keyframe_points.add(2)
        for k, (t, s) in zip(fc.keyframe_points, ((0, 1), (g["glass"], 0))): k.co = (t, s); k.interpolation = "CONSTANT"
        fc.update()
# the crawl (mimic_crawl.js): a wall with a window, what stands behind it, one tile each. The room is on the far side
K = D["crawl"]; W = D["window"]; y0 = D["offset"] * SC; w, half, lo, hi, top = T / 2, W["HALF"] * SC, W["SILL"] * SC, W["TOP"] * SC, K["top"] * SC
def prop(name, clips, boxes, colour):
    v, fa = [], []
    for x0, x1, a, b, z0, z1 in boxes:
        k = len(v); v += [(x, y, z) for x in (x0, x1) for y in (a, b) for z in (z0, z1)]; fa += [tuple(k + i for i in q) for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4))]
    me = bpy.data.meshes.new(name); me.from_pydata(v, [], fa); m = bpy.data.materials.new(name); m.diffuse_color = (*colour, 1); me.materials.append(m)
    o = bpy.data.objects.new(name, me); col["Stage"].objects.link(o); o.hide_select = True; o["clips"] = clips; bm = __import__("bmesh").new(); bm.from_mesh(me); __import__("bmesh").ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); return o
INSIDE = "Crawl_In Crawl_Down Crawl_OneCrate Crawl_ThreeCrates"
prop("Crawl_wall", INSIDE, [(-1.5 * T, -half, y0, y0 + .06, 0, hi), (half, 1.5 * T, y0, y0 + .06, 0, hi), (-half, half, y0, y0 + .06, 0, lo), (-1.5 * T, 1.5 * T, y0, y0 + .06, hi, hi + .35)], (.46, .44, .4))
prop("Crawl_frame", INSIDE, [(-half - .05, half + .05, y0 - .03, y0, hi, hi + .06), (-half - .05, half + .05, y0 - .03, y0, lo - .06, lo), (-half - .05, -half, y0 - .03, y0, lo, hi), (half, half + .05, y0 - .03, y0, lo, hi)], (.75, .73, .68))
crates = lambda n: [(-w + .04, w - .04, y0 + .09 + T * i, y0 + T * (i + 1) - .04, 0, top - .005) for i in range(n)]
laths = lambda n: [(-w + .015, w - .015, y0 + .065 + T * i, y0 + T * (i + 1) - .015, top * h - .09, top * h) for i in range(n) for h in (.12, 1)]
for n, clips in ((1, "Crawl_In Crawl_Down Crawl_OneCrate"), (3, "Crawl_ThreeCrates")): prop("Crawl_crates_%d" % n, clips, crates(n), (.36, .25, .14)); prop("Crawl_laths_%d" % n, clips, laths(n), (.27, .18, .1))
prop("Crawl_top", "Crawl_Over", [(-w, w, y0 - 2 * T, y0 + 2 * T, top - .06, top)], (.36, .25, .14))
glass = prop("Crawl_glass", "Crawl_In Crawl_OneCrate Crawl_ThreeCrates", [(-half, half, y0 + .02, y0 + .03, lo, hi)], (.45, .62, .68)); ga = bpy.data.actions.new("Glass_crawl"); ga.use_fake_user = True; glass.animation_data_create().action = ga
for i in range(3):
    fc = ga.fcurve_ensure_for_datablock(glass, "scale", index=i); fc.keyframe_points.add(2)
    for k, (t, s) in zip(fc.keyframe_points, ((0, 1), (K["hit"], 0))): k.co = (t, s); k.interpolation = "CONSTANT"
    fc.update()
dm = bpy.data.materials.new("Door"); dm.diffuse_color = (.3, .2, .12, 1); do.materials.append(dm); dob = bpy.data.objects.new("Door", do); col["Stage"].objects.link(dob); dob.hide_select = True
cam = bpy.data.objects.new("Game_view", bpy.data.cameras.new("Game_view")); col["Stage"].objects.link(cam); sc.camera = cam; cam.data.type = "ORTHO"; cam.rotation_mode = "QUATERNION"
def look(view, big, mid):
    f = {"game": Vector((-1, -1, .82)), "back": Vector((1, 1, .82)), "side": Vector((-1, 0, .08)), "other": Vector((1, 0, .08)), "front": Vector((0, -1, .08)), "top": Vector((0, -.01, 1))}[view].normalized()
    cam.rotation_quaternion = f.to_track_quat("Z", "Y"); cam.location = Vector(mid) + f * 20; cam.data.ortho_scale = big
sc.render.fps = 30; sc.view_settings.view_transform = "Standard"; sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading; sh.light, sh.color_type, sh.show_backface_culling = "FLAT", "TEXTURE", True
sc.world = bpy.data.worlds.new("World")
look("back", 3.7, (0, .7, .9)); G["show"](next(i for i, x in enumerate(PAIRS) if x[0] == "Mimic_Crawl_OneCrate_Near"))
if OUT != "-":
    for screen in bpy.data.screens:        # flat, as drawn: no light, no shine
        for a in screen.areas:
            if a.type == "VIEW_3D": v = a.spaces.active.shading; v.type, v.light, v.color_type, v.show_backface_culling = "SOLID", "FLAT", "TEXTURE", True
    bpy.ops.file.pack_all(); bpy.ops.wm.save_as_mainfile(filepath=OUT)
if SHEET:
    os.makedirs(SHEET, exist_ok=True); sc.render.resolution_x = sc.render.resolution_y = 420
    for i, x in enumerate(PAIRS):
        name = x[0].replace("Mimic_", "") + ("_" + (x[2] or "Bare") if x[1] else "")
        if not any(p in name for p in PART.split(",")): continue
        G["show"](i); last = sc.frame_end
        low = "Hold" in x[1] or "_vs_" in x[1]
        for v in VIEWS.split(","):
            look(v, *((5.2, (0, 1.3, .9)) if "Three" in name else (3.7, (0, .7, .9)) if "Crawl" in name else (10.5, (-1.2, .3, 4.1)) if "OverGap" in name else (5.4, (-1.2, .3, 3.1)) if any(n in name for n in ("SideWays", "Leap")) else ()) or (7.4 if "Climb_Window" in name else 9.6 if "TwoFloors" in name else 4.2 if "Climb_Wall" in name else 7 if "Climb_" in name else 5.6 if "Fence" in name else 2.2 if "Ending" in name else 2.5 if low else 3.6, (0, .3, 3.3) if "Climb_Window" in name else (0, .3, 3.6) if "TwoFloors" in name else (0, .3, 2) if "Climb_Wall" in name else (0, .3, 2.7) if "Climb_" in name else (0, .3, 1.7) if "Fence" in name else (0, .3, .75) if "Ending" in name else (0, .45, .5) if low else (0, -.4, 1.1)))
            for k in range(int(MANY)):
                sc.frame_set(round(last * k / (int(MANY) - (0 if bpy.data.actions[x[0]].use_cyclic else 1)))); sc.render.filepath = os.path.join(SHEET, f"{name}__{v}__{k:02d}.png"); bpy.ops.render.render(write_still=True)
