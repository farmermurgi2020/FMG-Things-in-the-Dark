"""Animated full-screen (16:9) version of the Workshop thumbnail: the YouTube intro and end card.
Uses the owner's files in content/ (git-ignored) and the cut-outs of tools/thumbnail.py.
  py tools/video/scene.py still <intro|intro2|end> <seconds> <out.png>
  py tools/video/scene.py render <intro|intro2|end>        writes <name>.mp4 (no sound) into content/Video/work, or into VIDEO_WORK if that is set
intro = Entity 001's, intro2 = Entity 002's (12.8 s, the Mimic comes last)."""
import os
import subprocess
import sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import thumbnail as T  # noqa: E402

ROOT = os.path.join(HERE, "..", "..")
WORK = os.path.join(ROOT, "content", "Video", os.environ.get("VIDEO_WORK", "work"))
FONTS = os.path.join(ROOT, "..", "FMG-ServerManagmentTool", "java", "res", "fonts")
W, H, OY, OX, FPS = 1536, 864, 44, 256, 60      # canvas; picture (x, y) sits at canvas (x + OX, y - OY)
EYES = (1172, 1199)
MX = 1228                                       # where the Mimic stands
STEP = 39.1                                     # distance between fence bars
INTRO, END, STATIC = 5.8, 20.0, 0.6             # seconds; STATIC = the noise burst at a join
SLAM, BLINK1, BLINK2, MARKS = 0.8, 2.3, 3.8, 4.8  # intro beats, on the hits of the music
# intro2: the title slams on the first big hit, the Mimic on the second one, 6.8 s later
INTRO2, ANGEL2, REACH2, DEATH2, DARK2, MIMIC2, NAME2 = 12.8, 2.3, 3.8, 5.3, 6.9, 7.6, 9.8
LENGTH = {"intro": INTRO, "intro2": INTRO2, "end": END}


def rgba(rgb, alpha):
    a = np.dstack([np.clip(rgb, 0, 255), np.clip(alpha, 0, 255)]).astype("uint8")
    return Image.fromarray(a)


