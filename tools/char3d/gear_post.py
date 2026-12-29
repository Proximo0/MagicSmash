#!/usr/bin/env python3
"""Gear layers -> the game's files (README "Gear layers"; gear_layers.py renders them).

    gear_post.py <raw root> <realm/client/art>

For each gbase_<race>_<kit> folder of the raw root: her body alone and each layer (gset_<race>_<kit>_<k>: 0 the kit's
own outfit, 1..4 CLOTH, LEATHER, MAIL, PLATE; gwpn_<race>_<kit>_<j>: her weapon layers, 0 her own) shrunk as
looks_post.py shrinks a body, then fitted onto her strips already in the game: the body with her own outfit and weapon
laid on is the picture the strip has, so the strip's place is found by laying one on the other (the head and cloak
marks of the strip stay right). Writes over the strip with her body alone and writes hero_<race>_<kit>_gear.png (every
layer's frames, each cut to its own pixels) and its sidecar hero_<race>_<kit>_gear.json:
    {"layers": [sets, weapons], "strips": {strip: [[[x, y, w, h, dx, dy] a layer] a frame]}}
x, y the cut's top left in the gear picture, w x h its size (0 x 0: nothing), dx, dy its top left in the frame.
A layer pixel that is only an outline (row 1) where her body has a pixel is a seam on it (the shader and RealmLooks.bake).
The strips without layers (the emotes, till they are rendered) keep their picture with her own outfit and weapon.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import looks_palette as P  # noqa: E402
import looks_post as L  # noqa: E402

SETS = 5
MIN_FIT = 0.9                  # her own look laid on the strip must cover this share of it, and it of the strip
CLIP_OK = 3                    # a layer's pixels past her frame (a weapon too long for her strip) above this are printed
MARGIN = 40                    # a strip may reach past the raw frame (looks_post.py cuts it centred on her body)


def front_mask(base, stem):
    fk = L.blocks(L.ids_of(L.load(base.path / (stem + "_hf.png"))))
    return np.isin(fk, base.front).sum(2) >= 8


def over(a, b):
    """b laid over a (index pictures): b's pixels win, but b's bare outline over a's pixel is a seam on a's."""
    o = a.copy()
    line = (b[..., 3] > 0) & (b[..., 0] == P.ROW_OUTLINE)
    solid = (b[..., 3] > 0) & ~line
    o[solid] = b[solid]
    seam = line & (a[..., 3] > 0) & (a[..., 0] != P.ROW_OUTLINE)
    o[seam, 2] |= P.SEAM
    bare = line & (a[..., 3] == 0)
    o[bare] = b[bare]
    return o


def padded(a):
    return np.pad(a, ((MARGIN, MARGIN), (MARGIN, MARGIN), (0, 0)))


def fit(frames, strip, n):
    """where the raw frames (144 x 144 blocks) sit in the game strip of n frames: (x0, y0) and how well they agree."""
    h, w = strip.shape[:2]
    fw = w // n
    best = (-1.0, 0, 0)
    have = strip[..., 3] > 0
    want = np.stack([f[..., 3] > 0 for f in frames])
    for y0 in range(0, frames[0].shape[0] - h + 1):
        for x0 in range(0, frames[0].shape[1] - fw + 1):
            got = want[:, y0:y0 + h, x0:x0 + fw]
            ref = np.stack([have[:, i * fw:(i + 1) * fw] for i in range(n)])
            inter = (got & ref).sum()
            iou = inter / max((got | ref).sum(), 1)
            if iou > best[0]:
                best = (iou, x0, y0)
    return best


def cut(a):
    b = L.bbox(a)
    return (a[b[1]:b[3], b[0]:b[2]], b[0], b[1]) if b else (None, 0, 0)


class Shelf:
    """layer cuts packed into one picture, row by row."""

    def __init__(self, width=256):
        self.w, self.x, self.y, self.row_h, self.items = width, 0, 0, 0, []

    def put(self, img):
        h, w = img.shape[:2]
        if self.x + w > self.w:
            self.x, self.y, self.row_h = 0, self.y + self.row_h, 0
        at = (self.x, self.y)
        self.items.append((at, img))
        self.x += w
        self.row_h = max(self.row_h, h)
        return at

    def image(self):
        out = np.zeros((max(self.y + self.row_h, 1), self.w, 4), np.uint8)
        for (x, y), img in self.items:
            out[y:y + img.shape[0], x:x + img.shape[1]] = img
        return out


def main(root, art):
    here = Path(__file__).resolve().parent
    pal = L.Palette(here / "hero_palette.json")
    done = 0
    for base_dir in sorted(root.glob("gbase_*")):
        if not (base_dir / "meta.json").exists():
            continue
        race, kit = base_dir.name[6:].split("_", 1)
        key = "hero_%s_%s" % (race, kit)
        side_path = art / (key + "_walk.json")
        if not side_path.exists():
            print("skip %s: no strips in the game" % key)
            continue
        sets = [root / ("gset_%s_%s_%d" % (race, kit, k)) for k in range(SETS)]
        arms = sorted((d for d in root.glob("gwpn_%s_%s_*" % (race, kit)) if d.is_dir()), key=lambda d: int(d.name.rsplit("_", 1)[1]))
        layers = sets + arms
        if not all((d / "meta.json").exists() for d in layers):
            print("skip %s: a layer is not rendered" % key)
            continue
        meta = json.loads((base_dir / "meta.json").read_text())
        stems = ["%s_%02d" % (a, i) for a, n in meta.items() for i in range(n)]
        raws = [L.RawSet(d, pal) for d in [base_dir] + layers]
        for r in raws:
            r.learn(stems)
        shelf = Shelf()
        rects = {}
        clipped = []
        for a, n in meta.items():
            name = L.strip_name(a)
            if not name:
                continue
            path = art / ("%s_%s.png" % (key, name) if name != "idle" else key + ".png")
            strip = np.asarray(Image.open(path).convert("RGBA"))
            base = [padded(raws[0].finish("%s_%02d" % (a, i), hf=True)) for i in range(n)]
            lay = []
            for r in raws[1:]:
                fr = []
                for i in range(n):
                    f = r.finish("%s_%02d" % (a, i))
                    f[front_mask(raws[0], "%s_%02d" % (a, i)) & (f[..., 3] > 0) & (f[..., 0] != P.ROW_OUTLINE), 2] |= P.FRONT
                    fr.append(padded(f))
                lay.append(fr)
            own = [over(over(base[i], lay[0][i]), lay[SETS][i]) for i in range(n)]
            iou, x0, y0 = fit(own, strip, n)
            if iou < MIN_FIT:
                raise SystemExit("%s %s: her own look does not fit the strip in the game (%.2f): another body or kit?" % (key, name, iou))
            h, w = strip.shape[:2]
            fw = w // n
            body = np.zeros_like(strip)
            per_frame = []
            for i in range(n):
                body[:, i * fw:(i + 1) * fw] = base[i][y0:y0 + h, x0:x0 + fw]
                row = []
                for k, fr in enumerate(lay):
                    lost = int((fr[i][..., 3] > 0).sum() - (fr[i][y0:y0 + h, x0:x0 + fw, 3] > 0).sum())
                    if lost > CLIP_OK:
                        clipped.append("%s %s %d %s: %d px past the frame" % (key, name, i, layers[k].name, lost))
                    c, dx, dy = cut(fr[i][y0:y0 + h, x0:x0 + fw])
                    if c is None:
                        row.append([0, 0, 0, 0, 0, 0])
                    else:
                        gx, gy = shelf.put(c)
                        row.append([gx, gy, c.shape[1], c.shape[0], dx, dy])
                per_frame.append(row)
            Image.fromarray(body).save(path)
            rects[name] = per_frame
            print("%s %s fit %.3f at %d,%d" % (key, name, iou, x0, y0))
        for line in clipped:
            print("clipped " + line)
        Image.fromarray(shelf.image()).save(art / (key + "_gear.png"))
        (art / (key + "_gear.json")).write_text(json.dumps({"layers": [SETS, len(arms)], "strips": rects}, separators=(",", ":")) + "\n")
        done += 1
    pal.save()
    rows = P.palette_rows(pal.rows)
    Image.fromarray(np.array(rows, np.uint8).reshape(P.ROWS, P.TONES, 3)).convert("RGBA").save(art / "hero_palette.png")
    print("GEAR heroes=%d fixed_rows=%d" % (done, len(pal.rows)))


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
