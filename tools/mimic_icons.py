# Icon drafts for the Mimic's effects (RM-25, RM-29), in the game's own moodle style: round face or sign with a thick darker outline, on
# vanilla's round tinted background. Writes content/sprites/mimic_icon_<name>.png (as in the game, at several sizes) and icon_<name>.png.
import os, sys, math
from PIL import Image, ImageDraw, ImageFilter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../content/sprites"); M = sys.argv[1]      # <game>/media/ui/Moodles
K = 8; S = 126 * K
def canvas(): im = Image.new("RGBA", (S, S)); return im, ImageDraw.Draw(im)
def P(*p): return [(x * K, y * K) for x, y in p]
def E(d, cx, cy, rx, ry, fill=None, line=None, w=3): d.ellipse([(cx - rx) * K, (cy - ry) * K, (cx + rx) * K, (cy + ry) * K], fill=fill, outline=line, width=int(w * K))
def poly(d, pts, fill, line=None, w=3):
    d.polygon(P(*pts), fill=fill)
    if line: d.line(P(*pts, pts[0], pts[1]), fill=line, width=int(w * K), joint="curve")
def L(d, pts, c, w): d.line(P(*pts), fill=c, width=int(w * K), joint="curve"); [E(d, x, y, w / 2, w / 2, c) for x, y in (pts[0], pts[-1])]
def head(d, c, dark, light, cx=63, cy=63, r=42):          # vanilla's round head: outline, colour, lighter top
    E(d, cx, cy, r + 3, r + 3, dark); E(d, cx, cy, r, r, c)
    d.chord([(cx - r + 4) * K, (cy - r + 3) * K, (cx + r - 4) * K, (cy + r - 16) * K], 190, 350, fill=light)
def teeth(d, y0, y1, x0, x1, n, c):
    w = (x1 - x0) / n
    for i in range(n):
        u = (i + .5) / n * 2 - 1; bow = (1 - u * u) * 5
        d.polygon(P((x0 + i * w, y0 + bow), (x0 + (i + 1) * w, y0 + bow), (x0 + (i + .5) * w, y0 + bow + 8)), fill=c)
        d.polygon(P((x0 + i * w, y1 + bow), (x0 + (i + 1) * w, y1 + bow), (x0 + (i + .5) * w, y1 + bow - 8)), fill=c)
def grin(d, cx, y, w, h, c="#f2ead2"):
    d.chord([(cx - w) * K, (y - h) * K, (cx + w) * K, (y + h) * K], 0, 180, fill="#0b0505")
    n = 9
    for i in range(n):
        x0, x1 = cx - w * .92 + i * w * 1.84 / n, cx - w * .92 + (i + 1) * w * 1.84 / n; xm = (x0 + x1) / 2
        d.polygon(P((x0, y), (x1, y), (xm, y + 7)), fill=c)
        f = lambda x: y + h * math.sqrt(max(0, 1 - ((x - cx) / w) ** 2)) - 1
        d.polygon(P((x0, f(x0)), (x1, f(x1)), (xm, f(xm) - 8)), fill=c)
RED, DRED, LRED = "#b3261a", "#4a0a06", "#cf4334"
SKIN, DSKIN, LSKIN = "#e6cf74", "#7d6420", "#f4e7a4"
def split(d, im):                                         # M.A.D. A: half your face, half its face
    a, da = canvas(); head(da, SKIN, DSKIN, LSKIN); E(da, 48, 56, 10, 12, "#fff", "#2a2008", 2); E(da, 48, 58, 3, 3, "#111"); L(da, [(37, 38), (55, 42)], "#6b5216", 3.5)
    L(da, [(38, 86), (44, 82), (50, 86), (56, 82), (63, 86)], "#2a2008", 4)
    b, db = canvas(); head(db, RED, DRED, LRED); E(db, 81, 54, 13, 16, "#fff", "#1c0403", 2); E(db, 82, 54, 6, 8, "#111"); grin(db, 63, 74, 34, 22)
    mask = Image.new("L", (S, S)); ImageDraw.Draw(mask).polygon(P((66, 0), (58, 26), (68, 44), (57, 62), (68, 80), (58, 100), (64, 126), (126, 126), (126, 0)), fill=255)
    a.paste(b, (0, 0), mask); im.alpha_composite(a); d = ImageDraw.Draw(im)
    L(d, [(65, 18), (58, 28), (68, 45), (57, 62), (68, 80), (58, 99), (62, 107)], "#120404", 3.5)
