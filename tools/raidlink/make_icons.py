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

# Tick boxes for the dark theme (theme.py): a real tick, not Tk's X (an X reads as "no").
# Drawn 4x and scaled down for smooth edges. Colours from theme.C.
from PIL import ImageDraw  # noqa: E402

BOX = 20
GAP = 8                         # clear space after the box, before its text


def box(fill, border, tick=None):
    k = 4
    n = BOX * k
    im = Image.new("RGBA", (n + GAP * k, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((k, k, n - k - 1, n - k - 1), radius=4 * k, fill=fill, outline=border, width=2 * k)
    if tick:
        d.line([(5 * k, 10 * k), (8.5 * k, 13.5 * k), (15 * k, 6.5 * k)], fill=tick, width=int(2.4 * k), joint="curve")
    return im.resize((BOX + GAP, BOX), Image.LANCZOS)


for name, args in {"check_off": ("#202020", "#808080"), "check_off_hover": ("#2E2E2E", "#BDBDBD"),
                   "check_on": ("#E6C35C", "#E6C35C", "#1A1A1A"),
                   "check_on_hover": ("#F0D27A", "#F0D27A", "#1A1A1A")}.items():
    box(*args).save(os.path.join(OUT, f"{name}.png"), optimize=True)
print("wrote tick boxes")
