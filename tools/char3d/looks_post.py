#!/usr/bin/env python3
"""Heroes by look: the raw pictures of build_hero.py's PARTS modes -> what the game loads (README "Looks").

    looks_post.py buckets <raw root> <buckets.json>         every way a head and a chest are turned in the body frames,
                                                            thinned to a list (kept; new turns are added at its end)
    looks_post.py import  <raw root> <buckets.json> <art>   strips, tiles, palette and sidecars into realm/client/art
    looks_post.py patch   <raw root> <art> class ...   new body strips for these classes only (the head kept)
    looks_post.py sheet   <art> <out.png> [race class ...]  a contact sheet of looks, composed as the game composes them

Raw root: body_<race>_<class>/ (PARTS=body), heads_<race>_<class>/ (PARTS=heads; the first class of a race has the
bare head, the hair and the faces, every class with headgear its `gear`), cloaks_<race>/ (PARTS=cloaks).
A game picture is an index picture: red = palette row (looks_palette.py; 0 empty, 240.. the look's own colours), green =
tone * 32, blue = bits (128 a seam, 64 the head goes over this pixel), alpha 255. Nothing is ever resampled.
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))   # run with -I: this folder is not on the path by itself
import looks_palette as P  # noqa: E402

RES, BLOCK = 576, 4
CLASSES = ["novice", "knight", "mage", "archer", "priest", "paladin", "halberdier"]
HAIRS = ["cropped", "long", "topknot", "crest", "braid", "wild", "tonsure"]
FACES = ["moustache", "beard", "longbeard", "paint", "patch", "mask"]
CLOAKS = ["cape", "cloak", "ragged"]
# Head tile rows of a race's parts picture: the bare head, each hair, each face, each class's headgear.
ROW_HAIR, ROW_FACE, ROW_GEAR = 1, 1 + len(HAIRS), 1 + len(HAIRS) + len(FACES)
HEAD_ROWS = ROW_GEAR + len(CLASSES)
# What a class's headgear covers: 1 her hair, 2 her face too (a great helm).
GEAR_HIDES = {"knight": 3, "paladin": 3, "mage": 1, "archer": 1, "halberdier": 1}
EMOTES = ["wave", "bow", "cheer", "dance", "laugh", "kneel", "salute", "weep"]
# Turns closer than this (degrees) share a tile.
HEAD_DEG, BACK_DEG = 13.0, 15.0
SCALE = 0.4667                # a human stands 28 world px tall (import_sprites.py)
PAD = 1
TMAX = 6


def ids_of(im):
    k = np.rint(im[..., 0] / 8.0).astype(np.int64) + 32 * np.rint((im[..., 1].astype(np.float32) - 40) / 64.0).astype(np.int64)
    return np.where(im[..., 3] > 127, k, 0)


def load(path):
    """a raw picture, mirrored: the renders face left, the game's heroes right."""
    return np.asarray(Image.open(path).convert("RGBA"))[:, ::-1]


def lum(c):
    return c[..., 0] * 0.299 + c[..., 1] * 0.587 + c[..., 2] * 0.114