def spiral(d, im):                                        # M.A.D. B: a face with one spiral eye, its smile, cracks
    head(d, SKIN, DSKIN, LSKIN); E(d, 47, 53, 14, 14, "#fff", "#2a2008", 2); E(d, 80, 52, 12, 14, "#fff", "#2a2008", 2); E(d, 80, 52, 3.5, 4, "#a01010")
    pts = [(47 + (1 + a * .62) * math.cos(a), 53 + (1 + a * .62) * math.sin(a)) for a in [i * .25 for i in range(68)]]; L(d, pts, "#a01010", 2.6)
    grin(d, 63, 76, 31, 18); L(d, [(66, 21), (71, 31), (64, 36), (69, 43)], "#7d3a14", 3)
def eyeonly(d, im):                                       # M.A.D. C: only its eyes and smile, in the dark
    head(d, "#121216", "#000000", "#1d1d24"); E(d, 46, 52, 7, 9, "#f4f8ff"); E(d, 81, 52, 7, 9, "#f4f8ff"); grin(d, 63, 72, 32, 24, "#eef2f6")
def fist(d, im):                                          # Fought off Death A: skull broken by an arrow up
    bone, dark = "#e9e4d2", "#4d4838"
    E(d, 63, 52, 34, 32, dark); poly(d, [(43, 70), (83, 70), (80, 96), (46, 96)], dark, dark, 6); E(d, 63, 52, 31, 29, bone); poly(d, [(46, 70), (80, 70), (78, 94), (48, 94)], bone)
    E(d, 51, 56, 8.5, 9.5, "#1c1912"); E(d, 75, 56, 8.5, 9.5, "#1c1912"); poly(d, [(63, 66), (58, 75), (68, 75)], "#1c1912")
    for x in (55, 63, 71): L(d, [(x, 83), (x, 94)], dark, 2.5)
    L(d, [(60, 21), (66, 31), (58, 38), (64, 47)], dark, 3)
    a = [(90, 44), (110, 68), (99, 68), (99, 104), (81, 104), (81, 68), (70, 68)]; poly(d, a, "#3fae4b", "#124d1a", 4); poly(d, [(90, 51), (101, 64), (94, 64), (94, 74), (86, 74), (86, 64), (79, 64)], "#7ddc80")
def x2(d, im):                                            # Fought off Death B: a boot in its face
    head(d, RED, DRED, LRED, 63, 70, 34); E(d, 50, 66, 9, 11, "#fff", "#1c0403", 2)
    for a in (-1, 1): L(d, [(44, 60 if a < 0 else 72), (56, 72 if a < 0 else 60)], "#1c0403", 3.5)
    L(d, [(44, 92), (52, 86), (60, 91), (68, 86), (76, 92)], "#1c0403", 4)
    boot = [(74, 14), (104, 14), (105, 44), (100, 62), (70, 70), (56, 66), (58, 56), (74, 46)]; poly(d, boot, "#6b4a2a", "#26170a", 4); poly(d, [(100, 62), (70, 72), (55, 68), (56, 62), (70, 65), (101, 55)], "#2f2117")
    for y in (24, 32, 40): L(d, [(76, y), (86, y + 2)], "#d8c9a4", 2.5)
def heart(d, im):                                         # Fought off Death C: a green heart with a scar, beating
    g, dk = "#4fbf5a", "#12491b"
    def h(s, c):
        t = [i / 60 * 2 * math.pi for i in range(61)]; d.polygon(P(*[(63 + s * 16 * math.sin(a) ** 3, 60 - s * (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a))) for a in t]), fill=c)
    h(2.75, dk); h(2.45, g); E(d, 45, 46, 8, 6, "#a6ecab")
    L(d, [(26, 64), (44, 64), (52, 46), (64, 84), (74, 58), (80, 64), (100, 64)], dk, 7); L(d, [(26, 64), (44, 64), (52, 46), (64, 84), (74, 58), (80, 64), (100, 64)], "#ffffff", 3.4)
