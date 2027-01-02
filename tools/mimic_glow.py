# The light of the Mimic's eyes and teeth as small pictures, for Project Viewpoint, whose bodies can't shine by themselves (owner, test VM1, 2027-01-01).
# Made from the model and its skin: what the game's own view lets shine (tools/shaders/mimic.frag, "shine"), with a soft light round it. The teeth are taken apart
# along the curve of the mouth, N pieces for each jaw. Run by make-mimic-probe-face.js.
# Usage: py tools/mimic_glow.py <mimic_mesh.json> <skin.png> <out folder>      prints the pieces: name, bone, 4 corners (top left, top right, bottom right, bottom left
# as somebody in front of it sees them), the way each faces; all in the drawing's pixels (x to its left, y down, depth)
import json, math, os, sys, numpy as np
from PIL import Image, ImageDraw, ImageFilter
mesh, skin, out = sys.argv[1:4]
model = json.load(open(mesh)); skin = np.array(Image.open(skin).convert("RGB")).astype(float) / 255; S = skin.shape[0]
os.makedirs(out, exist_ok=True)
for f in os.listdir(out):
    if f.startswith("glow_"): os.remove(os.path.join(out, f))
BIG = 4                                     # drawn this much larger, then made smaller: soft edges
pieces = []
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def light(mask, colour, blur, strength):    # the shape itself in its colour, round it a soft light
    im = Image.fromarray((mask * 255).astype(np.uint8)); w, h = im.size
    small = np.array(im.resize((w // BIG, h // BIG), Image.LANCZOS)).astype(float) / 255
    round_ = np.array(Image.fromarray((small * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(blur))).astype(float) / 255
    a = 1 - (1 - small) * (1 - np.clip(round_ * strength, 0, .55))
    edge = lambda n: np.minimum(1, np.minimum(np.arange(n), np.arange(n)[::-1]) / 3)
    rgb = np.ones(a.shape + (3,)) * np.array(colour)
    return a, rgb, edge
def save(name, a, rgb):
    im = np.zeros(a.shape + (4,), np.uint8); im[..., :3] = np.clip(rgb * 255, 0, 255); im[..., 3] = np.clip(a * 255, 0, 255); Image.fromarray(im).save(os.path.join(out, "glow_" + name + ".png"))

# ---- eyes: seen from the front, as bright as their skin there
E = model["Eyes"]; v = np.array([p[:3] for p in E["v"]]); uv = np.array([p[6:8] for p in E["v"]])
for name, side in (("eye_r", v[:, 0] < 15), ("eye_l", v[:, 0] >= 15)):
    faces = [f for f in E["f"] if all(side[i] for i in f[:3]) and f[5] < 0]
    pts = v[sorted({i for f in faces for i in f[:3]})]; M = 14
    x0, x1, y0, y1 = pts[:, 0].min() - M, pts[:, 0].max() + M, pts[:, 1].min() - M, pts[:, 1].max() + M; k = 2.0          # pixels of the picture for one of the drawing
    w, h = round((x1 - x0) * k) * BIG, round((y1 - y0) * k) * BIG; im = np.zeros((h, w)); near = np.full((h, w), 1e9); col, n = [], np.zeros(3)
    for f in faces:
        n += np.array(f[3:6]) * max(0, -f[5]); i = f[:3]; px, py = (v[i, 0] - x0) * k * BIG, (v[i, 1] - y0) * k * BIG          # its right is on the left of who looks at it
        gy, gx = np.mgrid[int(py.min()):int(py.max()) + 2, int(px.min()):int(px.max()) + 2]; gy, gx = gy.ravel(), gx.ravel()
        D = (py[1] - py[2]) * (px[0] - px[2]) + (px[2] - px[1]) * (py[0] - py[2])
        if abs(D) < 1e-6: continue
        A = ((py[1] - py[2]) * (gx - px[2]) + (px[2] - px[1]) * (gy - py[2])) / D; B = ((py[2] - py[0]) * (gx - px[2]) + (px[0] - px[2]) * (gy - py[2])) / D; w3 = np.stack([A, B, 1 - A - B], 1)
        ok = (w3 > -.01).all(1) & (gx < w) & (gy < h); gx, gy, w3 = gx[ok], gy[ok], w3[ok]; z = w3 @ v[i, 2]; ok = z < near[gy, gx]; gx, gy, w3 = gx[ok], gy[ok], w3[ok]; near[gy, gx] = z[ok]
        t = w3 @ uv[i] * S; c = skin[t[:, 1].astype(int) % S, t[:, 0].astype(int) % S]; im[gy, gx] = step(.3, .6, c.min(1)); col += [q for q in c[::9] if q.min() > .6]
    a, rgb, edge = light(im, np.mean(col, 0) if col else (1, 1, 1), 5, 1.5); a = a * edge(a.shape[1])[None] * edge(a.shape[0])[:, None]; save(name, a, rgb)
    n /= np.linalg.norm(n); at = lambda x, y: [x, y, pts[:, 2].min() + 4]
    pieces.append([name, "Bip01_Head", [at(x0, y0), at(x1, y0), at(x1, y1), at(x0, y1)], n.tolist()])

# ---- teeth: round the mouth, as on a ribbon
T = model["Teeth"]; v = np.array([p[:3] for p in T["v"]]); N = 8; up = list(range(len(v)))
def top(i):
    while up[i] != i: i = up[i]
    return i
first = {}
for i, h in enumerate(T["home"]):
    if h in first: up[top(i)] = top(first[h])
    else: first[h] = i
for f in T["f"]: up[top(f[1])] = top(f[0]); up[top(f[2])] = top(f[0])
low = {}
for i in range(len(v)): low[top(i)] = max(low.get(top(i), 0), v[i, 1])
lower = np.array([low[top(i)] > 205 for i in range(len(v))])
c = skin[int(T["v"][0][7] * S) % S, int(T["v"][0][6] * S) % S]
WIDE, BACK, DEEP = 116.0, -88.0, 113.0; ang = np.arctan2(v[:, 0] / WIDE, -(v[:, 2] - BACK) / DEEP)
for name, mine, bone in (("upper", ~lower, "Bip01_Head"), ("lower", lower, "Bip01_BackPack")):
    y0, y1 = v[mine, 1].min() - 12, v[mine, 1].max() + 12; a0, a1 = -math.pi / 2 - .06, math.pi / 2 + .06; W = 64
    h = round((y1 - y0) * 2) * BIG; im = Image.new("L", (W * N * BIG, h)); d = ImageDraw.Draw(im)
    for f in T["f"]:
        if all(mine[i] for i in f[:3]): d.polygon([((ang[i] - a0) / (a1 - a0) * W * N * BIG, (v[i, 1] - y0) * 2 * BIG) for i in f[:3]], fill=255)
    a, rgb, edge = light(np.array(im) / 255., c, 4, 1.1); a = a * edge(a.shape[1])[None] * edge(a.shape[0])[:, None]
    for k in range(N):
        save("%s_%d" % (name, k), a[:, k * W:(k + 1) * W], rgb[:, k * W:(k + 1) * W])
        p = [(1.03 * WIDE * math.sin(t), BACK - 1.03 * DEEP * math.cos(t)) for t in (a0 + (a1 - a0) * k / N, a0 + (a1 - a0) * (k + 1) / N)]; m = a0 + (a1 - a0) * (k + .5) / N
        n = np.array([math.sin(m) / WIDE, 0, -math.cos(m) / DEEP]); n /= np.linalg.norm(n)
        pieces.append(["%s_%d" % (name, k), bone, [[p[0][0], y0, p[0][1]], [p[1][0], y0, p[1][1]], [p[1][0], y1, p[1][1]], [p[0][0], y1, p[0][1]]], n.tolist()])
print(json.dumps(pieces))