def build():
    """All the layers, once."""
    bg = Image.open(os.path.join(T.IMG, "FMG_ThingsInTheDark_Logo_Background.jpeg")).convert("RGB")
    a = np.array(bg).astype(float)
    v = a.sum(axis=2) / 3
    L = {}
    # night sky: one colour per art-pixel row, from the clear columns between the bars
    cols = [x for x in list(range(48, 230)) + list(range(800, 976)) if 18 < (x - 56) % STEP < 34]
    rows = np.median(a[:, cols], axis=1)
    rows = np.array([rows[max(0, y - 14):y + 15].mean(axis=0) for y in range(1024)])
    sky = np.repeat(rows[OY:OY + H][:, None], W, axis=1)
    noise = np.random.default_rng(4).normal(0, 1.2, (H // 4, W // 4)).repeat(4, 0).repeat(4, 1)[..., None]
    sky += noise

    def patch(x0, x1, y0, y1, shift, fade_right):
        """Trees and moon from the picture, moved outwards by whole fence steps, melted into the sky."""
        w = np.ones(x1 - x0)
        ramp = np.linspace(0, 1, 40)
        if fade_right:
            w[-40:] = ramp[::-1]
        else:
            w[:40] = ramp
        X0 = round(x0 + OX + shift)
        c0, c1 = max(0, X0), min(W, X0 + x1 - x0)
        src = a[y0:y1, x0 + c0 - X0:x0 + c1 - X0]
        k = w[c0 - X0:c1 - X0][None, :, None]
        sky[y0 - OY:y1 - OY, c0:c1] = sky[y0 - OY:y1 - OY, c0:c1] * (1 - k) + src * k
    patch(46, 262, 46, 490, -8 * STEP, True)
    patch(772, 978, 46, 490, 8 * STEP, False)
    L["sky"] = Image.fromarray(np.clip(sky, 0, 255).astype("uint8")).convert("RGBA")

    # fence and ground, continued to both sides
    front = T.in_front(bg)
    fence = np.zeros((H, W, 4), "uint8")
    cell = np.dstack([a[486:816, 829:868], front[486:816, 829:868] * 255]).astype("uint8")   # bar at 836
    cell[64:, 21:, 3] = 0
    for y0, y1 in ((546, 563), (586, 603), (798, 812)):
        cell[y0 - 486:y1 - 486, :, 3] = 255
    k = -12
    while True:
        x = round(56 + OX + k * STEP) - 7
        k += 1
        if x >= W:
            break
        if x + 39 <= 0:
            continue
        c0, c1 = max(0, x), min(W, x + 39)
        part = cell[:, c0 - x:c1 - x]
        spot = fence[486 - OY:816 - OY, c0:c1]
        spot[part[..., 3] > 0] = part[part[..., 3] > 0]
    for y0, y1 in ((546, 563), (586, 603), (798, 812)):         # close the seams in the rails
        band = fence[y0 - OY:y1 - OY]
        for x in np.where(band[0, :, 3] == 0)[0]:
            band[:, x] = band[:, x - 1] if x else band[:, 1]
    ground = np.dstack([a[812:908], np.where(front[812:908], 255, 0)])
    xs = np.arange(W) - OX
    xs = np.where(xs < 62, 124 - xs, xs)
    xs = np.where(xs > 960, 1920 - xs, xs).clip(46, 977)
    g = ground[:, xs]
    fence[812 - OY:908 - OY] = g[:H - (812 - OY)]
    L["fence"] = Image.fromarray(fence)

    # badge and title, cut out
    r, b = a[..., 0], a[..., 2]
    yy, xx = np.mgrid[0:1024, 0:1024]
    badge = T.fill_holes(T.largest((r > b + 4) & (yy > 50) & (yy < 545) & (xx > 255) & (xx < 745)), 400000)
    letters = (yy > 545) & (yy < 795) & (xx > 225) & (xx < 800) & ((v > 125) & (r > b + 8) | (r > b + 40))
    title = letters | T.grow(letters, 9) & (v < 34) | T.grow(letters, 3)
    for name, m in (("badge", badge), ("title", title)):
        im = rgba(a, m * 255.0)
        box = Image.fromarray((m * 255).astype("uint8")).getbbox()
        L[name], L[name + "_at"] = im.crop(box), ((box[0] + box[2]) / 2 + OX, (box[1] + box[3]) / 2 - OY)

    # creatures
    L["death"] = T.silhouette(T.mask_death_angel(), 640, edge=(98, 118, 150))
    im = Image.new("RGBA", (1024, 1024))
    T.mimic(im, 430, 512, 900, mist=False)
    box = im.getbbox()
    L["mimic"], L["mimic_at"] = im.crop(box), ((box[0] + box[2]) / 2 - 512, (box[1] + box[3]) / 2 - 900)       # from between its feet
    y, x = np.mgrid[0:H, 0:W]
    far = np.clip(1 - np.hypot((x - MX) / 215, (y - 570) / 350), 0, 1) ** .7
    L["moonlit"] = rgba(np.ones((H, W, 3)) * (112, 140, 176), (np.round(far * 9) / 9 * 225)[::4, ::4].repeat(4, 0).repeat(4, 1)[:H, :W])
    for pose in ("calm", "pose_reach", "pose_lunge", "pose_grab", "pose_rising"):
        L[pose] = angel(pose)
    L["q8"], L["q6"] = T.question(8), T.question(6)

    # drifting mist, wraps around
    n = np.random.default_rng(9).random((H // 8, W // 8))
    f = np.fft.fft2(n)
    fy, fx = np.meshgrid(np.fft.fftfreq(n.shape[0]), np.fft.fftfreq(n.shape[1]), indexing="ij")
    n = np.fft.ifft2(f * np.exp(-((fy * 26) ** 2 + (fx * 60) ** 2) / 2)).real
    n = np.clip((n - n.mean()) / n.std() * 0.5 + 0.5, 0, 1)
    n = np.array(Image.fromarray((n * 255).astype("uint8")).resize((W, H), Image.BICUBIC)) / 255.0
    band = np.exp(-((np.arange(H) - 700) / 130.0) ** 2)[:, None]
    L["mist"] = n * band
    y, x = np.mgrid[0:H, 0:W]
    d = np.hypot((x - W / 2) / (W * 0.62), (y - H / 2) / (H * 0.68))
    L["vignette"] = rgba(np.zeros((H, W, 3)), np.clip((d - 0.62) * 420, 0, 215))
    return L


def angel(pose):
    im = Image.open(os.path.join(ROOT, "content", "sprites", f"{pose}_E.png")).convert("RGBA")
    im = im.crop(im.getbbox())
    im = im.resize((round(im.width * 2.6), round(im.height * 2.6)), Image.NEAREST)
    a = np.pad(np.array(im), ((4, 4), (4, 4), (0, 0)))
    solid = a[..., 3] > 100
    a[T.grow(solid, 3) & ~solid] = (8, 9, 14, 255)
    return Image.fromarray(a)


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name + ".ttf"), size)


def paste(base, im, cx, cy, scale=1.0, alpha=1.0):
    if alpha <= 0:
        return
    if scale != 1:
        im = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))), Image.BICUBIC)
    if alpha < 1:
        im = im.copy()
        im.putalpha(im.getchannel("A").point(lambda p: int(p * alpha)))
    x, y = round(cx - im.width / 2), round(cy - im.height / 2)
    x0, y0 = max(0, -x), max(0, -y)
    if x0 < im.width and y0 < im.height:
        base.alpha_composite(im.crop((x0, y0, im.width, im.height)), (max(0, x), max(0, y)))


