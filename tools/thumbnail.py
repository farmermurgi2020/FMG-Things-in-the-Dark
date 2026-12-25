"""Workshop thumbnail: the lunging Angel sprite and two silhouettes on the owner's background.
Everything comes from files in content/ (git-ignored). Run: py tools/thumbnail.py
Writes content/Image/out/thumbnail_1024.png and _512.png."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
IMG = os.path.join(ROOT, "content", "Image")
OUT = os.path.join(IMG, "out")
os.makedirs(OUT, exist_ok=True)
PX = 4                      # one art pixel of the background


def label(mask):
    """Number the connected parts of a mask, row runs joined with the row above. Returns labels (0 = off) and sizes."""
    parent, out, prev = [0], np.zeros(mask.shape, int), []

    def root(i):
        while parent[i] != i:
            i = parent[i]
        return i
    for y in range(mask.shape[0]):
        d = np.diff(np.concatenate(([0], mask[y].astype(int), [0])))
        runs = []
        for x0, x1 in zip(np.where(d == 1)[0], np.where(d == -1)[0]):
            mine = 0
            for px0, px1, pl in prev:
                if px0 < x1 and px1 > x0:
                    r = root(pl)
                    if mine and r != mine:
                        parent[max(r, mine)] = min(r, mine)
                    mine = min(r, mine) if mine else r
            if not mine:
                mine = len(parent)
                parent.append(mine)
            out[y, x0:x1] = mine
            runs.append((x0, x1, mine))
        prev = runs
    out = np.array([root(i) for i in range(len(parent))])[out]
    return out, np.bincount(out.ravel())


def largest(mask):
    """Biggest connected part of a mask."""
    lab, size = label(mask)
    size[0] = 0
    return lab == size.argmax()


def fill_holes(mask, limit):
    """Fill holes smaller than limit (eyes, light patches), not the gaps between limbs."""
    lab, size = label(np.pad(~mask, 1, constant_values=True))
    small = size < limit
    small[0] = False
    return mask | small[lab][1:-1, 1:-1]


def mask_death_angel():
    im = Image.open(os.path.join(IMG, "Death Angels.jpg")).convert("L").resize((960, 540), Image.LANCZOS)
    v = np.array(im.filter(ImageFilter.MedianFilter(3))).astype(int)
    m = abs(v - int(np.median(v[:40]))) > 13
    # the drawn floor: keep only the dark hands and feet there
    m[484:] &= v[484:] < 112
    m = np.array(Image.fromarray((m * 255).astype("uint8")).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))) > 0
    m[:, 846:] = False
    m[488:, 402:650] = False        # the drawn floor line between the feet
    return fill_holes(largest(m), 900)


def mask_mimic():
    im = Image.open(os.path.join(IMG, "Mimic.png")).convert("RGB").resize((894, 1200), Image.LANCZOS)
    a = np.array(im.filter(ImageFilter.MedianFilter(3))).astype(int)
    m = (a[..., 0] - a[..., 1] > 35) | (a.max(axis=2) < 70)
    m = np.array(Image.fromarray((m * 255).astype("uint8")).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))) > 0
    return fill_holes(largest(m), 2200)


def silhouette(mask, height, flip=False):
    """Dark cut-out in the background's pixel size with a pale moonlit rim. height in screen pixels."""
    ys, xs = np.where(mask)
    m = Image.fromarray((mask[ys.min():ys.max() + 1, xs.min():xs.max() + 1] * 255).astype("uint8"))
    h = height // PX
    w = round(m.width * h / m.height)
    g = np.pad(np.array(m.resize((w, h), Image.BOX)) > 95, 2)
    if flip:
        g = g[:, ::-1]
    near = np.zeros_like(g)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        near |= np.roll(g, (dy, dx), (0, 1))
    rim = near & ~g
    a = np.zeros(g.shape + (4,), "uint8")
    a[g] = (6, 7, 12, 255)
    top = g & ~np.roll(g, 1, 0)
    a[top] = (30, 38, 56, 255)
    a[rim] = (128, 152, 186, 255)
    return Image.fromarray(a).resize((g.shape[1] * PX, g.shape[0] * PX), Image.NEAREST)


Q = ["01110", "11011", "00011", "00110", "01100", "01100", "00000", "01100", "01100"]


def question(px):
    q = np.pad(np.array([[c == "1" for c in r] for r in Q]), 1)
    edge = np.zeros_like(q)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            edge |= np.roll(q, (dy, dx), (0, 1))
    a = np.zeros(q.shape + (4,), "uint8")
    a[edge] = (255, 255, 255, 255)
    a[q] = (214, 22, 28, 255)
    return Image.fromarray(a).resize((q.shape[1] * px, q.shape[0] * px), Image.NEAREST)


def put(base, im, cx, foot):
    base.alpha_composite(im, (round(cx - im.width / 2), round(foot - im.height)))


def shadow(base, cx, foot, w):
    s = Image.new("RGBA", (256, 256))
    ImageDraw.Draw(s).ellipse([(cx - w / 2) / PX, foot / PX - 3, (cx + w / 2) / PX, foot / PX + 3], fill=(0, 0, 0, 150))
    base.alpha_composite(s.resize((1024, 1024), Image.NEAREST))


def angel(scale, pose="E"):
    im = Image.open(os.path.join(ROOT, "content", "sprites", f"pose_lunge_{pose}.png")).convert("RGBA")
    im = im.crop(im.getbbox())
    im = im.resize((round(im.width * scale), round(im.height * scale)), Image.NEAREST)
    a = np.pad(np.array(im), ((4, 4), (4, 4), (0, 0)))
    solid = a[..., 3] > 100
    edge = np.zeros_like(solid)
    for dy in range(-3, 4):
        for dx in range(-3, 4):
            edge |= np.roll(solid, (dy, dx), (0, 1))
    a[..., :3] = np.clip(a[..., :3] * 1.08, 0, 255)
    a[edge & ~solid] = (8, 9, 14, 255)
    return Image.fromarray(a)


def main():
    bg = Image.open(os.path.join(IMG, "FMG_ThingsInTheDark_Logo_Background.jpeg")).convert("RGBA")
    mimic, death = mask_mimic(), mask_death_angel()
    for name, m in (("mimic", mimic), ("death", death)):
        Image.fromarray((m * 255).astype("uint8")).save(os.path.join(OUT, f"mask_{name}.png"))
    s = silhouette(mimic, 420)
    shadow(bg, 878, 896, 150)
    put(bg, s, 878, 900)
    put(bg, question(6), 868, 592)
    s = silhouette(death, 168)
    shadow(bg, 560, 944, 210)
    put(bg, s, 560, 950)
    put(bg, question(5), 560, 866)
    s = angel(2.5)
    shadow(bg, 160, 908, 190)
    put(bg, s, 172, 916)
    bg = bg.convert("RGB")
    bg.save(os.path.join(OUT, "thumbnail_1024.png"))
    bg.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "thumbnail_512.png"))


main()
