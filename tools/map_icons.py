# The Zone Manager's two map icons (owner, 2027-01-01): the Mimic's smiling fleshy face and the Weeping Angel with its hands before its face, as
# 20 x 20 pixel art. Writes common/media/ui/fmg_titd_zones/<name>.png, and content/sprites/mapicon_<name>.png, enlarged, for the Workbench.
import os
from PIL import Image
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
def rgb(h): return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)
MIMIC = ({"o": "2a0503", "r": "a81c10", "R": "d0402a", "d": "6e0f08", "w": "f6ebe6", "k": "0a0404", "t": "efc980"}, """
......oooooooo......
....oorRRRRRrroo....
...orRRrrrRRRrrdo...
..orRrrdrrrRrrrrdo..
..orwwwwrrrrwwwrdo..
.orwwwwwwrrwwwwwrdo.
.orwwkkwwrrwwkkwrdo.
.orwwkkwwddwwkkwrdo.
.orrwwwwrddrwwwrrdo.
.ordrrrrrrrrrrrrddo.
.okkrrrrrrrrrrrrkko.
.okkktrtrtrtrtrkkko.
.orkktktktktktktkdo.
.orkkkkkkkkkkkkkkdo.
..orkkkkkkkkkkkkdo..
..orkktktktktktkdo..
...ordtktktktkddo...
....oorddddddroo....
......oorrrroo......
........oooo........
""")
HALF = ({"o": "1b1f23", "s": "a3abb0", "S": "dfe4e6", "g": "79838a", "k": "262c31"}, """
.ooo....oo
oSSso.ooSS
oSsssooSSs
oSssgoSSsg
osssoSSsgk
ossgoSsgkk
osssoSkkkk
osgsoSkkkk
ossgoSSkSk
osgsoSSkSk
ossgoSSSSk
.osgsoSSSk
.ossgoSSSo
..osgoosSo
..osgsosSo
...oogosSo
...ossosSo
..osssosso
..ossggogo
..oooooooo
""")
def grid(art):
    colours, text = art
    rows = [r for r in text.split("\n") if r]
    return colours, rows
def draw(colours, rows):
    assert len(rows) == 20 and all(len(r) == 20 for r in rows), [len(r) for r in rows]
    im = Image.new("RGBA", (20, 20))
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            if c != ".": im.putpixel((x, y), rgb(colours[c]))
    return im
c, rows = grid(HALF)
rows = [r + "".join({"S": "s"}.get(q, q) if x < 4 else q for x, q in reversed(list(enumerate(r)))) for r in rows]      # light from the left
pics = {"mimic": draw(*grid(MIMIC)), "angel": draw(c, rows)}
out = os.path.join(ROOT, "FMGThingsInTheDark/common/media/ui/fmg_titd_zones")
os.makedirs(out, exist_ok=True)
for name, im in pics.items():
    im.save(os.path.join(out, name + ".png"))
    big = Image.new("RGBA", (560, 340), (214, 205, 176, 255))                   # on the map's paper colour: enlarged, and as in the game (20 px)
    big.alpha_composite(im.resize((300, 300), Image.NEAREST), (20, 20))
    def put(x, y, k, there):
        p = im.resize((20 * k, 20 * k), Image.NEAREST)
        if not there: p.putalpha(p.getchannel("A").point(lambda a: a * 55 // 100))
        if there: big.paste((233, 196, 92, 255), (x - 2, y - 2, x + 20 * k + 2, y + 20 * k + 2)); big.paste((27, 30, 33, 255), (x - 1, y - 1, x + 20 * k + 1, y + 20 * k + 1))
        big.alpha_composite(p, (x, y))
    put(360, 60, 1, True); put(420, 60, 1, False); put(360, 120, 3, True); put(450, 120, 3, False)
    big.save(os.path.join(ROOT, "content/sprites/mapicon_" + name + ".png"))