def blocks(a):
    h, w = a.shape[:2]
    rest = a.shape[2:]
    return a.reshape(h // BLOCK, BLOCK, w // BLOCK, BLOCK, *rest).swapaxes(1, 2).reshape(h // BLOCK, w // BLOCK, BLOCK * BLOCK, *rest)


class Palette:
    """The fixed materials' rows (tools/char3d/hero_palette.json): a colour key keeps its row and tones for good."""

    def __init__(self, path):
        self.path = path
        self.rows = json.loads(path.read_text())["rows"] if path.exists() else []
        self.at = {r["key"]: i for i, r in enumerate(self.rows)}

    def row(self, key, px):
        if key not in self.at:
            f = px.astype(np.float32)
            chroma = (f - f.mean(1, keepdims=True)).std(0).max() if len(px) else 0
            tones = cut(px, TMAX if chroma > 14 else 3)
            self.at[key] = len(self.rows)
            self.rows.append({"key": key, "tones": [[int(v) for v in t] for t in tones]})
            if P.ROW_FIXED + len(self.rows) > P.ROW_SKIN:
                raise SystemExit("the palette is full: %d fixed materials" % len(self.rows))
        i = self.at[key]
        return P.ROW_FIXED + i, np.array(self.rows[i]["tones"], np.float32)

    def save(self):
        self.path.write_text('{"rows": [\n' + ",\n".join(json.dumps(r) for r in self.rows) + "\n]}\n")


def cut(px, n):
    """up to n tones of a material's pixels (median cut), darkest first."""
    if len(px) == 0:
        return np.zeros((1, 3), np.uint8)
    q = Image.fromarray(px[None], "RGB").quantize(n, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    got = np.array(q.getpalette()[:n * 3], np.uint8).reshape(-1, 3)
    used = got[np.unique(np.asarray(q))]
    return used[np.argsort(lum(used.astype(np.float32)))]


class RawSet:
    """One folder of raw pictures: its materials, and each material's palette row and tones."""

    def __init__(self, path, pal):
        self.path = path
        self.mats = {r["id"]: r for r in json.loads((path / "mats.json").read_text())}
        self.pal = pal
        self.nid = max(self.mats) + 1
        self.front = [i for i, r in self.mats.items() if r["role"] == "front"]
        self.tones = None

    def pair(self, stem):
        return load(self.path / (stem + ".png")), ids_of(load(self.path / (stem + "_id.png")))

    def learn(self, stems):
        """each material's tones, from all these pictures: a look's material by its own three (dark, mid, light),
        a fixed one by its colour key's row."""
        px = {}
        for s in stems:
            im, k = self.pair(s)
            for i in np.unique(k):
                if i:
                    px.setdefault(int(i), []).append(im[(k == i) & (im[..., 3] > 127)][:, :3][::5])
        groups = {}
        for i, parts in px.items():
            r = self.mats[i]
            groups.setdefault((r["role"], r["key"]), []).append(i)
        self.tones = np.zeros((self.nid, TMAX, 3), np.float32)
        self.rowof = np.zeros(self.nid, np.int64)
        for (role, key), ids in sorted(groups.items()):
            allpx = np.concatenate([p for i in ids for p in px[i]])
            if role in P.MARK:
                t = cut(allpx, 3).astype(np.float32)
                if len(t) == 1:                  # one flat tone is the mid one
                    t = np.stack([t[0] * 0 - 999, t[0], t[0] * 0 - 999])
                elif len(t) == 2:
                    t = np.stack([t[0], t[1], t[1] * 0 - 999])
                row = P.MARK[role]
            else:
                row, t = self.pal.row(key, allpx)
            for i in ids:
                self.tones[i, :] = -999.0        # places with no tone are never the nearest
                self.tones[i, :len(t)] = t
                self.rowof[i] = row

    def finish(self, stem, hf=False):
        """one picture shrunk to game size as an index picture (h, w, 4)."""
        im, k = self.pair(stem)
        kb = blocks(k)
        cb = blocks(im[..., :3]).astype(np.float32)
        counts = (kb[..., None] == np.arange(self.nid)).sum(2)
        m = counts[..., 0] < 8
        mid = counts[..., 1:].argmax(2) + 1
        t = self.tones[mid]
        d = ((cb[:, :, :, None, :] - t[:, :, None, :, :]) ** 2).sum(-1)
        near = d.argmin(-1)
        mine = kb == mid[..., None]
        votes = ((near[..., None] == np.arange(TMAX)) & mine[..., None]).sum(2)
        o = np.zeros(m.shape + (4,), np.uint8)
        o[m, 0] = self.rowof[mid][m]
        o[m, 1] = (votes.argmax(-1) * 32)[m]
        o[m, 3] = 255
        seam = np.zeros_like(m)
        seam[:, :-1] |= (mid[:, :-1] != mid[:, 1:]) & m[:, :-1] & m[:, 1:]
        seam[:-1, :] |= (mid[:-1, :] != mid[1:, :]) & m[:-1, :] & m[1:, :]
        o[seam, 2] |= P.SEAM
        p = np.pad(m, 1)
        edge = (p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]) & ~m
        o[edge] = (P.ROW_OUTLINE, 0, 0, 255)
        if hf:
            fk = blocks(ids_of(load(self.path / (stem + "_hf.png"))))
            front = np.isin(fk, self.front).sum(2) >= 8
            o[front & (o[..., 3] > 0), 2] |= P.FRONT
        return o


# ---- turns

def qdeg(a, b):
    return math.degrees(2 * math.acos(min(1.0, abs(sum(x * y for x, y in zip(a, b))))))


def nearest(buckets, q):
    return min(range(len(buckets)), key=lambda i: qdeg(buckets[i], q))


def cmd_buckets(root, out):
    have = json.loads(out.read_text()) if out.exists() else {"head": [], "back": []}
    for key, deg in (("head", HEAD_DEG), ("back", BACK_DEG)):
        qs = []
        for d in sorted([*root.glob("body_*"), *root.glob("emote_*")]):
            a = json.loads((d / "anchors.json").read_text())
            for act in sorted(a):
                qs += [f[key][2:] for f in a[act]]
        for q in qs:                             # greedy: a turn further than the limit from every kept one is kept
            if not have[key] or qdeg(have[key][nearest(have[key], q)], q) > deg:
                have[key].append([round(v, 5) for v in q])
    out.write_text(json.dumps(have) + "\n")
    print("BUCKETS head=%d back=%d" % (len(have["head"]), len(have["back"])))


# ---- import

def strip_name(action):
    a = action.lower()
    if a.startswith("walking_"):
        return "walk"
    if a.startswith("death_"):
        return "die"
    if a.startswith("emote_"):
        return a[6:]
    return {"hit_a": "hit", "idle": "idle", "block_hit": ""}.get(a, "atk")


def bbox(a):
    ys, xs = np.nonzero(a[..., 3])
    return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1) if len(xs) else None


