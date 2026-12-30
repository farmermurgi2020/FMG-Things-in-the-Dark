"""Model pack for Project Viewpoint (first / third person view only; the game's own iso view keeps the sprites).

  blender -b --factory-startup -P tools/angel_viewpoint.py

Reads the approved models (content/blender/angel3d_v3/*.blend), builds the empty pedestal from the approved sprites, and
writes .obj + .mtl + .png and the manifest to FMGThingsInTheDark/common/media/viewpoint/. Edit this script, not the output.

The pack's axes (measured on a published pack): x east, y SOUTH, z up, one unit = one tile, origin = middle of the tile's
floor; a model faces south at 0 degrees, E -90, N 180, W 90. Blender's y runs north, so y and the winding are turned round.
"""
import math
import os

import bmesh
import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "content", "blender", "angel3d_v3")
SPRITES = os.path.join(ROOT, "content", "sprites")
OUT = os.path.join(ROOT, "FMGThingsInTheDark", "common", "media", "viewpoint")
SHEET = "fmg_titd_angel_01_"
FIRST = {"calm": 0, "reach": 4, "pedestal": 8, "lunge": 12, "kneel": 16, "grab": 20, "rising": 24}   # tools/make-tiles.js
GRAVE = "location_community_cemetary_01_", 11      # the game's own angel gravestone (S, E, N, W): an Angel asleep at home
TURN = (("S", 0), ("E", -90), ("N", 180), ("W", 90))
os.makedirs(OUT, exist_ok=True)


def pixels(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)[::-1].copy()            # row 0 = top


def save(a, path):
    h, w = a.shape[:2]
    img = bpy.data.images.new("out", w, h, alpha=False)
    img.pixels.foreach_set(a[::-1].astype(np.float32).ravel())
    img.filepath_raw, img.file_format = path, 'PNG'
    img.save()


def pedestal():
    """The 0.66 block of the sprites: four sides from the profile pictures, the top from the sprite's diamond, soft edges,
    a raised plaque on the front."""
    W, C = 0.66, 320
    atlas = np.ones((C * 2, C * 3, 4), np.float32)
    cell = {"front": (0, 0), "right": (1, 0), "back": (2, 0), "left": (0, 1), "top": (1, 1)}

    def sample(img, x, y):
        x, y = np.clip(x, 0, img.shape[1] - 1.001), np.clip(y, 0, img.shape[0] - 1.001)
        i, j = x.astype(int), y.astype(int)
        f, g = (x - i)[..., None], (y - j)[..., None]
        return ((img[j, i] * (1 - f) + img[j, i + 1] * f) * (1 - g)
                + (img[j + 1, i] * (1 - f) + img[j + 1, i + 1] * f) * g)

    v, u = (np.mgrid[0:C, 0:C] + 0.5) / C
    for name in ("front", "right", "back", "left"):
        img = pixels(os.path.join(SPRITES, f"angel_profile_pedestal_{name}.png"))
        ys, xs = np.where(img[..., 3] > 0.9)
        x0, x1, y0, y1 = xs.min() + 2, xs.max() - 2, ys.min() + 2, ys.max() - 2
        cx, cy = cell[name]
        atlas[cy * C:(cy + 1) * C, cx * C:(cx + 1) * C, :3] = sample(img, x0 + u * (x1 - x0), y0 + v * (y1 - y0))[..., :3]
    # top as drawn on the S sprite: left corner = north-west ... (tools/angel_sprites.py PED_*); u east, v south
    s = pixels(os.path.join(SPRITES, "pedestal_S.png"))
    L, R, T, B = (np.array(p) for p in ((21., 174.), (106., 174.), (63.5, 153.), (63.5, 195.)))
    u2, v2 = 0.03 + u * 0.94, 0.03 + v * 0.94
    p = T + u2[..., None] * (R - T) + v2[..., None] * (L - T)      # T = NW corner, R = NE, L = SW, B = SE
    cx, cy = cell["top"]
    atlas[cy * C:(cy + 1) * C, cx * C:(cx + 1) * C, :3] = sample(s, p[..., 0] - 0.5, p[..., 1] - 0.5)[..., :3]

    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for q in bm.verts:
        q.co.x, q.co.y, q.co.z = q.co.x * W, q.co.y * W, (q.co.z + 0.5) * W
    edges = [e for e in bm.edges if max(q.co.z for q in e.verts) > 0.1]
    bmesh.ops.bevel(bm, geom=edges, offset=0.012, segments=2, affect='EDGES', profile=0.6)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < -0.9], context='FACES')
    # plaque: where the front picture shows it (x 53-271 of 316, y 63-170 of 316)
    px = [(-0.5 + t) * W for t in (53 / 316, 273 / 316)]
    pz = [(1 - t) * W for t in (171 / 316, 62 / 316)]
    q = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    for k in q:
        k.co.x = px[0] if k.co.x < 0 else px[1]
        k.co.z = pz[0] if k.co.z < 0 else pz[1]
        k.co.y = -W / 2 - (0.010 if k.co.y < 0 else -0.004)
    bm.normal_update()
    uv = bm.loops.layers.uv.new()
    for f in bm.faces:
        n = f.normal
        side = "top" if n.z > 0.7 else max((("front", -n.y), ("back", n.y), ("right", -n.x), ("left", n.x)), key=lambda t: t[1])[0]
        cx, cy = cell[side]
        for lp in f.loops:
            c = lp.vert.co
            a = {"front": c.x, "back": -c.x, "right": -c.y, "left": c.y, "top": c.x}[side] / W + 0.5
            b = (0.5 - c.y / W) if side == "top" else 1 - c.z / W
            a, b = (min(0.994, max(0.006, t)) for t in (a, b))
            lp[uv].uv = ((cx + a) / 3, 1 - (cy + b) / 2)
    me = bpy.data.meshes.new("FMGTitD_Pedestal_Game")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("FMGTitD_Pedestal_Game", me)
    bpy.context.scene.collection.objects.link(ob)
    png = os.path.join(OUT, "pedestal.png")
    save(atlas, png)
    mat = bpy.data.materials.new("FMGTitD_Pedestal_Game")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(png)
    tex.image.pack()
    mat.node_tree.links.new(tex.outputs[0], mat.node_tree.nodes["Principled BSDF"].inputs[0])
    me.materials.append(mat)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "FMGTitD_Pedestal.blend"), compress=True)
    return ob