def ease(t, t0, d):
    p = min(1, max(0, (t - t0) / d))
    return 1 - (1 - p) ** 3


def lids(t, at):
    """0 = eyes open, 1 = shut. A blink of 0.3 s, shut exactly at `at`."""
    d = abs(t - at)
    return max(0.0, 1 - max(0, d - 0.04) / 0.13)


OTHER_MODS = ("FMG-RNGesus", "FMG Vehicle Zoning", "FMG Soft Reset Tool",       # folders in Zomboid/Workshop
              "FMG Server Management Tool", "FMG Server Management - Discord", "FMG PZ2Blender Area Export")


def text_block():
    im = Image.new("RGBA", (700, 420))
    d = ImageDraw.Draw(im)

    def line(y, s, f, fill, spacing=0):
        d.text((350, y), s, font=f, fill=fill, anchor="mm", stroke_width=5, stroke_fill=(6, 7, 12, 255))
    line(44, "THANK YOU FOR WATCHING", font("Anton-Regular", 62), (238, 232, 214, 255))
    d.rectangle([170, 92, 530, 95], fill=(170, 26, 30, 255))
    y = 130
    for head in ("GET THE MOD", "JOIN THE DISCORD", "SEE MY OTHER MODS", "SUPPORT ME"):
        line(y, head, font("Oswald-Bold", 32), (236, 240, 246, 255))
        y += 44
    line(y + 12, "Check the links in the description below", font("Inter-Bold", 30), (226, 58, 60, 255))
    return im


def name_line():
    im = Image.new("RGBA", (900, 90))
    ImageDraw.Draw(im).text((450, 45), "ENTITY 002: THE MIMIC", font=font("Anton-Regular", 60), fill=(226, 58, 60, 255), anchor="mm",
                            stroke_width=6, stroke_fill=(6, 7, 12, 255))
    return im


def mod_cards():
    """The other mods' Workshop pictures, framed."""
    out = []
    for m in OTHER_MODS:
        im = Image.open(os.path.join(os.path.expanduser("~"), "Zomboid", "Workshop", m, "preview.png")).convert("RGBA")
        card = Image.new("RGBA", (158, 158), (6, 7, 12, 255))
        card.paste(im.resize((152, 152), Image.LANCZOS), (3, 3))
        out.append(card)
    return out