def mirror(crack, inside):
    def f(d, im):
        E(d, 63, 54, 30, 38, "#3a2a12"); E(d, 63, 54, 27, 35, "#b98b3a"); E(d, 63, 54, 21, 29, "#9fc4cf"); poly(d, [(58, 90), (68, 90), (71, 112), (55, 112)], "#b98b3a", "#3a2a12", 3)
        inside(d)
        for c in crack: L(d, c, "#22343a", 2.4)
    return f
def itsface(d): E(d, 63, 56, 16, 20, DRED); E(d, 63, 56, 14, 18, RED); E(d, 57, 50, 5, 6, "#fff"); E(d, 57, 50, 2, 3, "#111"); E(d, 69, 50, 5, 6, "#fff"); E(d, 69, 50, 2, 3, "#111"); grin(d, 63, 60, 12, 10)
def dark(d): E(d, 63, 54, 21, 29, "#0d0d12"); E(d, 56, 48, 3, 4, "#f4f8ff"); E(d, 70, 48, 3, 4, "#f4f8ff"); grin(d, 63, 58, 13, 10, "#eef2f6")
def scared(d, im):                                        # Fear of My Reflection C: hiding behind the hands
    head(d, "#bfe3ee", "#2b5f73", "#e2f5fa"); E(d, 63, 60, 11, 12, "#fff", "#17323c", 2); E(d, 63, 61, 3, 3, "#111"); L(d, [(50, 90), (57, 86), (63, 90), (69, 86), (76, 90)], "#17323c", 3.5)
    for s in (-1, 1):
        for i in range(4): x = 63 + s * (15 + i * 7.5); L(d, [(x + s * 6, 96 - i * 3), (x, 44 + i * 4)], "#2b5f73", 9.5)
        for i in range(4): x = 63 + s * (15 + i * 7.5); L(d, [(x + s * 6, 96 - i * 3), (x, 44 + i * 4)], "#a9d6e4", 6)
CR = [[(52, 28), (60, 44), (55, 56), (64, 68), (60, 82)], [(60, 44), (76, 38)], [(64, 68), (80, 66)]]
# The stages of the haunting (owner, 2026-12-27; texts in docs/MIMIC.md section 1)
WOOD, DWOOD, LWOOD, NIGHT = "#96602f", "#33200d", "#b87d44", "#0b0b10"
def eyes(d, cx, y, gap, rx, ry, c="#f4f8ff"): [E(d, cx + s * gap, y, rx, ry, c) for s in (-1, 1)]
def worried(d, cx=63, cy=63, r=42, look=0, mouth=True):   # your face, wide-eyed; look = where it looks, -1 to 1
    head(d, SKIN, DSKIN, LSKIN, cx, cy, r); k = r / 42
    for s in (-1, 1):
        E(d, cx + s * 16 * k, cy - 7 * k, 11 * k, 13 * k, "#fff", "#2a2008", 2); E(d, cx + (s * 16 + look * 6) * k, cy - 6 * k, 3.5 * k, 4 * k, "#111")
        L(d, [(cx + s * 9 * k, cy - 29 * k), (cx + s * 24 * k, cy - 24 * k)], "#6b5216", 3.5 * k)
    if mouth: L(d, [(cx + x * k, cy + y * k) for x, y in ((-15, 23), (-8, 19), (0, 23), (8, 19), (15, 23))], "#2a2008", 4 * k)
def ajar(d, im):                                          # stage 0 A: a door ajar, eyes in the gap
    poly(d, [(27, 14), (99, 14), (99, 112), (27, 112)], WOOD, DWOOD, 5); poly(d, [(34, 21), (92, 21), (92, 112), (34, 112)], NIGHT)
    poly(d, [(66, 21), (92, 21), (92, 112), (66, 105)], LWOOD, DWOOD, 4); poly(d, [(72, 32), (86, 32), (86, 60), (72, 59)], WOOD, DWOOD, 2.5); poly(d, [(72, 71), (86, 72), (86, 101), (72, 98)], WOOD, DWOOD, 2.5); E(d, 71, 65, 3, 3, "#e8c659", DWOOD, 1.5)
    eyes(d, 50, 50, 7.5, 5, 7.5); eyes(d, 51, 51, 7.5, 1.8, 2.8, "#111")
