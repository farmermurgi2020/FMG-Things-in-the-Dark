# Paints the Mimic's skin (RM-27). Every body part is drawn unrolled, like a label taken off a bottle, with the same pen as the
# approved drawings (mimic_profiles.py), then wrapped round the 3D model: a line that leaves the front goes on round the side
# and the back, so there are no joins (owner, 2026-12-26). Face, hands and feet come from the drawings themselves and fade out.
# Run by tools/mimic_model.py:  py tools/mimic_paint.py <job.npz>   writes content/sprites/mimic_skin.png
import math, os, random, sys, tempfile, time
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image
import mimic_profiles as M
import mimic_skin as D
from mimic_shape import *

SIZE, SQ, PEN = 2048, 2.2, 100
smooth, DARK = M.smooth, M.DARK
EYES = ((-55, 107, 60), (90, 104, 180))
TRUNK2 = [r for r in TRUNK if r[0] <= 1020] + [(1060, 0, 124, -48, 104), (1140, 0, 126, -50, 104)]
ARM = [(256, 168, 60, -40, 90), (300, 200, 50, -28, 80)] + UPPER[1:5] + FORE[1:]
LEG = THIGH[:5] + SHIN[1:]


class Chart:                         # u along the skin (0 = front middle, or the outer side of a limb), y down
    def __init__(self, table, limb=False, back=0):
        self.t, self.limb = table, limb
        ys = np.arange(table[0][0], table[-1][0] + 1.0)
        self.ys, self.v = ys, np.array([lerp(table, y) for y in ys])

    def at(self, y):
        cx, hw, f, b = (np.interp(y, self.ys, self.v[:, i]) for i in range(4))
        return cx, np.maximum(hw, 6), (f + b) / 2, np.maximum((b - f) / 2, 6)

    def r(self, y):
        _, hw, _, half = self.at(y)
        return (hw + half) / 2 * 1.06

    def angle(self, x, y, d):        # trunk: 0 front .. pi back; limb: 0 outer side, + front, - back, +-pi inner side
        cx, hw, mid, half = self.at(y)
        a, b = (x - cx) / hw, (d - mid) / half
        return np.arctan2(-b, a) if self.limb else np.arctan2(a, -b)

    def out(self, x, y, d):          # how far outside this part's surface, in pixels
        cx, hw, mid, half = self.at(y)
        r = (np.abs((x - cx) / hw) ** SQ + np.abs((d - mid) / half) ** SQ) ** (1 / SQ)
        far = np.maximum(0, np.maximum(self.ys[0] - y, y - self.ys[-1]))
        return (r - 1) * np.minimum(hw, half) + far

    # points of the drawings to this chart: A by angle, F seen from the front, S from the side, B from the back
    def A(self, a, y):
        return (a * PEN, y)

    def _x(self, x, y, back):
        _, hw, _, half = self.at(y)
        q = min(.985, abs(x) / hw)
        a = math.atan2(q, (1 - q ** SQ) ** (1 / SQ))
        return self.A(math.copysign(math.pi - a if back else a, x), y)

    def F(self, x, y): return self._x(x, y, False)
    def B(self, x, y): return self._x(x, y, True) if x > 0 else self.A(2 * math.pi - self._x(-x, y, True)[0] / PEN, y)

    def S(self, d, y):
        _, hw, mid, half = self.at(y)
        q = max(-.985, min(.985, (d - mid) / half))
        return self.A(math.atan2((1 - abs(q) ** SQ) ** (1 / SQ), -q), y)


class Pen(M.View):                   # draws with angles; only the last step lays them out by the body's width at that height
    def __init__(self, chart, seed):
        super().__init__(seed)
        self.c = chart

    def T(self, pts):
        p = np.asarray(pts, float)
        x = p[:, 0] / PEN * self.c.r(p[:, 1]) - (0 if self.c.limb else 250)
        return list(zip((x + M.CX) * M.S, (p[:, 1] + M.TOP) * M.S))


C = {"trunk": Chart(TRUNK2), "neck": Chart(NECK), "head": Chart(HEAD), "arm": Chart(ARM, True), "leg": Chart(LEG, True)}