def more_mods(base, L, t):
    """Top right: the other mods, popping in one after the other."""
    a = ease(t, 1.4, 0.5)
    if a <= 0:
        return
    im = Image.new("RGBA", (548, 400))
    d = ImageDraw.Draw(im)
    d.text((274, 20), "MORE FMG MODS", font=font("Anton-Regular", 32), fill=(238, 232, 214, 255), anchor="mm",
           stroke_width=4, stroke_fill=(6, 7, 12, 255))
    paste(base, im, 1262, 220, 1, a)
    for i, card in enumerate(L["mods"]):
        p = ease(t, 1.7 + 0.18 * i, 0.35)
        paste(base, card, 1262 + (i % 3 - 1) * 164, 142 + i // 3 * 164, 0.7 + 0.3 * p, p)


def frame(L, name, t):
    base = L["sky"].copy()
    end = name == "end"
    # who is there: every blink changes something
    if end:
        blinks = [4.0, 8.0, 12.0, 16.0]
        pose = ["pose_lunge", "pose_grab", "pose_reach", "pose_rising", "pose_lunge"][sum(t >= b for b in blinks)]
        death, mimic, marks = 1, 1, 9
    elif name == "intro2":
        blinks = [ANGEL2, REACH2, DEATH2, NAME2]
        pose = [None, "calm", "pose_reach", "pose_lunge", "pose_grab"][sum(t >= b for b in blinks)]
        death, mimic, marks = t >= DEATH2, t >= MIMIC2, t - DEATH2 - 0.5
    else:
        blinks = [BLINK1, BLINK2]
        pose = ["calm", "pose_reach", "pose_lunge"][sum(t >= b for b in blinks)]
        death, mimic, marks = t >= BLINK1, t >= BLINK2, t - MARKS
    sway = np.sin(t * 1.3)
    dx, dy = (440, 536 + 2 * sway)
    if death:
        paste(base, L["death"], dx, dy)
    if mimic:
        base.alpha_composite(L["moonlit"])
    base.alpha_composite(L["fence"])
    m = np.roll(L["mist"], int(t * 26), axis=1) * 0.62 + np.roll(L["mist"], -int(t * 15) + 500, axis=1) * 0.4
    fog = np.empty((H, W, 4), "uint8")
    fog[..., :3] = (112, 132, 160)
    fog[..., 3] = np.clip(m * 150, 0, 255)
    base.alpha_composite(Image.fromarray(fog))

    d = ImageDraw.Draw(base)
    d.rectangle([0, H - 6, W, H], fill=(9, 10, 17, 255))
    step = {"calm": 0, "pose_reach": 14, "pose_lunge": 30}.get(pose, 30)
    if mimic:
        x, y = L["mimic_at"]
        p = min(1, (t - MIMIC2) / 0.18) if name == "intro2" else 1          # it leaps out of the picture's depth
        s = 1 + 0.35 * (1 - p)
        paste(base, L["mimic"], MX + x * s, 850 + y * s, s)
    if pose:
        im = L[pose]
        paste(base, im, 190 + step, 848 - im.height / 2)
    if marks > 0:
        pop = 1 + 0.7 * max(0, 1 - marks / 0.18)
        a = min(1, marks / 0.08)
        paste(base, L["q8"], dx - 262, dy - 178, pop, a)

    # badge and title
    if end:
        go = ease(t, 0.2, 0.9)
        s = 1 - 0.44 * go
        bx, by = L["badge_at"]
        paste(base, L["badge"], 768, by + (154 - by) * go, s)
        tx, ty = L["title_at"]
        paste(base, L["title"], 768, ty + (356 - ty) * go, s)
        paste(base, L["text"], 768, 646 + 26 * (1 - ease(t, 0.8, 0.7)), 1, ease(t, 0.8, 0.7))
        arrow = Image.new("RGBA", (60, 44))
        ImageDraw.Draw(arrow).polygon([(4, 4), (56, 4), (30, 40)], fill=(226, 58, 60, 255), outline=(6, 7, 12, 255), width=4)
        paste(base, arrow, 768, 808 + 6 * np.sin(t * 5), 1, ease(t, 1.6, 0.5))
    else:
        bx, by = L["badge_at"]
        paste(base, L["badge"], bx, by - 60 * (1 - ease(t, 0.15, 0.6)), 1, ease(t, 0.15, 0.5))
        tx, ty = L["title_at"]
        if t >= SLAM - 0.16:
            p = min(1, (t - SLAM + 0.16) / 0.16)
            paste(base, L["title"], tx, ty, 1 + 1.3 * (1 - p) ** 2, p)
        if name == "intro2" and t >= NAME2 - 0.14:
            p = min(1, (t - NAME2 + 0.14) / 0.14)
            paste(base, L["name"], 768, 806, 1 + 0.8 * (1 - p) ** 2, p)
    base.alpha_composite(L["vignette"])
    if end:
        more_mods(base, L, t)

    # the lights go out, two eyes open, then it is there
    if name == "intro2" and DARK2 <= t < MIMIC2:
        base = Image.new("RGBA", (W, H), (3, 3, 6, 255))
        if t > DARK2 + 0.25:
            d = ImageDraw.Draw(base)
            k = min(1, (t - DARK2 - 0.25) / 0.12)
            for ex in EYES:
                d.ellipse([ex - 7, 450 - 7 * k, ex + 7, 450 + 7 * k], fill=(255, 250, 232, 255))

    # blink, slow push-in, shake on the slam
    shut = max(lids(t, b) for b in blinks)
    if shut > 0:
        h = int(H / 2 * shut * 1.02)
        d = ImageDraw.Draw(base)
        d.rectangle([0, 0, W, h], fill=(0, 0, 0, 255))
        d.rectangle([0, H - h, W, H], fill=(0, 0, 0, 255))
    z = 1.0 + (0.0012 * t if end else 0.005 * t)
    sx = sy = 0
    hits = [] if end else [SLAM] + ([MIMIC2, NAME2] if name == "intro2" else [])
    hit = next((h for h in hits if h <= t < h + 0.35), None)
    if hit is not None:
        k = (22 if hit == MIMIC2 else 9) * (1 - (t - hit) / 0.35)
        sx, sy, z = k * np.sin(t * 95), k * np.cos(t * 121), z + 0.015
    cw, ch = W / z, H / z
    x0 = min(max(0, (W - cw) / 2 + sx), W - cw)
    y0 = min(max(0, (H - ch) / 2 + sy), H - ch)
    out = np.array(base.convert("RGB").resize((1920, 1080), Image.BICUBIC, box=(x0, y0, x0 + cw, y0 + ch))).astype(float)

    # light: fade in, flash on the slam, static at the join, fade out
    dur = LENGTH[name]
    if not end:
        out *= ease(t, 0, 0.5)
        if hit is not None and t < hit + 0.2:
            out += (150 if hit == MIMIC2 else 90) * (1 - (t - hit) / 0.2)
        noise_amount = max(0, (t - (dur - STATIC)) / STATIC)
    else:
        noise_amount = max(0, 1 - t / STATIC)
        out *= min(1, max(0, (dur - 0.1 - t) / 1.4))
    if noise_amount > 0:
        out = static(out, noise_amount, int(t * 30))
    return np.clip(out, 0, 255).astype("uint8")


def static(out, amount, seed):
    """The grab screen's look: torn lines, then snow."""
    rng = np.random.default_rng(seed)
    for _ in range(int(6 + 26 * amount)):
        y, h = rng.integers(0, 1060), rng.integers(4, 60)
        out[y:y + h] = np.roll(out[y:y + h], int(rng.normal(0, 260 * amount)), axis=1)
    snow = rng.integers(0, 230, (270, 480)).repeat(4, 0).repeat(4, 1)[..., None].astype(float)
    lines = (np.arange(1080) % 6 < 3)[:, None, None] * 0.25 + 0.75
    k = min(1, amount ** 1.5 * 1.15)
    return out * (1 - k) + snow * lines * k


LAYERS = None


def start():
    global LAYERS
    LAYERS = build()
    LAYERS["text"] = text_block()
    LAYERS["name"] = name_line()
    LAYERS["mods"] = mod_cards()


def job(x):
    return frame(LAYERS, *x).tobytes()


def main():
    mode, name = sys.argv[1:3]
    if mode == "still":
        start()
        for t in sys.argv[3].split(","):
            Image.fromarray(frame(LAYERS, name, float(t))).save(sys.argv[4].replace("%", t))
        return
    fps = 30 if name == "end" else FPS          # the end card moves slowly; written out as 60 either way
    n = round(LENGTH[name] * fps)
    out = os.path.join(WORK, name + ".mp4")
    ff = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1920x1080", "-r", str(fps),
                           "-i", "-", "-c:v", "h264_nvenc", "-preset", "p5", "-cq", "14", "-vf",
                           "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p", "-colorspace", "bt709",
                           "-color_primaries", "bt709", "-color_trc", "bt709", "-r", str(FPS), out], stdin=subprocess.PIPE)
    with Pool(max(4, os.cpu_count() - 4), start) as pool:
        for i, f in enumerate(pool.imap(job, [(name, i / fps) for i in range(n)], chunksize=4)):
            ff.stdin.write(f)
            if i % 120 == 0:
                print(f"{name}: frame {i} of {n}", flush=True)
    ff.stdin.close()
    if ff.wait():
        sys.exit("ffmpeg failed")
    print("written", out)


if __name__ == "__main__":
    main()
