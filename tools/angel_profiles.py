"""FMG Things in the Dark - level profile views of every Angel sprite, step 2 of 2: paints the maps written by
angel_profiles_geo.py with the pixels of the four sprites in content/sprites.

  C:/AI/ComfyUI/python_embeded/python.exe tools/angel_profiles.py <mapdir> <outdir>
Writes <pose>_{front,back,left,right}.png (see-through background) and sheet_<pose>.png (sprites above, profiles below).
"""
import os
import sys

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPR = os.path.join(ROOT, "content", "sprites")
maps, out = sys.argv[1:3]
POSES = sys.argv[3:] or ["calm", "reach", "lunge", "kneel", "grab", "rising", "pedestal"]
VIEWS = ["front", "right", "left", "back"]
UP = 8
LIGHT = np.array([-0.35, -1.0, 1.3])


def sprite(pose, f):
    n = f"{pose}_{f}.png" if pose in ("calm", "pedestal") else f"pose_{pose}_{f}.png"
    im = cv2.imread(os.path.join(SPR, n), cv2.IMREAD_UNCHANGED).astype(np.float32) / 255
    a = im[..., 3]
    solid = (a > 0.9).astype(np.uint8)
    # colour grown past the edge, so no background bleeds in; trust falls off in the last pixel
    rgb = cv2.inpaint((im[..., :3] * 255).astype(np.uint8), 1 - solid, 3, cv2.INPAINT_TELEA)
    big = cv2.resize(rgb, None, fx=UP, fy=UP, interpolation=cv2.INTER_CUBIC).astype(np.float32) / 255
    trust = cv2.distanceTransform(cv2.resize(solid, None, fx=UP, fy=UP, interpolation=cv2.INTER_NEAREST),
                                  cv2.DIST_L2, 5) / UP
    return im, big, np.clip(trust / 1.5, 0, 1).astype(np.float32)


