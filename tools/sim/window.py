# The painter of window.sh: reads the draw calls window.lua prints. The font is only close to the game's.
import sys, os
from PIL import Image, ImageDraw, ImageFont
MEDIA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../FMGThingsInTheDark/common")
im = Image.new("RGBA", (1330, 760), (214, 205, 176, 255)); clip = None; seen = 0
for line in sys.stdin.read().splitlines():
    if not line.startswith("DRAW\t"): continue
    f = line.split("\t")[1:]; kind = f[0]; x, y, w, h = (float(v) for v in f[1:5]); seen += 1
    if kind == "clip": clip = (int(x), int(y), int(x + w), int(y + h)); continue
    if kind == "unclip": clip = None; continue
    a, r, g, b = (float(v) for v in f[5:9]); col = (int(r * 255), int(g * 255), int(b * 255), int(a * 255))
    direct = clip is None and a >= 1 and kind != "image"          # solid: straight on the picture, a layer of its own is slow
    la = im if direct else Image.new("RGBA", im.size); d = ImageDraw.Draw(la)
    if kind == "rect": d.rectangle([x, y, x + w - 1, y + h - 1], fill=col)
    elif kind == "border": d.rectangle([x, y, x + w - 1, y + h - 1], outline=col)
    elif kind == "line": d.line([x, y, w, h], fill=col, width=int(float(f[9])))
    elif kind == "image": p = Image.open(os.path.join(MEDIA, f[9])).convert("RGBA").resize((int(w), int(h)), Image.NEAREST); p.putalpha(p.getchannel("A").point(lambda q: int(q * a))); la.paste(p, (int(x), int(y)))
    else: d.text((x, y), f[9], fill=col, font=ImageFont.truetype("arial.ttf", int(w * .72)), anchor={"left": "la", "centre": "ma", "right": "ra"}[kind])
    if clip: m = Image.new("L", im.size); ImageDraw.Draw(m).rectangle(clip, fill=255); la = Image.composite(la, Image.new("RGBA", im.size), m)
    if not direct: im.alpha_composite(la)
assert seen, "nothing was drawn"
im.convert("RGB").save(sys.argv[1])