def ground(v, y0, y1):               # plain muscle over the whole chart
    v.shape(np.array([(-2000, y0), (2000, y0), (2000, y1), (-2000, y1)], float), shade=2, outline=0)


def run(c, a0, y0, a1, y1, n=16):    # a line from one angle and height to another
    return [c.A(a0 + (a1 - a0) * i / n, y0 + (y1 - y0) * i / n) for i in range(n + 1)]


def around(v, fn):                   # limbs: also on both sides of the join on the inner side
    for k in (0, 1, -1):
        v.nr = np.random.default_rng(5); v.r = random.Random(5)
        fn(2 * math.pi * k)


def trunk():
    c, v = C["trunk"], Pen(C["trunk"], 21)
    F, S, B, A = c.F, c.S, c.B, c.A
    ground(v, 180, 1200)
    # upper chest and flank fibres under everything
    for i in range(16):
        v.ink(smooth(run(c, .15 + i * .19, 590 + 10 * math.sin(i), .2 + i * .185, 690)), w=2.4, alpha=.5)
    # loose strings under the ribs
    for i in range(2):
        v.ink(smooth([F(100 - i * 22, 612 + i * 6), F(56 - i * 10, 662 + i * 8), F(26, 716 + i * 12)]), w=5 - i, col=DARK, alpha=.9)
    # knotted waist: rows of knuckles all the way round
    for i in range(9):
        y = 655 + i * 29
        for a in (.62, 1.52, 2.42):
            h = .455
            v.shape(smooth([A(a - h, y + 2), A(a - h * .4, y - 7), A(a + h * .5, y - 6), A(a + h, y + 3), A(a + h * .95, y + 20), A(a + h * .3, y + 25), A(a - h * .6, y + 24), A(a - h, y + 18)], True),
                    shade=9, outline=2.8, rough=1)
    # rib cage: from the breastbone round to the backbone in one piece
    cage = smooth([F(26, 385), A(.42, 346), A(1, 336), A(1.6, 332), A(2, 345), A(2.4, 385), A(2.8, 412), B(18, 418), B(17, 520), B(17, 600), B(18, 645), A(2.5, 652), A(1.6, 654),
                   A(1, 640), A(.62, 622), F(34, 572), F(24, 470)], True)
    st = []
    for i in range(12):
        y = 358 + i * 25
        st.append(smooth([F(27, y + 24), A(.45, y + 6), A(.8, y + 3), A(1.2, y + 14), A(1.6, y + 25), A(2, y + 17), A(2.4, y + 6), A(2.75, y + 6), B(17, y + 16)]))
    v.shape(cage, strands=st, shade=26, sw=4.4, salpha=.82, outline=3.8)
    # trapezius, shoulder blade
    v.shape(smooth([A(2.95, 240), A(2.3, 244), A(1.85, 258), A(1.8, 282), A(2.15, 306), A(2.5, 345), B(56, 410), B(12, 520)], True), shade=20, outline=3.4,
            strands=[smooth([B(12 + i * 3, 270 + i * 40), A(2.62 + i * .03, 276 + i * 24), A(2.05 + i * .07, 256 + i * 14)]) for i in range(6)])
    v.shape(smooth([B(66, 372), B(112, 322), B(158, 322), B(166, 400), B(124, 506), B(90, 470)], True), shade=18, outline=4,
            strands=[smooth([B(84 + i * 7, 384 + i * 14), B(122 + i * 5, 352 + i * 18), B(158, 346 + i * 14)]) for i in range(5)])
    # seat, from the back round to the side
    v.shape(smooth([A(3.03, 918), A(2.5, 902), A(1.9, 893), A(1.42, 908), A(1.18, 955), A(1.12, 1005), A(1.24, 1062), A(1.55, 1118), A(2.2, 1124), A(2.8, 1118), A(3.06, 1085), A(3.07, 1000)], True), shade=24, outline=3.8,
            strands=[smooth([A(1.45 + i * .17, 922 + 3 * abs(i - 4)), A(1.36 + i * .2, 1000), A(1.5 + i * .17, 1096)]) for i in range(9)])
    v.ink(smooth([F(108, 985), F(70, 1010), F(24, 1042)]), w=3.4)
    v.ink(smooth([F(-9, 975), F(1, 966), F(10, 975), F(4, 988), F(-6, 984), F(-2, 976)]), w=3)
    # dark band: breastbone to navel, splitting to the hips
    q = [(0, 322), (22, 330), (20, 480), (32, 600), (13, 660), (12, 860), (38, 925), (99, 985), (95, 1002), (36, 962), (0, 930)]
    v.shape(smooth([F(x, y) for x, y in q] + [F(-x, y) for x, y in q[-2:0:-1]], True), base=DARK, shade=12, outline=3, strands=[smooth([F(k, 350), F(k + 2, 600), F(k, 880)]) for k in (-7, 1, 7)])
    # backbone
    v.shape(smooth([B(13, 236), B(16, 600), B(12, 900), B(1, 992), B(-12, 900), B(-16, 600), B(-13, 236)], True), base=DARK, shade=8, outline=3)
    for i in range(23):
        y, w = 250 + i * 29, 12 + 3 * math.sin(i / 22 * 3.1)
        v.shape(smooth([B(w, y + 4), B(.01, y - 5), B(-w, y + 4), B(-w * .7, y + 15), B(.01, y + 20), B(w * .7, y + 15)], True), shade=6, outline=2.6, rough=.8)
    return v.done()


