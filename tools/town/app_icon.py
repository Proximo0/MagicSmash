#!/usr/bin/env python3
"""Horde & Hearth's app icon: a hearth of fieldstone with a fire burning in it, drawn as pixel art.

    python3 -I tools/town/app_icon.py [REPO_ROOT] [SHEET.png]

Each small size is drawn on its own pixel grid (16, 32, 48, 64: the shapes are the same, the detail is the size's
own, so the 16 px one still reads as a fire in a stone arch); 128, 256 and 512 are the 64 px picture with every
pixel made 2, 4 and 8 px wide, so they stay pixel art. Colours are the village's (tools/town/fx.py's flames,
the fieldstone of tools/char3d/village_models.py). Writes
  realm/client/art/app_icon_<size>.png        16 32 48 64 128 256 512
  realm/client/art/app_icon.png               the 256 px one (Godot's project icon, the Linux window's)
  realm/client/art/app_icon.ico               16 to 256 (the Windows exe)
  realm/packaging/flatpak/icons/io.github.proximo0.HordeAndHearth.png and .svg  (256 px; the svg is the 64 px grid)
and, when asked, a sheet of every size on dark and light ground. Pillow only."""
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
ART = ROOT / "realm/client/art"
FLATPAK = ROOT / "realm/packaging/flatpak/icons/io.github.proximo0.HordeAndHearth"
DRAWN = (16, 32, 48, 64)
SCALED = {128: 2, 256: 4, 512: 8}

OUT = (14, 10, 12)                       # the outline
STONE = [(44, 42, 48), (66, 62, 64), (92, 86, 84), (124, 116, 106)]
MORTAR = (30, 28, 32)
SOOT = (20, 14, 14)
LOG = [(46, 30, 22), (78, 52, 34), (112, 78, 50)]
FIRE = [(104, 20, 14), (184, 48, 14), (234, 108, 20), (252, 174, 42), (255, 236, 150)]
EMBER = (255, 140, 40)


def inside(n, fx, fy):
    """The opening of the hearth (an arch), in units of the icon (0..1)."""
    cx, w, top, foot = 0.5, 0.29, 0.40, 0.86
    if fy > foot or abs(fx - cx) > w:
        return False
    if fy >= top:
        return True
    return (fx - cx) ** 2 / w ** 2 + (fy - top) ** 2 / 0.17 ** 2 <= 1.0


def hearth(fx, fy):
    """The stone surround: an arch-topped block with a hearthstone slab under it."""
    cx = 0.5
    if 0.86 <= fy <= 0.96 and abs(fx - cx) <= 0.47:
        return "slab"
    if fy > 0.86 or abs(fx - cx) > 0.42:
        return None
    if fy >= 0.30:
        return "stone"
    return "stone" if (fx - cx) ** 2 / 0.42 ** 2 + (fy - 0.30) ** 2 / 0.25 ** 2 <= 1.0 else None


def flame(fx, fy, n):
    """0 none .. 4 the white heart: a tall tongue in the middle, two smaller beside it."""
    best = 0
    for cx, base, h, w in ((0.5, 0.80, 0.50, 0.16), (0.39, 0.80, 0.30, 0.085), (0.61, 0.80, 0.33, 0.09)):
        t = (base - fy) / h                                  # 0 at the foot, 1 at the tip
        if t < 0 or t > 1:
            continue
        lean = 0.03 * t * t * (1 if cx >= 0.5 else -1)
        half = w * (1 - t) ** 0.7 * (0.55 + 0.45 * min(1.0, t * 4))
        d = abs(fx - cx - lean)
        if d > half:
            continue
        k = 1 - d / max(half, 1e-6)                          # 1 on the axis
        v = k * 0.75 + (1 - t) * 0.6
        level = 1 + int(min(3.99, v * 2.6))
        if n <= 16:
            level = min(level, 3) + (1 if (k > 0.5 and t < 0.45 and cx == 0.5) else 0)
        best = max(best, level)
    return best


def logs(fx, fy):
    """Two crossed logs under the fire, and the coals."""
    for (x0, y0, x1, y1) in ((0.30, 0.86, 0.70, 0.74), (0.30, 0.74, 0.70, 0.86)):
        t = ((fx - x0) * (x1 - x0) + (fy - y0) * (y1 - y0)) / ((x1 - x0) ** 2 + (y1 - y0) ** 2)
        if 0 <= t <= 1:
            px, py = x0 + t * (x1 - x0), y0 + t * (y1 - y0)
            if (fx - px) ** 2 + (fy - py) ** 2 <= 0.05 ** 2:
                return 2 if fy < py else 1
    return 0


