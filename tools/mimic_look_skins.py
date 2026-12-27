# Skins for the drafts of the Mimic's look (tools/mimic_look.py): "now" = the skin in the game, "shadow" = black with a trace of its lines,
# "glow" = only what shines (small eyes, teeth), black everywhere else. "blood" = dark blood red, its big eyes ("bloodglow" = what shines),
# "blood2" = the same with the small eyes of the shadow.
import os, sys, numpy as np
from PIL import Image
out = sys.argv[1]; os.makedirs(out, exist_ok=True)
im = Image.open(os.path.join(os.path.dirname(__file__), "../content/sprites/mimic_skin.png")).convert("RGB")
S = im.size[0]; a = np.asarray(im).astype(np.float32)
im.save(out + "/skin_now.png")
lit = np.clip(a[..., 0] / 140, 0, 1)[..., None] ** 1.6
rng = np.random.default_rng(3)                            # torn, hand-drawn grey streaks along the limbs, as in the owner's picture
streak = np.repeat(np.repeat(rng.random((S // 64, S // 4)), 64, 0), 4, 1)[:S, :S]
streak = np.asarray(Image.fromarray((streak * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC)) / 255
sh = np.array((2, 2, 3)) + lit * (np.array((7, 7, 9)) + 15 * np.clip((streak - .72) / .28, 0, 1)[..., None])
gl = np.zeros_like(a)
yy, xx = np.mgrid[0:S, 0:S] + .5
for u, r in ((60, 12), (180, 10)):
    d = np.hypot((xx - u) / 1, (yy - (S - 60)) / 1.25)
    m = np.clip((r - d) / 6 + .5, 0, 1)[..., None]
    box = (abs(xx - u) < 57) & (yy > S - 118)
    sh[box] = 4; gl += m * 255; sh = sh * (1 - m) + np.array((250, 252, 255)) * m
sh[S - 90:S - 30, 670:730] = (222, 226, 230); gl[S - 90:S - 30, 670:730] = (200, 205, 210)      # the teeth
# dark blood (owner, 2026-12-27: the red was too bright): wet and dried patches, the drawn lines stay black
def noise(cells, seed):
    r = np.random.default_rng(seed); o = np.zeros((S, S), np.float32)
    for k in range(4): n = cells * 2 ** k; o += np.asarray(Image.fromarray((r.random((n, n)) * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC), np.float32) / 255 / 2 ** k
    return (o - o.min()) / (o.max() - o.min())
wet, dry = noise(24, 4)[..., None], noise(40, 9)[..., None]
bl = lit * (np.array((66, 6, 7)) * (.62 + .62 * wet)) * (1 - .55 * np.clip((dry - .55) / .2, 0, 1)) + np.array((5, 1, 1))
bl2, bg = bl.copy(), np.zeros_like(a)
strip = (yy > S - 118) & (xx < 240)
white = np.clip((a.min(2) - 70) / 110, 0, 1)[..., None] * strip[..., None]           # the big eyes: whites shine, pupils stay holes
bl = np.where(strip[..., None], np.array((8, 1, 1)) * (1 - white) + np.array((255, 244, 226)) * white, bl); bg += white * np.array((255, 244, 226))
bl2 = np.where(strip[..., None], 4, bl2); bl2 = bl2 * (1 - gl.max(2, keepdims=True) * strip[..., None] / 255) + gl * strip[..., None]
for t in (bl, bl2, bg): t[S - 90:S - 30, 670:730] = (240, 226, 196)                    # the teeth, old bone
for k, v in (("shadow", sh), ("glow", gl), ("blood", bl), ("blood2", bl2), ("bloodglow", bg)): Image.fromarray(np.clip(v, 0, 255).astype(np.uint8)).save(out + "/skin_" + k + ".png")