def keyhole(d, im):                                       # stage 0 B: an eye at the keyhole
    poly(d, [(35, 12), (91, 12), (91, 114), (35, 114)], "#c39a45", "#3a2a12", 5); [E(d, x, y, 3.5, 3.5, "#7a5a1e", "#3a2a12", 1.5) for x in (43, 83) for y in (20, 106)]
    poly(d, [(55, 60), (71, 60), (80, 101), (46, 101)], NIGHT, "#3a2a12", 4); E(d, 63, 49, 24, 24, NIGHT, "#3a2a12", 4)
    d.polygon(P(*[(63 + 19 * math.cos(a), 49 + 12 * math.sin(a) * abs(math.sin(a)) ** .3) for a in [i * math.pi / 30 for i in range(60)]]), fill="#fff")
    E(d, 63, 49, 9, 10, RED); E(d, 63, 49, 4, 5, "#111"); [L(d, p, "#c8392c", 1.4) for p in ([(47, 49), (53, 47)], [(79, 49), (73, 52)], [(50, 54), (55, 52)])]
def behind(d, im):                                        # stage 0 C: you, and what stands behind you
    E(d, 78, 47, 38, 38, "#000"); E(d, 78, 47, 35, 35, "#17171d"); eyes(d, 82, 32, 12, 6, 8); eyes(d, 80, 34, 12, 2.2, 3, "#111")
    worried(d, 50, 74, 36, 1); d.polygon(P((25, 56), (19, 68), (31, 68)), fill="#8fd3ea"); E(d, 25, 69, 6, 6, "#8fd3ea")
def doorway(d, im):                                       # stage 1 A: the open door, and it stands there
    poly(d, [(24, 12), (102, 12), (102, 114), (24, 114)], WOOD, DWOOD, 5); poly(d, [(32, 20), (94, 20), (94, 114), (32, 114)], NIGHT)
    poly(d, [(56, 70), (70, 70), (82, 80), (84, 114), (42, 114), (44, 80)], RED, DRED, 3); E(d, 63, 50, 25, 28, DRED); E(d, 63, 50, 22, 25, RED)
    eyes(d, 63, 43, 9, 7, 9, "#fff"); eyes(d, 63, 44, 9, 2.6, 3.4, "#111"); grin(d, 63, 54, 18, 15)
def shock(d, im):                                         # stage 1 B: your face as you see it
    worried(d, 56, 68, 41, 0, False); E(d, 56, 92, 9, 12, "#2a0a08", "#2a2008", 2)
    for x, tall in ((95, 1), (110, 0)):
        for c, w in (("#1c0403", 13), ("#ffffff", 7)):
            if tall: L(d, [(x, 17), (x, 42)], c, w); L(d, [(x, 56), (x, 56.1)], c, w)
            else: L(d, [(x - 4, 24), (x + 1, 17), (x + 7, 22), (x + 5, 31), (x + 1, 36), (x + 1, 43)], c, w - 1); L(d, [(x + 1, 56), (x + 1, 56.1)], c, w)
def peek(d, im):                                          # stage 1 C: it looks round the frame, long fingers on it
    E(d, 75, 56, 34, 38, DRED); E(d, 75, 56, 31, 35, RED); d.chord([48 * K, 24 * K, 102 * K, 66 * K], 190, 350, fill=LRED)
    E(d, 66, 48, 10, 13, "#fff", "#1c0403", 2); E(d, 90, 48, 10, 13, "#fff", "#1c0403", 2); E(d, 64, 49, 3.5, 4.5, "#111"); E(d, 88, 49, 3.5, 4.5, "#111"); grin(d, 77, 63, 26, 20)
    poly(d, [(20, 10), (54, 10), (54, 116), (20, 116)], WOOD, DWOOD, 5); poly(d, [(27, 14), (35, 14), (35, 112), (27, 112)], LWOOD)
    for i in range(4): y = 71 + i * 10; L(d, [(60, y + 2), (45, y), (29, y + 4)], DRED, 9.5)
    for i in range(4): y = 71 + i * 10; L(d, [(60, y + 2), (45, y), (29, y + 4)], RED, 5.5)
