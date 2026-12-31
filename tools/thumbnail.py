"""Workshop thumbnail: the lunging Angel sprite, the Mimic and the silhouette of what comes next on the owner's background.
Everything comes from files in content/ (git-ignored). Run: py tools/thumbnail.py
Writes content/Image/out/thumbnail_1024.png and _512.png; poster.png and workshop/preview.png are copied from those by hand once approved."""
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


def mimic(bg, height, cx, foot, px=2, mist=True):
    """The game's own Mimic in the pose of the owner's drawing, with its black flames and the pool under it. height is the body's alone.
    mist=False: only the Mimic, for an empty picture (the video's title card).
    Pictures: OWN=tools/sim/lean.js POSES='{"Run":1}' SHOT="180,8,900,0.6,N" tools/sim/shade.sh, N 0 body, 1 flames, 2 pool."""
    body, flames, pool = (Image.open(os.path.join(IMG, f"mimic_lean_{n}.png")).convert("RGBA") for n in ("body", "flames", "pool"))
    x0, y0, x1, y1 = body.getchannel("A").point(lambda v: 255 * (v > 200)).getbbox()
    k = height / px / (y1 - y0)

    def small(im):
        a = np.asarray(im).astype(float)
        a[..., :3] *= a[..., 3:] / 255                  # shrink without the empty dots' colour
        out = np.dstack([np.asarray(Image.fromarray(a[..., c].astype("float32")).resize((round(im.width * k), round(im.height * k)), Image.BOX)) for c in range(4)])
        out[..., :3] /= np.maximum(out[..., 3:], 1) / 255
        return out

    def lay(a, dx=0, dy=0):
        im = Image.fromarray(np.clip(a, 0, 255).astype("uint8"))
        im = im.resize((im.width * px, im.height * px), Image.NEAREST)
        full = Image.new("RGBA", bg.size)
        full.paste(im, (round(cx - (x0 + x1) / 2 * k * px + dx), round(foot - y1 * k * px + dy)))
        f = np.asarray(full).copy()
        f[:, :46] = f[:, 978:] = 0                       # nothing over the frame
        bg.alpha_composite(Image.fromarray(f))

    if mist:
        # mist lit by the moon behind it: black flames need something to be black against
        yy, xx = np.mgrid[0:256, 0:256] * 4
        far = np.hypot((xx - cx) / 200, (yy - (foot - height * .66)) / 330)
        glow = np.zeros((256, 256, 4))
        glow[..., :3] = (112, 140, 176)
        glow[..., 3] = np.round(np.clip(1 - far, 0, 1) ** .7 * 9) / 9 * 225
        glow[:, :12] = glow[:, 244:] = 0
        keep = bg.copy()
        bg.alpha_composite(Image.fromarray(glow.astype("uint8")).resize((1024, 1024), Image.NEAREST))
        # the mist is behind the fence
        keep.putalpha(Image.fromarray((in_front(keep) * 255).astype("uint8")))
        bg.alpha_composite(keep)
    p = small(pool)
    h, w = p.shape[:2]
    p = np.asarray(Image.fromarray(np.clip(p, 0, 255).astype("uint8")).resize((round(w * .52), h), Image.BOX)).astype(float)   # narrower, or it runs out of the picture
    lay(p, dx=(w - p.shape[1]) * px / 2)
    f = small(flames)
    f[..., 3] = np.round(np.clip(f[..., 3] * 1.25, 0, 255) / 51) * 51      # few steps, like the rest of the picture
    f[..., :3] = (4, 4, 8)
    # the same flames once more, larger, behind: at this size the game's own would be a thin line
    n = Image.fromarray(np.clip(f, 0, 255).astype("uint8"))
    for wide, tall in ((1.22, 1.13), (1.1, 1.06)):
        g = np.asarray(n.resize((round(n.width * wide), round(n.height * tall)), Image.NEAREST)).astype(float)
        lay(g, dx=-(x0 + x1) / 2 * k * px * (wide - 1), dy=-y1 * k * px * (tall - 1))
    lay(f)
    b = small(body)
    rgb, on = b[..., :3], b[..., 3] > 120
    pale = np.clip((rgb.min(2) - 50) / 50, 0, 1)[..., None]                # eyes and teeth
    lit = 255 * (np.clip(rgb * np.array([1.6, 1.15, 1.15]) / 255, 0, 1) ** np.array([.78, .95, .95]))
    b[..., :3] = lit * (1 - pale) + np.clip(rgb * 1.5 + 50, 0, 255) * pale
    # eyes: too small to survive the shrinking, so both are set by hand where the model has them, white in a black hollow
    big = np.asarray(body.crop((x0, y0, x1, y0 + (y1 - y0) // 6)))
    lab, size = label((big[..., :3].min(2) > 200) & (big[..., 3] > 200))
    blobs = []
    for n in range(1, len(size)):
        ys, xs = np.where(lab == n)
        if len(ys) > 40 and .6 < (np.ptp(xs) + 1) / (np.ptp(ys) + 1) < 1.7:
            blobs.append((len(ys) / ((np.ptp(xs) + 1) * (np.ptp(ys) + 1)), len(ys), xs.mean(), ys.mean()))
    eyes = sorted((e for e in blobs if e[0] > .6), key=lambda e: -e[1])[:2]
    print("eyes", [(round(e[2]), round(e[3]), e[1]) for e in eyes])
    for _, _, ex, ey in eyes:
        u, v = int((x0 + ex) * k), int((y0 + ey) * k)
        b[v - 2:v + 4, u - 1:u + 3, :3] = b[v - 1:v + 3, u - 2:u + 4, :3] = (6, 2, 4)
        b[v:v + 2, u:u + 2, :3] = (255, 250, 232)
    near = grow(on, 1)
    b[..., 3] = near * 255
    b[near & ~on] = (10, 3, 6, 255)
    lay(b)


def silhouette(mask, height, flip=False, edge=(128, 152, 186)):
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
    a[rim] = edge + (255,)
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


def grow(m, n):
    return np.array(Image.fromarray((m * 255).astype("uint8")).filter(ImageFilter.MaxFilter(2 * n + 1))) > 0


def in_front(bg):
    """Everything on the background that stands in front of something behind the fence: bars, grass, badge, title."""
    a = np.array(bg.convert("RGB")).astype(int)
    r, g, b, v = a[..., 0], a[..., 1], a[..., 2], a.sum(axis=2) // 3
    yy, xx = np.mgrid[0:1024, 0:1024]
    m = np.zeros(v.shape, bool)
    # bars: their dark left edges in a clear strip under the title
    strip = np.median(v[815:834], axis=0)
    ref = np.array([np.percentile(strip[max(46, x - 30):max(76, min(978, x + 30))], 70) for x in range(978)])
    dark = [x for x in range(50, 976) if strip[x] < 0.68 * ref[x]]
    lefts = [x for i, x in enumerate(dark) if i == 0 or x - dark[i - 1] > 10]
    print(len(lefts), "bars at", lefts)
    # spear tips: one shape for all, what most of the tips clear of badge and trees differ from the sky by
    tips = []
    for x in lefts:
        m[548:850, x:x + 14] = True
        if 700 < x < 940:
            sky = np.median(v[486:548, x - 14:x - 8], axis=1)[:, None]
            tips.append(abs(v[486:548, x - 7:x + 21] - sky) > 7)
    tip = fill_holes(largest(np.mean(tips, axis=0) >= 0.5), 60)
    for x in lefts:
        if x < 950:
            m[486:548, x - 7:x + 21] |= tip
    for y0, y1 in ((546, 563), (586, 603), (798, 812)):
        m[y0:y1, 44:980] = True
    m |= (yy > 815) & (g > b + 4)
    m |= yy > 846
    # badge: its brown outline against the blue night, with everything inside it
    badge = largest((r > b + 4) & (yy > 50) & (yy < 545) & (xx > 255) & (xx < 745))
    m |= fill_holes(badge, 400000)
    return m | title_of(bg)


def title_of(bg):
    """The title: pale and red letters plus their black outline."""
    a = np.array(bg.convert("RGB")).astype(int)
    r, b, v = a[..., 0], a[..., 2], a.sum(axis=2) // 3
    yy, xx = np.mgrid[0:1024, 0:1024]
    title = (yy > 545) & (yy < 795) & (xx > 225) & (xx < 800) & ((v > 125) & (r > b + 8) | (r > b + 40))
    return title | grow(title, 9) & (v < 34) | grow(title, 3)


def main():
    bg = Image.open(os.path.join(IMG, "FMG_ThingsInTheDark_Logo_Background.jpeg")).convert("RGBA")
    title = bg.copy()
    title.putalpha(Image.fromarray((title_of(bg) * 255).astype("uint8")))
    death = mask_death_angel()
    Image.fromarray((death * 255).astype("uint8")).save(os.path.join(OUT, "mask_death.png"))
    # the Death Angel is the biggest: behind the fence, its head over the bars on the left
    front = bg.copy()
    front.putalpha(Image.fromarray((in_front(bg) * 255).astype("uint8")))
    s = silhouette(death, 600, edge=(98, 118, 150))
    put(bg, s, 454, 852)
    bg.alpha_composite(front)
    put(bg, question(8), 160, 398)
    # no question mark since 0.6.0; as tall as the fence, leaning on its rail (owner, 2026-12-31)
    words = bg.crop((740, 905, 980, 955))
    mimic(bg, 410, 880, 900)
    white = np.asarray(words.convert("L")) > 90
    bg.paste(words, (740, 905), Image.fromarray((white * 255).astype("uint8")))      # "A FMG MOD" stays on top of the pool
    bg.alpha_composite(title)
    s = angel(2.5)
    shadow(bg, 160, 908, 190)
    put(bg, s, 172, 916)
    bg = bg.convert("RGB")
    bg.save(os.path.join(OUT, "thumbnail_1024.png"))
    bg.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "thumbnail_512.png"))


if __name__ == "__main__":
    main()
