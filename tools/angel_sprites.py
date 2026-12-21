"""FMG Things in the Dark - RM-8 sprite renders, run inside the live Blender.

exec(open(r"<repo>/tools/angel_sprites.py").read(), g); then call g["..."] functions.
The game's sprite camera: orthographic, 30 degrees down, looking north-west (Blender: from +X -Y), 1 tile = 90.51 px
at 2x (a tile is a 128 x 64 diamond, one tile of height = 78.4 px). A 2x tile sprite is 128 x 256 with the floor
centre of the tile at (64, 224). Facings S, E, N, W = the model's front (-Y) turned to face -Y, +X, +Y, -X.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

PX_PER_TILE = 64 * math.sqrt(2)          # 90.51
W, H = 128, 256
FLOOR_PX = (64, 224)                      # floor centre of the tile, from the top-left
FACING_TURN = {"S": 0, "E": 90, "N": 180, "W": -90}
CAM = "FMGTitD_IsoCam"
VANILLA = {"S": "location_community_cemetary_01_11", "E": "location_community_cemetary_01_12",
           "N": "location_community_cemetary_01_13", "W": "location_community_cemetary_01_14"}


def iso_camera(scene, oversample=4):
    cam = bpy.data.objects.get(CAM)
    if cam is None:
        cam = bpy.data.objects.new(CAM, bpy.data.cameras.new(CAM))
        scene.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = H / PX_PER_TILE          # ortho_scale spans the longer side (the height)
    elev = math.radians(30)
    d = Vector((1, -1, 0)).normalized() * math.cos(elev) + Vector((0, 0, math.sin(elev)))
    # the frame centre sits (H/2 - FLOOR_PX[1]) px from the floor point on screen; move along the screen's up axis
    up = Vector((0, 0, 1)) - d * d.z
    up.normalize()
    centre = up * ((FLOOR_PX[1] - H / 2) / PX_PER_TILE)
    cam.location = centre + d * 20
    cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    cam.data.clip_end = 100
    scene.camera = cam
    scene.render.resolution_x = W * oversample
    scene.render.resolution_y = H * oversample
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    return cam


def render_to(scene, path):
    scene.render.filepath = path
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    bpy.ops.render.render(write_still=True)
    return path


def load_rgba(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)[::-1].copy()          # top row first


def save_rgba(arr, path):
    h, w = arr.shape[:2]
    img = bpy.data.images.new("_tmp_save", w, h, alpha=True)
    img.pixels.foreach_set(np.ascontiguousarray(arr[::-1]).astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)


def downsample(arr, f):
    """Box-filter down by f with premultiplied alpha."""
    h, w = arr.shape[:2]
    a = arr.reshape(h // f, f, w // f, f, 4).astype(np.float64)
    rgb = (a[..., :3] * a[..., 3:4]).mean((1, 3))
    al = a[..., 3].mean((1, 3))
    out = np.zeros((h // f, w // f, 4))
    nz = al > 1e-6
    out[..., :3][nz] = rgb[nz] / al[nz][:, None]
    out[..., 3] = al
    return out


def vanilla(facing):
    from bl_ext.user_default.pz_scene_setup import service
    return service.ctx().index.image(VANILLA[facing]).astype(np.float64) / 255.0


# ------------------------------------------------------------------ pedestal (A3) from the vanilla sprites
# The vanilla block is a 0.66-tile cube, the same in all four sprites. Its outline on the 128 x 256 canvas:
PED_L, PED_R = (21.0, 174.0), (106.0, 174.0)          # left / right corners of the top
PED_T, PED_B = (63.5, 153.0), (63.5, 195.0)            # back / front corners of the top
PED_H_PX = 51.0                                        # 0.66 tiles of height


def _top_cover(xc, yc, grow=0.6, ss=4):
    """Coverage (0-1) of the top-face diamond, grown by grow px so it meets the side faces, supersampled ss x ss."""
    cx, cy = PED_T[0], (PED_T[1] + PED_B[1]) / 2
    hw, hh = (PED_R[0] - PED_L[0]) / 2 + grow * 2, (PED_B[1] - PED_T[1]) / 2 + grow
    cov = np.zeros_like(xc)
    for i in range(ss):
        for j in range(ss):
            x = xc - 0.5 + (i + 0.5) / ss
            y = yc - 0.5 + (j + 0.5) / ss
            cov += (np.abs(x - cx) / hw + np.abs(y - cy) / hh <= 1.0)
    return cov / (ss * ss)


def _bilinear(img, x, y):
    h, w = img.shape[:2]
    x = np.clip(x, 0, w - 1.001)
    y = np.clip(y, 0, h - 1.001)
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = (x - x0)[..., None]
    fy = (y - y0)[..., None]
    return (img[y0, x0] * (1 - fx) * (1 - fy) + img[y0, x0 + 1] * fx * (1 - fy) + img[y0 + 1, x0] * (1 - fx) * fy
            + img[y0 + 1, x0 + 1] * fx * fy)


def pedestal_sprite(facing="S", footprint=0.10, seed=7):
    """The empty pedestal for one facing: vanilla's side faces kept, the top face repainted."""
    v = vanilla(facing)
    out = np.zeros_like(v)
    ys, xs = np.mgrid[0:H, 0:W].astype(np.float64)
    xc, yc = xs + 0.5, ys + 0.5
    L, R, T, B = map(np.array, (PED_L, PED_R, PED_T, PED_B))
    # side faces: below the two front edges of the top, inside the block outline
    def below(p0, p1):
        t = (xc - p0[0]) / (p1[0] - p0[0])
        return yc >= p0[1] + t * (p1[1] - p0[1])
    left_face = (xc >= L[0]) & (xc <= B[0]) & below(L, B) & (yc <= L[1] + PED_H_PX + (xc - L[0]) * 0.5)
    right_face = (xc > B[0]) & (xc <= R[0] + 0.5) & below(B, R) & (yc <= B[1] + PED_H_PX - (xc - B[0]) * 0.5)
    sides = (left_face | right_face) & (v[..., 3] > 0.02)
    out[sides] = v[sides]
    # top face: the left face's texture mapped onto the diamond, toned to the vanilla top's visible corner tips
    cover = _top_cover(xc, yc)
    top = cover > 0
    plain = vanilla("N")                                   # the north view's left face has no plaque
    e1, e2 = B - L, T - L                                   # top: p = L + u e1 + v e2
    det = e1[0] * e2[1] - e1[1] * e2[0]
    px, py = xc - L[0], yc - L[1]
    u = (px * e2[1] - py * e2[0]) / det
    w = (e1[0] * py - e1[1] * px) / det
    sx = L[0] + u * (B[0] - L[0])                           # left face: TL=L, TR=B, down = height
    sy = L[1] + u * (B[1] - L[1]) + (0.1 + 0.8 * w) * PED_H_PX
    src = _bilinear(plain, sx, sy)
    tips = np.zeros((H, W), bool)
    for cx, cy in (PED_L, PED_R):
        tips |= ((xc - cx) ** 2 + (yc - cy) ** 2 < 7 ** 2) & top & (v[..., 3] > 0.9)
    side_rgb = plain[left_face & (plain[..., 3] > 0.9)][:, :3]
    tip_rgb = v[tips][:, :3] if tips.sum() > 8 else side_rgb * 1.12
    s_mean, s_std = side_rgb.mean(0), side_rgb.std(0) + 1e-6
    t_mean, t_std = tip_rgb.mean(0), tip_rgb.std(0) + 1e-6
    rgb = (src[..., :3] - s_mean) / s_std * np.minimum(t_std, s_std) * 0.8 + t_mean
    # a faint lighter rim along the two front edges, and a faint stain where the statue stood
    d_edge = np.minimum(np.abs((yc - L[1]) - (xc - L[0]) * 0.5), np.abs((yc - B[1]) + (xc - B[0]) * 0.5))
    rgb += (d_edge < 1.6)[..., None] * 0.05
    rx, ry = (xc - 63.5) / 30.0, (yc - 174.0) / 15.0
    rgb -= (np.exp(-(rx ** 2 + ry ** 2) ** 2 * 1.5) * footprint)[..., None]
    a, oa = cover[..., None], out[..., 3:4]
    na = a + oa * (1 - a)
    mix = (np.clip(rgb, 0, 1) * a + out[..., :3] * oa * (1 - a)) / np.maximum(na, 1e-6)
    out[..., :3] = np.where(top[..., None], mix, out[..., :3])
    out[..., 3] = na[..., 0]
    return out