def samp(img, x, y):
    n = len(x)                                   # remap takes at most 32,767 points in a row
    g = [np.resize((q * UP - 0.5).astype(np.float32), (n // 1000 + 1, 1000)) for q in (x, y)]
    r = cv2.remap(img, g[0], g[1], cv2.INTER_LINEAR, borderValue=0)
    return r.reshape(-1, *img.shape[2:])[:n]


def fill(img, known, inside):
    """Unknown pixels take the colour around them, near ones first (blurs of growing size)."""
    k = known.astype(np.float32)
    res, have = img * k[..., None], k > 0
    for s in (1.5, 3, 6, 12, 24, 48):
        w = cv2.GaussianBlur(k, (0, 0), s)
        c = cv2.GaussianBlur(img * k[..., None], (0, 0), s) / np.maximum(w, 1e-6)[..., None]
        new = inside & ~have & (w > 0.04)
        res[new], have = c[new], have | new
    if (inside & ~have).any():
        res[inside & ~have] = res[have].mean(0)
    return res


def paint(pose, view, sp):
    m = np.load(os.path.join(maps, f"{pose}_{view}.npz"))
    n, r, c = int(m["size"]), m["rows"], m["cols"]
    col, tot = np.zeros((len(r), 3), np.float32), np.zeros(len(r), np.float32)
    for f in "SENW":
        _, big, trust = sp[f]
        w = np.clip(m["facing" + f], 0, 1) ** 6 * m["seen" + f] * samp(trust, m["x" + f], m["y" + f])
        w = w.astype(np.float32)
        col += samp(big, m["x" + f], m["y" + f]) * w[:, None]
        tot += w
    img = np.zeros((n, n, 3), np.float32)
    inside, known = np.zeros((n, n), bool), np.zeros((n, n), bool)
    img[r, c] = col / np.maximum(tot, 1e-6)[:, None]
    inside[r, c], known[r, c] = True, tot > 0.004
    img = fill(img, known, inside)
    if pose != "pedestal":
        # the sprites hold about 90 pixels a tile: crisp edges come from the shape, colour stays the sprites'
        nor = np.zeros((n, n, 3), np.float32)
        nor[r, c] = m["normal"]
        turn = {"front": (1, 1), "back": (-1, -1)}.get(view)
        L = LIGHT / np.linalg.norm(LIGHT)
        if turn:
            L = np.array([L[0], L[1] * turn[1], L[2]])
        else:
            L = np.array([1.0 if view == "left" else -1.0, -0.35, 1.3])
            L /= np.linalg.norm(L)
        lit = np.zeros((n, n), np.float32)
        lit[inside] = 0.45 + 0.55 * np.clip(nor[inside] @ L, 0, 1)
        k = inside.astype(np.float32)
        s = n / 110
        soft = cv2.GaussianBlur(lit, (0, 0), s) / np.maximum(cv2.GaussianBlur(k, (0, 0), s), 1e-4)
        dep = np.zeros((n, n), np.float32)
        dep[r, c] = m["depth"]
        dsoft = cv2.GaussianBlur(dep, (0, 0), s / 2) / np.maximum(cv2.GaussianBlur(k, (0, 0), s / 2), 1e-4)
        crease = np.clip(1 - 2.2 * np.clip(dep - dsoft, 0, 0.15), 0.6, 1)
        look = {"front": (0, 1, 0), "back": (0, -1, 0), "left": (-1, 0, 0), "right": (1, 0, 0)}[view]
        hollow = (inside & (nor @ np.array(look, np.float32) > 0.05)).astype(np.float32)      # the inside of the hood
        img *= (1 - 0.65 * cv2.GaussianBlur(hollow, (0, 0), n / 500))[..., None]
        img *= (np.clip(lit / np.maximum(soft, 1e-3), 0.72, 1.18) ** 0.8 * crease)[..., None]
    a = cv2.GaussianBlur(inside.astype(np.float32), (0, 0), 0.7)
    full = fill(img, inside, np.ones_like(inside))
    print(pose, view, f"from the sprites: {known.sum() / inside.sum():.0%}")
    return (np.dstack([np.clip(full, 0, 1), a]) * 255).astype(np.uint8)


def outline(pose, sp):
    """How well the shape's outline covers each sprite (overlap / union), and a picture: red = only the shape."""
    m = np.load(os.path.join(maps, f"{pose}_mesh.npz"))
    pics, score = [], []
    for f in "SENW":
        a = np.zeros((256 * 4, 128 * 4), np.uint8)
        for tri in (m[f][m["faces"]] * 4).astype(np.int32):
            if tri.min() > 0:
                cv2.fillConvexPoly(a, tri, 255)
        a = cv2.resize(a, (128, 256), interpolation=cv2.INTER_AREA) > 127
        b = sp[f][0][..., 3] > 0.5
        score.append((a & b).sum() / (a | b).sum())
        pic = (sp[f][0][..., :3] * 255 * b[..., None]).astype(np.uint8)
        pic[a & ~b] = (0, 0, 255)
        pic[b & ~a] = (255, 120, 0)
        pics.append(pic[70:250])
    print(pose, "outline match S E N W:", " ".join(f"{s:.0%}" for s in score))
    cv2.imwrite(os.path.join(out, f"outline_{pose}.png"),
                cv2.resize(np.hstack(pics), None, fx=4, fy=4, interpolation=cv2.INTER_NEAREST))


def over(bg, im, x, y):
    h, w = im.shape[:2]
    a = im[..., 3:4] / 255.0
    bg[y:y + h, x:x + w] = (im[..., :3] * a + bg[y:y + h, x:x + w] * (1 - a)).astype(np.uint8)


os.makedirs(out, exist_ok=True)
for pose in POSES:
    sp = {f: sprite(pose, f) for f in "SENW"}
    outline(pose, sp)
    res = {}
    for v in VIEWS:
        res[v] = paint(pose, v, sp)
        cv2.imwrite(os.path.join(out, f"{pose}_{v}.png"), res[v])
    n = 512
    sheet = np.full((n + 560, 4 * n, 3), 120, np.uint8)
    for i, f in enumerate("SENW"):
        s = (sp[f][0] * 255).astype(np.uint8)[56:250]
        s = cv2.resize(s, None, fx=2.6, fy=2.6, interpolation=cv2.INTER_NEAREST)
        over(sheet, s, i * n + (n - s.shape[1]) // 2, 30)
        cv2.putText(sheet, f"sprite {f}", (i * n + 12, 28), 0, 0.7, (255, 255, 255), 1, cv2.LINE_AA)
    for i, v in enumerate(VIEWS):
        over(sheet, cv2.resize(res[v], (n, n), interpolation=cv2.INTER_AREA), i * n, 560)
        cv2.putText(sheet, v, (i * n + 12, 580), 0, 0.7, (255, 255, 255), 1, cv2.LINE_AA)
    cv2.imwrite(os.path.join(out, f"sheet_{pose}.png"), sheet)