def export(name, ob):
    me = ob.data
    M = ob.matrix_world
    N = M.to_3x3().inverted().transposed()
    uv = me.uv_layers.active.data
    index = {"v": {}, "vt": {}, "vn": {}}
    lines = {"v": [], "vt": [], "vn": []}

    def ref(kind, values, digits):
        text = " ".join(f"{x:.{digits}f}" for x in values)
        if text not in index[kind]:
            index[kind][text] = len(index[kind]) + 1
            lines[kind].append(f"{kind} {text}")
        return index[kind][text]

    faces, corners = [], set()
    me.calc_loop_triangles()
    for t in me.loop_triangles:
        f = []
        for lp in reversed(t.loops):                      # y turned round, so the winding too
            p = M @ me.vertices[me.loops[lp].vertex_index].co
            n = (N @ me.corner_normals[lp].vector).normalized()
            f.append((ref("v", (p.x, -p.y, p.z), 4), ref("vt", uv[lp].uv, 5), ref("vn", (n.x, -n.y, n.z), 2)))
        corners.update(f)
        faces.append("f " + " ".join("/".join(map(str, c)) for c in f))
    with open(os.path.join(OUT, name + ".obj"), "w", newline="\n") as h:
        h.write(f"# FMG Things in the Dark: {name}. x east, y south, z up, tile units\nmtllib {name}.mtl\nusemtl stone\n")
        h.write("\n".join(lines["v"] + lines["vt"] + lines["vn"] + faces) + "\n")
    with open(os.path.join(OUT, name + ".mtl"), "w", newline="\n") as h:
        h.write(f"newmtl stone\nKd 1 1 1\nd 1\nmap_Kd {name}.png\n")
    c = np.array([(M @ v.co)[:] for v in me.vertices])
    print("PACK", name, len(faces), "triangles", len(corners), "corners", "min", c.min(0).round(3), "max", c.max(0).round(3), flush=True)


for name in FIRST:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if name == "pedestal":
        export(name, pedestal())
        continue
    stem = "FMGTitD_Angel" + name.capitalize()
    bpy.ops.wm.open_mainfile(filepath=os.path.join(SRC, stem + ".blend"))
    export(name, bpy.data.objects[stem + "_Game"])
    save(pixels(os.path.join(SRC, stem + ".png")), os.path.join(OUT, name + ".png"))



def gravestone(top=0.66):
    """An Angel at home: the calm one standing on the pedestal, both as exported, so nothing jumps when it leaves."""
    out, start = {"v": [], "vt": [], "vn": [], "f": []}, {"v": 0, "vt": 0, "vn": 0}
    for name, dz in (("pedestal", 0.0), ("calm", top)):
        out["f"].append("usemtl " + name)
        lines = open(os.path.join(OUT, name + ".obj")).read().splitlines()
        for text in lines:
            kind, _, rest = text.partition(" ")
            if kind == "v":
                x, y, z = rest.split()
                out["v"].append(f"v {x} {y} {float(z) + dz:.4f}")
            elif kind in ("vt", "vn"):
                out[kind].append(text)
            elif kind == "f":
                out["f"].append("f " + " ".join("/".join(str(int(i) + start[k]) for i, k in zip(c.split("/"), ("v", "vt", "vn")))
                                                for c in rest.split()))
        start = {k: len(out[k]) for k in start}
    with open(os.path.join(OUT, "gravestone.obj"), "w", newline="\n") as h:
        h.write("# FMG Things in the Dark: gravestone. x east, y south, z up, tile units\nmtllib gravestone.mtl\n")
        h.write("\n".join(out["v"] + out["vt"] + out["vn"] + out["f"]) + "\n")
    with open(os.path.join(OUT, "gravestone.mtl"), "w", newline="\n") as h:
        h.write("".join(f"newmtl {n}\nKd 1 1 1\nd 1\nmap_Kd {n}.png\n" for n in ("pedestal", "calm")))
    print("PACK gravestone", sum(q.startswith("f ") for q in out["f"]), "triangles")


gravestone()
with open(os.path.join(OUT, "angels.properties"), "w", newline="\n") as h:
    h.write("# Made by tools/angel_viewpoint.py. A bind is model,degrees,x,y,z,scale\n")
    h.write("id=fmg-things-in-the-dark\nname=FMG Things in the Dark\nversion=1\n")
    for name, first in FIRST.items():
        h.write(f"model.{name}={name}.obj\n")
        for i, (_, deg) in enumerate(TURN):
            h.write(f"bind.{SHEET}{first + i}={name},{deg},0,0,0,1\n")
    h.write("model.gravestone=gravestone.obj\n")
    for i, (_, deg) in enumerate(TURN):
        h.write(f"bind.{GRAVE[0]}{GRAVE[1] + i}=gravestone,{deg},0,0,0,1\n")
print("PACK done")