def neck():
    c, v = C["neck"], Pen(C["neck"], 22)
    ground(v, 120, 400)
    for i in range(13):
        v.ink(smooth(run(c, .12 + i * .245, 175, .1 + i * .245, 338)), w=2.8, alpha=.62)
    return v.done()


def head():
    c, v = C["head"], Pen(C["head"], 23)
    F, S, B, A = c.F, c.S, c.B, c.A
    ground(v, -80, 340)
    for i in range(6):               # side drawing's strands over the back of the cheek
        v.ink(smooth([S(-58 + i * 15, -12 + i * 6), S(-24 + i * 9, 50 + i * 10), S(-28 + i * 8, 130 + i * 10), S(-62 + i * 7, 222 + i * 3)]), w=2.8, alpha=.66)
    for i in range(3):
        v.ink(smooth([B(14 + i * 9, -8 + i * 9), B(50 + i * 9, 40 + i * 12), B(62 + i * 9, 110 + i * 8), B(40 + i * 9, 180)]), w=2.8, alpha=.6, amp=3)
    v.shape(smooth([B(16, 176), B(60, 172), B(78, 196), B(60, 238), B(14, 244)], True), shade=14, outline=3, strands=[smooth([B(22 + i * 10, 180), B(17 + i * 8, 238)]) for i in range(5)])
    v.shape(smooth([B(9, -27), B(13, 40), B(6, 110), B(.01, 172), B(-6, 110), B(-13, 40), B(-9, -27)], True), base=DARK, shade=6, outline=3, rough=2)
    # creases round the corner of the mouth
    v.ink(smooth([S(-62, 140), S(-42, 164), S(-46, 208), S(-80, 246), S(-134, 276)]), w=3.6, alpha=.85)
    v.ink(smooth([S(-46, 142), S(-28, 172), S(-36, 220), S(-72, 256)]), w=2.6, alpha=.6)
    v.ink(smooth([S(-160, 143), S(-124, 136), S(-84, 139), S(-50, 130)]), w=3, alpha=.7)
    for i in range(3):               # jaw
        v.ink(smooth([S(-150 + i * 8, 284 - i * 3), S(-104 + i * 8, 272 - i * 8), S(-70 + i * 10, 246 - i * 8)]), w=2.4, alpha=.5)
    return v.done()


