"""Kneeling robe for the 'kneel' pose (owner 2026-12-20: "one knee down, the other foot forward with the knee up,
torso upright, reaching" - like a man kneeling to reach out).

The lower robe is the fitted 3D robe (tools/angel_models.py) reshaped to drape over two legs: the front knee raised
(thigh level, shin straight down), the back knee on the ground with its foot behind. Every point of the reshaped robe
keeps the vanilla pixel it had when standing (projected through the game camera), so the robe keeps vanilla's own
folds, grain and grime; only the change in how much each bit faces the light is added.

Run inside Blender: KN = {"__name__": "angel_kneel_lib"}; exec(open(path).read(), KN)
  KN["kneel_robe"](scene, facing, S, M, tmpdir) -> RGBA (H x W) in the ground frame
"""
import math
import os
import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HIP_STAND = 0.85            # tiles above the ground (S["HIP_Z"])
HIP_KNEEL = 0.55
DROP = HIP_STAND - HIP_KNEEL
LEGS = [  # (a, b, radius): capsules the robe drapes over (front -Y; the raised knee on +X, towards the camera)
    ((0.09, 0.0, 0.52), (0.11, -0.37, 0.52), 0.085),    # front thigh, level: the knee up and forward
    ((0.11, -0.37, 0.52), (0.11, -0.39, 0.06), 0.07),   # front shin, straight down
    ((0.11, -0.39, 0.06), (0.11, -0.49, 0.03), 0.055),  # front foot
    ((-0.09, 0.02, 0.52), (-0.09, -0.08, 0.07), 0.10),  # back thigh, down to the knee on the ground
    ((-0.09, -0.08, 0.07), (-0.09, 0.34, 0.07), 0.08),  # back shin, lying behind
    ((-0.09, 0.34, 0.08), (-0.09, 0.40, 0.02), 0.06),   # back foot, on its toes
]
MARGIN = 0.025              # cloth thickness over the legs
LIGHT = Vector((-0.35, -1.0, 1.3)).normalized()         # same sun as S["look_setup"]


def _ray_exit(o, d, a, b, r):
    """Largest t >= 0 where the horizontal ray o + t d is inside capsule (a, b, r); None if it misses."""
    # sample: the capsule is small, a fine march is plenty and simple
    best = None
    ab = b - a
    L2 = ab.length_squared
    for i in range(1, 160):
        t = i * 0.005
        p = o + d * t
        k = max(0.0, min(1.0, (p - a).dot(ab) / L2)) if L2 > 0 else 0.0
        if (p - (a + ab * k)).length <= r:
            best = t
    return best


def kneel_point(p):
    """Standing robe point (figure frame, on the ground) -> kneeling."""
    x, y, z = p
    if z >= HIP_STAND:
        return Vector((x, y, z - DROP))
    t = z / HIP_STAND
    zk = HIP_KNEEL * t
    r = math.hypot(x, y)
    if r < 1e-6:
        return Vector((x, y, zk))
    d = Vector((x / r, y / r, 0))
    o = Vector((0, 0, zk))
    need = 0.0
    for a, b, rad in LEGS:
        e = _ray_exit(o, d, Vector(a), Vector(b), rad + MARGIN)
        if e is not None:
            need = max(need, e)
    rr = max(r, need)
    return Vector((d.x * rr, d.y * rr, zk))


def _robe_meshes(M):
    """(standing bmesh, kneeling bmesh) with the same vertices and faces."""
    st = bmesh.new()
    M["robe"](st)
    st.verts.ensure_lookup_table()
    kn = st.copy()
    kn.verts.ensure_lookup_table()
    segs = 40
    n = len(kn.verts)
    rings = n // segs
    # reshape, then smooth only the push-out (radius change) around each ring and between rings
    new = [kneel_point(v.co) for v in st.verts]
    delta = np.array([math.hypot(new[i].x, new[i].y) - math.hypot(st.verts[i].co.x, st.verts[i].co.y)
                      if st.verts[i].co.z < HIP_STAND else 0.0 for i in range(n)])
    D = delta[:rings * segs].reshape(rings, segs)
    for _ in range(2):
        D = 0.5 * D + 0.25 * (np.roll(D, 1, 1) + np.roll(D, -1, 1))
        D[1:-1] = 0.5 * D[1:-1] + 0.25 * (D[:-2] + D[2:])
    for i in range(rings * segs):
        v0 = st.verts[i].co
        r0 = math.hypot(v0.x, v0.y)
        if r0 < 1e-6 or v0.z >= HIP_STAND:
            kn.verts[i].co = new[i]
            continue
        rr = r0 + D.flat[i]
        kn.verts[i].co = Vector((v0.x / r0 * rr, v0.y / r0 * rr, new[i].z))
    for i in range(rings * segs, n):
        kn.verts[i].co = new[i]
    return st, kn