def union(a, b):
    if a is None or b is None:
        return a or b
    return (min(a[0], b[0]), min(a[1], b[1]), max(a[2], b[2]), max(a[3], b[3]))


def tiles_of(root, pal, race, buckets):
    """the race's head tiles: {(row, bucket): index tile (bare whole, the others what they change)} and cloak tiles."""
    heads, cloaks = {}, {}
    nb, nc = len(buckets["head"]), len(buckets["back"])
    first = True
    for cls in CLASSES:
        d = root / ("heads_%s_%s" % (race, cls))
        if not d.exists():
            continue
        meta = json.loads((d / "meta.json").read_text())
        names = meta["variants"]
        if not names:                            # a class with a bare head
            continue
        st = RawSet(d, pal)
        st.learn(["%s_b%02d" % (n, b) for n in ["bare"] + names for b in range(nb)])
        for b in range(nb):
            bare = st.finish("bare_b%02d" % b)
            if first:
                heads[(0, b)] = bare
            for n in names:
                if n == "gear":
                    row = ROW_GEAR + CLASSES.index(cls)
                elif n.startswith("hair_") and first:
                    row = ROW_HAIR + HAIRS.index(n[5:])
                elif n.startswith("face_") and first:
                    row = ROW_FACE + FACES.index(n[5:])
                else:
                    continue
                var = st.finish("%s_b%02d" % (n, b))
                diff = np.zeros_like(var)
                ch = (var != bare).any(-1)
                diff[ch] = var[ch]
                diff[ch & (var[..., 3] == 0)] = (P.ERASE, 0, 0, 255)
                heads[(row, b)] = diff
        first = False
    d = root / ("cloaks_" + race)
    if d.exists():
        st = RawSet(d, pal)
        st.learn(["cloak_%s_b%02d" % (n, b) for n in CLOAKS for b in range(nc)])
        for b in range(nc):
            for i, n in enumerate(CLOAKS):
                cloaks[(i, b)] = st.finish("cloak_%s_b%02d" % (n, b))
    return heads, cloaks