def arm():
    c, v = C["arm"], Pen(C["arm"], 24)
    A = c.A
    ground(v, 180, 1560)

    def lines(k):
        for i in range(17):
            a = k - math.pi + (i + .5) * 2 * math.pi / 17
            v.ink(smooth(run(c, a, 400 + v.r.uniform(0, 60), a + .12, 925 - v.r.uniform(0, 60))), w=2.6 * v.r.uniform(.7, 1.3), alpha=.66)
        for i in range(12):
            a = k - math.pi + (i + .5) * 2 * math.pi / 12
            v.ink(smooth(run(c, a, 985 + v.r.uniform(0, 50), a + .6, 1425 - v.r.uniform(0, 50))), w=2.4 * v.r.uniform(.7, 1.3), alpha=.6)
        for i in range(11):
            for a in (.2, 1.9, 3.7, 5.3):
                y = 1010 + i * 33 + a * 9
                v.ink(smooth(run(c, k - math.pi + a, y, k - math.pi + a + 1.0, y + 52, 8)), w=2.3, alpha=.6)

    def cap(k):                      # shoulder: one point, on the outside
        v.shape(smooth([A(k - 3.1, 200), A(k - 3.1, 300), A(k - 2.5, 362), A(k - 1.75, 440), A(k - .85, 503), A(k, 526), A(k + .85, 503), A(k + 1.75, 440), A(k + 2.5, 362), A(k + 3.1, 300), A(k + 3.1, 200)], True),
                shade=26, strands=[smooth([A(k - 2.6 + i * .4, 268), A(k - 2.0 + i * .31, 360 - 7 * abs(i - 6.5)), A(k - 1.1 + i * .17, 486 - 9 * abs(i - 6.5))]) for i in range(14)])

    def elbow(k):
        a = np.linspace(-math.pi - 1.2, math.pi + 1.2, 130)
        h = lambda t: 31 + 18 * abs(math.cos(2 * t)) ** .6
        top, low = np.array([A(k + t, 955 - h(t)) for t in a]), np.array([A(k + t, 955 + h(t) * .85) for t in a])
        v.shape(np.vstack([top, low[::-1]]), shade=14, outline=3.2, rough=1, edges=[top, low],
                strands=[smooth([A(k + m - .42, 955 + y), A(k + m, 955 + y + 15), A(k + m + .42, 955 + y)]) for m in (-math.pi / 2, 0, math.pi / 2, math.pi) for y in (-18, 10)])
    around(v, lines); around(v, cap); elbow(0)
    return v.done()


def leg():
    c, v = C["leg"], Pen(C["leg"], 25)
    A, H = c.A, math.pi / 2
    ground(v, 900, 2230)

    def lines(k):
        for i in range(18):
            a = k - math.pi + (i + .5) * 2 * math.pi / 18
            v.ink(smooth(run(c, a, 1000 + v.r.uniform(0, 60), a + .25, 1440 - v.r.uniform(0, 60))), w=2.6 * v.r.uniform(.7, 1.3), alpha=.64)
        for i in range(12):
            a = k - math.pi + (i + .5) * 2 * math.pi / 12
            v.ink(smooth(run(c, a, 1530 + v.r.uniform(0, 60), a + .2, 2110 - v.r.uniform(0, 60))), w=2.4 * v.r.uniform(.7, 1.3), alpha=.6)
        for i in range(9):
            for a in (.3, 2.4, 4.5):
                y = 1075 + i * 41 + a * 7
                v.ink(smooth(run(c, k - math.pi + a, y, k - math.pi + a + .85, y - 44, 8)), w=2.5, alpha=.6)
        for i in range(14):
            for a in (.5, 3.3):
                y = 1560 + i * 38 + a * 6
                v.ink(smooth(run(c, k - math.pi + a, y, k - math.pi + a + 1.0, y - 40, 8)), w=2.4, alpha=.58)

    def back(k):                     # two calf bellies, the heel tendon, the folds behind the knee
        for m, w in ((-H - .58, .5), (-H + .62, .54)):
            a = k + m
            v.shape(smooth([A(a, 1532), A(a + w, 1612), A(a + w, 1705), A(a + .1, 1815), A(a - w, 1705), A(a - w, 1612)], True), shade=11, outline=2.8,
                    strands=[smooth([A(a + q * .7, 1556), A(a + q, 1660), A(a + q * .3, 1790)]) for q in (-.26, -.08, .1, .28)])
        v.shape(smooth([A(k - H - .14, 1800), A(k - H + .16, 1800), A(k - H + .13, 1950), A(k - H + .22, 2100), A(k - H - .2, 2100), A(k - H - .12, 1950)], True), base=DARK, shade=6, outline=2.2)
        for y, w in ((1486, 4), (1507, 3)):
            v.ink(smooth([A(k - H - .7, y - 8), A(k - H, y + 5), A(k - H + .7, y - 9)]), w=w)

    def shin(k):
        a = k + 1.3
        v.shape(smooth([A(a - .14, 1520), A(a + .14, 1520), A(a + .3, 1700), A(a + .24, 1950), A(a + .12, 2105), A(a - .12, 2105), A(a - .24, 1950), A(a - .3, 1700)], True), base=DARK, shade=8, outline=2.4)

    def knee(k):                     # one kneecap, from the inside of the front round to the side
        a = k + H - .12
        v.shape(smooth([A(a - .95, 1462), A(a - .5, 1441), A(a + .1, 1438), A(a + .65, 1450), A(a + .98, 1476), A(a + .9, 1508), A(a + .5, 1530), A(a - .15, 1534), A(a - .75, 1520), A(a - 1.05, 1494)], True), shade=14, outline=3.6,
                strands=[smooth([A(a - .6, 1474), A(a, 1462), A(a + .6, 1475)]), smooth([A(a - .4, 1510), A(a, 1517), A(a + .4, 1509)])])
    for f in (lines, back, shin, knee):
        around(v, f)
    return v.done()


