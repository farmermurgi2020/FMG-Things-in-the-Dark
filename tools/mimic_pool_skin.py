# The Mimic's skin for the game: the owner's picture with its pool painted into an empty corner, see-through round it. The game's own view never
# shows that corner (the shader draws a moving pool instead); Project Viewpoint does, it knows nothing of our shader (owner, 2027-01-01).
# Run by make-mimic-probe-body.js. Usage: py tools/mimic_pool_skin.py <skin.png> <out.png> <u> <v> <size> <flames u> <v> <wide> <high> <how many>   (of the picture, 0 to 1)
import sys, numpy as np
from PIL import Image
src, out = sys.argv[1:3]; u, v, size, fu, fv, fw, fh, many = map(float, sys.argv[3:11]); many = int(many)
im = np.array(Image.open(src).convert("RGBA")); im[..., 3] = 255; S = im.shape[0]
x0, y0, n = round(u * S), round(v * S), round(size * S); M = 8          # M: see-through edge, so nothing red creeps in from a distance
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def speck(x, y): return np.mod(np.sin(x * 41.3 + y * 289.1) * 437.58, 1)
def cloud(x, y):
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j; f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    return (speck(i, j) * (1 - f) + speck(i + 1, j) * f) * (1 - g) + (speck(i, j + 1) * (1 - f) + speck(i + 1, j + 1) * f) * g
y, x = (np.mgrid[0:n, 0:n] + .5) / n * 2 - 1; r = np.hypot(x, y); wx, wy = x / np.maximum(r, .001), y / np.maximum(r, .001)
t = cloud(wx * 2.6, wy * 2.6) * .65 + cloud(wx * 5.5 + r * 2, wy * 5.5) * .35          # the tongues of tools/shaders/mimic.frag, standing still
a = (1 - step(.22 + .36 * t, .52 + .46 * t, r)) * (1 - step(.85, 1, r))
im[max(0, y0 - M):y0 + n + M, max(0, x0 - M):x0 + n + M] = 0
im[y0:y0 + n, x0:x0 + n, 3] = np.clip(a * 255, 0, 255)
# The flames on its body, for Viewpoint too: soft everywhere, full at the foot, thinner towards the tip (tools/shaders/mimic.frag, standing still)
fx, fy, w, h = round(fu * S), round(fv * S), round(fw * S / many), round(fh * S)
im[max(0, fy - M):fy + h + M, fx - M:fx + w * many + M] = 0
for k in range(many):
    q, p = np.mgrid[0:h, 0:w]; p = (p + .5) / w * 2 - 1; q = 1 - (q + .5) / h
    own = k * 7.3 + 1.7; p = p + (cloud(q * 2.6, q * 0 + own) - .5) * .9 * q
    d = np.abs(p) / (1 - .6 * q)
    a = .62 * (1 - step(0, 1, d)) * step(0, .35, q) * (1 - step(.35, 1, q)) * np.clip(.6 + .7 * cloud(p * 1.6 + own, q * 2.6), 0, 1)
    edge = np.minimum(1, np.minimum(np.arange(w), np.arange(w)[::-1]) / 5)[None, :]
    im[fy:fy + h, fx + k * w:fx + (k + 1) * w, 3] = np.clip(a * edge * 255, 0, 255)
Image.fromarray(im).save(out)
