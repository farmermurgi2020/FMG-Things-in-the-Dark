"""FMG Things in the Dark - the Angel's body as measured in the four sprites: wings, robe, hood. Used by the level
pictures (angel_profiles_geo.py) and the 3D model (angel_model3d.py). exec with M = the angel_models namespace set.
"""
import math

import bmesh
import numpy as np
from mathutils import Vector

# The wings and hood as measured in the sprites (tiles, figure on the ground). The same spot of a wing was read off in
# three or four sprites; the old fitted wing was a flat board. Rows from the top tip down: inner edge, outer edge, each
# as (x + y, x - y, z) of the figure's left wing - the two numbers the sprites show directly - and how far the middle
# bows to the back.
WING = [
    ((0.315, -0.06, 1.680), (0.340, -0.05, 1.680), 0.000), ((0.268, -0.09, 1.645), (0.435, 0.02, 1.640), 0.008),
    ((0.290, -0.14, 1.510), (0.520, 0.10, 1.525), 0.020), ((0.250, -0.14, 1.455), (0.545, 0.13, 1.440), 0.030),
    ((0.150, -0.15, 1.400), (0.555, 0.15, 1.350), 0.040), ((0.120, -0.15, 1.250), (0.550, 0.16, 1.200), 0.045),
    ((0.120, -0.14, 1.070), (0.510, 0.16, 1.070), 0.045), ((0.130, -0.12, 0.940), (0.465, 0.15, 0.940), 0.035),
    ((0.170, -0.06, 0.820), (0.390, 0.12, 0.820), 0.020), ((0.240, 0.04, 0.720), (0.300, 0.08, 0.715), 0.005),
]
HOOD_C, HOOD_SIZE = (0.0, -0.04, 1.41), (0.116, 0.120, 0.145)
# the robe's width in the sprites: height -> half width seen from a corner
ROBE_Z = [-0.03, 0.02, 0.07, 0.12, 0.20, 0.31, 0.46, 0.66]
ROBE_W = [0.460, 0.425, 0.365, 0.332, 0.308, 0.286, 0.262, 0.240]
# vanilla's figure stands 2.5 px left of the tile's middle in all four sprites; our arms and heads were drawn around the
# middle. So each part knows the column it was drawn around, and the parts move over to meet the body.
BODY_X, PART_X = 61.5, 64.0
PART_SHIFT = Vector(((PART_X - BODY_X) / 64, 0, 0))


def curve(rows, n):
    """Smooth line through the rows (Catmull-Rom), n steps between two."""
    r = np.array(rows, float)
    out = []
    for i in range(len(r) - 1):
        a, b, c, d = r[max(i - 1, 0)], r[i], r[i + 1], r[min(i + 2, len(r) - 1)]
        for k in range(n):
            q = k / n
            out.append(0.5 * (2 * b + (c - a) * q + (2 * a - 5 * b + 4 * c - d) * q * q + (3 * b - a - 3 * c + d) * q ** 3))
    return np.array(out + [r[-1]])


def wing(bm, side, nu=20):
    xyz = lambda e: ((e[0] + e[1]) / 2, (e[0] - e[1]) / 2, e[2])
    rows = curve([xyz(i) + xyz(o) + (b,) for i, o, b in WING], 6)
    sheets = []
    for face in (1, -1):                              # back and front of the wing
        grid = []
        for j, r in enumerate(rows):
            end = min(1.0, (min(j, len(rows) - 1 - j) + 0.3) / 4) ** 0.5       # rounded at both tips
            line = []
            for i in range(nu + 1):
                u = i / nu
                p = r[:3] * (1 - u) + r[3:6] * u
                rim = math.sin(math.pi * u) ** 0.4 if 0 < u < 1 else 0.0
                p[1] += 4 * u * (1 - u) * r[6] + face * (0.014 + 0.014 * u) * rim * end
                line.append(bm.verts.new((p[0] * side, p[1], p[2])))
            grid.append(line)
        sheets.append(grid)
        for a, b in zip(grid, grid[1:]):
            for i in range(nu):
                q = (a[i], a[i + 1], b[i + 1], b[i])
                bm.faces.new(q if face * side > 0 else q[::-1])           # looking outwards
    k, w = sheets
    rim = [(j, 0) for j in range(len(rows))] + [(len(rows) - 1, i) for i in range(1, nu + 1)] \
        + [(j, nu) for j in range(len(rows) - 2, -1, -1)] + [(0, i) for i in range(nu - 1, 0, -1)]
    for (a, b), (c, d) in zip(rim, rim[1:] + rim[:1]):
        bm.faces.new((k[a][b], k[c][d], w[c][d], w[a][b]))
    bmesh.ops.remove_doubles(bm, verts=[v for g in sheets for l in g for v in l], dist=1e-5)


def robe(bm):
    M["robe"](bm)
    prof = [(0.0, 0.270, 0.240), (0.04, 0.255, 0.225), (0.18, 0.215, 0.185), (0.42, 0.180, 0.145), (0.58, 0.155, 0.118)]
    zs, was = [q[0] * M["FIG_H"] for q in prof], [1.08 * math.hypot(q[1], q[2]) for q in prof]
    for v in bm.verts:
        if v.co.z < ROBE_Z[-1]:
            k = np.interp(v.co.z, ROBE_Z, ROBE_W) / np.interp(v.co.z, zs, was)
            v.co.x *= k
            v.co.y *= k
            if v.co.z < 0.1:
                v.co.z -= 0.03 * (1 - max(0.0, v.co.z) / 0.1)


def hooded_head(bm):
    c = Vector(HOOD_C)
    M["ellipsoid"](bm, c + Vector((0, -0.025, -0.05)), (0.07, 0.075, 0.105), segs=20, rings=14)
    nu, nv, end = 72, 40, math.pi * 0.86              # a shell from the crown to the neck, with an arched opening
    grid = []
    for j in range(nv + 1):
        th = end * j / nv
        row = []
        for i in range(nu):
            ph = 2 * math.pi * i / nu - math.pi / 2     # i = 0 looks forward
            x, y = HOOD_SIZE[0] * math.sin(th) * math.cos(ph), HOOD_SIZE[1] * math.sin(th) * math.sin(ph)
            z = HOOD_SIZE[2] * math.cos(th) + 0.02 * max(0.0, 1 - th / (math.pi * 0.35))
            f = max(0.0, -y) / HOOD_SIZE[1]             # the brim comes to a point in front of the face
            y -= 0.085 * f * min(1.0, max(0.0, (z + 0.07) / 0.12)) * max(0.0, 1 - abs(x) / 0.16)
            row.append(bm.verts.new(c + Vector((x, y, z))))
        grid.append(row)
    for j in range(nv):
        th = end * (j + 0.5) / nv
        for i in range(nu):
            d = 360 * (i + 0.5) / nu
            d = min(d, 360 - d) / 54
            if d < 1 and th > math.pi * (0.30 + 0.22 * (1 - math.sqrt(1 - d * d))):
                continue
            bm.faces.new((grid[j][i], grid[j][(i + 1) % nu], grid[j + 1][(i + 1) % nu], grid[j + 1][i]))
    M["tube"](bm, [c + Vector((0.01, 0.03, -0.03)), Vector((0, 0.03, 1.30)), Vector((0, 0.03, 0.80 * M["FIG_H"]))],
              [0.10, 0.14, 0.17], segs=20, squash=0.8)
