"""Turns the guild crest (tools/art/crest.png, the author's own image) into the game textures the addon uses.
WoW needs power-of-two sizes and reads TGA, so: crest.tga (128) for the window header and welcome box,
crest32.tga (32) for the pop-ups, and crestmini.tga (64): the owl cut in close, for the minimap button
and the AddOns list icon, where the whole crest is too small to make out.
Run: python tools/art/make_crest.py   (needs Pillow)"""
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "YeahNahMate", "Media")
src = Image.open(os.path.join(HERE, "crest.png")).convert("RGBA")
for name, size in (("crest.tga", 128), ("crest32.tga", 32)):
    src.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, name))
    print("wrote", name, size)
src.crop((76, 72, 174, 170)).resize((64, 64), Image.LANCZOS).save(os.path.join(OUT, "crestmini.tga"))
print("wrote crestmini.tga 64")
# crestowl.tga (64): the owl alone, centred, no shield rim showing, for the counts beside recipes on
# the game's profession window (UI/ProfTab.lua, 13 Dec).
src.crop((68, 85, 166, 183)).resize((64, 64), Image.LANCZOS).save(os.path.join(OUT, "crestowl.tga"))
print("wrote crestowl.tga 64")

# crestglow.tga (64): the whole crest with a soft gold glow round it, for our tab on the game's
# profession window (UI/ProfTab.lua, 13 Dec): the crest a little smaller than the image, the glow in
# the space round it.
from PIL import ImageFilter
CREST, GLOW_SIZE = 50, 64
crest = src.resize((CREST, CREST), Image.LANCZOS)
canvas = Image.new("RGBA", (GLOW_SIZE, GLOW_SIZE), (0, 0, 0, 0))
at = ((GLOW_SIZE - CREST) // 2, (GLOW_SIZE - CREST) // 2)
shape = Image.new("L", (GLOW_SIZE, GLOW_SIZE), 0)
shape.paste(crest.split()[3], at)
halo = shape.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(4))
halo = halo.point(lambda a: min(255, int(a * 1.6)))
glow = Image.new("RGBA", (GLOW_SIZE, GLOW_SIZE), (255, 205, 90, 0))
glow.putalpha(halo)
canvas = Image.alpha_composite(canvas, glow)
canvas.alpha_composite(crest, at)
canvas.save(os.path.join(OUT, "crestglow.tga"))
print("wrote crestglow.tga 64")
