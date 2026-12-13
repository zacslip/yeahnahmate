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

# Raid card badges: original line art drawn here (no game art), gold on dark, one per raid kind.
# ui.py picks one by the raid's title or channel (onyxia / hyjal / barrow), else the swords.
# A grey copy of each for finished raids. Drawn 4x and scaled down for smooth edges.
import math  # noqa: E402

BADGE = 64
GOLD, GOLD_DIM, PANEL, RIM = "#E6C35C", "#8C8C8C", "#1E1E1E", "#3A3A3A"


def badge(draw_art, colour):
    k = 4
    n = BADGE * k
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, n - 1, n - 1), radius=14 * k, fill=PANEL, outline=RIM, width=k)
    draw_art(d, n, k, colour)
    return im.resize((BADGE, BADGE), Image.LANCZOS)


def art_dragon(d, n, k, c):
    """A dragon's wing, filled, with its finger bones and deep scallops: Onyxia."""
    P = lambda x, y: (n * x, n * y)  # noqa: E731

    def curve(p0, p1, p2, steps=12):                                   # a quadratic curve through p1
        return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
                 (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1])
                for t in (i / steps for i in range(steps + 1))]
    shoulder, wrist = P(0.20, 0.80), P(0.44, 0.18)
    arm = curve(shoulder, P(0.18, 0.34), wrist)
    tips = [P(0.88, 0.14), P(0.92, 0.42), P(0.80, 0.66), P(0.58, 0.82)]
    outline = arm + curve(wrist, P(0.66, 0.10), tips[0])[1:]
    for a, b in zip(tips, tips[1:]):                                   # the membrane sags between tips
        mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        sag = (mx + (wrist[0] - mx) * 0.42, my + (wrist[1] - my) * 0.42)
        outline += curve(a, sag, b)[1:]
    outline += curve(tips[-1], P(0.42, 0.66), shoulder)[1:]
    d.polygon(outline, fill=c)
    for t in tips:                                                     # finger bones, in the panel colour
        d.line(curve(wrist, ((wrist[0] + t[0]) / 2, (wrist[1] + t[1]) / 2 - n * 0.03), t), fill=PANEL,
               width=int(1.5 * k), joint="curve")
    d.line(arm, fill=PANEL, width=int(1.5 * k), joint="curve")
    d.polygon([P(0.40, 0.20), P(0.38, 0.06), P(0.50, 0.17)], fill=c)  # the claw on the wrist


def art_mountain(d, n, k, c):
    """A mountain with a great tree standing on its peak: Hyjal Summit."""
    P = lambda x, y: (n * x, n * y)  # noqa: E731
    w = int(2.2 * k)
    d.polygon([P(0.10, 0.84), P(0.42, 0.50), P(0.52, 0.58), P(0.62, 0.48), P(0.90, 0.84)], fill=c)
    d.polygon([P(0.42, 0.50), P(0.36, 0.60), P(0.46, 0.58), P(0.52, 0.58)], fill=PANEL)   # snow line
    d.line([P(0.58, 0.49), P(0.58, 0.30)], fill=c, width=int(3 * k))                        # the trunk
    d.line([P(0.58, 0.40), P(0.50, 0.33)], fill=c, width=w)
    d.line([P(0.58, 0.38), P(0.66, 0.31)], fill=c, width=w)
    for cx, cy, r in ((0.58, 0.18, 0.11), (0.45, 0.25, 0.08), (0.71, 0.25, 0.08), (0.52, 0.14, 0.07),
                      (0.65, 0.14, 0.07)):                              # the canopy, filled
        d.ellipse((n * (cx - r), n * (cy - r), n * (cx + r), n * (cy + r)), fill=c)


def art_crypt(d, n, k, c):
    """A crypt doorway under an arch, steps going down: Barrow Deeps."""
    w = int(2.2 * k)
    x0, x1, base, spring = n * 0.24, n * 0.76, n * 0.80, n * 0.46
    r = (x1 - x0) / 2
    d.arc((x0, spring - r, x1, spring + r), 180, 360, fill=c, width=w)
    d.line([(x0, spring), (x0, base)], fill=c, width=w)
    d.line([(x1, spring), (x1, base)], fill=c, width=w)
    ix0, ix1 = n * 0.36, n * 0.64
    ir = (ix1 - ix0) / 2
    d.arc((ix0, n * 0.52 - ir, ix1, n * 0.52 + ir), 180, 360, fill=c, width=int(1.4 * k))
    d.line([(ix0, n * 0.52), (ix0, base)], fill=c, width=int(1.4 * k))
    d.line([(ix1, n * 0.52), (ix1, base)], fill=c, width=int(1.4 * k))
    for i, y in enumerate((0.62, 0.69, 0.76)):                                         # steps down into it
        inset = 0.02 + i * 0.025
        d.line([(ix0 + inset * n, y * n), (ix1 - inset * n, y * n)], fill=c, width=int(1.2 * k))
    d.line([(n * 0.14, base), (n * 0.86, base)], fill=c, width=w)
    top = spring - r
    d.polygon([(n * 0.45, top - n * 0.07), (n * 0.55, top - n * 0.07), (n * 0.52, top + n * 0.02),
               (n * 0.48, top + n * 0.02)], fill=c)                                    # the keystone


def art_swords(d, n, k, c):
    """Two crossed swords: any other raid."""
    w = int(2.6 * k)
    for s in (1, -1):
        a = math.radians(45 if s == 1 else 135)
        cx, cy = n * 0.5, n * 0.52
        tip = (cx + math.cos(a) * n * 0.34, cy - math.sin(a) * n * 0.34)
        hilt = (cx - math.cos(a) * n * 0.22, cy + math.sin(a) * n * 0.22)
        d.line([hilt, tip], fill=c, width=w)
        gx, gy = cx - math.cos(a) * n * 0.14, cy + math.sin(a) * n * 0.14            # cross guard
        px, py = -math.sin(a) * n * 0.09, -math.cos(a) * n * 0.09
        d.line([(gx + px, gy + py), (gx - px, gy - py)], fill=c, width=w)
        pr = n * 0.035
        d.ellipse((hilt[0] - pr, hilt[1] - pr, hilt[0] + pr, hilt[1] + pr), fill=c)


for kind, fn in {"onyxia": art_dragon, "hyjal": art_mountain, "barrow": art_crypt, "raid": art_swords}.items():
    badge(fn, GOLD).save(os.path.join(OUT, f"badge_{kind}.png"), optimize=True)
    badge(fn, GOLD_DIM).save(os.path.join(OUT, f"badge_{kind}_past.png"), optimize=True)
print("wrote badges")


# Round choice buttons (one of a few, e.g. how often to read), matching the tick boxes.
def radio(fill, border, dot=None):
    k = 4
    n = BOX * k
    im = Image.new("RGBA", (n + GAP * k, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((k, k, n - k - 1, n - k - 1), fill=fill, outline=border, width=2 * k)
    if dot:
        r = 4.5 * k
        d.ellipse((n / 2 - r, n / 2 - r, n / 2 + r, n / 2 + r), fill=dot)
    return im.resize((BOX + GAP, BOX), Image.LANCZOS)


for name, args in {"radio_off": ("#202020", "#808080"), "radio_off_hover": ("#2E2E2E", "#BDBDBD"),
                   "radio_on": ("#202020", "#E6C35C", "#E6C35C"),
                   "radio_on_hover": ("#2E2E2E", "#F0D27A", "#F0D27A")}.items():
    radio(*args).save(os.path.join(OUT, f"{name}.png"), optimize=True)
print("wrote choice buttons")
