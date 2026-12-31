"""Entity 002's YouTube thumbnail (1280x720) and the wide banner for posts (1920x1080), from the pieces of the title card.
  py tools/video/thumb_mimic.py        writes both into content/Video (git-ignored)"""
import os
from PIL import Image, ImageDraw
import scene as S
import thumbnail as T

OUT = os.path.join(S.ROOT, "content", "Video")


def words(text, size, fill, stroke):
    f = S.font("Anton-Regular", size)
    im = Image.new("RGBA", (1500, size * 2))
    ImageDraw.Draw(im).text((750, size), text, font=f, fill=fill, anchor="mm", stroke_width=stroke, stroke_fill=(6, 7, 12, 255))
    return im.crop(im.getbbox())


def thumb(L):
    base = L["sky"].copy()
    glow = L["moonlit"].resize((round(S.W * 1.5), round(S.H * 1.5)), Image.NEAREST)
    S.paste(base, glow, 1090 - (S.MX - S.W / 2) * 1.5, 432)
    base.alpha_composite(L["fence"])
    big = Image.new("RGBA", (1400, 1400))
    T.mimic(big, 1010, 700, 1300, px=4, mist=False)
    big = big.crop(big.getbbox())
    S.paste(base, big, 1130, 40 + big.height / 2)       # its legs run out of the picture
    S.paste(base, L["badge"], 200, 170, 0.62)
    for text, size, fill, y in (("ENTITY 002", 110, (238, 232, 214, 255), 430), ("THE MIMIC", 220, (226, 40, 44, 255), 620)):
        im = words(text, size, fill, 12)
        S.paste(base, im, 60 + im.width / 2, y)
    base.alpha_composite(L["vignette"])
    return base.convert("RGB").resize((1280, 720), Image.LANCZOS)


if __name__ == "__main__":
    S.start()
    thumb(S.LAYERS).save(os.path.join(OUT, "youtube_thumbnail_entity_002.jpg"), quality=93)
    Image.fromarray(S.frame(S.LAYERS, "intro2", 11.5)).save(os.path.join(OUT, "discord_banner_entity_002_1920x1080.png"))