def save_sprite(arr, path, preview_scale=0):
    save_rgba(arr, path)
    if preview_scale:
        big = np.repeat(np.repeat(arr, preview_scale, 0), preview_scale, 1)
        save_rgba(big, path.replace(".png", f"_x{preview_scale}.png"))


def sheet(images, bg=(0.35, 0.35, 0.35), scale=3):
    """Side by side on a grey card, scaled up for viewing."""
    h = max(i.shape[0] for i in images)
    w = sum(i.shape[1] for i in images)
    card = np.zeros((h, w, 4))
    card[..., :3] = bg
    card[..., 3] = 1
    x = 0
    for i in images:
        a = i[..., 3:4]
        card[:i.shape[0], x:x + i.shape[1], :3] = i[..., :3] * a + card[:i.shape[0], x:x + i.shape[1], :3] * (1 - a)
        x += i.shape[1]
    return np.repeat(np.repeat(card, scale, 0), scale, 1)


# ------------------------------------------------------------------ comparing a figure with the vanilla sprites
PED_TOP_Z = 0.66


def render_facing(scene, ob, facing, path, z=0.0, oversample=4, extra=()):
    """Render ob alone, turned to facing, standing at height z on the tile centre."""
    keep = (ob.location.copy(), ob.rotation_euler.copy())
    hidden = []
    for o in scene.objects:
        if o.type in ('MESH', 'CURVE') and o is not ob and o not in extra and not o.hide_render:
            o.hide_render = True
            hidden.append(o)
    ob.hide_render = False
    ob.location = (0, 0, z)
    ob.rotation_euler = (0, 0, math.radians(FACING_TURN[facing]))
    iso_camera(scene, oversample)
    render_to(scene, path)
    ob.location, ob.rotation_euler = keep
    for o in hidden:
        o.hide_render = False
    return downsample(load_rgba(path), oversample)


def compare(scene, ob, outdir, tag, z=PED_TOP_Z):
    """Silhouette of ob on the pedestal vs the vanilla gravestone, per facing: overlap score and an overlay sheet
    (red = vanilla only, green = ours only, yellow = both). Only the figure counts (above the pedestal top)."""
    scores, overlays, renders = {}, [], []
    for f in "SENW":
        r = render_facing(scene, ob, f, os.path.join(outdir, f"_{tag}_{f}.png"), z)
        v = vanilla(f)
        mv, mr = v[..., 3] > 0.3, r[..., 3] > 0.3
        mv[150:, :] &= False
        mr[150:, :] &= False
        scores[f] = round(float((mv & mr).sum() / max(1, (mv | mr).sum())), 3)
        ov = np.zeros((H, W, 4))
        ov[..., 0], ov[..., 1], ov[..., 3] = mv, mr, 1
        overlays.append(ov[:160])
        renders.append(r)
    save_rgba(sheet(overlays, scale=2), os.path.join(outdir, f"{tag}_overlay.png"))
    return scores, renders


# ------------------------------------------------------------------ the look: stone material, light, colour match
def stone_material(name="FMGTitD_StoneRender"):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.95
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n1 = nt.nodes.new("ShaderNodeTexNoise")
    n1.inputs["Scale"].default_value = 55.0
    n1.inputs["Detail"].default_value = 8.0
    n2 = nt.nodes.new("ShaderNodeTexNoise")
    n2.inputs["Scale"].default_value = 3.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (0.22, 0.21, 0.2, 1)
    ramp.color_ramp.elements[1].color = (0.62, 0.61, 0.58, 1)
    mix = nt.nodes.new("ShaderNodeMath")
    mix.operation = 'MULTIPLY_ADD'
    mix.inputs[1].default_value = 0.5
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.25
    nt.links.new(tc.outputs["Object"], n1.inputs["Vector"])
    nt.links.new(tc.outputs["Object"], n2.inputs["Vector"])
    nt.links.new(n1.outputs["Fac"], mix.inputs[0])
    nt.links.new(n2.outputs["Fac"], mix.inputs[2])
    nt.links.new(mix.outputs[0], ramp.inputs["Fac"])
    # grime: darker and browner towards the feet, and in the crevices (ambient occlusion)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
    zr = nt.nodes.new("ShaderNodeMapRange")
    zr.inputs["From Min"].default_value = 0.0
    zr.inputs["From Max"].default_value = 1.4
    nt.links.new(sep.outputs["Z"], zr.inputs["Value"])
    gz = nt.nodes.new("ShaderNodeMix")
    gz.data_type = 'RGBA'
    gz.blend_type = 'MULTIPLY'
    gz.inputs["Factor"].default_value = 1.0
    nt.links.new(ramp.outputs["Color"], gz.inputs[6])
    zc = nt.nodes.new("ShaderNodeValToRGB")
    zc.color_ramp.elements[0].color = (0.62, 0.55, 0.48, 1)
    zc.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1)
    nt.links.new(zr.outputs["Result"], zc.inputs["Fac"])
    nt.links.new(zc.outputs["Color"], gz.inputs[7])
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.08
    ac = nt.nodes.new("ShaderNodeValToRGB")
    ac.color_ramp.elements[0].color = (0.35, 0.32, 0.3, 1)
    ac.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1)
    nt.links.new(ao.outputs["AO"], ac.inputs["Fac"])
    ga = nt.nodes.new("ShaderNodeMix")
    ga.data_type = 'RGBA'
    ga.blend_type = 'MULTIPLY'
    ga.inputs["Factor"].default_value = 1.0
    nt.links.new(gz.outputs[2], ga.inputs[6])
    nt.links.new(ac.outputs["Color"], ga.inputs[7])
    nt.links.new(ga.outputs[2], b.inputs["Base Color"])
    nt.links.new(n1.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    nt.links.new(b.outputs["BSDF"], o.inputs["Surface"])
    return m


def look_setup(scene, samples=48):
    """Cycles, a sun from the south and above (vanilla lights the south face), soft grey sky."""
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = 'Standard'
    sun = bpy.data.objects.get("FMGTitD_Sun")
    if sun is None:
        sun = bpy.data.objects.new("FMGTitD_Sun", bpy.data.lights.new("FMGTitD_Sun", 'SUN'))
        scene.collection.objects.link(sun)
    sun.data.energy = 4.5
    sun.data.angle = math.radians(25)
    d = Vector((-0.35, -1.0, 1.3)).normalized()           # light comes from here
    sun.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    w = scene.world or bpy.data.worlds.new("World")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.55, 0.56, 0.6, 1)
    bg.inputs["Strength"].default_value = 0.35
    old = bpy.data.objects.get("Light")
    if old:
        old.hide_render = True


def _cm_params(img, ref, mi, mr):
    return [(img[..., c][mi].mean(), img[..., c][mi].std() + 1e-6, ref[..., c][mr].mean(), ref[..., c][mr].std())
            for c in range(3)]


def _cm_apply(img, p):
    out = img.copy()
    for c, (am, asd, bm, bsd) in enumerate(p):
        out[..., c] = np.clip((img[..., c] - am) / asd * bsd + bm, 0, 1)
    return out


def colour_match(img, ref, mask_img=None, mask_ref=None):
    """Match each channel's mean and spread of img's figure to the vanilla figure."""
    mi = img[..., 3] > 0.5 if mask_img is None else mask_img
    mr = ref[..., 3] > 0.5 if mask_ref is None else mask_ref
    out = img.copy()
    for c in range(3):
        a, b = img[..., c][mi], ref[..., c][mr]
        out[..., c] = np.clip((img[..., c] - a.mean()) / (a.std() + 1e-6) * b.std() + b.mean(), 0, 1)
    return out