CHART = {"trunk": trunk, "neck": neck, "head": head, "arm": arm, "leg": leg}


def make(name):
    t = time.time()
    if name in CHART:
        im = np.asarray(CHART[name](), np.float32)
    else:                            # the approved drawings hardly ever change: kept until their scripts do
        age = max(os.path.getmtime(q.__file__) for q in (M, D))
        keep = os.path.join(tempfile.gettempdir(), f"mimic_view_{name}_{int(age)}.npy")
        if not os.path.exists(keep):
            np.save(keep, np.asarray(D.part(name), np.uint8))
        im = np.load(keep).astype(np.float32)
    return name, im, time.time() - t


def pick(im, x, y):                  # smooth lookup in a picture
    x, y = np.clip(x, 0, im.shape[1] - 1.01), np.clip(y, 0, im.shape[0] - 1.01)
    i, j = x.astype(int), y.astype(int)
    f, g = (x - i)[:, None], (y - j)[:, None]
    return (im[j, i] * (1 - f) + im[j, i + 1] * f) * (1 - g) + (im[j + 1, i] * (1 - f) + im[j + 1, i + 1] * f) * g


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def tubes(pts, radii, q):            # distance outside a tube through these points
    p = smooth(pts, n=10); r = np.interp(np.linspace(0, 1, len(p)), np.linspace(0, 1, len(radii)), radii)
    return np.min([np.linalg.norm(q - a, axis=1) - b for a, b in zip(p, r)], axis=0)


