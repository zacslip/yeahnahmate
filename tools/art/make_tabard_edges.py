"""Draws the ten edges of the guild banner (UI/Tabard.lua), one for each border a guild tabard can have.
All drawn here from scratch, white and grey so the addon can tint them with the guild's own colour.
Each is 128x128 and is stretched over the banner's cloth, which is 74 wide and 69 high.
Run: python tools/art/make_tabard_edges.py   (needs Pillow)"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "YeahNahMate", "Media")
Z = 8                                           # drawn this much bigger, then shrunk
PATH = [(12.4, 6), (12.4, 38), (37, 57.2), (61.6, 38), (61.6, 6)]
HALF = 3.2                                      # half the edge's width


def walk(step):
    """Points along the edge, from the top down each side to the tip, so both sides mirror."""
    for side, mirror in (((0, 1, 2), 1), ((4, 3, 2), -1)):
        pts, carry = [PATH[i] for i in side], 0
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            length, t = math.hypot(x1 - x0, y1 - y0), carry
            while t < length:
                yield x0 + (x1 - x0) * t / length, y0 + (y1 - y0) * t / length, math.atan2(y1 - y0, x1 - x0), mirror
                t += step
            carry = t - length


def edge(style):
    im = Image.new("RGBA", (74 * Z, 69 * Z), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def poly(at, pts, v, outline=70):
        x, y, a, m = at
        q = [((x + u * math.cos(a) - w * m * math.sin(a)) * Z, (y + u * math.sin(a) + w * m * math.cos(a)) * Z) for u, w in pts]
        d.polygon(q, fill=(v, v, v, 255), outline=outline and (outline,) * 3 + (255,), width=3 if outline else 0)

    def line(w, v):
        d.line([(x * Z, y * Z) for x, y in PATH], fill=(v, v, v, 255), width=int(w * Z), joint="curve")

    def oval(cx, cy, rx, ry, n=14):
        return [(cx + rx * math.cos(k * 2 * math.pi / n), cy + ry * math.sin(k * 2 * math.pi / n)) for k in range(n)]

    if style == 0:                              # ribbon
        line(5.1, 80), line(4, 225), line(1.3, 255)
    elif style == 1:                            # feathers
        for at in walk(2.6):
            for s in (1, -1):
                poly(at, [(-2.2, 0), (1.2, s * 3.7), (2.6, s * 2.9), (1.6, 0)], 235 if s > 0 else 190)
        line(.9, 255)
    elif style == 2:                            # leaves
        line(2.2, 150)
        for i, at in enumerate(walk(2.3)):
            s = 1 if i % 2 else -1
            poly(at, [(-2.6, s * -.3), (-1.4, s * 2.6), (1.4, s * 3.9), (3.6, s * 2.6), (3, s * -.2)], 245 if s > 0 else 200)
    elif style == 3:                            # bands
        line(5.1, 60)
        for at in walk(4):
            poly(at, [(-1.6, -2.2), (1.6, -2.2), (1.6, 2.2), (-1.6, 2.2)], 225)
            poly(at, [(-1.2, -1.4), (1, -1.4), (1, -.3), (-1.2, -.3)], 255, None)
    elif style == 4:                            # runes
        line(6.1, 225), line(4, 40)
        for i, at in enumerate(walk(3.6)):
            poly(at, [(-1.4, 0), (0, -1.7), (1.4, 0), (0, 1.7)] if i % 2 else [(-.5, -1.8), (.5, -1.8), (.5, 1.8), (-.5, 1.8)], 240, None)
    elif style == 5:                            # bones
        line(1.7, 205)
        for at in walk(7):
            poly(at, oval(0, 0, 2.7, 2.9), 240)
            poly(at, [(1.6, -1.7), (4, -1.3), (4, 1.3), (1.6, 1.7)], 220)
            for s in (1, -1):
                poly(at, oval(.5, s * 1.15, .85, .75, 8), 25, None)
    else:                                       # studs: hollow squares, cut squares, brackets, teeth
        line(.8, 170)
        for at in walk(6.2):
            if style == 9:
                poly(at, [(-2.4, 2.4), (-2.4, -2.6), (2.6, 2.4)], 240)
                continue
            poly(at, [(-2.2, -2.4), (2.2, -2.4), (2.2, 2.4), (-2.2, 2.4)], 240)
            if style == 6:
                poly(at, [(-1, -1.2), (1, -1.2), (1, 1.2), (-1, 1.2)], 45, None)
            elif style == 7:
                poly(at, [(-2.2, -1.4), (-1.4, -2.2), (2.2, 1.4), (1.4, 2.2)], 45, None)
            else:
                poly(at, [(-2.2, -.7), (2.2, -.7), (2.2, .7), (-2.2, .7)], 45, None)
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    shadow.putalpha(im.getchannel("A").filter(ImageFilter.GaussianBlur(6)).point(lambda a: int(a * .6)))
    shadow.alpha_composite(im)
    return shadow.resize((128, 128), Image.LANCZOS)


if __name__ == "__main__":
    for n in range(10):
        edge(n).save(os.path.join(OUT, "tabard%d.tga" % n))
        print("wrote tabard%d.tga" % n)
    # The soft gold glow behind the round one: the circle is 50 of the 64.
    big = Image.new("L", (256, 256), 0)
    ImageDraw.Draw(big).ellipse((22, 22, 233, 233), fill=255)
    big = big.filter(ImageFilter.GaussianBlur(11)).point(lambda a: min(255, int(a * 1.3)))
    glow = Image.new("RGBA", (64, 64), (255, 205, 90, 0))
    glow.putalpha(big.resize((64, 64), Image.LANCZOS))
    glow.save(os.path.join(OUT, "tabardglow.tga"))
    print("wrote tabardglow.tga")
