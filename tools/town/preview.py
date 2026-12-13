"""The whole village as the client draws it at night, in one picture (and by day, and with the walk grid marked)."""
import numpy as np
from PIL import Image

import plan as P
from fx import fire_layout

# The night's colours: village_night.gdshader carries the same four.
AMB, FIRE, LAMP, WIN = (0.42, 0.5, 0.76), (1.0, 0.72, 0.42), (1.0, 0.82, 0.54), (1.0, 0.78, 0.48)


def night_preview(ground, light, things, pics, cells, path, placed, S, CELL, fire=None, fires=()):
    h, w = ground.shape[:2]
    canvas = ground.astype(np.float32).copy()
    for th in things:
        a, left, top = placed(th, pics, S)
        x0, y0, x1, y1 = max(left, 0), max(top, 0), min(left + a.shape[1], w), min(top + a.shape[0], h)
        if x1 <= x0 or y1 <= y0:
            continue
        blk = a[y0 - top:y1 - top, x0 - left:x1 - left].astype(np.float32)
        al = blk[..., 3:4] / 255.0
        canvas[y0:y1, x0:x1] = canvas[y0:y1, x0:x1] * (1 - al) + blk[..., :3] * al
    Image.fromarray(canvas.astype(np.uint8)).save(str(path).replace(".png", "_day.png"))
    lim = Image.fromarray(np.clip(light * 255, 0, 255).astype(np.uint8), "RGBA").resize((w, h), Image.BILINEAR)
    lf = np.asarray(lim, np.float32) / 255.0
    mult = (np.array(AMB)[None, None] * lf[..., 3:4] + np.array(FIRE)[None, None] * lf[..., 0:1]
            + np.array(LAMP)[None, None] * lf[..., 1:2] + np.array(WIN)[None, None] * lf[..., 2:3])
    night = canvas * np.clip(mult, 0.0, 1.0)
    if fire is not None:
        lay = fire_layout()
        sheet = np.asarray(fire.convert("RGBA"), np.float32)
        for x, y, _depth, kind in fires:
            fy, fw, fh, _n = lay[kind]
            fr = sheet[fy:fy + fh, 0:fw]
            k = P.PIC_K * S
            fim = np.asarray(Image.fromarray(fr.astype(np.uint8)).resize((max(1, round(fw * k)), max(1, round(fh * k))), Image.NEAREST), np.float32)
            left = round((x - P.X0) * S - fim.shape[1] / 2)
            top = round((y - P.Y0) * S - fim.shape[0])
            if left < 0 or top < 0 or left + fim.shape[1] > w or top + fim.shape[0] > h:
                continue
            al = fim[..., 3:4] / 255.0
            night[top:top + fim.shape[0], left:left + fim.shape[1]] = night[top:top + fim.shape[0], left:left + fim.shape[1]] * (1 - al) + fim[..., :3] * al
    Image.fromarray(np.clip(night, 0, 255).astype(np.uint8)).save(path)
    walk = np.repeat(np.repeat(cells, CELL * S, 0), CELL * S, 1)
    mark = canvas[:walk.shape[0], :walk.shape[1]].copy()
    mark[~walk] = mark[~walk] * 0.45 + np.array([120.0, 0.0, 0.0])
    Image.fromarray(np.clip(mark, 0, 255).astype(np.uint8)).save(str(path).replace(".png", "_walk.png"))
