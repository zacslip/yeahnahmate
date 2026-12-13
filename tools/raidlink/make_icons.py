"""The Raid Link app's icons from the guild crest (tools/art/crest.png, the author's own image).
Small sizes (16-32) use the owl cut in close, like the addon's minimap button, where the whole crest is
too small to make out. Run: python tools/raidlink/make_icons.py   (needs Pillow; the app itself doesn't)"""
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "assets")
src = Image.open(os.path.join(HERE, "..", "art", "crest.png")).convert("RGBA")
owl = src.crop((76, 72, 174, 170))


def icon(n):
    return (owl if n <= 32 else src).resize((n, n), Image.LANCZOS)


os.makedirs(OUT, exist_ok=True)
for n in (16, 32, 48, 64, 128):
    icon(n).save(os.path.join(OUT, f"crest{n}.png"), optimize=True)
sizes = (16, 24, 32, 48, 64, 128, 256)
icon(256).save(os.path.join(OUT, "crest.ico"), sizes=[(n, n) for n in sizes],
               append_images=[icon(n) for n in sizes[:-1]])
print("wrote", sorted(os.listdir(OUT)))
