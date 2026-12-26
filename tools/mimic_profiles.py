# The Mimic's front, side and back profile (RM-27), drawn in the style of the owner's picture content/Image/Mimic.png.
# Same height lines in all three, neutral pose with the arms slightly away, so the 3D model can be built over them.
# The face on the front view is the picture's own, turned upright. Run: py tools/mimic_profiles.py
# Writes content/sprites/mimic_profile_{front,side,back}.png and mimic_profile_sheet.png (git-ignored).
import math, os, random
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "content", "Image", "Mimic.png")
OUT = os.path.join(ROOT, "content", "sprites")
W, H = 1100, 2400          # one view; figure centre x = 550, ground y = 2290
CX, TOP = 550, 90
S = 2                      # drawn at double size, then shrunk
BG = (155, 155, 155)
INK = (28, 4, 4)
RED, DARK, LIGHT = (139, 21, 2), (88, 11, 2), (166, 32, 8)


def smooth(pts, closed=False, n=14):
    p = [np.array(q, float) for q in pts]
    out = []
    m = len(p)
    for i in range(m if closed else m - 1):
        if closed:
            a, b, c, d = p[(i - 1) % m], p[i], p[(i + 1) % m], p[(i + 2) % m]
        else:
            a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, m - 1)]
        for k in range(n):
            t = k / n
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    if not closed:
        out.append(p[-1])
    return np.array(out)