def colour(P, N, im):
    x, y, d = P[:, 0], P[:, 1], P[:, 2]
    ax = np.abs(x)

    def chart(n, lx=None):
        c = C[n]
        yy = np.clip(y, c.ys[0], c.ys[-1])
        a, r = c.angle(ax, yy, d), c.r(yy)
        if not c.limb:
            return pick(im[n], a * r - 250 + M.CX, y + M.TOP), a
        one = pick(im[n], a * r + M.CX, y + M.TOP)
        two = pick(im[n], (a - np.sign(a) * 2 * math.pi) * r + M.CX, y + M.TOP)
        w = (.5 * step(math.pi - .3, math.pi, np.abs(a)))[:, None]
        return one * (1 - w) + two * w, a

    def view(n, h):
        a, b = D.VIEWS[n]
        return pick(im[n], h - a, y - D.Y0)

    q = np.stack([ax, y, d], 1)
    s_arm = np.minimum(C["arm"].out(ax, y, d), tubes(*[np.array(SHOULDER[0], float), SHOULDER[1]], q))
    s_arm = np.where(ax < 130, 999, s_arm)
    s = {"trunk": np.where(y > 1160, 999, C["trunk"].out(ax, y, d)), "neck": C["neck"].out(ax, y, d), "head": C["head"].out(ax, y, d), "arm": s_arm}
    names = list(s)
    S = np.stack([s[n] for n in names], 1)
    order = np.sort(S, 1)
    best = np.argmin(S, 1)
    # seat and lower belly end, legs begin
    ta = C["trunk"].angle(ax, np.clip(y, 248, 1140), d)
    yb = np.interp(ta, [0, .5, 1.1, 1.45, 1.8, 2.2, 2.7, 3.14], [1052, 1044, 1030, 1064, 1104, 1108, 1098, 1072])
    legs = (y > yb) & (ax < 230)
    best = np.where(legs, 4, np.where((y > 700) & (ax < 200), 0, best))
    names.append("leg")
    out = np.zeros_like(P)
    for i, n in enumerate(names):
        m = best == i
        out[m] = chart(n)[0][m]
    # surfaces that face straight up would smear the lines: plain muscle there
    w = (step(.55, .85, -N[:, 1]) * (best == 0) * (y < 420))[:, None]
    out = out * (1 - w) + np.array(M.RED, np.float32) * (1.08 + .05 * np.sin(x * .21 + d * .05) * np.sin(d * .17))[:, None] * w
    crease = np.where(y < 640, order[:, 1] - order[:, 0], 99)
    crease = np.where(ax > 235, 99, crease) * (1 + 2.2 * step(0, 50, d))
    crease = np.minimum(crease, np.where(ax < 200, np.abs(y - yb) * 1.2, 99))
    # collar
    dc = tubes(np.array(COLLAR, float), [10, 12, 13, 13, 13, 13], q)
    band = (1 - step(2.5, 4, dc)) * (best != 3)
    out = out * (1 - band[:, None]) + np.array(DARK, np.float32) * (.9 + .2 * step(-6, 6, -dc))[:, None] * band[:, None]
    crease = np.where((best != 3) & (dc < 14), np.abs(dc - 3.5) * 1.3, crease)
    wob = 1 + .35 * np.sin(x * .11 + y * .07) + .25 * np.sin(y * .19 - d * .13)
    line = 1 - step(1.6 * wob, 3.6 * wob, crease)
    soft = np.exp(-crease / 9) * .28 * (1 - .7 * w[:, 0])
    out = out * (1 - soft[:, None])
    out = out * (1 - .9 * line[:, None]) + np.array(M.INK, np.float32) * .9 * line[:, None]
    # the drawn face, fading out towards the sides
    ha = C["head"].angle(ax, np.clip(y, -32, 298), d)
    w = ((1 - step(.85, 1.3, ha)) * step(-24, 10, y) * (best == 2))[:, None]
    out = out * (1 - w) + view("front", x) * w
    # hands and feet: the drawings, only where the skin faces them
    for m, parts in ((step(1395, 1440, y) * (ax > 250), (("front", x, -N[:, 2]), ("back", -x, N[:, 2]))),
                     (step(2075, 2120, y) * (ax < 230), (("front", x, -N[:, 2]), ("back", -x, N[:, 2] - .3), ("side", d, np.abs(N[:, 0]))))):
        base = np.tile(np.array(M.RED, np.float32) * 1.03, (len(P), 1))
        tot = np.zeros(len(P)); mix = np.zeros_like(P)
        for n, h, f in parts:
            t = step(.3, .75, f)
            mix += view(n, h) * t[:, None]; tot += t
        t = np.clip(tot, 0, 1)[:, None]
        z = base * (1 - t) + mix / np.maximum(tot, 1e-6)[:, None] * t
        out = out * (1 - m[:, None]) + z * m[:, None]
    return out


def paint(job):
    P, N, names, file = job
    im = {n: np.load(f"{file}_{n}.npy", mmap_mode="r") for n in names}
    return colour(P, N, im)


