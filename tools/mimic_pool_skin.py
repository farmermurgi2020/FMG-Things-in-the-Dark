# The Mimic's skin for the game: the owner's picture with its pool painted into an empty corner, see-through round it. The game's own view never
# shows that corner (the shader draws a moving pool instead); Project Viewpoint does, it knows nothing of our shader (owner, 2027-01-01).
# Run by make-mimic-probe-body.js. Usage: py tools/mimic_pool_skin.py <skin.png> <out.png> <u> <v> <size> <flames u> <v> <wide> <high> <how many> <live out.png> <blaze u> <v> <its mark u> <v> <calm out.png>   (of the picture, 0 to 1)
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
    q, p = np.mgrid[0:h, 0:w]; p = ((p + .5) / w * 2 - 1) * 1.9; q = 1 - (q + .5) / h          # the picture is wider than the flame: with our add-on it curls
    own = k * 7.3 + 1.7; p = p + (cloud(q * 2.6, q * 0 + own) - .5) * .9 * q
    d = np.abs(p) / (1 - .6 * q)
    a = .62 * (1 - step(0, 1, d)) * step(0, .35, q) * (1 - step(.35, 1, q)) * np.clip(.6 + .7 * cloud(p * 1.6 + own, q * 2.6), 0, 1)
    edge = np.minimum(1, np.minimum(np.arange(w), np.arange(w)[::-1]) / 5)[None, :]
    im[fy:fy + h, fx + k * w:fx + (k + 1) * w, 3] = np.clip(a * edge * 255, 0, 255)
# two small spots: one that only the second skin colours (the blaze in Viewpoint), and white = the blaze burns in the game's own view (sandbox switch)
bx, by, mx, my = (round(float(a) * S) for a in sys.argv[12:16])
im[by - 16:my + 16, bx - 16:bx + 16] = 0
Image.fromarray(im).save(sys.argv[16])
im[my - 8:my + 8, mx - 8:mx + 8] = 255
Image.fromarray(im).save(out)

# A second skin, worn only while our Viewpoint add-on is on (owner, 2027-01-02; ThingsintheDark-Addon, java/look). It can change each point of the body by
# its colour alone, so the colour says what the point is. What shines: nearly white with 6 more red and 6 less green than blue. Flames and pool: red + blue = 200,
# red's part of it = how far across (flames .28 to .49, pool .51 to .72), green = how far up, 0 to .22 of it. Half see-through (.49) = casts no shadow.
live = np.array(im); m = im[..., :3].min(-1).astype(int); eye = (m > 110) & (im[..., 3] == 255); m = np.minimum(m, 249)
for c, more in enumerate((6, -6, 0)): live[..., c] = np.where(eye, m + more, live[..., c])
def says(part, high, a): r = np.round(part * 200); return np.stack([r, np.round(high * .22 * 200), 200 - r, np.broadcast_to(np.round(a * 255), r.shape)], -1).astype(np.uint8)
y, x = (np.mgrid[0:n, 0:n] + .5) / n
live[y0:y0 + n, x0:x0 + n] = says(.51 + .21 * x, y, np.where(np.hypot(x - .5, y - .5) < .5, 1, 0))
for k in range(many):
    q, p = np.mgrid[0:h, 0:w]; p = (p + .5) / w; q = 1 - (q + .5) / h; i = fx + k * w
    # solid (and with a shadow) where the moving fire mostly is, fading out to the sides and the tip: a hard edge would stand still in the fire
    soft = lambda v, a, b: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
    a = .49 + .51 * (1 - soft(q, .25, .8)) * (1 - soft(abs(p - .5) * 2, .1, .5)); a[:, :2] = a[:, -2:] = a[:2] = a[-2:] = 0
    live[fy:fy + h, i:i + w] = says(.28 + .21 * p, q, a)
live[by - 10:by + 10, bx - 10:bx + 10] = (30, 0, 170, 125)          # the blaze: no other point has this colour
Image.fromarray(live).save(sys.argv[11])