def sheet_of(tiles, rows, cols, box):
    x0, y0, x1, y1 = box
    tw, th = x1 - x0, y1 - y0
    img = np.zeros((rows * th, cols * tw, 4), np.uint8)
    for (r, b), t in tiles.items():
        img[r * th:(r + 1) * th, b * tw:(b + 1) * tw] = t[y0:y1, x0:x1]
    return img


def cmd_import(root, buckets_path, art):
    here = Path(__file__).resolve().parent
    pal = Palette(here / "hero_palette.json")
    buckets = json.loads(buckets_path.read_text())
    nb, nc = len(buckets["head"]), len(buckets["back"])
    races = [r for r in P.RACES if (root / ("heads_%s_%s" % (r, CLASSES[0]))).exists() or any(root.glob("heads_%s_*" % r))]
    parts = {r: tiles_of(root, pal, r, buckets) for r in races}
    # One tile box for every race (the game's shader has one tile size): what any head or cloak ever covers.
    hbox = cbox = None
    for heads, cloaks in parts.values():
        for t in heads.values():
            hbox = union(hbox, bbox(t))
        for t in cloaks.values():
            cbox = union(cbox, bbox(t))
    cbox = cbox or (0, 0, 1, 1)
    half_h = next(iter(parts[races[0]][0].values())).shape[0] // 2
    half_c = next(iter(parts[races[0]][1].values())).shape[0] // 2 if parts[races[0]][1] else 0
    looks = {
        "tile": [hbox[2] - hbox[0], hbox[3] - hbox[1]], "buckets": nb, "rows": HEAD_ROWS,
        "cloak_tile": [cbox[2] - cbox[0], cbox[3] - cbox[1]], "cloak_buckets": nc,
        "hairs": HAIRS, "faces": FACES, "cloaks": CLOAKS, "classes": CLASSES, "races": races,
        "gear_hides": [GEAR_HIDES.get(c, 0) for c in CLASSES],
        "gear": {r: [int(any((ROW_GEAR + i, b) in parts[r][0] for b in range(nb))) for i in range(len(CLASSES))] for r in races},
        "skins": {r: P.SKIN_NAMES[r] for r in P.RACES}, "hair_colours": P.HAIR_NAMES, "dyes": P.DYE_NAMES,
    }
    for race in races:
        heads, cloaks = parts[race]
        Image.fromarray(sheet_of(heads, HEAD_ROWS, nb, hbox)).save(art / ("hero_%s_parts.png" % race))
        Image.fromarray(sheet_of(cloaks, len(CLOAKS), max(nc, 1), cbox)).save(art / ("hero_%s_cloaks.png" % race))
    n_heroes = 0
    for race in races:
        heads, cloaks = parts[race]
        # What a head or a cloak may cover in each bucket, against its joint.
        hext = [None] * nb
        for (r, b), t in heads.items():
            hext[b] = union(hext[b], bbox(t))
        cext = [None] * nc
        for (r, b), t in cloaks.items():
            cext[b] = union(cext[b], bbox(t))
        for cls in CLASSES:
            # Her body's folders: the walk and the fight, and (when they are rendered) the emotes.
            dirs = [d for d in (root / ("body_%s_%s" % (race, cls)), root / ("emote_%s_%s" % (race, cls))) if d.exists()]
            if not dirs:
                continue
            strips, mids = {}, []
            bottom = 0
            for d in dirs:
                st = RawSet(d, pal)
                meta = json.loads((d / "meta.json").read_text())
                anch = json.loads((d / "anchors.json").read_text())
                st.learn(["%s_%02d" % (a, i) for a, n in meta.items() for i in range(n)])
                for a, n in meta.items():
                    name = strip_name(a)
                    if not name:
                        continue
                    frames, marks, ext = [], [], None
                    for i in range(n):
                        f = st.finish("%s_%02d" % (a, i), hf=True)
                        h, bk = anch[a][i]["head"], anch[a][i]["back"]
                        hb, bb = nearest(buckets["head"], h[2:]), nearest(buckets["back"], bk[2:])
                        ho = (round((RES - h[0]) / BLOCK - half_h), round(h[1] / BLOCK - half_h))
                        bo = (round((RES - bk[0]) / BLOCK - half_c), round(bk[1] / BLOCK - half_c))
                        frames.append(f)
                        marks.append((ho, hb, bo, bb))
                        box = bbox(f)
                        if name in ("idle", "walk") and box:
                            mids.append((box[0] + box[2]) / 2.0)
                        for o, e in ((ho, hext[hb]), (bo, cext[bb] if cext else None)):
                            if e:
                                box = union(box, (o[0] + e[0], o[1] + e[1], o[0] + e[2], o[1] + e[3]))
                        ext = union(ext, box)
                    strips[name] = (frames, marks, ext)
                    bottom = max(bottom, ext[3])
            # One middle and one bottom line for the hero (her body's middle, her feet): every strip is drawn centred
            # on the one and standing on the other. Each strip is as wide and as tall as its own frames need, so a
            # death's width is not paid by every frame of the walk.
            centre = int(round(sorted(mids)[len(mids) // 2]))
            y1 = min(bottom + PAD, RES // BLOCK)
            key = "hero_%s_%s" % (race, cls)
            look, sizes = {}, []
            for name, (frames, marks, ext) in strips.items():
                half = max(centre - ext[0], ext[2] - centre) + PAD
                x0, x1, y0 = centre - half, centre + half, max(ext[1] - PAD, 0)
                img = np.zeros((y1 - y0, (x1 - x0) * len(frames), 4), np.uint8)
                for i, f in enumerate(frames):
                    lo, hi = max(x0, 0), min(x1, f.shape[1])
                    img[:, i * (x1 - x0) + lo - x0:i * (x1 - x0) + hi - x0] = f[y0:y1, lo:hi]
                # Where each frame's head and cloak tiles go (their top left, in the frame), and which.
                look[name] = [v for ho, hb, bo, bb in marks for v in (ho[0] + hbox[0] - x0, ho[1] + hbox[1] - y0, hb, bo[0] + cbox[0] - x0, bo[1] + cbox[1] - y0, bb)]
                sizes.append("%s:%dx%dx%d" % (name, len(frames), x1 - x0, y1 - y0))
                Image.fromarray(img).save(art / ("%s_%s.png" % (key, name) if name != "idle" else key + ".png"))
            side = {"frames": len(strips["walk"][0]), "fps": 12, "scale": SCALE, "atk_frames": len(strips["atk"][0]),
                    "hit_frames": len(strips["hit"][0]), "die_frames": len(strips["die"][0]),
                    "emotes": {e: len(strips[e][0]) for e in EMOTES if e in strips}, "look": look}
            (art / (key + "_walk.json")).write_text(json.dumps(side) + "\n")
            n_heroes += 1
            print(key, " ".join(sizes))
    pal.save()
    rows = P.palette_rows(pal.rows)
    Image.fromarray(np.array(rows, np.uint8).reshape(P.ROWS, P.TONES, 3)).convert("RGBA").save(art / "hero_palette.png")
    (art / "hero_looks.json").write_text(json.dumps(looks) + "\n")
    print("LOOKS heroes=%d races=%d head_tile=%dx%d buckets=%d cloak_tile=%dx%d buckets=%d fixed_rows=%d" % (
        n_heroes, len(races), looks["tile"][0], looks["tile"][1], nb, looks["cloak_tile"][0], looks["cloak_tile"][1], nc, len(pal.rows)))


# ---- re-render some classes' bodies without rendering everything

def _offset(old, new, rows):
    """where in the full frame `new` the picture `old` was cut from: (x0, y0, share of pixels that agree)."""
    h, w = old.shape[:2]
    pad = max(h, w)
    big = np.zeros((new.shape[0] + 2 * pad, new.shape[1] + 2 * pad), np.int32)
    big[pad:pad + new.shape[0], pad:pad + new.shape[1]] = np.where(new[..., 3] > 0, new[..., 0].astype(np.int32) + 1, 0)
    want = np.where(old[..., 3] > 0, old[..., 0].astype(np.int32) + 1, 0)[:rows]
    wins = np.lib.stride_tricks.sliding_window_view(big, want.shape)
    best = (0, 0, -1)
    for y in range(wins.shape[0]):
        hits = (wins[y] == want).sum((1, 2))
        x = int(hits.argmax())
        if hits[x] > best[2]:
            best = (x - pad, y - pad, int(hits[x]))
    return best[0], best[1], best[2] / want.size


def cmd_patch(root, art, classes):
    """Writes anew the body strips of these classes from <root>/body_* and emote_*, leaving every head and cloak
    tile alone: each strip is cut where the old one was cut (found by laying the old picture, whose head and chest
    have not moved, on the new one), grown if the new figure needs more room, and the tiles' places in the frame
    moved by as much. For a change to what is below the chest (a robe, legs)."""
    here = Path(__file__).resolve().parent
    pal = Palette(here / "hero_palette.json")
    kept = len(pal.rows)
    for race in P.RACES:
        for cls in classes:
            dirs = [d for d in (root / ("body_%s_%s" % (race, cls)), root / ("emote_%s_%s" % (race, cls))) if d.exists()]
            if not dirs:
                continue
            key = "hero_%s_%s" % (race, cls)
            side = json.loads((art / (key + "_walk.json")).read_text())
            sizes, worst = [], 1.0
            for d in dirs:
                st = RawSet(d, pal)
                meta = json.loads((d / "meta.json").read_text())
                st.learn(["%s_%02d" % (a, i) for a, n in meta.items() for i in range(n)])
                for a, n in meta.items():
                    name = strip_name(a)
                    if not name:
                        continue
                    path = art / ("%s_%s.png" % (key, name) if name != "idle" else key + ".png")
                    old = np.array(Image.open(path).convert("RGBA"))
                    w = old.shape[1] // n
                    frames = [st.finish("%s_%02d" % (a, i), hf=True) for i in range(n)]
                    x0, y0, score = _offset(old[:, :w], frames[0], old.shape[0] // 2)
                    worst = min(worst, score)
                    ext = None
                    for f in frames:
                        ext = union(ext, bbox(f))
                    centre, y1 = x0 + w // 2, y0 + old.shape[0]
                    if ext[3] > y1:
                        print("%s %s: %d px of the new figure fall under the old bottom line" % (key, name, ext[3] - y1))
                    half = max(w // 2, centre - ext[0] + PAD, ext[2] - centre + PAD)
                    nx0, nx1, ny0 = centre - half, centre + half, min(y0, max(ext[1] - PAD, 0))
                    img = np.zeros((y1 - ny0, (nx1 - nx0) * n, 4), np.uint8)
                    for i, f in enumerate(frames):
                        lx, hx = max(nx0, 0), min(nx1, f.shape[1])
                        ly, hy = max(ny0, 0), min(y1, f.shape[0])
                        img[ly - ny0:hy - ny0, i * (nx1 - nx0) + lx - nx0:i * (nx1 - nx0) + hx - nx0] = f[ly:hy, lx:hx]
                    look = side["look"][name]
                    for i in range(len(look) // 6):
                        look[6 * i] += x0 - nx0
                        look[6 * i + 1] += y0 - ny0
                        look[6 * i + 3] += x0 - nx0
                        look[6 * i + 4] += y0 - ny0
                    Image.fromarray(img).save(path)
                    sizes.append("%s:%dx%d" % (name, nx1 - nx0, y1 - ny0))
            (art / (key + "_walk.json")).write_text(json.dumps(side) + "\n")
            print(key, "agree %.3f" % worst, " ".join(sizes))
    if len(pal.rows) != kept:
        raise SystemExit("new materials: run the whole import instead")

# ---- the game's composition, for contact sheets (realm/godot/src/looks.rs does the same)

class Art:
    def __init__(self, art):
        self.art = art
        self.looks = json.loads((art / "hero_looks.json").read_text())
        self.pal = np.asarray(Image.open(art / "hero_palette.png").convert("RGB"))
        self.parts = {}

    def race_parts(self, race):
        if race not in self.parts:
            self.parts[race] = (np.asarray(Image.open(self.art / ("hero_%s_parts.png" % race)).convert("RGBA")),
                                np.asarray(Image.open(self.art / ("hero_%s_cloaks.png" % race)).convert("RGBA")))
        return self.parts[race]

    def colour(self, px, race, look):
        """index pixels (n, 4) -> rgba."""
        row = px[:, 0].astype(np.int64)
        r = P.RACES.index(race)
        row = np.where(row == P.MARK["skin"], P.ROW_SKIN + r * 8 + look["skin"], row)
        row = np.where(row == P.MARK["hair"], P.ROW_HAIR + look["hair_colour"], row)
        row = np.where(row == P.MARK["dye_a"], P.ROW_DYE + look["dye_a"], row)
        row = np.where(row == P.MARK["dye_b"], P.ROW_DYE + look["dye_b"], row)
        row = np.where(row == P.MARK["cloak"], P.ROW_DYE + look["cloak_colour"], row)
        if look.get("worn", 0):                  # her metal in her armour tier's finish (realm_core::looks palette_row)
            fixed = (row >= P.ROW_FIXED) & (row < P.ROW_FIXED + P.FIXED_ROWS)
            row = np.where(fixed, P.ROW_WORN + (look["worn"] - 1) * P.FIXED_ROWS + row - P.ROW_FIXED, row)
        c = self.pal[row, px[:, 1] >> 5].astype(np.float32)
        c = np.where((px[:, 2:3] & P.SEAM) > 0, c * P.LINE, c)
        out = np.zeros((len(px), 4), np.uint8)
        out[:, :3] = c.astype(np.uint8)
        out[:, 3] = np.where(px[:, 0] > 0, 255, 0)
        return out

    def frame(self, race, cls, strip, i, look):
        key = "hero_%s_%s" % (race, cls)
        side = json.loads((self.art / (key + "_walk.json")).read_text())
        img = np.asarray(Image.open(self.art / ("%s_%s.png" % (key, strip) if strip != "idle" else key + ".png")).convert("RGBA"))
        n = len(side["look"][strip]) // 6
        fw = img.shape[1] // n
        body = img[:, i * fw:(i + 1) * fw].copy()
        gear_path = self.art / (key + "_gear.json")
        if gear_path.exists():                   # what she wears laid on her body (gear_post.py; realm/godot/src/gear.rs)
            import gear_post  # noqa: E402
            g = json.loads(gear_path.read_text())
            gimg = np.asarray(Image.open(self.art / (key + "_gear.png")).convert("RGBA"))
            sets, arms = g["layers"]
            rects = g["strips"].get(strip)
            if rects:
                for layer in (min(look.get("set", 0), sets - 1), sets + (look.get("arm", 0) if look.get("arm", 0) < arms else 0)):
                    gx, gy, w_, h_, dx, dy = rects[i][layer]
                    if w_:
                        cutp = np.zeros_like(body)
                        cutp[dy:dy + h_, dx:dx + w_] = gimg[gy:gy + h_, gx:gx + w_]
                        body = gear_post.over(body, cutp)
        hx, hy, hb, bx, by, bb = side["look"][strip][i * 6:i * 6 + 6]
        heads, cloaks = self.race_parts(race)
        L = self.looks
        tw, th = L["tile"]
        cw, ch = L["cloak_tile"]
        ci = CLASSES.index(cls)
        if look.get("set", 0) and gear_path.exists():   # her armour set's headgear (realm_core::wears SET_HELM_CLASS)
            ci = [2, 3, 6, 1][look["set"] - 1]
        gear = look.get("gear", 1) and L["gear"][race][ci]
        hides = L["gear_hides"][ci] if gear else 0
        tile = heads[0:th, hb * tw:(hb + 1) * tw].copy()
        rows = []
        if look["face"] and not hides & 2:
            rows.append(ROW_FACE + look["face"] - 1)
        if look["hair"] and not hides & 1:
            rows.append(ROW_HAIR + look["hair"] - 1)
        if gear:
            rows.append(ROW_GEAR + ci)
        for r in rows:
            t = heads[r * th:(r + 1) * th, hb * tw:(hb + 1) * tw]
            on = t[..., 3] > 0
            tile[on] = t[on]
            tile[on & (t[..., 0] == P.ERASE)] = 0
        out = body.copy()
        H, W = body.shape[:2]
        for ty in range(th):
            for tx in range(tw):
                x, y = hx + tx, hy + ty
                if 0 <= x < W and 0 <= y < H and tile[ty, tx, 0] and (body[y, x, 0] == 0 or body[y, x, 2] & P.FRONT):
                    out[y, x] = tile[ty, tx]
        if look["cloak"]:
            t = cloaks[(look["cloak"] - 1) * ch:look["cloak"] * ch, bb * cw:(bb + 1) * cw]
            for ty in range(ch):
                for tx in range(cw):
                    x, y = bx + tx, by + ty
                    if 0 <= x < W and 0 <= y < H and t[ty, tx, 0] and out[y, x, 0] == 0:
                        out[y, x] = t[ty, tx]
        return self.colour(out.reshape(-1, 4), race, look).reshape(H, W, 4)


DEFAULT = {"hair": 1, "hair_colour": 1, "skin": 0, "face": 0, "gear": 1, "cloak": 0, "cloak_colour": 0, "dye_a": 0, "dye_b": 0}


def cmd_sheet(art, out, args):
    """rows of looks: each argument is race:class[:strip[:key=value,...]] (strip `walk`; `all` every strip's frames)."""
    a = Art(art)
    rows = []
    for spec in args:
        bits = spec.split(":")
        race, cls = bits[0], bits[1]
        strip = bits[2] if len(bits) > 2 and bits[2] else "walk"
        look = dict(DEFAULT)
        if len(bits) > 3:
            look.update({k: int(v) for k, v in (kv.split("=") for kv in bits[3].split(","))})
        side = json.loads((art / ("hero_%s_%s_walk.json" % (race, cls))).read_text())
        for s in ([k for k in side["look"] if k != "idle"] if strip == "all" else [strip]):
            n = len(side["look"][s]) // 6
            rows.append([a.frame(race, cls, s, i, look) for i in range(n)])
    sc = 4
    w = max(sum(f.shape[1] for f in r) for r in rows)
    h = sum(r[0].shape[0] for r in rows)
    img = Image.new("RGBA", (w * sc, h * sc), (58, 66, 58, 255))
    y = 0
    for r in rows:
        x = 0
        for f in r:
            t = Image.fromarray(f)
            img.alpha_composite(t.resize((t.width * sc, t.height * sc), Image.NEAREST), (x * sc, y * sc))
            x += f.shape[1]
        y += r[0].shape[0]
    img.convert("RGB").save(out)
    print("SHEET", out, img.size)


if __name__ == "__main__":
    if len(sys.argv) >= 4 and sys.argv[1] == "buckets":
        cmd_buckets(Path(sys.argv[2]), Path(sys.argv[3]))
    elif len(sys.argv) >= 5 and sys.argv[1] == "import":
        cmd_import(Path(sys.argv[2]), Path(sys.argv[3]), Path(sys.argv[4]))
    elif len(sys.argv) >= 5 and sys.argv[1] == "patch":
        cmd_patch(Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4:])
    elif len(sys.argv) >= 4 and sys.argv[1] == "sheet":
        cmd_sheet(Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4:])
    else:
        raise SystemExit(__doc__)
