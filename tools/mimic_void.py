# The void's pictures (owner, 2026-12-27: trail and smoke must look like the pool under the Mimic): torn, soft, black. Same tongues as in
# tools/shaders/mimic.frag. Usage: py tools/mimic_void.py <out folder>; run by make-mimic-probe-body.js.
#   ground_0..3  256 x 128, flat on the ground, two tiles across      shred_0..7  192 x 288, a rising plume
import os, sys, numpy as np
from PIL import Image
out = sys.argv[1]; os.makedirs(out, exist_ok=True)
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def cloud(x, y, seed):
    r = np.random.default_rng(seed).random((64, 64)); i, j = np.floor(x).astype(int), np.floor(y).astype(int); f, g = x - i, y - j; f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    at = lambda a, b: r[a % 64, b % 64]
    return (at(i, j) * (1 - f) + at(i + 1, j) * f) * (1 - g) + (at(i, j + 1) * (1 - f) + at(i + 1, j + 1) * f) * g
def save(a, name):
    im = np.zeros(a.shape + (4,), np.uint8); im[..., 3] = np.clip(a * 255, 0, 255); Image.fromarray(im).save(os.path.join(out, name + ".png"))
for k in range(4):
    y, x = np.mgrid[0:128, 0:256] + .5; x, y = x / 128 - 1, y / 64 - 1; r = np.hypot(x, y); wx, wy = x / np.maximum(r, .001), y / np.maximum(r, .001)
    t = cloud(wx * 2.6 + 9, wy * 2.6 + 9, k) * .65 + cloud(wx * 5.5 + r * 2 + 20, wy * 5.5 + 20, k + 50) * .35
    save(.93 * (1 - step(.12 + .4 * t, .5 + .48 * t, r)) * (1 - step(.85, 1, r)), "ground_%d" % k)
for k in range(8):
    y, x = np.mgrid[0:288, 0:192] + .5; x, h = x / 96 - 1, 1 - y / 288                      # h: 0 at the foot, 1 at the top
    lean = .25 * (cloud(h * 2.2 + 3, h * 0 + 3, k + 10) - .5) * h; q = x - lean
    tongues = cloud(q * 3.2 + 9, h * 1.3 + 9, k + 20) * .6 + cloud(q * 7 + 20, h * 2.6 + 20, k + 30) * .4
    body = 1.15 - 1.25 * h - 1.1 * np.abs(q) ** 1.7 + 1.0 * (tongues - .55)
    save(.93 * step(0, .42, body) * step(.08, .28, h + .12 * (tongues - .5)) * (1 - step(.82, 1, np.abs(x))) * (1 - step(.9, 1, h)), "shred_%d" % k)
