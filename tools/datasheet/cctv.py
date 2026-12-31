# Makes a picture look like a security camera feed for a data sheet: cold grey, scan lines, noise, torn bands (owner, 2026-12-31).
#   py tools/datasheet/cctv.py <picture> content/Image/mimic_cctv.png     Needs Pillow and numpy.
import sys, numpy as np
from PIL import Image, ImageFilter
src, out = sys.argv[1:3]
W, H = 1564, 716                       # twice the frame on the sheet
im = Image.open(src).convert("RGB"); w, h = im.size
ch = w * H / W; top = h * .03          # full width, from just above the head
im = im.crop((0, int(top), w, int(top + ch))).resize((W // 4, H // 4), Image.LANCZOS).resize((W, H), Image.BICUBIC)
a = np.asarray(im).astype(float) / 255
g = a @ [.62, .28, .10]                # red counts most, or the red body goes black
lo, hi = np.percentile(g, 2), np.percentile(g, 99.6)
g = np.clip((g - lo) / (hi - lo), 0, 1) ** .72
r = np.random.default_rng(2); y = np.arange(H); 
glow = np.asarray(Image.fromarray((g * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(14))) / 255
g = 1 - (1 - g) * (1 - .22 * glow)
# lines pushed sideways, a few torn bands
sh = np.zeros(H, int)
for c, t, s in ((.13, 14, 16), (.71, 10, -22), (.90, 20, 12)): c = int(c * H); sh[c:c + t] = s
sh += np.repeat(r.integers(-1, 2, H // 4 + 1), 4)[:H]
g = np.stack([np.roll(g[i], sh[i]) for i in y])
fine = np.repeat(np.repeat(r.normal(0, 1, (H // 2, W // 2)), 2, 0), 2, 1)
streak = np.asarray(Image.fromarray(r.normal(0, 1, (H // 4, W // 24)).astype("float32")).resize((W, H), Image.BILINEAR))
g = g + .055 * fine + .035 * streak
for c, t in ((.13, 14), (.71, 10), (.90, 20)):
    c = int(c * H); n = np.repeat(r.random((t // 2, W // 6 + 1)), 6, 1)[:, :W]; g[c:c + t] += np.repeat(n > .8, 2, 0) * .3 + .05
g *= np.where(y % 6 < 3, 1.0, .74)[:, None]
yy, xx = np.mgrid[-1:1:H * 1j, -1:1:W * 1j]; g *= np.clip(1.12 - .42 * (xx ** 2 + yy ** 2), 0, 1)
g = np.clip(g, 0, 1)[..., None]
rgb = g ** np.array([1.12, 1.04, .88]) * np.array([.93, .95, 1.0])          # the Angel picture's cold grey
Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("uint8")).save(out)