def draw(n):
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    px = im.load()
    course = max(2, n // 8)                                  # the height of a course of stone
    for y in range(n):
        for x in range(n):
            fx, fy = (x + 0.5) / n, (y + 0.5) / n
            h = hearth(fx, fy)
            if h is None:
                continue
            col = None
            if inside(n, fx, fy):
                col = SOOT
                lg = logs(fx, fy)
                if lg:
                    col = LOG[lg]
                f = flame(fx, fy, n)
                if f:
                    col = FIRE[f]
                if not f and not lg and fy > 0.8:
                    col = EMBER if (x * 7 + y * 3) % 5 == 0 else FIRE[1]
            elif h == "slab":
                col = STONE[2] if fy < 0.9 else STONE[1]
                if n >= 32 and (x * 5) % max(3, n // 5) == 0:
                    col = MORTAR
            else:
                row = y // course
                off = (course * 3 // 2) * (row % 2)
                brick = max(3, n // 5)
                seam_y = y % course == course - 1
                seam_x = (x + off) % brick == 0
                if n >= 32 and (seam_y or seam_x):
                    col = MORTAR
                else:
                    shade = ((x + off) // brick * 7 + row * 3) % 3
                    col = STONE[1 + shade] if n >= 32 else STONE[2]
                # firelight on the stones round the opening, darker away from it
                d = ((fx - 0.5) ** 2 + (fy - 0.62) ** 2) ** 0.5
                if d < 0.36 and col != MORTAR:
                    col = tuple(min(255, int(c + (0.36 - d) * 260 * w)) for c, w in zip(col, (1.0, 0.55, 0.2)))
            px[x, y] = col + (255,)
    # the keystone and the dark lip of the arch, on the sizes big enough for it
    if n >= 32:
        for y in range(n):
            for x in range(n):
                if px[x, y][3] and not inside(n, (x + 0.5) / n, (y + 0.5) / n):
                    if any(inside(n, (x + 0.5 + dx) / n, (y + 0.5 + dy) / n) for dx, dy in ((0, 1), (1, 0), (-1, 0))):
                        px[x, y] = STONE[0] + (255,)
    # a spark or two over the fire
    sparks = {16: [(10, 6)], 32: [(20, 11), (12, 14)], 48: [(30, 14), (18, 19), (31, 20)], 64: [(40, 18), (24, 22), (42, 26)]}
    for sx, sy in sparks[n]:
        if px[sx, sy][:3] == SOOT:
            px[sx, sy] = FIRE[3] + (255,)
    # a one-pixel outline round everything
    alpha = [[px[x, y][3] > 0 for x in range(n)] for y in range(n)]
    for y in range(n):
        for x in range(n):
            if alpha[y][x]:
                continue
            if any(0 <= x + dx < n and 0 <= y + dy < n and alpha[y + dy][x + dx] for dx, dy in ((0, 1), (1, 0), (-1, 0), (0, -1))):
                px[x, y] = OUT + (255,)
    return im


def svg(im):
    rects = []
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = im.getpixel((x, y))
            if a:
                rects.append('<rect x="%d" y="%d" width="1" height="1" fill="#%02x%02x%02x"/>' % (x, y, r, g, b))
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="256" height="256" shape-rendering="crispEdges">\n'
            '<!-- Horde & Hearth: a hearth with its fire (tools/town/app_icon.py, the 64 px picture) -->\n%s\n</svg>\n'
            % (im.width, im.height, "\n".join(rects)))


def main():
    out = {n: draw(n) for n in DRAWN}
    for size, k in SCALED.items():
        out[size] = out[64].resize((size, size), Image.NEAREST)
    for size, im in out.items():
        im.save(ART / ("app_icon_%d.png" % size), optimize=True)
    out[256].save(ART / "app_icon.png", optimize=True)
    ico = [16, 32, 48, 64, 128, 256]
    out[256].save(ART / "app_icon.ico", format="ICO", sizes=[(s, s) for s in ico], append_images=[out[s] for s in ico[:-1]])
    if FLATPAK.parent.is_dir():
        out[256].save(FLATPAK.with_suffix(".png"), optimize=True)
        FLATPAK.with_suffix(".svg").write_text(svg(out[64]))
    if len(sys.argv) > 2:
        sizes = sorted(out)
        w = sum(sizes) + 24 * (len(sizes) + 1)
        sheet = Image.new("RGBA", (w, 2 * 512 + 72), (18, 16, 22, 255))
        x = 24
        for s in sizes:
            sheet.alpha_composite(out[s], (x, 24))
            light = Image.new("RGBA", (s, s), (200, 196, 186, 255))
            light.alpha_composite(out[s])
            sheet.alpha_composite(light, (x, 512 + 48))
            x += s + 24
        sheet.save(sys.argv[2])
    print("APP_ICON ok sizes=%s ico=%s" % (",".join(str(s) for s in sorted(out)), ",".join(str(s) for s in ico)))


if __name__ == "__main__":
    main()
