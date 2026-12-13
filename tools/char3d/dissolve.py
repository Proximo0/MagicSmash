#!/usr/bin/env python3
"""A death strip that dissolves instead of falling: for a thing with no body to leave (a ghost).

usage: dissolve.py <strips dir> <key> <action>     after post.py, before import_sprites.py

Rewrites <key>_<action>.png in place. Each frame loses more of its pixels, in 2 px clumps so they read as motes,
and what is left drifts up; the last frame is empty, so the client draws no corpse. The clumps are the same on
every run (a fixed seed)."""
import sys

import numpy as np
from PIL import Image

RISE_PX = 7          # how far the last motes have drifted up
CLUMP = 2

src, key, action = sys.argv[1:4]
path = "%s/%s_%s.png" % (src, key, action.lower())
im = np.asarray(Image.open(path).convert("RGBA")).copy()
fr = im.shape[0]
n = im.shape[1] // fr
side = fr // CLUMP + 1
noise = np.random.default_rng(7).random((side, side)).repeat(CLUMP, 0).repeat(CLUMP, 1)[:fr, :fr]
out = np.zeros_like(im)
for i in range(n):
    t = i / (n - 1)                                   # 0 whole .. 1 gone
    frame = np.where((noise > t * 1.1 - 0.05)[..., None], im[:, i * fr:(i + 1) * fr], 0)
    rise = int(round(RISE_PX * t * t))
    if rise:
        frame = np.roll(frame, -rise, 0)
        frame[-rise:] = 0
    out[:, i * fr:(i + 1) * fr] = frame
Image.fromarray(out).save(path)
print("dissolved", path, "%d frames" % n)
