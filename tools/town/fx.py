"""The village's moving lights as pixel art: the flames' looping frames, smoke puffs and a soft halo."""
import math

import numpy as np
from PIL import Image

# The flames, bottom to tip: ember red to white heat (index 0 is clear).
FIRE_COLS = [(0, 0, 0, 0), (104, 20, 14, 255), (184, 48, 14, 255), (234, 108, 20, 255), (252, 174, 42, 255),
             (255, 230, 126, 255), (255, 250, 212, 255)]
FIRE_BANDS = [0.04, 0.2, 0.37, 0.54, 0.7, 0.86]
FRAMES = 24
# name -> (frame width, frame height, how wide the bed is against its height). bake.py writes the table to the data.
FLAMES = {"big": (72, 84, 0.0), "mid": (40, 52, 0.0), "small": (18, 26, 0.0), "forge": (44, 20, 1.0)}


def tile_noise(rng, w, period, cx, cy):
    """Noise 0..1, w wide and `period` tall, that wraps top to bottom."""
    gw, gh = int(w / cx) + 3, max(2, int(round(period / cy)))
    g = rng.random((gh, gw)).astype(np.float32)
    y = np.arange(period, dtype=np.float32) * gh / period
    x = np.arange(w, dtype=np.float32) / cx
    yi, xi = y.astype(int), x.astype(int)
    yf, xf = y - yi, x - xi
    yf = yf * yf * (3 - 2 * yf)
    xf = xf * xf * (3 - 2 * xf)
    y1 = (yi + 1) % gh
    a = g[np.ix_(yi, xi)] * (1 - xf)[None, :] + g[np.ix_(yi, xi + 1)] * xf[None, :]
    b = g[np.ix_(y1, xi)] * (1 - xf)[None, :] + g[np.ix_(y1, xi + 1)] * xf[None, :]
    return a * (1 - yf)[:, None] + b * yf[:, None]


def flame_frames(rng, fw, fh, bed):
    """FRAMES pictures of one fire, fw x fh, that loop. Tongues are the crests of a tall-celled noise that climbs by
    whole periods over the strip (so the last frame meets the first); a finer noise tears their edges and lets
    flamelets break away near the top."""
    period = fh * 2
    nt = tile_noise(rng, fw, period, fw / (9.0 if bed else 5.5), fh / 1.5)
    nt2 = tile_noise(rng, fw, period, fw / (16.0 if bed else 10.0), fh / 3.0)
    nr = tile_noise(rng, fw, period, fw / 9.0, fh / 6.0)
    xs = (np.arange(fw, dtype=np.float32) + 0.5) / fw * 2.0 - 1.0
    ys = 1.0 - (np.arange(fh, dtype=np.float32) + 0.5) / fh           # 0 at the bed, 1 at the top
    xg, yg = np.meshgrid(xs, ys)
    out = []
    for t in range(FRAMES):
        s1 = int(round(t * period / FRAMES)) % period
        s2 = int(round(t * 2 * period / FRAMES)) % period
        a = np.roll(nt, -s1, 0)[:fh]
        b = np.roll(nt2, -s2, 0)[:fh]
        r = np.roll(nr, -s2, 0)[:fh]
        crest = 1.0 - np.abs(2.0 * (a * 0.62 + b * 0.38) - 1.0)       # sharp where the noise crosses its middle
        sway = np.sin(yg * 3.4 - t / FRAMES * math.tau) * 0.13 * yg
        env = np.clip(1.0 - (np.abs(xg - sway) / 0.97) ** (6.0 if bed else 2.1), 0.0, 1.0)
        top = env ** 0.7 * (0.18 + 0.76 * crest ** 1.25)
        heat = np.clip((top - yg) / np.maximum(top, 0.05), 0.0, 1.0)
        heat = heat ** 0.8 - (r - 0.45) * 0.55 * yg * (heat > 0.0)
        idx = np.zeros((fh, fw), np.uint8)
        for j, th in enumerate(FIRE_BANDS):
            idx[heat > th] = j + 1
        out.append(np.array(FIRE_COLS, np.uint8)[idx])
    return out


def fire_layout():
    """name -> [y, frame width, frame height, frames] in the strip."""
    out, y = {}, 0
    for name, (fw, fh, _bed) in FLAMES.items():
        out[name] = [y, fw, fh, FRAMES]
        y += fh
    return out


def fire_strip(rng):
    lay = fire_layout()
    w = max(v[1] for v in lay.values()) * FRAMES
    hgt = sum(v[2] for v in lay.values())
    sheet = np.zeros((hgt, w, 4), np.uint8)
    for name, (fw, fh, bed) in FLAMES.items():
        y = lay[name][0]
        for k, fr in enumerate(flame_frames(rng, fw, fh, bed)):
            sheet[y:y + fh, k * fw:(k + 1) * fw] = fr
    return Image.fromarray(sheet, "RGBA")


def puff_strip(rng, n=4, size=24):
    """Smoke: n puffs side by side, three greys, a ragged rim."""
    sheet = np.zeros((size, size * n, 4), np.uint8)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    for k in range(n):
        v = np.zeros((size, size), np.float32)
        for _ in range(6):
            cx, cy = rng.uniform(7, size - 7, 2)
            r = rng.uniform(4.0, 7.5)
            v = np.maximum(v, 1.0 - np.hypot(x - cx, y - cy) / r)
        cols = np.zeros((size, size, 4), np.uint8)
        cols[v > 0.0] = (150, 150, 162, 120)
        cols[v > 0.3] = (178, 178, 190, 150)
        cols[(v > 0.55) & (y < size * 0.5)] = (206, 206, 214, 160)
        sheet[:, k * size:(k + 1) * size] = cols
    return Image.fromarray(sheet, "RGBA")


def glow_disc(size=64):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    d = np.hypot(x - size / 2 + 0.5, y - size / 2 + 0.5) / (size / 2)
    a = np.clip(1.0 - d, 0.0, 1.0) ** 2.2
    img = np.zeros((size, size, 4), np.uint8)
    img[..., :3] = 255
    img[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(img, "RGBA")
