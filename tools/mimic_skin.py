# The approved front, side and back drawings without their grey background and outline (RM-27): tools/mimic_paint.py takes the
# face, hands and feet from them. Used from there, not run by itself.
import numpy as np
from PIL import Image, ImageFilter
import mimic_profiles as M

# name: left and right edge in the drawing (0 = the middle of the body)
VIEWS = {"front": (-430, 430), "back": (-430, 430), "side": (-190, 170)}
Y0, Y1 = -55, 2230


def blur(a, r):
    a = a.astype(np.float64)
    for _ in range(2):
        for ax in (0, 1):
            pad = [(0, 0), (0, 0)]; pad[ax] = (r + 1, r)
            c = np.cumsum(np.pad(a, pad, mode="edge"), axis=ax)
            n = a.shape[ax]
            a = (np.take(c, range(2 * r + 1, 2 * r + 1 + n), ax) - np.take(c, range(0, n), ax)) / (2 * r + 1)
    return a.astype(np.float32)


def fill(im, face=None):                        # the grey behind the drawing becomes the nearest colour, so no grey shows at the edges
    a = np.asarray(im, np.int16)
    grey = (abs(a[..., 0] - a[..., 2]) < 40) & (a[..., 0] > 90) & (a[..., 0] < 200)
    out, known = a.astype(np.float32), ~grey
    if face:                         # front view: the eyes' whites stay; the drawn mouth goes, the model has its own
        x0, y0 = face
        ys, xs = np.mgrid[0:a.shape[0], 0:a.shape[1]]
        eyes = np.zeros(known.shape, bool)
        for ex, ey, rx, ry in ((-55, 107, 34, 46), (90, 104, 27, 40)):
            eyes |= ((xs - x0 - ex) / rx) ** 2 + ((ys - y0 - ey) / ry) ** 2 < 1
        known |= eyes
    m = Image.fromarray((known * 255).astype(np.uint8))
    known = np.asarray(m.filter(ImageFilter.MinFilter(9))) > 0       # without the ink edge: the model has its own outline
    if face:
        head = np.asarray(m.filter(ImageFilter.MinFilter(25))) > 0
        known = np.where(ys < y0 + 235, head, known)
        dark, tooth = a.max(2) < 60, (a[..., 1] > 60) & (ys > y0 + 154)
        gone = (dark | tooth) & (ys > y0 + 154) & (ys < y0 + 292) & (abs(xs - x0 - 6) < 118)
        known &= np.asarray(Image.fromarray((gone * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))) == 0
    if face:
        known |= eyes
    # spread only the skin's own red (no ink lines, eyes or teeth), softly, from fine to coarse; then a little grain like the drawing's
    skin = known & (a[..., 0] > 110) & (a[..., 1] < 70)
    w, col = skin.astype(np.float32), out * skin[..., None]
    soft, have = np.zeros_like(out), np.zeros_like(w)
    for r in (4, 10, 24, 60, 150):
        bw = blur(w, r)
        bc = np.stack([blur(col[..., i], r) for i in range(3)], -1)
        t = np.clip(bw / .12, 0, 1) * (1 - have)
        soft += bc / np.maximum(bw, 1e-4)[..., None] * t[..., None]
        have += t
    soft += np.array(M.RED, np.float32) * (1 - have)[..., None]
    rng = np.random.default_rng(3)
    grain = blur(rng.normal(0, 1, w.shape).astype(np.float32), 3)
    soft *= (1 + .05 * grain / grain.std())[..., None]
    edge = np.clip(blur(known.astype(np.float32), 3) * 2 - 1, 0, 1) * known       # fades in, no hard step
    if face:
        edge = np.where(eyes, 1, edge)
    out = out * edge[..., None] + soft * (1 - edge)[..., None]
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def side_plain():                    # the head without its drawn eye and mouth: those come from the front view
    v = M.View(8)
    M.side(v, False, face=False)
    return v.done()


DRAW = {"front": M.front, "back": M.back, "side": side_plain}


def part(name):
    a, b = VIEWS[name]
    im = DRAW[name]().crop((M.CX + a - 12, 0, M.CX + b + 12, M.H))
    return fill(im, (12 - a, M.TOP) if name == "front" else None).crop((12, M.TOP + Y0, 12 + b - a, M.TOP + Y1))