def twins(d, im):                                         # stage 2 A: you twice, one of them isn't
    head(d, SKIN, DSKIN, LSKIN, 82, 50, 34); eyes(d, 88, 42, 11, 9, 11, "#120404"); eyes(d, 88, 42, 11, 3, 3.6, "#ff3b2a"); grin(d, 87, 53, 22, 20); worried(d, 43, 77, 33, 1)
def mask(d, im):                                          # stage 2 B: your face is its mask
    head(d, RED, DRED, LRED, 74, 57, 40); E(d, 90, 46, 11, 14, "#fff", "#1c0403", 2); E(d, 91, 47, 4, 5, "#111"); grin(d, 76, 64, 31, 23)
    a, da = canvas(); worried(da, 48, 68, 35); a = a.rotate(14, Image.BICUBIC, center=(48 * K, 68 * K)); im.alpha_composite(a); d = ImageDraw.Draw(im)
    for c, w in ((DRED, 9.5), (RED, 5.5)): [L(d, [(26 + i * 12, 118 - abs(i - 1) * 3), (31 + i * 9, 98 - (i == 1) * 4)], c, w) for i in range(4)]
def notme(d, im):                                         # stage 2 C: the mirror smiles, you don't
    def it(d): E(d, 63, 56, 17, 20, DSKIN); E(d, 63, 56, 15, 18, SKIN); eyes(d, 63, 50, 6.5, 5, 6, "#120404"); eyes(d, 63, 50, 6.5, 1.9, 2.3, "#ff3b2a"); grin(d, 63, 59, 12.5, 12)
    mirror([[(44, 36), (52, 42), (48, 50)], [(82, 68), (75, 72), (78, 80)]], it)(d, im)
ICONS = {"mad_a": (split, 1), "mad_b": (spiral, 1), "mad_c": (eyeonly, 1), "death_a": (fist, 0), "death_b": (x2, 0), "death_c": (heart, 0),
         "fear_a": (mirror(CR, itsface), 1), "fear_b": (mirror(CR[:1], dark), 1), "fear_c": (scared, 1),
         "stage0_a": (ajar, 1), "stage0_b": (keyhole, 1), "stage0_c": (behind, 1), "stage1_a": (doorway, 1), "stage1_b": (shock, 1), "stage1_c": (peek, 1),
         "stage2_a": (twins, 1), "stage2_b": (mask, 1), "stage2_c": (notme, 1)}
for name, (f, bad) in ICONS.items():
    im, d = canvas(); f(d, im); im = im.resize((126, 126), Image.LANCZOS); im.save(os.path.join(OUT, "icon_%s.png" % name))
    sheet = Image.new("RGBA", (560, 200), "#4b5144"); x = 14; tint = (190, 52, 46) if bad else (64, 178, 76)
    for px in (160, 96, 64, 48, 32):
        g = 128 if px > 128 else px; bg = Image.open(os.path.join(M, str(g), "_Moodles_BGsolid.png")).convert("RGBA").resize((px, px), Image.LANCZOS)
        r, gg, b, a = bg.split(); bg = Image.merge("RGBA", [c.point(lambda v, t=t: v * t // 255) for c, t in zip((r, gg, b), tint)] + [a])
        y = 100 - px // 2; sheet.alpha_composite(bg, (x, y)); sheet.alpha_composite(Image.open(os.path.join(M, str(g), "_Moodles_BGoutline.png")).convert("RGBA").resize((px, px), Image.LANCZOS), (x, y))
        sheet.alpha_composite(im.resize((px, px), Image.LANCZOS), (x, y)); x += px + 16
    sheet.convert("RGB").save(os.path.join(OUT, "mimic_icon_%s.png" % name))