def _texture(S, facing):
    """vanilla figure (cut from its block), its edge grown outwards so edge points never pick up the background."""
    v = S["vanilla"](facing)
    m = S["figure_mask"](facing)
    fig = v * m[..., None]
    fig[..., 3] = m.astype(float)
    grown = S["_inpaint"](fig, ~m, iters=8)
    name = "_FMGTitD_KneelTex"
    img = bpy.data.images.get(name)
    if img is None or tuple(img.size) != (S["W"], S["H"]):
        if img:
            bpy.data.images.remove(img)
        img = bpy.data.images.new(name, S["W"], S["H"], alpha=True)
    img.colorspace_settings.name = 'sRGB'
    img.pixels.foreach_set(np.ascontiguousarray(grown[::-1]).ravel().astype(np.float32))
    img.update()
    return img


def _material(img):
    m = bpy.data.materials.get("_FMGTitD_KneelMat") or bpy.data.materials.new("_FMGTitD_KneelMat")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "vanilla"
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Linear'
    tex.extension = 'EXTEND'
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = 'DOT_PRODUCT'
    dot.inputs[1].default_value = LIGHT
    lam = nt.nodes.new("ShaderNodeMath")
    lam.operation = 'MAXIMUM'
    lam.inputs[1].default_value = 0.0
    amb = nt.nodes.new("ShaderNodeMath")
    amb.operation = 'MULTIPLY_ADD'
    amb.inputs[1].default_value = 0.65
    amb.inputs[2].default_value = 0.35
    old = nt.nodes.new("ShaderNodeAttribute")
    old.attribute_name = "light_old"
    div = nt.nodes.new("ShaderNodeMath")
    div.operation = 'DIVIDE'
    clamp = nt.nodes.new("ShaderNodeClamp")
    clamp.inputs["Min"].default_value = 0.65
    clamp.inputs["Max"].default_value = 1.4
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = 'RGBA'
    mul.blend_type = 'MULTIPLY'
    mul.inputs["Factor"].default_value = 1.0
    em = nt.nodes.new("ShaderNodeEmission")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    L = nt.links.new
    L(uv.outputs["UV"], tex.inputs["Vector"])
    L(geo.outputs["Normal"], dot.inputs[0])
    L(dot.outputs["Value"], lam.inputs[0])
    L(lam.outputs[0], amb.inputs[0])
    L(amb.outputs[0], div.inputs[0])
    L(old.outputs["Fac"], div.inputs[1])
    L(div.outputs[0], clamp.inputs["Value"])
    L(tex.outputs["Color"], mul.inputs[6])
    L(clamp.outputs[0], mul.inputs[7])
    L(mul.outputs[2], em.inputs["Color"])
    L(tex.outputs["Alpha"], mix.inputs["Fac"])
    L(tr.outputs[0], mix.inputs[1])
    L(em.outputs[0], mix.inputs[2])
    L(mix.outputs[0], out.inputs["Surface"])
    return m


def kneel_robe(scene, facing, S, M, tmpdir):
    st, kn = _robe_meshes(M)
    turn = Matrix.Rotation(math.radians(S["FACING_TURN"][facing]), 3, 'Z')
    # vanilla pixel and light of each standing point (on its block), handed to the kneeling copy
    st.normal_update()
    uvs, light = [], []
    for v in st.verts:
        px, py = S["project"]((v.co.x, v.co.y, v.co.z + S["PED_TOP_Z"]), facing)
        uvs.append((px / S["W"], 1 - py / S["H"]))
        n = turn @ v.normal
        light.append(0.35 + 0.65 * max(0.0, n.dot(LIGHT)))
    st.free()
    uv_layer = kn.loops.layers.uv.new("vanilla")
    kn.verts.ensure_lookup_table()
    for f in kn.faces:
        for lp in f.loops:
            lp[uv_layer].uv = uvs[lp.vert.index]
    name = "FMGTitD_KneelRobe"
    old = bpy.data.objects.get(name)
    if old:
        me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        bpy.data.meshes.remove(me)
    me = bpy.data.meshes.new(name)
    kn.to_mesh(me)
    kn.free()
    at = me.attributes.new("light_old", 'FLOAT', 'POINT')
    at.data.foreach_set("value", light)
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    me.materials.append(_material(_texture(S, facing)))
    eng, samples, dn = scene.render.engine, scene.cycles.samples, scene.cycles.use_denoising
    vt = scene.view_settings.view_transform
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 16
    scene.cycles.use_denoising = False
    scene.view_settings.view_transform = 'Standard'
    try:
        r = S["render_facing"](scene, ob, facing, os.path.join(tmpdir, f"_kneelrobe_{facing}.png"), 0.0)
    finally:
        scene.render.engine, scene.cycles.samples, scene.cycles.use_denoising = eng, samples, dn
        scene.view_settings.view_transform = vt
        ob.hide_render = ob.hide_viewport = True
    return r