def _blur(a, r=2):
    k = 2 * r + 1
    p = np.pad(a, ((r, r), (r, r)) + ((0, 0),) * (a.ndim - 2), mode='edge')
    c = np.cumsum(np.cumsum(p, 0), 1)
    c = np.pad(c, ((1, 0), (1, 0)) + ((0, 0),) * (a.ndim - 2))
    return (c[k:, k:] - c[:-k, k:] - c[k:, :-k] + c[:-k, :-k]) / (k * k)


def histogram_match(img, ref, mi, mr):
    """Give img's figure the same brightness distribution as the vanilla figure (keeps each pixel's tint)."""
    lum_i = img[..., :3].mean(-1)
    lum_r = ref[..., :3].mean(-1)
    src = np.sort(lum_i[mi])
    dst = np.sort(lum_r[mr])
    q = np.searchsorted(src, lum_i[mi]) / max(1, len(src) - 1)
    new = np.interp(q, np.linspace(0, 1, len(dst)), dst)
    out = img.copy()
    tint = ref[mr][:, :3].mean(0) / max(1e-6, ref[mr][:, :3].mean())
    out[mi, :3] = np.clip(new[:, None] * tint, 0, 1)
    return out


def vanilla_grain(shape, strength=1.0):
    """Fine grime from the vanilla robe (its high-pass detail), mirror-tiled to cover shape."""
    v = vanilla("S")
    patch = v[100:148, 44:84, :3].mean(-1)
    detail = patch - _blur(patch, 2)
    tile = np.block([[detail, detail[:, ::-1]], [detail[::-1], detail[::-1, ::-1]]])
    reps = (shape[0] // tile.shape[0] + 1, shape[1] // tile.shape[1] + 1)
    return np.tile(tile, reps)[:shape[0], :shape[1]] * strength


def figure_sprite(scene, ob, facing, outdir, tag, pedestal=None, oversample=4):
    """ob rendered on the pedestal top, colour-matched to the vanilla figure, laid over the pedestal sprite."""
    r = render_facing(scene, ob, facing, os.path.join(outdir, f"_{tag}_{facing}.png"), PED_TOP_Z, oversample)
    v = vanilla(facing)
    fig_v = v[..., 3] > 0.5
    fig_v[150:] = False
    r = histogram_match(r, v, r[..., 3] > 0.02, fig_v)
    base = pedestal if pedestal is not None else pedestal_sprite(facing)
    a = r[..., 3:4]
    out = base.copy()
    na = a + base[..., 3:4] * (1 - a)
    out[..., :3] = (r[..., :3] * a + base[..., :3] * base[..., 3:4] * (1 - a)) / np.maximum(na, 1e-6)
    out[..., 3] = na[..., 0]
    return out


# ------------------------------------------------------------------ 2D edits of the vanilla sprite (owner, 2026-12-20)
# The statue sprites are the vanilla figure itself, cut off its block and stood on the ground; poses are 2D edits.
GROUND_SHIFT = 52                 # px: the block's height (0.66 tiles x 78.4 px)


def figure_mask(facing, light=0.47):
    """Vanilla pixels that belong to the figure, not the block. Above the block's top: everything. On the top face:
    pixels darker than the light stone top (the robe's hem), kept only where they join the robe above."""
    v = vanilla(facing)
    ys, xs = np.mgrid[0:H, 0:W].astype(np.float64)
    xc, yc = xs + 0.5, ys + 0.5
    cx, cy = PED_T[0], (PED_T[1] + PED_B[1]) / 2
    hw, hh = (PED_R[0] - PED_L[0]) / 2, (PED_B[1] - PED_T[1]) / 2
    d = np.abs(xc - cx) / hw + np.abs(yc - cy) / hh
    on_top = d <= 1.0
    below_top = (yc > cy) & ~on_top                            # side faces and below
    lum = _blur(v[..., :3].mean(-1), 1)
    alpha = v[..., 3] > 0.05
    m = alpha & ~on_top & ~below_top                            # above the top face
    hem = alpha & on_top & (lum < light)
    # keep hem pixels joined to the figure above (grow the figure into them, 4-connected)
    while True:
        g = m.copy()
        g[1:] |= m[:-1]
        g[:-1] |= m[1:]
        g[:, 1:] |= m[:, :-1]
        g[:, :-1] |= m[:, 1:]
        g = m | (g & hem)
        if (g == m).all():
            break
        m = g
    # on the top face: in each column everything above the hem's lowest robe pixel is robe (fills highlights)
    for x in range(W):
        rows = np.where(m[:, x] & on_top[:, x])[0]
        if len(rows):
            lo = rows.max()
            col = on_top[:, x] & alpha[:, x]
            col[lo + 1:] = False
            m[:, x] |= col
    return m


def figure_on_ground(facing, light=0.47):
    v = vanilla(facing)
    m = figure_mask(facing, light)
    fig = v * m[..., None]
    out = np.zeros_like(v)
    out[GROUND_SHIFT:] = fig[:H - GROUND_SHIFT]
    return out


def _in_poly(poly, xc, yc):
    inside = np.zeros(xc.shape, bool)
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        cross = ((y1 > yc) != (y2 > yc)) & (xc < (x2 - x1) * (yc - y1) / ((y2 - y1) + 1e-9) + x1)
        inside ^= cross
    return inside


# Calm pose: the clasped hands and forearms lifted onto the face (vanilla coordinates, before the ground shift).
# poly = the hands piece; move = (dx, dy); body_edge = the robe's outline beside the hands (vacated pixels past it go
# transparent, the rest are filled with the robe from fill_dy px below).
CALM_EDIT = {
    "S": {"poly": [(39, 78), (47, 76), (58, 75), (62, 80), (61, 90), (52, 96), (39, 95)], "move": (6, -16),
          "outside": lambda x, y: x < 48, "fill_dy": 14},
    "E": {"poly": [(66, 79), (76, 78), (81, 84), (81, 97), (72, 99), (60, 96), (58, 88)], "move": (-7, -16),
          "outside": lambda x, y: x >= 73, "fill_dy": 15},
}


def hands_over_eyes(v, facing):
    e = CALM_EDIT.get(facing)
    if not e:
        return v
    ys, xs = np.mgrid[0:H, 0:W].astype(np.float64)
    xc, yc = xs + 0.5, ys + 0.5
    piece = _in_poly(e["poly"], xc, yc) & (v[..., 3] > 0.05)
    dx, dy = e["move"]
    out = v.copy()
    # 1. fill where the hands were
    vac = piece.copy()
    out_side = e["outside"](xc, yc)
    out[vac & out_side] = 0
    fy = np.clip(ys.astype(int) + e["fill_dy"], 0, H - 1)
    fill = v[fy, xs.astype(int)]
    k = vac & ~out_side
    out[k] = fill[k]
    # 2. paste the hands piece at its new place, with a 1 px shadow under it
    moved = np.zeros((H, W), bool)
    tgt = np.zeros_like(v)
    sy, sx = np.where(piece)
    ty, tx = sy + dy, sx + dx
    ok = (ty >= 0) & (ty < H) & (tx >= 0) & (tx < W)
    tgt[ty[ok], tx[ok]] = v[sy[ok], sx[ok]]
    moved[ty[ok], tx[ok]] = True
    below = np.zeros_like(moved)
    below[1:] = moved[:-1]
    below &= ~moved & (out[..., 3] > 0)
    out[below, :3] *= 0.72
    out[moved] = tgt[moved]
    return out


def calm_sprite(facing):
    v = hands_over_eyes(vanilla(facing), facing)
    m = figure_mask(facing)
    # the edit may add pixels above the block that weren't figure before: count everything above the top as figure
    m |= (v[..., 3] > 0.05) & (np.arange(H)[:, None] < PED_T[1])
    fig = v * m[..., None]
    # keep only the figure's main piece (drops specks the edit left behind)
    a = fig[..., 3] > 0.05
    seed = np.zeros_like(a)
    seed[np.unravel_index(np.argmax(a.sum(1)[:, None] * a), a.shape)] = True
    while True:
        g = seed.copy()
        g[1:] |= seed[:-1]
        g[:-1] |= seed[1:]
        g[:, 1:] |= seed[:, :-1]
        g[:, :-1] |= seed[:, 1:]
        g[1:, 1:] |= seed[:-1, :-1]
        g[:-1, :-1] |= seed[1:, 1:]
        g[1:, :-1] |= seed[:-1, 1:]
        g[:-1, 1:] |= seed[1:, :-1]
        g &= a
        if (g == seed).all():
            break
        seed = g
    fig[a & ~seed] = 0
    out = np.zeros_like(v)
    out[GROUND_SHIFT:] = fig[:H - GROUND_SHIFT]
    return out


# ------------------------------------------------------------------ calm pose v2: modelled arms over vanilla's figure
# (owner, 2026-12-20: hands like the show's "eyes covered" still; head and hood stay exactly vanilla)
_ELEV = math.radians(30)
_D = Vector((1, -1, 0)).normalized() * math.cos(_ELEV) + Vector((0, 0, math.sin(_ELEV)))
_R = Vector((1, 1, 0)).normalized()
_U = (Vector((0, 0, 1)) - _D * _D.z).normalized()


def project(p_model, facing):
    """Pixel (x, y) on the 128 x 256 canvas of a point given in the model's own space (front -Y), turned to facing."""
    p = Matrix.Rotation(math.radians(FACING_TURN[facing]), 3, 'Z') @ Vector(p_model)
    return 64 + p.dot(_R) * PX_PER_TILE, 224 - p.dot(_U) * PX_PER_TILE


def triangulate(pixels):
    """The model-space point that lands on the given pixels, {facing: (x, y)}, least squares."""
    rows, rhs = [], []
    for f, (px, py) in pixels.items():
        Rz = Matrix.Rotation(math.radians(FACING_TURN[f]), 3, 'Z')
        r = Rz.transposed() @ _R
        u = Rz.transposed() @ _U
        rows.append(list(r) + [0]); rhs.append((px - 64) / PX_PER_TILE)
        rows.append(list(u) + [0]); rhs.append((224 - py) / PX_PER_TILE)
    A = np.array([r[:3] for r in rows])
    sol, *_ = np.linalg.lstsq(A, np.array(rhs), rcond=None)
    return Vector(sol)


EYES_PX = {"S": (51, 67), "E": (67, 70)}     # between the eyes on the vanilla sprites (owner-approved head, untouched)


def remove_clasped_hands(v, facing):
    e = CALM_EDIT.get(facing)
    if not e:
        return v
    ys, xs = np.mgrid[0:H, 0:W].astype(np.float64)
    xc, yc = xs + 0.5, ys + 0.5
    piece = _in_poly(e["poly"], xc, yc) & (v[..., 3] > 0.05)
    out = v.copy()
    out_side = e["outside"](xc, yc)
    out[piece & out_side] = 0
    fy = np.clip(ys.astype(int) + e["fill_dy"], 0, H - 1)
    fill = v[fy, xs.astype(int)]
    k = piece & ~out_side
    out[k] = fill[k]
    return out, piece


def calm_sprite_v2(scene, facing, tmpdir, arms_builder):
    """Vanilla's figure with its clasped hands removed and modelled arms (hands over the eyes) laid over it,
    then cut off the block and stood on the ground. N and W (back views) stay vanilla."""
    v = vanilla(facing)
    if facing in EYES_PX:
        eyes = triangulate(EYES_PX)
        arms = arms_builder(eyes)
        arms.data.materials.clear()
        arms.data.materials.append(stone_material())
        look_setup(scene)
        sun = bpy.data.objects["FMGTitD_Sun"]
        sun.data.energy, sun.data.angle = 2.2, math.radians(70)
        scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
        r = render_facing(scene, arms, facing, os.path.join(tmpdir, f"_arms_{facing}.png"), 0.0)
        v2, piece = remove_clasped_hands(v, facing)
        ref = piece & (v[..., :3].mean(-1) > 0.35)            # vanilla's lit sleeve and hand pixels
        r = colour_match(r, v, r[..., 3] > 0.02, ref)
        # vanilla's own fine grain and creases from the same spot (the robe left after removing the old hands)
        lum2 = v2[..., :3].mean(-1)
        solid = v2[..., 3] > 0.95
        inner = solid.copy()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            inner &= np.roll(np.roll(solid, dy, 0), dx, 1)
        detail = np.clip(lum2 - _blur(lum2, 1), -0.08, 0.08) * inner
        r[..., :3] = np.clip(r[..., :3] + (0.9 * detail * (r[..., 3] > 0.02))[..., None], 0, 1)
        a = r[..., 3:4]
        na = a + v2[..., 3:4] * (1 - a)
        v2[..., :3] = (r[..., :3] * a + v2[..., :3] * v2[..., 3:4] * (1 - a)) / np.maximum(na, 1e-6)
        v2[..., 3] = na[..., 0]
        v = v2
    m = figure_mask(facing)
    m |= (v[..., 3] > 0.05) & (np.arange(H)[:, None] < PED_T[1])
    fig = v * m[..., None]
    out = np.zeros_like(v)
    out[GROUND_SHIFT:] = fig[:H - GROUND_SHIFT]
    return out


# ------------------------------------------------------------------ menacing poses (owner, 2026-12-20: 2-3 poses)
MENACE_POSES = ("lunge", "grab", "rising")


def menace_sprite(scene, facing, pose, tmpdir, MN, M):
    """Vanilla's figure on the ground with a snarling face in the hood (S, E) and clawed arms in a pose, modelled,
    rendered with the game camera behind a body blocker, toned and grained like the calm arms (no outline)."""
    v = vanilla(facing)
    eyes = triangulate(EYES_PX)
    stone = stone_material()
    dark = bpy.data.materials.get("FMGTitD_Dark") or M["material"]("FMGTitD_Dark", (0.05, 0.05, 0.05))
    with_face = facing in EYES_PX
    parts = MN["build"](eyes, pose, with_face, stone, dark)
    blocker = MN["body_blocker"](M, stone)
    blocker.parent = parts
    blocker.location = (0, 0, PED_TOP_Z)
    look_setup(scene)
    sun = bpy.data.objects["FMGTitD_Sun"]
    sun.data.energy, sun.data.angle = 2.2, math.radians(70)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    r = render_facing(scene, parts, facing, os.path.join(tmpdir, f"_menace_{pose}_{facing}.png"), 0.0, extra=(blocker,))
    if with_face:
        v2, _ = remove_clasped_hands(v, facing)
    else:
        v2 = v.copy()
    lit = (v[..., 3] > 0.9) & (v[..., :3].mean(-1) > 0.35)
    lit[:40] = False
    lit[140:] = False
    r = colour_match(r, v, r[..., 3] > 0.02, lit)
    lum2 = v2[..., :3].mean(-1)
    solid = v2[..., 3] > 0.95
    inner = solid.copy()
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        inner &= np.roll(np.roll(solid, dy, 0), dx, 1)
    detail = np.clip(lum2 - _blur(lum2, 1), -0.08, 0.08) * inner
    tile = np.clip(vanilla_grain((H, W)), -0.08, 0.08)          # outside vanilla's outline: its robe grain, tiled
    detail = np.where(inner, detail, tile)
    r[..., :3] = np.clip(r[..., :3] + (0.9 * detail * (r[..., 3] > 0.02))[..., None], 0, 1)
    a = r[..., 3:4]
    na = a + v2[..., 3:4] * (1 - a)
    v2[..., :3] = (r[..., :3] * a + v2[..., :3] * v2[..., 3:4] * (1 - a)) / np.maximum(na, 1e-6)
    v2[..., 3] = na[..., 0]
    m = figure_mask(facing)
    m |= (v2[..., 3] > 0.05) & (np.arange(H)[:, None] < PED_T[1])
    fig = v2 * m[..., None]
    out = np.zeros_like(v2)
    out[GROUND_SHIFT:] = fig[:H - GROUND_SHIFT]
    blocker.parent = None
    return out


# ------------------------------------------------------------------ hood down (owner, 2026-12-20)
HEAD_FROM_EYES = (0.0, 0.085, 0.01)          # head centre behind the point between the eyes
HOOD_R = (0.135, 0.15, 0.165)


def hood_object(M, name="FMGTitD_HoodProbe", r=HOOD_R, peak=0.06):
    """vanilla's hood as a solid shape at the head (for its outline on each sprite)."""
    import bmesh
    old = bpy.data.objects.get(name)
    if old:
        me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        bpy.data.meshes.remove(me)
    eyes = triangulate(EYES_PX)
    c = eyes + Vector(HEAD_FROM_EYES)
    bm = bmesh.new()
    M["ellipsoid"](bm, c + Vector((0, 0.01, 0.01)), r, segs=24, rings=14)
    M["cone"](bm, c + Vector((0, 0.03, r[2] * 0.6)), c + Vector((0, 0.06, r[2] + peak)), r[0] * 0.55, segs=10)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def hood_mask(scene, facing, M, tmpdir, occlude=False):
    """vanilla's hood on the sprite, only where it is in front: from behind (N, W) the near wing hides part of it,
    and those wing pixels must stay (owner 2026-12-20: the wing looked cut / melted)."""
    sc_engine = scene.render.engine
    scene.render.engine = 'BLENDER_WORKBENCH'
    sh = scene.display.shading
    keep = (sh.light, sh.color_type)
    sh.light, sh.color_type = 'FLAT', 'OBJECT'
    ob = hood_object(M)
    if not occlude:
        # owner 2026-12-20: from behind, the rounded top between the wings IS the hood (my "near wing tip" was wrong)
        r = render_facing(scene, ob, facing, os.path.join(tmpdir, f"_hood_{facing}.png"), 0.0, oversample=2)
        sh.light, sh.color_type = keep
        scene.render.engine = sc_engine
        ob.hide_render = True
        return r[..., 3] > 0.4
    wing_proxy_mask(scene, facing, M, tmpdir, render=False)
    wp = bpy.data.objects["FMGTitD_WingProbe"]
    wp.hide_render = wp.hide_viewport = False
    ob.color = (1, 0, 0, 1)
    wp.color = (0, 1, 0, 1)
    wp.parent = ob
    wp.location = (0, 0, PED_TOP_Z)
    r = render_facing(scene, ob, facing, os.path.join(tmpdir, f"_hood_{facing}.png"), 0.0, oversample=2, extra=(wp,))
    wp.parent = None
    sh.light, sh.color_type = keep
    scene.render.engine = sc_engine
    ob.hide_render = True
    wp.hide_render = wp.hide_viewport = True
    return (r[..., 3] > 0.4) & (r[..., 0] > r[..., 1])


# ------------------------------------------------------------------ statue poses, round 2 (owner, 2026-12-20)
# head: "hood" = vanilla's hooded head untouched; "show" = hood pushed down, the show's screaming head.
# arms: side -> claw spec (tools/angel_menace.py) or "eyes" (a hand over the eyes, tools/angel_arms.py).
# lean: degrees the body above the hips bends forward; kneel: the robe below the hips squashed to this fraction.
SPRITE_POSES = {
    "reach": {"head": "hood", "lean": 6, "kneel": None, "arms": {
        -1: "eyes",
        1: {"elbow": (0.07, -0.19, -0.03), "wrist": (0.06, -0.42, 0.03), "palm": (0, -1, -0.3), "curl": 0.45}}},
    "lunge": {"head": "show", "lean": 22, "kneel": None, "arms": {
        1: {"elbow": (0.12, -0.15, -0.05), "wrist": (0.17, -0.35, -0.01), "palm": (0, -1, -0.3), "curl": 0.6},
        -1: {"elbow": (-0.12, -0.15, -0.03), "wrist": (-0.17, -0.35, 0.01), "palm": (0, -1, -0.3), "curl": 0.6}}},
    # kneel (owner 2026-12-20): one knee down, the other knee up, torso upright leaning in, both arms reaching out;
    # the lower robe is rebuilt over the legs by tools/angel_kneel.py
    "kneel": {"head": "show", "lean": 10, "kneel": None, "kneel3d": True, "arms": {
        1: {"elbow": (0.07, -0.2, -0.04), "wrist": (0.09, -0.44, -0.02), "palm": (0, -1, -0.2), "curl": 0.5},
        -1: {"elbow": (-0.09, -0.19, -0.05), "wrist": (-0.08, -0.42, -0.04), "palm": (0, -1, -0.2), "curl": 0.55}}},
    "grab": {"head": "show", "lean": 8, "kneel": None, "arms": {
        1: {"elbow": (0.17, -0.09, 0.12), "wrist": (0.22, -0.20, 0.35), "palm": (0, -1, -0.8), "curl": 0.75},
        -1: {"elbow": (-0.10, -0.18, -0.08), "wrist": (-0.13, -0.40, -0.04), "palm": (0, -1, 0.1), "curl": 0.55}}},
    "rising": {"head": "show", "lean": 0, "kneel": None, "arms": {
        1: {"elbow": (0.23, -0.04, 0.04), "wrist": (0.31, -0.12, 0.28), "palm": (0, -1, 0.2), "curl": 0.7},
        -1: {"elbow": (-0.23, -0.04, 0.04), "wrist": (-0.31, -0.12, 0.28), "palm": (0, -1, 0.2), "curl": 0.7}}},
}
# vanilla's arms seen from behind (stick out past the robe): removed when the pose moves the arms
BACK_ARMS = {"W": ([(40, 69), (48, 69), (48, 97), (40, 97)], lambda x, y: x < 47.5),
             "N": ([(75, 75), (85, 75), (85, 97), (75, 97)], lambda x, y: x > 75.5)}
HIP_Z = 0.85                       # tiles above the ground: where the body bends / the robe is squashed to


def _inpaint(img, fill, iters=60):
    """Fill the pixels in `fill` from their filled neighbours, outwards (diffusion)."""
    out = img.copy()
    known = (out[..., 3] > 0.5) & ~fill
    todo = fill.copy()
    for _ in range(iters):
        if not todo.any():
            break
        acc = np.zeros(out.shape[:2] + (3,))
        n = np.zeros(out.shape[:2])
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            k = np.roll(np.roll(known, dy, 0), dx, 1)
            acc += np.roll(np.roll(out[..., :3], dy, 0), dx, 1) * k[..., None]
            n += k
        now = todo & (n > 0)
        out[now, :3] = acc[now] / n[now][:, None]
        out[now, 3] = 1.0
        known |= now
        todo &= ~now
    return out


def bend(fig, facing, lean_deg, kneel, hip_z=None):
    """2D lean (body above the hips tips forward) and kneel (robe below the hips squashed, wider at the hem),
    on a figure standing on the ground (128 x 256)."""
    if not lean_deg and not kneel:
        return fig
    th = math.radians(lean_deg or 0)
    k = kneel or 1.0
    o = Vector(project((0, 0, 0), facing))
    fwd = Vector(project((0, -1, 0), facing)) - o           # screen px per tile forward
    ys, xs = np.mgrid[0:H, 0:W].astype(np.float64) + 0.5
    z = (224 - ys) / 78.4
    hz = HIP_Z if hip_z is None else hip_z
    zp_out = hz * k
    h = np.maximum(0.0, z - zp_out)
    dx = fwd.x * h * math.sin(th)
    dy = fwd.y * h * math.sin(th) + 78.4 * h * (1 - math.cos(th))
    z_in = np.where(z <= zp_out, z / k, z - zp_out + hz)
    widen = np.where(z <= zp_out, 1 + 0.22 * (1 - np.clip(z / max(zp_out, 1e-6), 0, 1)), 1.0)
    sx = 64 + (xs - dx - 64) / widen
    sy = 224 - z_in * 78.4 - dy
    pm = fig.copy()
    pm[..., :3] *= pm[..., 3:4]
    s = _bilinear(pm, sx - 0.5, sy - 0.5)
    out = np.zeros_like(fig)
    out[..., 3] = s[..., 3]
    nz = s[..., 3] > 1e-4
    out[nz, :3] = s[nz, :3] / s[nz, 3:4]
    out[..., 3] = np.where(out[..., 3] > 0.02, out[..., 3], 0)
    return out


DBG = {}


def pose_sprite(scene, facing, name, tmpdir, MN, M, A, F=None, KN=None):
    spec = SPRITE_POSES[name]
    v = vanilla(facing)
    eyes = triangulate(EYES_PX)
    stone = stone_material()
    dark = bpy.data.materials.get("FMGTitD_Dark") or M["material"]("FMGTitD_Dark", (0.05, 0.05, 0.05))
    ys, xs = np.mgrid[0:H, 0:W].astype(np.float64) + 0.5
    # 1. take away what the pose replaces: vanilla's clasped hands (front views) or its arms seen from behind
    if facing in CALM_EDIT:
        v2, _ = remove_clasped_hands(v, facing)
    else:
        v2 = v.copy()
        poly, outside = BACK_ARMS[facing]
        v2[_in_poly(poly, xs, ys) & outside(xs, ys)] = 0
    hood = None
    back = facing in ("N", "W")
    if spec["head"] == "show":
        if back:
            # owner 2026-12-21: from behind, the statue keeps vanilla's outline exactly - wings, body, everything. Only
            # the hood cap (fixed shape the owner marked) changes: the bare back of the head is painted into it later.
            hood = cap_mask(facing)
        else:
            # front views: vanilla's hood (and its dark rim) is taken away for the new head
            hood = _grow(hood_mask(scene, facing, M, tmpdir), 2)
            v2[hood] = 0
    # 2. the body (no head) as it stands, for what may be filled back in behind the old hood
    body = MN["body_blocker"](M, stone, with_head=spec["head"] == "hood")
    if hood is not None:
        body.is_holdout = False
        eng = scene.render.engine
        scene.render.engine = 'BLENDER_WORKBENCH'
        bm_ = render_facing(scene, body, facing, os.path.join(tmpdir, f"_body_{facing}.png"), PED_TOP_Z, oversample=2)
        scene.render.engine = eng
        body.is_holdout = True
        body_px = bm_[..., 3] > 0.4
    # 3. the new parts, rendered behind the body blocker
    parts = MN["build"](eyes, spec, stone, dark, A, F)
    head = bpy.data.objects.get("FMGTitD_ShowHead") if (spec["head"] == "show" and F is not None) else None
    body.parent = parts
    body.location = (0, 0, PED_TOP_Z)
    if head is not None:
        head.hide_render = head.hide_viewport = False
    look_setup(scene)
    sun = bpy.data.objects["FMGTitD_Sun"]
    sun.data.energy, sun.data.angle = 2.2, math.radians(70)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    # pass A: arms (with the head) behind the body blocker - the arms layer in front views
    r = render_facing(scene, parts, facing, os.path.join(tmpdir, f"_pose_{name}_{facing}.png"), 0.0,
                      extra=(body,) + ((head,) if head is not None else ()))
    r_arms = r_head = None
    if back:
        # pass B (back views): the arms alone, no blocker - drawn UNDER vanilla, so they leave it at its outline
        r_arms = render_facing(scene, parts, facing, os.path.join(tmpdir, f"_arms_{name}_{facing}.png"), 0.0)
    if head is not None:
        # pass H: the head alone, nothing of the body cutting into it (only arms in front of it), so its curls wrap
        # round the side into the neck in every view (owner 2026-12-20: the E side looked cut flat)
        parts.is_holdout = True
        r_head = render_facing(scene, parts, facing, os.path.join(tmpdir, f"_head_{name}_{facing}.png"), 0.0,
                               extra=(head,))
        parts.is_holdout = False
    body.parent = None
    headmask = r_head[..., 3] > 0.3 if r_head is not None else None
    lit = (v[..., 3] > 0.9) & (v[..., :3].mean(-1) > 0.35)
    lit[:40] = False
    lit[140:] = False
    cm = _cm_params(r, v, r[..., 3] > 0.02, lit)
    r = _cm_apply(r, cm)
    lum2 = v[..., :3].mean(-1)
    solid = v[..., 3] > 0.95
    inner = solid.copy()
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        inner &= np.roll(np.roll(solid, dy, 0), dx, 1)
    detail = np.where(inner, np.clip(lum2 - _blur(lum2, 1), -0.08, 0.08), np.clip(vanilla_grain((H, W)), -0.08, 0.08))
    if headmask is not None:
        detail = np.where(headmask, 0.25 * detail, detail)      # keep the face crisp: little added grain there

    def _finish(img):
        img[..., :3] = np.clip(img[..., :3] + (0.9 * detail * (img[..., 3] > 0.02))[..., None], 0, 1)
        if headmask is not None:                                  # and a light sharpen on the face
            sharp = np.stack([img[..., c] + 0.6 * (img[..., c] - _blur(img[..., c], 1)) for c in range(3)], -1)
            img[..., :3] = np.where(headmask[..., None], np.clip(sharp, 0, 1), img[..., :3])
        return img
    r = _finish(r)
    r_arms = _finish(_cm_apply(r_arms, cm)) if r_arms is not None else None
    r_head = _finish(_cm_apply(r_head, cm)) if r_head is not None else None
    if back:
        if r_head is not None:
            DBG[facing + "_head"] = r_head.copy()
            v2 = paint_cap(v2, r_head, hood)
        top, under = None, r_arms
    else:
        top, under = (_over(r_head, r) if r_head is not None else r), None
    # 4. behind the old hood: body/wing pixels the new head doesn't cover are filled from around them
    if hood is not None and not back:
        gap = hood & ((top[..., 3] < 0.5) if top is not None else True)
        wing = wing_proxy_mask(scene, facing, M, tmpdir)
        DBG[facing] = {"erased": v2.copy(), "gap": gap, "wing": wing, "r": r.copy(), "hood": hood}
        v2, done = fill_wing_gap(v2, gap, wing)
        DBG[facing]["filled"] = v2.copy()
    if spec.get("kneel3d") and KN is not None:
        return _kneel_composite(scene, facing, spec, v2, top, under, hood, tmpdir, M, KN)
    late_head = None
    if under is not None:
        v2 = _over(v2, under)
    if top is not None:
        v2 = _over(top, v2)
    v2 = fill_holes(v2)
    m = figure_mask(facing)
    m |= (v2[..., 3] > 0.05) & (np.arange(H)[:, None] < PED_T[1])
    if hood is not None:
        m |= hood & (v2[..., 3] > 0.05)
    fig = v2 * m[..., None]
    out = np.zeros_like(v2)
    out[GROUND_SHIFT:] = fig[:H - GROUND_SHIFT]
    # owner 2026-12-21: no lean in back views - the 2D shear slid vanilla's wings sideways
    out = bend(out, facing, 0 if back else spec["lean"], spec["kneel"])
    if late_head is not None:
        th = math.radians(spec["lean"])
        o = Vector(project((0, 0, 0), facing))
        fwd = Vector(project((0, -1, 0), facing)) - o
        h = (eyes.z - PED_TOP_Z) - HIP_Z                       # the head's height above the hips
        dx = fwd.x * h * math.sin(th)
        dy = fwd.y * h * math.sin(th) + 78.4 * h * (1 - math.cos(th))
        hg = _ground(late_head)
        ix, iy = int(round(dx)), int(round(dy))
        moved = np.zeros_like(hg)
        ys0, ys1 = max(0, iy), min(H, H + iy)
        xs0, xs1 = max(0, ix), min(W, W + ix)
        moved[ys0:ys1, xs0:xs1] = hg[ys0 - iy:ys1 - iy, xs0 - ix:xs1 - ix]
        out = fill_holes(_over(out, moved))                       # behind the wings
    return remove_specks(out)


# ------------------------------------------------------------------ wing behind the old hood (owner, 2026-12-20)
# Taking vanilla's hood away also takes the bit of wing it hid. Smearing the gap made the wing look melted, so the
# gap is filled with vanilla's own wing pixels continued along the wing's length (feather lines run that way).
def wing_proxy_mask(scene, facing, M, tmpdir, render=True):
    """Where the fitted wings are on the sprite (the statue on its block)."""
    import bmesh
    name = "FMGTitD_WingProbe"
    old = bpy.data.objects.get(name)
    if old:
        me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        bpy.data.meshes.remove(me)
    bm = bmesh.new()
    for side in (-1, 1):
        M["wing"](bm, side, spread_deg=M["FIT"]["w_spread"], lift=0.0)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if not render:
        return None
    eng = scene.render.engine
    scene.render.engine = 'BLENDER_WORKBENCH'
    r = render_facing(scene, ob, facing, os.path.join(tmpdir, f"_wing_{facing}.png"), PED_TOP_Z, oversample=2)
    scene.render.engine = eng
    ob.hide_render = ob.hide_viewport = True
    return r[..., 3] > 0.4


def _grow(m, n=1):
    for _ in range(n):
        m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
    return m


def fill_wing_gap(img, gap, wing, reach=30):
    """img: RGBA; gap: pixels to fill; wing: the wing's area. Each gap pixel inside the wing takes vanilla's wing pixels
    met going both ways along the wing's long axis (blended by distance), so the texture continues instead of smearing.
    Returns (img, filled mask)."""
    out = img.copy()
    known = (img[..., 3] > 0.5) & ~gap
    todo = gap.copy()
    ys, xs = np.nonzero(_grow(gap, 12) & wing)
    if len(xs) < 5 or not todo.any():
        return out, np.zeros_like(gap)
    pts = np.stack([xs, ys], 1).astype(np.float64)
    pts -= pts.mean(0)
    w, v = np.linalg.eigh(pts.T @ pts)
    u = v[:, 1]                                                  # the wing's long axis on screen
    done = np.zeros_like(gap)
    for y, x in zip(*np.nonzero(todo)):
        hits = []
        for sgn in (1, -1):
            for t in range(1, reach):
                sx, sy = int(round(x + sgn * u[0] * t)), int(round(y + sgn * u[1] * t))
                if not (0 <= sx < W and 0 <= sy < H):
                    break
                if known[sy, sx]:
                    # take the pixel a little past the edge, so the gap's own rim isn't copied in
                    sx2, sy2 = int(round(x + sgn * u[0] * (t + 1))), int(round(y + sgn * u[1] * (t + 1)))
                    ok = 0 <= sx2 < W and 0 <= sy2 < H and known[sy2, sx2]
                    hits.append((t, img[sy2, sx2, :3] if ok else img[sy, sx, :3]))
                    break
        if not hits or (len(hits) == 1 and hits[0][0] > 3):
            continue                                             # outside the outline: stays empty
        if len(hits) == 2:
            (t1, c1), (t2, c2) = hits
            col = (c1 * t2 + c2 * t1) / (t1 + t2)
        else:
            col = hits[0][1]
        out[y, x, :3] = col
        out[y, x, 3] = 1.0
        done[y, x] = True
    # vanilla's fine stone grain, so the filled bit isn't smoother than its surroundings
    g = np.clip(vanilla_grain((H, W)), -0.08, 0.08)
    out[done, :3] = np.clip(out[done, :3] + 0.9 * g[done][:, None], 0, 1)
    return out, done


def _over(top, base, w=None):
    a = top[..., 3:4] * (1.0 if w is None else w[..., None])
    na = a + base[..., 3:4] * (1 - a)
    out = base.copy()
    out[..., :3] = (top[..., :3] * a + base[..., :3] * base[..., 3:4] * (1 - a)) / np.maximum(na, 1e-6)
    out[..., 3] = na[..., 0]
    return out


def _ground(img):
    out = np.zeros_like(img)
    out[GROUND_SHIFT:] = img[:H - GROUND_SHIFT]
    return out


def _down(img, n):
    out = np.zeros_like(img)
    out[n:] = img[:H - n]
    return out


def _kneel_composite(scene, facing, spec, v2, r, under, hood, tmpdir, M, KN):
    """Kneel: vanilla's figure above the hips (edited), lowered onto the rebuilt kneeling robe; the new parts on top."""
    m = figure_mask(facing)
    m |= (v2[..., 3] > 0.05) & (np.arange(H)[:, None] < PED_T[1])
    if hood is not None:
        m |= hood & (v2[..., 3] > 0.05)
    if under is not None:
        v2 = _over(v2, under)
        m |= under[..., 3] > 0.05
    body = _ground(v2 * m[..., None])
    parts = _ground(r) if r is not None else np.zeros_like(body)
    drop = int(round(KN["DROP"] * 78.4))
    hip_row = 224 - KN["HIP_STAND"] * 78.4                   # ground frame, standing
    ys = np.arange(H, dtype=np.float64)[:, None] * np.ones((1, W))
    upper_w = np.clip((hip_row + 3 - ys) / 6.0, 0, 1)         # vanilla above the hips, fading out just below them
    upper = body.copy()
    upper[..., 3] *= upper_w
    robe = KN["kneel_robe"](scene, facing, globals(), M, tmpdir)
    g = np.clip(vanilla_grain((H, W)), -0.08, 0.08)             # the stretched bits get vanilla's fine grain back
    robe[..., :3] = np.clip(robe[..., :3] + 0.7 * g[..., None] * (robe[..., 3:4] > 0.02), 0, 1)
    new_hip = hip_row + drop
    robe[..., 3] *= np.clip((ys - (new_hip - 8)) / 6.0, 0, 1)   # only the robe below the (lowered) waist shows
    out = _over(_down(upper, drop), robe)
    out = fill_holes(_over(_down(parts, drop), out))
    lean = 0 if facing in ("N", "W") else spec["lean"]          # back views: moved down whole, no lean
    return remove_specks(bend(out, facing, lean, None, hip_z=KN["HIP_KNEEL"]))


def fill_holes(img, max_px=80):
    """Small see-through holes fully enclosed by the statue (left by the edits) are filled from around them."""
    from collections import deque
    empty = img[..., 3] < 0.5
    seen = np.zeros_like(empty)
    holes = np.zeros_like(empty)
    for y0 in range(H):
        for x0 in range(W):
            if not empty[y0, x0] or seen[y0, x0]:
                continue
            q = deque([(y0, x0)])
            seen[y0, x0] = True
            comp, edge = [], False
            while q:
                y, x = q.popleft()
                comp.append((y, x))
                if y in (0, H - 1) or x in (0, W - 1):
                    edge = True
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < H and 0 <= nx < W and empty[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
            if not edge and len(comp) <= max_px:
                for y, x in comp:
                    holes[y, x] = True
    if not holes.any():
        return img
    out = _inpaint(img, holes)
    g = np.clip(vanilla_grain((H, W)), -0.08, 0.08)
    out[holes, :3] = np.clip(out[holes, :3] + 0.9 * g[holes][:, None], 0, 1)
    return out


def remove_specks(img, max_px=40):
    """Small bits of stone not joined to the statue (left over from the old hood's rim) are removed."""
    from collections import deque
    solid = img[..., 3] > 0.1
    seen = np.zeros_like(solid)
    out = img.copy()
    comps = []
    for y0, x0 in zip(*np.nonzero(solid)):
        if seen[y0, x0]:
            continue
        q = deque([(y0, x0)])
        seen[y0, x0] = True
        comp = []
        while q:
            y, x = q.popleft()
            comp.append((y, x))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < H and 0 <= nx < W and solid[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
        comps.append(comp)
    biggest = max(len(c) for c in comps) if comps else 0
    for c in comps:
        if len(c) <= max_px and len(c) < biggest:
            for y, x in c:
                out[y, x] = 0
    return out


def _shift(img, dx, dy):
    out = np.zeros_like(img)
    ys0, ys1 = max(0, dy), min(H, H + dy)
    xs0, xs1 = max(0, dx), min(W, W + dx)
    out[ys0:ys1, xs0:xs1] = img[ys0 - dy:ys1 - dy, xs0 - dx:xs1 - dx]
    return out


NOTCH = {}
HEAD_OUT = 7     # px, back views: head moved outward past the near wing (N right, W left)
HEAD_DROP = 0    # px, back views: extra drop of the head below the hood top
HEADPOS = {}   # (pose, facing) -> (skull centre x, head top y) after placing, back views


def notch_shift(v, head, band=20, limit=20, lift_max=10):
    """(dx, dy) px to move the head so it sits centred in the notch between vanilla's two wing tops (back views),
    its top just under the higher wing tip, so the curls fill the V between the wings (it is drawn behind them)."""
    xs, ys = [], []
    a = v[..., 3] > 0.5
    y_top = int(np.nonzero(a.any(1))[0].min())          # the higher wing tip
    for y in range(y_top, y_top + band):
        cols = np.nonzero(a[y])[0]
        if len(cols) < 2:
            continue
        gaps = np.nonzero(np.diff(cols) > 1)[0]
        for g in gaps:
            x0, x1 = cols[g], cols[g + 1]
            if 30 < (x0 + x1) / 2 < 95:
                xs.append((x0 + x1) / 2)
                ys.append(y)
    hy, hx = np.nonzero(head[..., 3] > 0.5)
    if not xs or not len(hx):
        return 0, 0
    top = hy < np.percentile(hy, 50)                    # the skull, not the collar
    dx = int(np.clip(round(np.median(xs) - hx[top].mean()), -limit, limit))
    dy = int(np.clip((y_top + 2) - hy.min(), -lift_max, 0))
    return dx, dy


def rebuild_wing_top(v2, v, hood, facing, drop=6, blend=3, near_w=13):
    """Back views: the near wing's top, hidden under vanilla's hood, rebuilt from vanilla's far wing tip mirrored
    (and set lower: the near wing is closer to the camera). Painted only into the cut hood and empty pixels, so the
    near wing's own feathers below stay vanilla's. West is North mirrored, so W is done flipped."""
    flip = facing == "W"
    a2, av, hd = (v2[:, ::-1].copy(), v[:, ::-1], hood[:, ::-1]) if flip else (v2.copy(), v, hood)
    ys, xs = np.nonzero(hd)
    hx0, hx1, hy0, hy1 = xs.min(), xs.max(), ys.min(), ys.max()
    solid = av[..., 3] > 0.5
    y_top = int(np.nonzero(solid.any(1))[0].min())
    Y, X = np.mgrid[0:H, 0:W]
    far = solid & (X < hx0 - 1) & (Y >= y_top) & (Y <= hy1 + blend)
    fy, fx = np.nonzero(far)
    if not len(fx):
        return v2
    # owner 2026-12-20 (round 9): the hood outline reaches past the near wing into empty sky on its outer side, and the
    # rebuilt tip filled that too - a bulge beside the wing. The tip now stays inside vanilla's own near-wing outline.
    # Round 10: even inside that outline the mirrored tip was too wide (owner's red mark) - the near wing seen from
    # behind is a strip about 13 px wide on the inner side (owner's green mark). The far tip is squeezed to that
    # width (the near wing is seen more edge-on); vanilla's hood pixels beyond the strip stay empty.
    ny, nx = np.nonzero(hd & solid)
    cx0 = nx.min() if len(nx) else hx0
    cx1 = cx0 + (near_w or 0)
    tip = fx[fy <= hy0 + 15]
    f0, f1 = (tip.min(), tip.max()) if len(tip) else (fx.min(), fx.max())
    s = (near_w or 0) / max(f1 - f0, 1)
    out = a2.copy()
    if near_w is None:
        # round-9 geometry (full-width tip into the whole hood outline): kept only to place the head where the owner
        # approved it in W - the drawn wing uses near_w
        axis = fx.mean() + (hx0 + hx1) / 2.0
        for y, x in zip(fy, fx):
            ty, tx = y + drop, int(round(axis - x))
            if 0 <= ty < H and 0 <= tx < W and (hd[ty, tx] or (out[ty, tx, 3] < 0.5 and ty < hy0 + 6)):
                out[ty, tx] = av[y, x]
        return out[:, ::-1].copy() if flip else out
    for y, x in zip(fy, fx):
        ty, tx = y + drop, int(round(cx0 + (f1 - x) * s))   # mirrored: far wing's inner edge -> near strip's inner edge
        if not (0 <= ty < H and cx0 <= tx <= cx1):
            continue
        # only into the cut hood where vanilla had stone, or empty sky just above it within the near wing's width
        if (hd[ty, tx] and solid[ty, tx]) or (out[ty, tx, 3] < 0.5 and ty < hy0 + 6 and cx0 <= tx <= cx1):
            out[ty, tx] = av[y, x]
    return out[:, ::-1].copy() if flip else out


# ------------------------------------------------------------------ back views: the hood cap (owner, 2026-12-21)
# Fixed shapes, marked on vanilla and corrected by the owner (red = hood, green = wing). Everything outside the cap
# stays vanilla's own pixels; the bare back of the head is painted only inside it, so the outline cannot change.
# Polygons in sprite pixels (x, y) on vanilla's own frame (pedestal still under it).
CAP_N = [(53, 66), (53, 46), (77, 46), (77, 74), (68, 74), (62, 70)]
CAP_N_WING = [(63, 52), (58.5, 55), (56.5, 69), (68.5, 75), (70, 72.5), (67.5, 65), (64.5, 56)]
CAP_W_EXTRA = [(73, 66), (73, 46), (60, 46), (60, 66)]          # W's cap is ~2 px wider than N mirrored
CAP_W_WING = [(69, 51), (70.5, 55), (71, 65.5), (63.5, 67.5), (55.5, 75), (57, 67.5), (60, 60), (64.5, 54)]


def cap_mask(facing):
    """Vanilla's hood cap in a back view (N or W), wing strips taken out."""
    ys, xs = np.mgrid[0:H, 0:W].astype(np.float64) + 0.5
    v = vanilla(facing)
    if facing == "N":
        m = _in_poly(CAP_N, xs, ys) & ~_in_poly(CAP_N_WING, xs, ys)
    else:
        m = np.roll(_in_poly(CAP_N, xs, ys)[:, ::-1], -4, 1) | _in_poly(CAP_W_EXTRA, xs, ys)
        m &= ~_in_poly(CAP_W_WING, xs, ys)
    return m & (v[..., 3] > 0.3)


CURL_BOOST = 1.5


def _skull_box(head):
    """Crown-to-nape box of the rendered head: the rows above the neck (the narrowest row below the widest one),
    leaving out the neck and the folded-hood collar under it."""
    a = head[..., 3] > 0.5
    rows = np.nonzero(a.any(1))[0]
    y0 = rows.min()
    widths = np.array([a[y].sum() for y in range(y0, rows.max() + 1)])
    wide = int(np.argmax(widths[: max(3, len(widths) // 2)]))
    neck = wide + int(np.argmin(widths[wide: wide + max(4, len(widths) // 2)]))
    y1 = y0 + max(neck, wide + 2)
    xs = np.nonzero(a[y0:y1 + 1].any(0))[0]
    return y0, y1, xs.min(), xs.max()


def paint_cap(v2, head, cap):
    """The rendered back of the bare head (crown to nape) stretched over the whole cap and painted only inside it.
    Colour comes from solid head pixels only (no bright fringe)."""
    cy, cx = np.nonzero(cap)
    y0, y1, x0, x1 = cy.min(), cy.max(), cx.min(), cx.max()
    hy0, hy1, hx0, hx1 = _skull_box(head)
    sy = hy0 + (cy - y0 + 0.5) * (hy1 - hy0 + 1) / float(y1 - y0 + 1) - 0.5
    sx = hx0 + (cx - x0 + 0.5) * (hx1 - hx0 + 1) / float(x1 - x0 + 1) - 0.5
    iy = np.clip(np.floor(sy).astype(int), 0, H - 2); ix = np.clip(np.floor(sx).astype(int), 0, W - 2)
    fy = np.clip(sy - iy, 0, 1); fx = np.clip(sx - ix, 0, 1)
    acc = np.zeros((len(cy), 3)); wsum = np.zeros(len(cy))
    for dy, dx, w in ((0, 0, (1 - fy) * (1 - fx)), (0, 1, (1 - fy) * fx), (1, 0, fy * (1 - fx)), (1, 1, fy * fx)):
        p = head[iy + dy, ix + dx]
        ww = w * (p[:, 3] > 0.9)
        acc += p[:, :3] * ww[:, None]; wsum += ww
    ok = wsum > 0.05
    out = v2.copy()
    out[cy[ok], cx[ok], :3] = acc[ok] / wsum[ok, None]
    out[cy[ok], cx[ok], 3] = 1.0
    # the curls must read as hair at game size, not smooth hood cloth: local contrast lifted inside the cap only
    m = np.zeros((H, W), bool); m[cy[ok], cx[ok]] = True
    for c in range(3):
        ch = out[..., c]
        ch[m] = np.clip(ch[m] + CURL_BOOST * (ch - _blur(ch, 1))[m], 0, 1)
    return out
