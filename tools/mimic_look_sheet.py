# Puts the rendered Mimic (tools/mimic_look.py) into one of the owner's own screenshots, in two looks, as moving pictures (.png that move):
# "void" / "void2" = dark blood red with big / small shining eyes in a darkness that follows it and eats the ground, "shadow" = all black, only eyes and teeth shine.
# Everything drawn here can be made in the game: ragged pool and shreds = part of its hidden body item, trail = the game's own ground
# circles in black, smoke = drawn like the change's smoke, shine = its own shader.
import os, sys, numpy as np
from multiprocessing import Pool
from PIL import Image, ImageFilter
SRC, SHOT = sys.argv[1:3]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../content/sprites")
W, H, N, MS, SC = 760, 560, 48, 60, .72
UNIT = 600 / (1.2351 * 1.5) * SC                          # pixels per clip unit
rng = np.random.default_rng(5)
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
def noise(w, h, cells, seed):
    r = np.random.default_rng(seed); out = np.zeros((h, w), np.float32); amp = 1
    for k in range(4):
        n = max(2, int(cells * 2 ** k)); g = (r.random((n * h // w + 2, n)) * 255).astype(np.uint8)
        out += amp * np.asarray(Image.fromarray(g).resize((w, h), Image.BICUBIC), np.float32) / 255; amp *= .5
    return (out - out.min()) / (out.max() - out.min())
SKIN = {"void": ("blood", "bloodglow"), "void2": ("blood2", "glow"), "shadow": ("shadow", "glow")}
LOOKS = (os.environ.get("LOOKS") or "void,void2").split(",")
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
G1, G2 = noise(W, H, 9, 1), noise(W, H * 2, 16, 2)
def ground(night, size=(W, H)):
    im = Image.open(SHOT).convert("RGB").crop((1180, 380, 1180 + 507, 380 + 373)).resize((W, H), Image.LANCZOS)
    a = np.asarray(im, np.float32) / 255
    if night:
        g = a.mean(2, keepdims=True); a = (a * .5 + g * .5) * np.array((.3, .35, .47))
    return a
def load(kind, name, box=None):
    a = np.asarray(Image.open(os.path.join(SRC, "%s_%s.png" % (kind, name))).convert("RGBA").resize((int(600 * SC),) * 2, Image.LANCZOS) if box is None
        else Image.open(os.path.join(SRC, "%s_%s.png" % (kind, name))).convert("RGBA").resize(box, Image.LANCZOS), np.float32) / 255
    return a
def place(a, x, y):                                       # into an empty picture, the middle of a at x, y
    out = np.zeros((H, W, 4), np.float32); h, w = a.shape[:2]; x0, y0 = int(x - w / 2), int(y - h / 2)
    ax, ay, bx, by = max(0, x0), max(0, y0), min(W, x0 + w), min(H, y0 + h)
    if bx > ax and by > ay: out[ay:by, ax:bx] = a[ay - y0:by - y0, ax - x0:bx - x0]
    return out
def blur(m, r): return np.asarray(Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), np.float32) / 255
def shreds(mask, t, tall, seed=0, lean=.12):              # torn strips that rise off the outline and thin out
    out = np.zeros_like(mask); K = 16
    for k in range(1, K + 1):
        up = int(tall * k / K); s = np.zeros_like(mask); s[:H - up] = mask[up:]
        s = np.roll(s, int(lean * up + 3 * np.sin(k * .7 + t * 6.283 * 2 + seed)), 1)
        n = np.roll(G2, (-int(t * H * 2) , 37 * seed), (0, 1))[:H]
        n = np.asarray(Image.fromarray((n * 255).astype(np.uint8)).resize((W, H * 3), Image.BILINEAR), np.float32)[:H] / 255      # long strips
        out = np.maximum(out, s * step(.36 + .42 * k / K, .46 + .42 * k / K, n) * (1 - .75 * k / K))
    return out
def smoke(cx, cy, t, wide, tall, n, size, seed):
    r = np.random.default_rng(seed); keep = np.ones((H, W), np.float32)
    for i in range(n):
        p = (t * (1 + i % 2) + r.random()) % 1; a = r.random() * 6.283; d = np.sqrt(r.random())
        x = cx + np.cos(a) * d * wide + 14 * np.sin(p * 5 + i); y = cy + np.sin(a) * d * wide * .5 - p * tall * (.5 + r.random()); s = size * (.6 + .8 * r.random()) * (.7 + .6 * p)
        q = np.s_[max(0, int(y - 2 * s)):max(0, int(y + 2 * s)), max(0, int(x - 2 * s)):max(0, int(x + 2 * s))]       # only where it is
        k = np.exp(-(((xx[q] - x) / s) ** 2 + ((yy[q] - y) / s) ** 2) * 2) * np.sin(np.pi * p) * .5
        keep[q] *= 1 - k * (.45 + .55 * G1[q])
    return 1 - keep
def over(img, rgb, a): return img * (1 - a[..., None]) + np.asarray(rgb, np.float32) * a[..., None]
def frame(job):
    name, night, i = job; look = name[:4] if name[:4] == "void" else name; t = i / N; img = ground(night)
    show = step(0, .1, t) * (1 - step(.92, 1, t))
    path = lambda u: (W * .3 + u * 300, H * .40 + u * 150)               # the way it walks, middle of the body; its feet are lower
    x, y = path(t); feet = .5 * 1.2351 * .866 * UNIT; n = "Walk_%d" % (i * 64 // N % 32)
    body = place(load(SKIN[name][0], n), x, y); body[..., 3] *= show; m = body[..., 3]
    # the ground: black where it stands and where it walked, eaten away at the edges, closing again behind it
    pool = np.zeros((H, W), np.float32); big = 1 if look == "void" else .5
    for k in range(9):
        u = t - k * .045
        if u < 0: continue
        px, py = path(u); r = (118 - 8 * k) * big; d = np.hypot((xx - px) / r, (yy - py - feet) / (r * .5))
        pool = np.maximum(pool, step(1.25, .62, d + .75 * (G1 - .5)) * (1 - k / 10))
    if look == "void":
        d = np.hypot((xx - x) / 330, (yy - y - feet * .55) / 235)
        img = over(img, (0, 0, 0), step(1.1, .1, d + .35 * (G1 - .5)) * .84 * show)
        img = over(img, (0, 0, .004), pool * .98 * show)
        img = over(img, (0, 0, .004), smoke(x, y + feet * .75, t, 95, 230, 60, 52, 7) * show)
        img = over(img, (0, 0, 0), np.clip(shreds(blur(m, 5), t, 70, 1) * 1.1, 0, 1))
        img = over(img, (0, 0, 0), blur(m, 7) * .8)
        img = img * (1 - m[..., None]) + body[..., :3] * (.55 if night else 1) * m[..., None]
        img = over(img, (0, 0, 0), smoke(x, y + feet * 1.02, t, 80, 45, 34, 30, 8) * .95 * show)       # its feet sink into it
    else:
        img = over(img, (0, 0, .004), pool * .92 * show)
        img = over(img, (0, 0, 0), np.clip(shreds(m, t, 78, 2) + .9 * shreds(m, t, 34, 5, -.25), 0, 1))
        img = over(img, (0, 0, .004), smoke(x, y + feet * .3, t, 42, 170, 46, 26, 9) * .75 * show)
        img = img * (1 - m[..., None]) + body[..., :3] * (.35 if night else .85) * m[..., None]
    g = place(load(SKIN[name][1], n), x, y); s = g[..., :3].max(2) * g[..., 3] * show
    tone, halo = (np.array((.97, .98, 1)), np.array((.8, .88, 1))) if look == "shadow" else (np.array((1, .96, .86)), np.array((1, .8, .55)))
    img = np.clip(img * (1 - s[..., None]) + s[..., None] * tone + (blur(s, 3) * 1.0 + blur(s, 10) * 1.3)[..., None] * halo, 0, 1)
    if look == "shadow":
        if i % 24 in (9, 10, 13):                        # now and then its head tears for an instant
            r = np.random.default_rng(i)
            for _ in range(5):
                hy = int(y - feet * .98 + r.random() * 42); dx = int(r.integers(-18, 19)); q = slice(max(0, hy), hy + int(r.integers(3, 9)))
                x0, x1 = max(0, int(x - 70)), min(W, int(x + 90)); img[q, x0:x1] = np.roll(img[q, x0:x1], dx, 1)
    return (np.clip(img, 0, 1) * 255).astype(np.uint8) & 0xFC        # fewer shades: a smaller file, and white stays white
def close(kind):                                          # three stills: whole, face, side
    look = kind[:4] if kind[:4] == "void" else kind; tiles = []
    for name, seed in (("full", 1), ("face", 2), ("side", 3)):
        base = np.ones((H, W, 3), np.float32) * np.array((.27, .28, .29)) * (1.12 - .5 * np.hypot((xx - W / 2) / W, (yy - H / 2) / H))[..., None]
        body = place(load(SKIN[kind][0], name, (H, H)), W / 2, H / 2); m = body[..., 3]
        if look == "void":
            d = np.hypot((xx - W / 2) / 340, (yy - H / 2) / 330); base = over(base, (0, 0, 0), step(1.15, .2, d + .6 * (G1 - .5)))
            base = over(base, (0, 0, 0), np.clip(shreds(blur(m, 4), .3, 90, seed) * 1.2, 0, 1)); img = base * (1 - m[..., None]) + body[..., :3] * m[..., None]
            img = over(img, (0, 0, 0), smoke(W / 2, H * .93, .4, 210, 60, 50, 60, seed))
        else:
            base = over(base, (0, 0, 0), np.clip(shreds(m, .3, 95, seed) + .9 * shreds(m, .6, 50, seed + 3, -.2), 0, 1))
            base = over(base, (0, 0, 0), smoke(W / 2, H * .7, .4, 120, 260, 40, 36, seed) * .5); img = base * (1 - m[..., None]) + body[..., :3] * .8 * m[..., None]
        g = place(load(SKIN[kind][1], name, (H, H)), W / 2, H / 2); s = g[..., :3].max(2) * g[..., 3]
        tone, halo = (1, np.array((.8, .88, 1))) if look == "shadow" else (np.array((1, .96, .86)), np.array((1, .8, .55)))
        img = np.clip(img * (1 - s[..., None]) + s[..., None] * tone + (blur(s, 4) * .7 + blur(s, 16) * .9)[..., None] * halo, 0, 1)
        tiles.append((np.clip(img, 0, 1) * 255).astype(np.uint8)[:, W // 2 - 260:W // 2 + 260])
    return np.concatenate(tiles, 1)
if __name__ == "__main__":
    only = sys.argv[3:]                                   # frame numbers = just look at those, in the source folder
    with Pool(6) as p:
        for look in LOOKS:
            Image.fromarray(close(look)).save(os.path.join(SRC if only else OUT, "mimic_look_%s_close.png" % look))
            for night in (0, 1):
                fr = [Image.fromarray(f) for f in p.map(frame, [(look, night, int(i)) for i in (only or range(N))], 2)]
                if only: [f.save(os.path.join(SRC, "try_%s_%d_%s.png" % (look, night, i))) for f, i in zip(fr, only)]; continue
                name = "mimic_look_%s_%s.png" % (look, "night" if night else "day")
                fr[0].save(os.path.join(OUT, name), save_all=True, append_images=fr[1:], duration=MS, loop=0)
                print(name, os.path.getsize(os.path.join(OUT, name)) // 1024, "KB")