if __name__ == "__main__":
    t0 = time.time()
    J = np.load(sys.argv[1])
    with ProcessPoolExecutor(5) as ex:           # the eight pictures at the same time
        res = list(ex.map(make, ["trunk", "leg", "arm", "front", "back", "head", "side", "neck"]))
    im = {n: a for n, a, _ in res}
    print("pictures", {n: round(t, 1) for n, _, t in res}, "%.1f s" % (time.time() - t0), flush=True)
    if len(sys.argv) > 2:
        for n in CHART:
            Image.fromarray(im[n].astype(np.uint8)).save(os.path.join(sys.argv[2], "chart_" + n + ".png"))
    # which point of the body is at each pixel of the skin
    uv, co, no = J["uv"] * SIZE, J["co"], J["no"]
    uv[..., 1] = SIZE - uv[..., 1]
    P = np.zeros((SIZE, SIZE, 3), np.float32); N = np.zeros_like(P); have = np.zeros((SIZE, SIZE), np.uint8)
    for t in range(len(uv)):
        a, b, c = uv[t]
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        x0, y0 = np.maximum(np.floor(uv[t].min(0) - 1).astype(int), 0); x1, y1 = np.minimum(np.ceil(uv[t].max(0) + 1).astype(int), SIZE - 1)
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        w1 = ((gx - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (gy - a[1])) / det
        w2 = ((b[0] - a[0]) * (gy - a[1]) - (gx - a[0]) * (b[1] - a[1])) / det
        w = np.stack([1 - w1 - w2, w1, w2], -1)
        ok = (w > -1e-6).all(-1)
        near = (w > -.06).all(-1) & (have[y0:y1 + 1, x0:x1 + 1] == 0)        # a little over the edge, unless taken
        for m, k in ((near, 4 if J["inside"][t] else 1), (ok, 3 if J["inside"][t] else 2)):
            P[y0:y1 + 1, x0:x1 + 1][m] = w[m] @ co[t]; N[y0:y1 + 1, x0:x1 + 1][m] = w[m] @ no[t]; have[y0:y1 + 1, x0:x1 + 1][m] = k
    print("map %.1f s, %d%% used" % (time.time() - t0, 100 * (have > 0).mean()), flush=True)
    m = have > 0
    p, n = P[m], N[m]
    n = n / np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
    file = os.path.join(tempfile.gettempdir(), "mimic_chart")
    for k, a in im.items():
        np.save(f"{file}_{k}.npy", a)
    with ProcessPoolExecutor(4) as ex:
        cols = np.concatenate(list(ex.map(paint, [(p[i:i + 150000], n[i:i + 150000], list(im), file) for i in range(0, len(p), 150000)])))
    out = np.zeros((SIZE, SIZE, 3), np.float32) + np.array(M.RED, np.float32)
    out[m] = cols
    out[have >= 3] = (12, 2, 2)
    known = m.copy()
    for _ in range(6):               # colour a few pixels past every edge
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1)) & ~known
            out[k] = np.roll(out, (dy, dx), (0, 1))[k]; known |= k
    sheet = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    sheet.paste(M.RED, (0, SIZE - 118, SIZE, SIZE))
    for ex_, ey, u in EYES:
        gx, gy = np.meshgrid(np.arange(-55, 55) + .5, np.arange(-55, 55) + .5)
        rx, ry = (31, 41) if ex_ < 0 else (23, 34)
        r, a = np.hypot(gx / rx, gy / ry), np.arctan2(gy, gx)
        rough = .035 * np.sin(a * 7 + 1) + .025 * np.sin(a * 13) + .02 * np.sin(a * 29 + 2)
        rough = rough * .45
        size = .54 if ex_ < 0 else .6
        c = np.array((226, 208, 204)) * (1 - .1 * (np.sin(a * 23) * np.sin(r * 9) > .55))[..., None]     # white with faint sketch strokes
        ring = (step(.8, .98, r + rough) * .55 + (1 - step(size, size + .13, r + rough)) * .6)[..., None]
        c = c * (1 - ring) + np.array((60, 30, 28)) * ring
        hole = (1 - step(size - .03, size + .04, r + rough))[..., None]
        c = c * (1 - hole) + np.array((6, 4, 4)) * hole
        sheet.paste(Image.fromarray(c.astype(np.uint8)), (u - 55, SIZE - 60 - 55))
    for i, c in enumerate(((196, 148, 78), (110, 30, 22), (12, 2, 2), M.INK)):
        sheet.paste(c, (675 + i * 60, SIZE - 85, 725 + i * 60, SIZE - 35))
    sheet.save(os.path.join(M.OUT, "mimic_skin.png"))
    print("skin written, %.1f s" % (time.time() - t0))