class View:
    def __init__(self, seed):
        self.r = random.Random(seed)
        self.nr = np.random.default_rng(seed)
        self.img = Image.new("RGB", (W * S, H * S), BG)

    def T(self, pts):
        return [((x + CX) * S, (y + TOP) * S) for x, y in pts]

    def wobble(self, pts, amp):
        n = len(pts)
        if n < 3:
            return pts
        k = max(4, n // 5)
        base = np.arange(n) / (n - 1) * (k - 1)
        ox = np.interp(base, np.arange(k), self.nr.normal(0, amp, k))
        oy = np.interp(base, np.arange(k), self.nr.normal(0, amp, k))
        return np.asarray(pts, float) + np.stack([ox, oy], 1)

    def ink(self, pts, w=3.0, alpha=0.8, amp=1.2, taper=True, col=INK, passes=1, clip=None):
        for _ in range(passes):
            q = np.array(self.T(self.wobble(pts, amp)))
            pad = int(w * S + 4)
            lo = np.maximum(q.min(0).astype(int) - pad, 0)
            hi = np.minimum(q.max(0).astype(int) + pad, self.img.size)
            if (hi <= lo).any():
                continue
            layer = Image.new("L", tuple(int(t) for t in hi - lo), 0)
            d = ImageDraw.Draw(layer)
            q = [tuple(p) for p in q - lo]
            n = len(q) - 1
            for i in range(n):
                f = i / max(1, n)
                ww = w * (0.35 + 0.65 * math.sin(math.pi * min(1, max(0, f * 0.92 + 0.04)))) if taper else w * (0.8 + 0.4 * self.r.random())
                x, y = q[i]
                rad = ww * S / 2
                d.line([q[i], q[i + 1]], fill=int(255 * alpha), width=max(1, int(round(ww * S))))
                d.ellipse([x - rad, y - rad, x + rad, y + rad], fill=int(255 * alpha))
            if clip is not None:
                part = clip.crop((int(lo[0]), int(lo[1]), int(hi[0]), int(hi[1])))
                layer = ImageChops.multiply(layer, part)
            self.img.paste(col, (int(lo[0]), int(lo[1])), layer)

    def mask(self, poly):
        m = Image.new("L", self.img.size, 0)
        ImageDraw.Draw(m).polygon(self.T(poly), fill=255)
        return m

    # A filled, softly shaded muscle shape with an ink outline.
    def shape(self, poly, base=RED, shade=26, outline=4.2, rough=1.6, strands=(), sw=2.6, salpha=0.62, lit_poly=None, edges=None):
        poly = self.wobble(poly, 0.8)
        m = self.mask(poly)
        box = m.getbbox()
        pad = 40 * S
        box = (max(0, box[0] - pad), max(0, box[1] - pad), min(m.size[0], box[2] + pad), min(m.size[1], box[3] + pad))
        mc = m.crop(box)
        a = np.asarray(mc, float) / 255
        sc = mc if lit_poly is None else self.mask(lit_poly).crop(box)
        soft = np.asarray(sc.filter(ImageFilter.GaussianBlur(shade * S / 2)), float) / 255
        lit = np.clip((soft - 0.5) * 2, 0, 1)[..., None]
        grain = Image.fromarray((self.nr.random((a.shape[0] // 24 + 2, a.shape[1] // 10 + 2)) * 255).astype(np.uint8)).resize((a.shape[1], a.shape[0]), Image.BICUBIC)
        g = (np.asarray(grain, float) / 255 - 0.5)[..., None]
        b, dk, lt = np.array(base, float), np.array(base, float) * 0.62, np.minimum(np.array(base, float) * 1.08 + 3, 255)
        c = dk + (b - dk) * np.clip(lit * 1.6, 0, 1) + (lt - b) * np.clip(lit * 1.5 - 0.6, 0, 1)
        c = np.clip(c * (1 + 0.16 * g), 0, 255)
        old = np.asarray(self.img.crop(box), float)
        new = old * (1 - a[..., None]) + c * a[..., None]
        self.img.paste(Image.fromarray(new.astype(np.uint8)), box[:2])
        for s in strands:
            self.ink(s, w=sw * (0.7 + 0.6 * self.r.random()), alpha=salpha * (0.7 + 0.45 * self.r.random()), clip=m)
        if outline:
            for q in (edges or [np.vstack([poly, poly[:1]])]):
                self.ink(q, w=outline, alpha=0.92, amp=rough, taper=False)
                self.ink(q, w=1.6, alpha=0.45, amp=rough * 1.8, taper=False)
        return m

    # A limb: centre line, half widths to the left and right of it, strands along or across.
    def limb(self, pts, wl, wr, n=7, lean=0.0, base=RED, band=None, hatch=0, open_end=False, shade=24):
        c = smooth(pts)
        t = np.linspace(0, 1, len(c))
        d = np.gradient(c, axis=0)
        d /= np.linalg.norm(d, axis=1)[:, None]
        nm = np.stack([-d[:, 1], d[:, 0]], 1)
        k = np.linspace(0, 1, len(wl))
        wl_, wr_ = np.interp(t, k, wl), np.interp(t, np.linspace(0, 1, len(wr)), wr)
        L, R = c + nm * wl_[:, None], c - nm * wr_[:, None]
        poly = np.vstack([L, R[::-1]])
        self.last = (c, nm, wl_, wr_, t)

        def at(u, v):
            i = u * (len(c) - 1)
            i0 = int(min(max(i, 0), len(c) - 2))
            f = i - i0
            cc = c[i0] * (1 - f) + c[i0 + 1] * f
            ww = wl_[i0] if v > 0 else wr_[i0]
            return cc + nm[i0] * ww * v
        strands = []
        for i in range(n):
            v = -0.8 + 1.6 * (i + 0.5) / n + self.r.uniform(-0.07, 0.07)
            a, b = self.r.uniform(0.0, 0.18), self.r.uniform(0.78, 1.0)
            strands.append([at(a + (b - a) * j / 16, max(-0.97, min(0.97, v + lean * (j / 16 - 0.5)))) for j in range(17)])
        for i in range(hatch):
            u = (i + 0.7) / (hatch + 0.8) + self.r.uniform(-0.012, 0.012)
            side = 1 if lean >= 0 else -1
            strands.append([at(min(0.99, u + 0.075 * j / 8), side * (-0.92 + 1.1 * j / 8)) for j in range(9)])
        e0, e1 = (c[0] - c[2]), (c[-1] - c[-3])
        e0, e1 = e0 / np.linalg.norm(e0) * 40, e1 / np.linalg.norm(e1) * 40
        longer = np.vstack([L[:1] + e0, L, L[-1:] + e1, R[-1:] + e1, R[::-1], R[:1] + e0])
        m = self.shape(poly, base=base, strands=strands, shade=shade, lit_poly=longer, edges=[L, R])
        if band:                     # the dark tendon band the picture has down its shins and middle
            v0, bw = band
            bp = [at(0.03 + 0.94 * j / 20, v0 - bw * (0.5 + 0.5 * math.sin(math.pi * j / 20))) for j in range(21)]
            bq = [at(0.03 + 0.94 * j / 20, v0 + bw * (0.5 + 0.5 * math.sin(math.pi * j / 20))) for j in range(21)]
            self.shape(np.vstack([bp, bq[::-1]]), base=DARK, outline=2.0, shade=8, rough=1.0)
        self.at = at
        return m

    def finger(self, pts, w0):
        c = smooth(pts, n=8)
        n = len(c)
        d = np.gradient(c, axis=0)
        d /= np.linalg.norm(d, axis=1)[:, None]
        nm = np.stack([-d[:, 1], d[:, 0]], 1)
        t = np.linspace(0, 1, n)
        w = w0 * (1 - 0.5 * t - 0.42 * t ** 4) * (1 + 0.22 * np.exp(-((t - 0.42) / 0.07) ** 2) + 0.16 * np.exp(-((t - 0.72) / 0.06) ** 2))
        self.shape(np.vstack([c + nm * w[:, None], (c - nm * w[:, None])[::-1]]), shade=9, outline=3.0, rough=1.0,
                   strands=[c[2:-3]], sw=1.8)

    def done(self):
        return self.img.resize((W, H), Image.LANCZOS)


def mir(p):
    return [(-x, y) for x, y in p]


def both(fn):
    fn(lambda p: p)
    fn(mir)


# ---- heights shared by the three views (y, ground = 2200) ----
SHO, ELB, WRI, KNU, TIP = 335, 955, 1425, 1530, 1765
CROTCH, KNEE, ANK, GROUND = 1050, 1490, 2085, 2200


def hand(v, f, back):
    # thumb on the inner side (towards the thigh)
    v.finger(f([(338, 1455), (312, 1520), (300, 1590), (304, 1650)]), 13)
    for x0, x1, tip in ((342, 330, 1735), (358, 354, 1772), (374, 380, 1762), (389, 404, 1715)):
        v.finger(f([(x0, KNU - 25), (x0 + (x1 - x0) * .35, KNU + 70), (x1, KNU + 145), (x1 + (x1 - x0) * .1, tip)]), 11.5)
    palm = smooth(f([(341, 1415), (330, 1470), (329, 1530), (348, 1546), (366, 1550), (386, 1544), (402, 1526), (393, 1470), (374, 1415)]), True)
    st = [smooth(f([(350 + i * 6, 1420), (340 + i * 17, KNU + 2)])) for i in range(4)]
    v.shape(palm, shade=14, strands=st, outline=3.4)
    if not back:                  # thumb inside: what shows from the front is the back of the hand (owner, 2026-12-26)
        for x in (342, 359, 376, 391):
            v.shape(smooth(f([(x - 8, KNU - 12), (x, KNU - 20), (x + 8, KNU - 12), (x, KNU + 2)]), True), shade=6, outline=2, rough=.7)


def arm_front(v, f, back=False):
    s = 1 if f([(1, 0)])[0][0] > 0 else -1
    hand(v, f, back)
    v.limb(f([(302, ELB - 25), (330, 1130), (346, 1290), (358, WRI + 5)]), [30, 40, 26, 17], [30, 40, 26, 17], n=6, lean=0.9 * s, hatch=11)
    v.limb(f([(214, SHO - 30), (248, 520), (280, 740), (302, ELB + 12)]), [44, 52, 45, 31], [44, 52, 45, 31], n=8, lean=0.25 * s)
    v.shape(smooth(f([(278, ELB - 38), (302, ELB - 52), (328, ELB - 30), (334, ELB + 8), (314, ELB + 36), (288, ELB + 28), (274, ELB - 4)]), True),
            shade=14, outline=3.2, strands=[smooth(f([(288, ELB - 25), (304, ELB - 8), (320, ELB - 22)])), smooth(f([(290, ELB + 10), (306, ELB + 20), (322, ELB + 6)]))])


def shoulder(v, f):
    st = [smooth(f([(150 + i * 14, 268 + i * 5), (196 + i * 11, 340), (216 + i * 9, 440)])) for i in range(6)]
    v.shape(smooth(f([(150, 262), (205, 256), (252, 292), (274, 360), (280, 440), (268, 505), (238, 500), (204, 430), (164, 340)]), True), strands=st)


def leg_front(v, f, back=False):
    s = 1 if f([(1, 0)])[0][0] > 0 else -1
    if back:
        v.shape(smooth(f([(84, 2065), (76, 2130), (70, 2180), (92, 2204), (122, 2196), (124, 2140), (116, 2065)]), True), shade=14)
        v.shape(smooth(f([(112, 2140), (150, 2166), (168, 2192), (140, 2204), (112, 2202)]), True), shade=10, outline=3.2)
    else:
        v.shape(smooth(f([(82, 2068), (70, 2130), (66, 2180), (96, 2205), (150, 2206), (178, 2188), (150, 2150), (120, 2110), (114, 2068)]), True),
                shade=16, strands=[smooth(f([(92 + i * 6, 2085), (90 + i * 16, 2180)])) for i in range(5)])
        for i, (x, y, w) in enumerate(((80, 2196, 15), (104, 2203, 11), (125, 2204, 10), (145, 2202, 10), (164, 2196, 9))):
            v.shape(smooth(f([(x - w, y - 12), (x, y - 20), (x + w, y - 12), (x + w * .8, y + 8), (x, y + 14), (x - w * .8, y + 8)]), True), shade=6, outline=2.6, rough=.8)
    v.limb(f([(104, KNEE - 20), (110, 1660), (106, 1880), (100, ANK + 10)]), [31, 44, 34, 20], [31, 50, 32, 20], n=5, lean=0.8 * s, hatch=13,
           band=None if back else (-0.1 * s, 0.24))
    if back:                      # two calf bellies and the heel tendon
        for x0, x1 in ((70, 107), (109, 156)):
            m = (x0 + x1) / 2
            v.shape(smooth(f([(m, 1530), (x1, 1610), (x1 - 2, 1710), (m + (108 - m) * .4, 1800), (x0 + 2, 1710), (x0 + 1, 1610)]), True), shade=9, outline=2.6,
                    strands=[smooth(f([(m + k, 1550), (m + k * 1.5, 1660), (m + (106 - m) * .4, 1780)])) for k in (-8, 0, 8)])
        v.shape(smooth(f([(101, 1790), (112, 1790), (107, 1950), (108, 2090), (96, 2090), (98, 1950)]), True), base=DARK, shade=6, outline=2.2)
    v.limb(f([(70, 985), (84, 1140), (98, 1330), (104, KNEE + 10)]), [44, 60, 50, 31], [58, 66, 50, 31], n=6, lean=0.95 * s, hatch=9)
    if back:
        v.ink(smooth(f([(80, KNEE - 6), (104, KNEE + 6), (130, KNEE - 8)])), w=4)
        v.ink(smooth(f([(84, KNEE + 14), (104, KNEE + 22), (126, KNEE + 12)])), w=3)
    else:
        v.shape(smooth(f([(80, KNEE - 34), (104, KNEE - 48), (128, KNEE - 34), (134, KNEE + 6), (118, KNEE + 36), (90, KNEE + 36), (76, KNEE + 4)]), True), shade=14, outline=3.4,
                strands=[smooth(f([(88, KNEE - 16), (104, KNEE - 26), (122, KNEE - 14)])), smooth(f([(92, KNEE + 18), (106, KNEE + 24), (120, KNEE + 14)]))])


TORSO_R = [(0, 262), (70, 255), (150, 262), (190, 300), (186, 400), (176, 500), (150, 580), (104, 640), (60, 668), (42, 710), (36, 780), (38, 850), (52, 895),
           (92, 930), (118, 975), (122, 1020), (80, 1040), (30, 1046), (0, CROTCH)]
TORSO = TORSO_R + [(-x, y) for x, y in TORSO_R[-2:0:-1]]


def torso_front(v):
    v.shape(smooth(TORSO, True), shade=34)

    def ribs(f):
        pts = smooth(f([(26, 372), (90, 338), (160, 362), (176, 440), (164, 540), (122, 606), (60, 618), (34, 560), (24, 470)]), True)
        st = []
        for i in range(10):
            y = 368 + i * 25
            st.append(smooth(f([(28, y + 24), (74, y + 4), (128, y + 6), (178, y + 30)])))
        v.shape(pts, strands=st, shade=26, sw=4.2, salpha=0.8, outline=3.6)
    both(ribs)
    # loose skin strings under the ribs, as in the picture
    both(lambda f: [v.ink(smooth(f([(118 - i * 24, 612 + i * 6), (84 - i * 14, 660 + i * 8), (40, 716 + i * 14)])), w=5 - i, col=DARK, alpha=.95) for i in range(2)])
    # knotted belly on both sides of the middle
    for f in (lambda p: p, mir):
        for i in range(8):
            y = 652 + i * 29
            v.shape(smooth(f([(8, y), (28, y - 9), (43 - 6 * math.sin(i / 7 * 3.1), y + 2), (40 - 6 * math.sin(i / 7 * 3.1), y + 20), (20, y + 25), (8, y + 20)]), True), shade=9, outline=2.8, rough=1)
    # dark band: breastbone to navel, splitting to the hips
    v.shape(smooth([(-22, 330), (22, 330), (20, 480), (34, 600), (14, 660), (12, 860), (40, 925), (100, 985), (96, 1002), (36, 962), (0, 930), (-36, 962), (-96, 1002), (-100, 985),
                    (-40, 925), (-12, 860), (-14, 660), (-34, 600), (-20, 480)], True), base=DARK, shade=12, outline=3,
            strands=[smooth([(0, 350), (3, 600), (0, 880)]), smooth([(-8, 640), (-5, 860)]), smooth([(8, 640), (5, 860)])])
    both(lambda f: v.ink(smooth(f([(112, 985), (70, 1010), (24, 1042)])), w=3.4))
    v.ink(smooth([(-9, 975), (0, 966), (10, 975), (4, 988), (-6, 984), (-2, 976)]), w=3)
    # neck collar
    v.shape(smooth([(-130, 262), (-70, 236), (70, 236), (130, 262), (96, 316), (0, 352), (-96, 316)], True), shade=14,
            strands=[smooth([(x, 250), (x * .9, 322)]) for x in range(-90, 100, 18)])
    v.shape(smooth([(-150, 262), (-128, 258), (-88, 312), (0, 342), (88, 312), (128, 258), (150, 262), (98, 334), (0, 368), (-98, 334)], True), base=DARK, shade=7, outline=3)


def torso_back(v):
    v.shape(smooth(TORSO, True), shade=34)

    def side(f):
        # ribs from behind
        st = [smooth(f([(18, 440 + i * 25), (80, 446 + i * 24), (132, 470 + i * 21), (180, 510 + i * 16)])) for i in range(8)]
        v.shape(smooth(f([(16, 420), (120, 440), (178, 470), (164, 545), (120, 612), (52, 640), (16, 640)]), True), strands=st, shade=24, sw=4.2, salpha=.8, outline=3.2)
        # trapezius
        v.shape(smooth(f([(8, 236), (64, 244), (170, 272), (110, 320), (60, 400), (10, 520)]), True), shade=20, outline=3.4,
                strands=[smooth(f([(12 + i * 4, 262 + i * 40), (60 + i * 4, 290 + i * 22), (128 - i * 8, 292 + i * 8)])) for i in range(6)])
        # shoulder blade
        v.shape(smooth(f([(66, 372), (120, 318), (184, 322), (176, 400), (128, 506), (92, 470)]), True), shade=18, outline=4,
                strands=[smooth(f([(84 + i * 8, 384 + i * 14), (128 + i * 5, 350 + i * 18), (172, 344 + i * 14)])) for i in range(5)])
        # small of the back and hip
        for i in range(8):
            y = 655 + i * 29
            v.shape(smooth(f([(12, y), (26, y - 6), (40, y + 4), (38, y + 22), (22, y + 26), (12, y + 20)]), True), shade=8, outline=2.6, rough=1)
        v.shape(smooth(f([(6, 915), (56, 905), (108, 950), (126, 1020), (112, 1082), (60, 1100), (12, 1070)]), True), shade=24, outline=3.8,
                strands=[smooth(f([(20 + i * 12, 925 + i * 7), (50 + i * 12, 990), (44 + i * 13, 1080)])) for i in range(6)])
    both(side)
    # backbone
    v.shape(smooth([(-13, 250), (13, 250), (17, 600), (13, 900), (0, 990), (-13, 900), (-17, 600)], True), base=DARK, shade=8, outline=3)
    for i in range(23):
        y = 262 + i * 29
        w = 12 + 3 * math.sin(i / 22 * 3.1)
        v.shape(smooth([(-w, y + 4), (0, y - 5), (w, y + 4), (w * .7, y + 15), (0, y + 20), (-w * .7, y + 15)], True), shade=6, outline=2.6, rough=.8)


def head_front(v):
    v.shape(smooth([(-92, 130), (-98, 180), (-82, 236), (-46, 284), (0, 306), (46, 288), (86, 240), (108, 180), (100, 110), (0, 90)], True), shade=22,
            strands=[smooth([(-88 + i * 7, 168 + i * 8), (-66 + i * 8, 232 + i * 7), (-22 + i * 5, 286)]) for i in range(4)]
            + [smooth([(100 - i * 6, 160 + i * 8), (74 - i * 7, 232 + i * 8), (26 - i * 4, 288)]) for i in range(4)])
    src = Image.open(SRC).convert("RGB")
    k = src.size[0] / 1652.0
    poly = [(607, 105), (622, 62), (655, 36), (684, 28), (706, 24), (735, 4), (770, 14), (800, 34), (836, 58), (860, 92), (874, 118), (884, 150), (872, 190), (868, 230), (860, 268),
            (846, 312), (816, 322), (784, 306), (752, 286), (716, 256), (690, 258), (668, 246), (640, 226), (620, 196), (612, 150)]
    m = Image.new("L", src.size, 0)
    ImageDraw.Draw(m).polygon([(x * k, y * k) for x, y in poly], fill=255)
    a = np.asarray(src, int)
    grey = (abs(a[..., 0] - a[..., 2]) < 26) & (a[..., 0] > 120)
    inside = Image.new("L", src.size, 0)
    ImageDraw.Draw(inside).polygon([(x * k, y * k) for x, y in [(640, 80), (840, 80), (862, 170), (838, 296), (700, 240), (640, 220)]], fill=255)
    keep = np.asarray(m) * (~grey | (np.asarray(inside) > 0))
    m = Image.fromarray(keep.astype(np.uint8)).filter(ImageFilter.MedianFilter(5))
    cx, cy, z = 742 * k, 165 * k, 190 * k
    box = tuple(int(t) for t in (cx - z, cy - z, cx + z, cy + z))
    size = int(380 * S)
    hd = src.crop(box).resize((size, size), Image.LANCZOS).rotate(-33, Image.BICUBIC)
    hm = m.crop(box).resize((size, size), Image.LANCZOS).rotate(-33, Image.BICUBIC)
    at = (int((CX + 4) * S - size / 2), int((TOP + 128) * S - size / 2))
    v.img.paste(hd, at, hm)


HEAD_B = [(0, -34), (28, -22), (62, -26), (96, 0), (124, 46), (136, 104), (130, 160), (112, 214), (84, 252), (40, 270), (0, 276)]


def head_back(v):
    v.shape(smooth(HEAD_B + [(-x - (4 if y < 100 else 0), y) for x, y in HEAD_B[-2:0:-1]], True), shade=34, rough=3)
    for f in (lambda p: p, mir):
        for i in range(5):
            v.ink(smooth(f([(14 + i * 9, -10 + i * 9), (52 + i * 10, 40 + i * 14), (66 + i * 11, 120 + i * 10), (40 + i * 10, 222 + i * 2)])), w=2.8, alpha=.6, amp=3)
        v.shape(smooth(f([(20, 180), (72, 176), (104, 214), (70, 262), (16, 270)]), True), shade=14, outline=3, strands=[smooth(f([(24 + i * 14, 186), (18 + i * 12, 262)])) for i in range(5)])
    # the dark crack over the crown
    v.shape(smooth([(-9, -30), (10, -26), (14, 40), (6, 110), (0, 176), (-8, 110), (-12, 40)], True), base=DARK, shade=6, outline=3, rough=2)
    for x, y, a in ((-60, 60, 22), (58, 92, 18), (-34, 130, 15), (84, 40, 14), (-92, 120, 14)):
        v.ink(smooth([(x - a, y), (x, y - a * .7), (x + a, y), (x, y + a * .6), (x - a, y)]), w=2.6, alpha=.6, amp=2)


# ---- side view, looking to the left; x = depth, front is negative ----
def side(v, arm=True, face=True):
    f = lambda p: p
    # far arm and leg peek out a little, darker
    # leg
    v.shape(smooth([(-8, 2070), (-40, 2120), (-110, 2162), (-150, 2184), (-148, 2204), (-60, 2206), (30, 2206), (44, 2184), (34, 2130), (26, 2070)], True), shade=18,
            strands=[smooth([(4 + i * 4, 2090), (-30 + i * 6, 2140 + i * 5), (-118 + i * 14, 2182 + i * 3)]) for i in range(5)])
    for i in range(3):
        v.shape(smooth([(-158 + i * 20, 2184), (-140 + i * 20, 2176), (-124 + i * 18, 2186), (-128 + i * 18, 2206), (-154 + i * 20, 2206)], True), shade=6, outline=2.6, rough=.8)
    v.limb([(10, KNEE - 20), (22, 1650), (22, 1880), (12, ANK + 10)], [40, 40, 28, 23], [30, 56, 34, 22], n=5, lean=.7, hatch=13, band=(.45, .2))
    v.shape(smooth([(30, 1530), (72, 1600), (76, 1700), (48, 1830), (30, 1760), (24, 1640)], True), shade=16, outline=2.8,
            strands=[smooth([(36 + i * 7, 1560 + i * 14), (46 + i * 7, 1680), (42 + i * 3, 1800)]) for i in range(4)])
    v.limb([(26, 990), (14, 1150), (4, 1330), (8, KNEE + 10)], [62, 74, 54, 38], [58, 58, 46, 32], n=7, lean=.8, hatch=9)
    v.shape(smooth([(-34, KNEE - 40), (-10, KNEE - 52), (10, KNEE - 30), (12, KNEE + 14), (-8, KNEE + 38), (-34, KNEE + 24), (-42, KNEE - 6)], True), shade=14, outline=3.4,
            strands=[smooth([(-32, KNEE - 18), (-10, KNEE - 26), (6, KNEE - 12)])])
    # trunk: chest deep, waist thin, upper back bent forward
    trunk = [(-70, 236), (-6, 214), (60, 236), (112, 290), (138, 370), (142, 460), (124, 550), (92, 640), (66, 720), (56, 800), (62, 870), (92, 930), (104, 1000), (88, 1070), (30, 1090),
             (-30, 1060), (-46, 1000), (-36, 930), (-14, 870), (-12, 790), (-14, 720), (-34, 668), (-86, 628), (-122, 560), (-134, 470), (-126, 380), (-104, 300)]
    # backbone knobs along the back edge
    back = smooth([(30, 212), (74, 236), (118, 286), (143, 370), (147, 460), (129, 552), (97, 640), (71, 720), (60, 800), (65, 868), (88, 915)])
    for i in range(23):
        x, y = back[int((i + .5) / 23 * (len(back) - 1))]
        v.shape(smooth([(x - 22, y - 13), (x - 2, y - 13), (x + 7, y - 2), (x, y + 11), (x - 22, y + 13)], True), shade=6, outline=2.6, rough=.8)
    v.shape(smooth(trunk, True), shade=34)
    st = [smooth([(-128, 404 + i * 26), (-70, 380 + i * 27), (10, 392 + i * 25), (100, 366 + i * 26)]) for i in range(10)]
    v.shape(smooth([(-108, 350), (-20, 330), (70, 350), (108, 430), (98, 540), (50, 622), (-30, 652), (-88, 616), (-120, 540), (-126, 440)], True), shade=26, strands=st, sw=4.2, salpha=.8, outline=3.6)
    for i in range(8):
        y = 668 + i * 29
        v.shape(smooth([(-10, y), (10, y - 6), (34, y + 2), (32, y + 22), (8, y + 27), (-10, y + 20)], True), shade=9, outline=2.8, rough=1)
    v.shape(smooth([(-16, 640), (-4, 660), (-2, 870), (-30, 950), (-44, 960), (-30, 900), (-14, 860), (-16, 760)], True), base=DARK, shade=6, outline=2.6)
    # hip
    v.shape(smooth([(-6, 910), (54, 900), (98, 950), (112, 1020), (92, 1090), (30, 1110), (-14, 1060), (-24, 980)], True), shade=24, outline=3.8,
            strands=[smooth([(6 + i * 14, 918 + i * 4), (30 + i * 13, 990), (14 + i * 14, 1090)]) for i in range(6)])
    # neck, bent forward under the skull
    v.shape(smooth([(-96, 214), (10, 176), (70, 236), (60, 316), (-20, 350), (-108, 330)], True), shade=18,
            strands=[smooth([(-70 + i * 22, 214 - i * 2), (-86 + i * 24, 326 - i * 3)]) for i in range(6)])
    v.shape(smooth([(-112, 306), (-60, 330), (10, 326), (62, 280), (74, 296), (18, 346), (-60, 354), (-122, 330)], True), base=DARK, shade=6, outline=3)
    head_side(v, face)
    if arm:
        near_arm(v)


# near arm, hanging straight, over the body
def near_arm(v):
    v.finger([(-6, 1452), (-34, 1510), (-46, 1580), (-40, 1645)], 13)
    for x0, x1, tip in ((40, 46, 1718), (26, 26, 1764), (10, 6, 1774), (-6, -14, 1736)):
        v.finger([(x0, KNU - 25), (x0 + (x1 - x0) * .4, KNU + 70), (x1 + 3, KNU + 145), (x1 - 8, tip)], 11.5)
    v.shape(smooth([(-6, 1415), (-18, 1470), (-20, 1530), (0, 1546), (30, 1548), (50, 1530), (46, 1470), (28, 1415)], True), shade=14, outline=3.4,
            strands=[smooth([(0 + i * 7, 1424), (-10 + i * 16, KNU)]) for i in range(4)])
    for x in (-8, 9, 26, 41):
        v.shape(smooth([(x - 8, KNU - 12), (x, KNU - 20), (x + 8, KNU - 12), (x, KNU + 2)], True), shade=6, outline=2, rough=.7)
    v.limb([(30, ELB - 25), (28, 1130), (18, 1290), (11, WRI + 5)], [32, 42, 26, 17], [32, 42, 26, 17], n=6, lean=.9, hatch=11)
    v.limb([(24, SHO - 30), (28, 520), (30, 740), (30, ELB + 12)], [46, 56, 46, 33], [46, 56, 46, 33], n=8, lean=.25)
    v.shape(smooth([(22, ELB - 44), (52, ELB - 36), (68, ELB), (52, ELB + 32), (24, ELB + 34), (8, ELB)], True), shade=14, outline=3.2,
            strands=[smooth([(22, ELB - 16), (44, ELB - 4), (56, ELB - 14)]), smooth([(24, ELB + 14), (42, ELB + 18)])])
    v.shape(smooth([(-46, 300), (6, 256), (64, 272), (98, 330), (94, 420), (58, 500), (22, 520), (-14, 480), (-42, 400)], True), shade=26,
            strands=[smooth([(-26 + i * 18, 306 - i * 2), (-8 + i * 12, 400), (16 + i * 5, 500)]) for i in range(7)])


def head_side(v, face=True):
    ox, oy = -84, 0
    p = lambda q: [(x + ox, y + oy) for x, y in q]
    # skull with an open jaw; the gape reaches far back, as in the picture
    v.shape(smooth(p([(-44, -22), (4, -34), (30, -22), (66, -26), (108, 6), (132, 60), (132, 122), (108, 182), (72, 226), (30, 262), (-30, 290), (-82, 292), (-112, 276), (-104, 254),
                      (-60, 226), (-20, 186), (-6, 158), (-54, 160), (-112, 166), (-128, 150), (-124, 118), (-132, 98), (-120, 74), (-116, 34), (-88, 0)]), True), shade=30, rough=2.6,
            strands=[smooth(p([(20 + i * 18, -14 + i * 6), (62 + i * 10, 50 + i * 10), (58 + i * 8, 130 + i * 10), (24 + i * 10, 214 + i * 4)])) for i in range(6)])
    if not face:
        return
    # mouth
    v.shape(smooth(p([(-116, 160), (-60, 152), (0, 146), (26, 160), (22, 196), (-10, 236), (-60, 266), (-104, 268), (-98, 250), (-108, 220), (-104, 188)]), True), base=(14, 2, 2), shade=3, outline=4)
    v.shape(smooth(p([(-118, 158), (-60, 150), (0, 146), (8, 156), (-56, 166), (-112, 172)]), True), base=(120, 34, 24), shade=4, outline=2)
    v.shape(smooth(p([(-104, 258), (-56, 250), (-14, 224), (2, 222), (-24, 250), (-60, 272), (-104, 274)]), True), base=(120, 34, 24), shade=4, outline=2)
    tooth = (196, 148, 78)
    for i in range(9):
        x, y = -112 + i * 12.5, 168 - i * 1.6
        h = 17 + (5 if i in (1, 3) else 0) - i * .8
        v.shape(np.array(p([(x - 5.5, y), (x + 5.5, y - 1), (x + 3, y + h * .8), (x, y + h), (x - 3.5, y + h * .8)])), base=tooth, shade=3, outline=1.8, rough=.5)
    for i in range(8):
        x, y = -100 + i * 11.5, 259 - max(0, i - 2) * 5.6
        h = 16 - i * .6
        v.shape(np.array(p([(x - 5, y), (x + 5, y - 1), (x + 2, y - h), (x - 2, y - h)])), base=tooth, shade=3, outline=1.8, rough=.5)
    v.ink(smooth(p([(26, 150), (44, 170), (36, 214), (0, 252), (-50, 280)])), w=3.4, alpha=.8)
    # brow, bulging eye seen from the side, nose slits
    v.shape(smooth(p([(-116, 22), (-76, 4), (-34, 22), (-14, 64), (-30, 108), (-74, 124), (-112, 108), (-124, 64)]), True), shade=14, outline=3.2,
            strands=[smooth(p([(-100, 16), (-60, 12), (-24, 40)])), smooth(p([(-104, 116), (-60, 118), (-26, 92)]))])
    v.shape(smooth(p([(-128, 62), (-114, 32), (-88, 26), (-68, 44), (-64, 70), (-76, 96), (-100, 104), (-122, 90)]), True), base=(226, 208, 204), shade=7, outline=4.4)
    v.shape(smooth(p([(-129, 64), (-122, 46), (-106, 42), (-96, 56), (-97, 76), (-108, 88), (-122, 82)]), True), base=(6, 4, 4), shade=2, outline=2)
    v.ink(smooth(p([(-128, 122), (-118, 128), (-120, 138)])), w=5)
    v.ink(smooth(p([(-112, 142), (-80, 134), (-40, 138), (0, 130)])), w=3, alpha=.7)


def front():
    v = View(7)
    both(lambda f: leg_front(v, f))
    both(lambda f: arm_front(v, f))
    torso_front(v)
    both(lambda f: shoulder(v, f))
    head_front(v)
    return v.done()


def back():
    v = View(9)
    both(lambda f: arm_front(v, f, True))
    both(lambda f: leg_front(v, f, True))
    torso_back(v)
    both(lambda f: shoulder(v, f))
    head_back(v)
    return v.done()


def sideview(arm=True):
    v = View(8)
    side(v, arm)
    return v.done()


if __name__ == "__main__":
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor(4) as ex:
        bare = ex.submit(sideview, False)
        jobs = [(n, ex.submit(fn)) for n, fn in (("front", front), ("side", sideview), ("back", back))]
        done = [(n, j.result()) for n, j in jobs]
        bare.result().save(os.path.join(OUT, "mimic_profile_side_noarm.png"))
    sheet = Image.new("RGB", (W * 3, H), BG)
    for i, (n, im) in enumerate(done):
        im.save(os.path.join(OUT, f"mimic_profile_{n}.png"))
        sheet.paste(im, (W * i, 0))
    sheet.save(os.path.join(OUT, "mimic_profile_sheet.png"))
    print("written", [n for n, _ in done])
