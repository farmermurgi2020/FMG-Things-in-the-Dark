# The tall black flames beside the Mimic (owner, 2027-01-02, test VF1: "like a flame, chaotic in every direction with curved movement patterns").
# A small simulated fire for each: black smoke that is blown out at the foot, rises, swirls and curls over, as a loop of pictures.
# The game lays them on the body (FMGThingsInTheDarkMimicProbeLimbs.lua). Run by make-mimic-probe-body.js, always gives the same pictures.
# Usage: py tools/mimic_flames.py <out folder> [sheet.png]      writes flame_<which>_<picture>.png, 128 x 160, the foot at the middle of x, 0.85 of y
import sys, os, numpy as np
from PIL import Image
out = sys.argv[1]; W, H, MANY, LOOP, FADE = 128, 160, 4, 36, 12
os.makedirs(out, exist_ok=True)
y0, x0 = np.mgrid[0:H, 0:W].astype(np.float32)
kx, ky = np.meshgrid(np.fft.rfftfreq(W) * 2 * np.pi, np.fft.fftfreq(H) * 2 * np.pi); k2 = kx * kx + ky * ky; k2[0, 0] = 1
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def look(f, x, y):
    x, y = np.clip(x, 0, W - 1.01), np.clip(y, 0, H - 1.01); i, j = x.astype(int), y.astype(int); u, v = x - i, y - j
    return (f[j, i] * (1 - u) + f[j, i + 1] * u) * (1 - v) + (f[j + 1, i] * (1 - u) + f[j + 1, i + 1] * u) * v
def still(u, v):          # nothing may pile up or vanish: this is what makes it curl
    a, b = np.fft.rfft2(u), np.fft.rfft2(v); d = (kx * a + ky * b) / k2
    return np.fft.irfft2(a - kx * d, (H, W)), np.fft.irfft2(b - ky * d, (H, W))
def soft(s):
    for _ in range(3): s = (s + np.roll(s, 1, 0) + np.roll(s, -1, 0) + np.roll(s, 1, 1) + np.roll(s, -1, 1)) / 5
    return s
def fire(seed):
    rnd = np.random.default_rng(seed); u = np.zeros((H, W), np.float32); v = u.copy(); s = u.copy(); frames = []
    wind = [(rnd.uniform(0, 6.28), rnd.uniform(.05, .16), rnd.uniform(.6, 1)) for _ in range(4)]
    puffs = []
    for t in range(60 + (LOOP + FADE) * 3):
        sway = sum(a * np.sin(t * w + p) for p, w, a in wind) / 2
        fx, fy = W / 2 + 7 * sway, H * .85
        near = np.exp(-((x0 - fx) ** 2 / 480 + (y0 - fy) ** 2 / 150))
        s = np.maximum(s, near * (.8 + .2 * np.sin(t * .31 + seed)))
        u += near * .8 * np.sin(t * .17 + seed * 2.1) * (1 + .6 * sway); v -= near * .7 + s * .10
        if t % 9 == 0: puffs.append([W / 2 + rnd.uniform(-34, 34), H * rnd.uniform(.2, .75), rnd.choice([-1, 1]) * rnd.uniform(.5, 1.0), rnd.uniform(9, 20), 26])          # a gust that turns
        for p in puffs:
            dx, dy = x0 - p[0], y0 - p[1]; g = np.exp(-(dx * dx + dy * dy) / (2 * p[3] ** 2)) * p[2] * .085 * np.sin(np.pi * p[4] / 26); u -= dy / p[3] * g * 2; v += dx / p[3] * g * 2; p[4] -= 1; p[1] -= .7
        puffs = [p for p in puffs if p[4] > 0]
        w = np.gradient(v, axis=1) - np.gradient(u, axis=0); gy, gx = np.gradient(np.abs(w)); n = np.hypot(gx, gy) + 1e-5          # keeps the small curls alive
        u += .16 * gy / n * w; v -= .16 * gx / n * w
        u, v = still(u, v); u = u.astype(np.float32); v = v.astype(np.float32)
        bx, by = x0 - u, y0 - v; u, v = look(u, bx, by) * .985, look(v, bx, by) * .985
        bx, by = x0 - u, y0 - v; s = look(s, bx, by) * .984 - .006; s = np.maximum(s, 0)
        if t >= 60 and (t - 60) % 3 == 0: frames.append(soft(s))
    for i in range(FADE): k = (i + .5) / FADE; frames[i] = frames[i] * k + frames[LOOP + i] * (1 - k)          # its end runs into its start
    return frames[:LOOP]
edge = step(0, 14, np.minimum(x0, W - 1 - x0)) * step(0, 14, np.minimum(y0, H - 1 - y0))
shots = []
for k in range(MANY):
    for i, s in enumerate(fire(k * 5 + 3)):
        a = step(.05, .5, s) * edge * step(6, 44, y0) * (1 - .4 * step(H * .76, H * .9, y0))
        im = np.zeros((H, W, 4), np.uint8); im[..., 3] = np.clip(a * 245, 0, 255); im = Image.fromarray(im)
        im.save(os.path.join(out, "flame_%d_%02d.png" % (k, i)))
        if i % 4 == 0: shots.append(im)
if len(sys.argv) > 2:
    sheet = Image.new("RGB", (W * 9, H * MANY), (150, 150, 140))
    for n, im in enumerate(shots): sheet.paste(im, (n % 9 * W, n // 9 * H), im)
    sheet.save(sys.argv[2])
