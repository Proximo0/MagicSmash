"""The stable's mounts and pets (Horde & Hearth, 15 Dec 2026), drawn by code in the figures' style: built at 4x from
shaded shapes (capsules for limbs and necks, ellipses for bodies and heads), each pixel knowing its material and how
lit it is, then shrunk as post.py shrinks the heroes' renders: a 4x4 block takes the material most of it is and that
material's most common of three flat tones, a darker pixel where two materials meet, a 1 px outline.

  python3 tools/char3d/beasts2d.py <art dir> [sheet.png]

Writes for every mount `mount_<art>_walk.png` (8 frames), `mount_<art>.png` (the standing frame) and
`mount_<art>_walk.json` (frames, fps, scale, `saddle`: where a rider's hips sit, in sprite px from the frame's
bottom centre, one [x, y] a frame, and `front`: how many px of the bottom rows to draw over the rider); for every
pet `pet_<art>_walk.png` (8 frames), `pet_<art>_idle.png` (4 frames), `pet_<art>.png` and its json. The art names
are the core's (`realm/core/src/tables/beasts.rs`). Needs only numpy and Pillow; nothing from outside.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

S = 4                                    # render scale (post.py's 4x)
OUT = np.array([18, 13, 20], np.uint8)   # post.py's outline
LINE = 0.62
L = np.array([-0.55, 0.62, 0.56])        # light from the upper left, in front (x right, y up, z out)
L = L / np.linalg.norm(L)
SCALE = 0.4667                           # the heroes' sidecar scale: sprite px to field px
FPS = 10
MK = 1.4                                 # mounts drawn 1.4x their plan, so a saddle sits at a rider's hip


class Pic:
    """A 4x canvas: material id, shade (0..1) and coverage, drawn far to near (each shape over the last)."""

    def __init__(self, w, h, k=1.0):
        self.w, self.h = w, h
        self.mat = np.zeros((h * S, w * S), np.int32)
        self.lit = np.zeros((h * S, w * S), np.float32)
        ys, xs = np.mgrid[0:h * S, 0:w * S]
        # Sprite coordinates of each sub-pixel's centre: x from the centre line, y up from the bottom.
        # `k` draws the same plan k times larger (the mounts: planned at pony scale, drawn to stand by the heroes).
        self.X = ((xs + 0.5) / S - w / 2) / k
        self.Y = (h - (ys + 0.5) / S) / k

    def put(self, mask, mat, lit):
        self.mat[mask] = mat
        self.lit[mask] = np.clip(lit[mask] if np.ndim(lit) else lit, 0, 1)

    def ell(self, cx, cy, rx, ry, mat, rot=0.0, gain=1.0, flat=False):
        c, s = math.cos(rot), math.sin(rot)
        dx, dy = self.X - cx, self.Y - cy
        u, v = (dx * c + dy * s) / rx, (-dx * s + dy * c) / ry
        d = u * u + v * v
        m = d <= 1
        if flat:
            self.put(m, mat, np.full(d.shape, gain * 0.6))
            return
        nz = np.sqrt(np.clip(1 - d, 0, 1))
        nx, ny = u * c - v * s, u * s + v * c
        self.put(m, mat, gain * (0.25 + 0.75 * (nx * L[0] + ny * L[1] + nz * L[2])))

    def cap(self, p0, p1, r0, r1, mat, gain=1.0):
        """A tapered capsule from p0 (radius r0) to p1 (r1)."""
        (x0, y0), (x1, y1) = p0, p1
        vx, vy = x1 - x0, y1 - y0
        ln2 = vx * vx + vy * vy or 1e-6
        t = np.clip(((self.X - x0) * vx + (self.Y - y0) * vy) / ln2, 0, 1)
        px, py = x0 + t * vx, y0 + t * vy
        r = r0 + (r1 - r0) * t
        dx, dy = self.X - px, self.Y - py
        dist = np.sqrt(dx * dx + dy * dy)
        m = dist <= r
        q = np.clip(dist / np.maximum(r, 1e-3), 0, 1)
        nz = np.sqrt(1 - q * q)
        nx, ny = dx / np.maximum(dist, 1e-6) * q, dy / np.maximum(dist, 1e-6) * q
        self.put(m, mat, gain * (0.25 + 0.75 * (nx * L[0] + ny * L[1] + nz * L[2])))

    def poly(self, pts, mat, gain=0.7):
        """A flat polygon (cloth, barding): even-odd fill."""
        m = np.zeros(self.X.shape, bool)
        n = len(pts)
        for i in range(n):
            (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % n]
            cross = ((y0 > self.Y) != (y1 > self.Y)) & (self.X < (x1 - x0) * (self.Y - y0) / ((y1 - y0) or 1e-9) + x0)
            m ^= cross
        self.put(m, mat, np.full(self.X.shape, gain))

    def shrink(self, pal):
        """post.py's shrink with fixed tones: `pal[mat]` is (dark, mid, light)."""
        h, w = self.h, self.w
        kb = self.mat.reshape(h, S, w, S).transpose(0, 2, 1, 3).reshape(h, w, S * S)
        lb = self.lit.reshape(h, S, w, S).transpose(0, 2, 1, 3).reshape(h, w, S * S)
        nm = max(pal) + 1
        counts = (kb[..., None] == np.arange(nm)).sum(2)
        m = counts[..., 0] < 8
        mid = counts[..., 1:].argmax(2) + 1
        mine = kb == mid[..., None]
        tone = np.where(lb < 0.34, 0, np.where(lb < 0.68, 1, 2))
        votes = ((tone[..., None] == np.arange(3)) & mine[..., None]).sum(2)
        t = votes.argmax(-1)
        o = np.zeros((h, w, 4), np.uint8)
        tab = np.zeros((nm, 3, 3), np.uint8)
        for k, v in pal.items():
            tab[k] = v
        col = tab[mid, t]
        o[m, :3] = col[m]
        o[m, 3] = 255
        seam = np.zeros_like(m)
        seam[:, :-1] |= (mid[:, :-1] != mid[:, 1:]) & m[:, :-1] & m[:, 1:]
        seam[:-1, :] |= (mid[:-1, :] != mid[1:, :]) & m[:-1, :] & m[1:, :]
        o[seam, :3] = (o[seam, :3] * LINE).astype(np.uint8)
        p = np.pad(m, 1)
        edge = (p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]) & ~m
        o[edge, :3] = OUT
        o[edge, 3] = 255
        return o


def ramp(dark, mid, light):
    return (dark, mid, light)


# ---------------------------------------------------------------- four legs
def ik(hip, foot, a, b, bend):
    """The knee of a two-bone leg from `hip` to `foot` (lengths a, b), bent to the side `bend` (+1 forward)."""
    dx, dy = foot[0] - hip[0], foot[1] - hip[1]
    d = min(math.hypot(dx, dy), a + b - 1e-3)
    ang = math.atan2(dy, dx)
    k = math.acos(max(-1, min(1, (a * a + d * d - b * b) / (2 * a * d))))
    return hip[0] + a * math.cos(ang + bend * k), hip[1] + a * math.sin(ang + bend * k)


def foot_at(phase, stride, lift, duty=0.62):
    """Where a foot is (x along the body, y up) at a phase of the walk: on the ground going back, then up and forward."""
    p = phase % 1.0
    if p < duty:
        return stride / 2 - stride * p / duty, 0.0
    q = (p - duty) / (1 - duty)
    return -stride / 2 + stride * (0.5 - 0.5 * math.cos(math.pi * q)), lift * math.sin(math.pi * q)


# A lateral walk: left hind, left fore, right hind, right fore a quarter apart.
PHASE = {"lh": 0.0, "lf": 0.25, "rh": 0.5, "rf": 0.75}


def quad(pic, q, f, nf, moving=True):
    """A four-legged beast, facing right. `q` is its plan (sizes and materials), `f` the frame of `nf`."""
    ph = f / nf if moving else 0.0
    bob = (math.cos(4 * math.pi * ph) * q.get("bob", 0.8)) if moving else 0.0
    leg = q["leg"]
    by = leg + q["body_r"] * 0.55 + bob          # the body's centre height
    bl = q["body_len"]
    hips = {"h": (-bl * 0.42, by - q["body_r"] * 0.3), "f": (bl * 0.40, by - q["body_r"] * 0.25)}
    stride, lift = (q["stride"], q["lift"]) if moving else (0, 0)

    def one_leg(side, near):
        end = side[1]
        hip = hips[end]
        fx, fy = foot_at(PHASE[side] + 0.0, stride, lift) if moving else ((-0.06 if side[0] == "l" else 0.06) * bl, 0.0)
        foot = (hip[0] + fx + (0.0 if end == "f" else -0.5), fy + q["hoof"] * 0.5)
        a, b = q["thigh"], leg + q["body_r"] * 0.2 - q["thigh"]
        bend = 1 if end == "h" else -1
        knee = ik(hip, foot, a, b, bend)
        m = q["leg_mat"] if near else q["far_mat"]
        g = 1.0 if near else 0.75
        pic.cap(hip, knee, q["thigh_r"] * (1.0 if end == "h" else 0.85), q["shin_r"] * 1.2, m, g)
        pic.cap(knee, foot, q["shin_r"], q["shin_r"] * 0.85, m, g)
        if q.get("hoof_mat"):
            pic.ell(foot[0] + 0.3, foot[1] - q["hoof"] * 0.1, q["shin_r"] * 1.05, q["hoof"] * 0.55, q["hoof_mat"] if near else q["far_hoof"], gain=g)
        elif q.get("paw"):
            pic.ell(foot[0] + q["paw"] * 0.4, foot[1] - 0.2, q["paw"], q["paw"] * 0.6, m, gain=g)

    one_leg("rh", False)
    one_leg("rf", False)
    # Tail behind the body.
    if q.get("tail"):
        q["tail"](pic, (-bl * 0.5, by + q["body_r"] * 0.35), ph, moving)
    pic.ell(0, by, bl * 0.55, q["body_r"], q["body_mat"], rot=q.get("body_tilt", 0.0))
    if q.get("belly"):
        pic.ell(bl * 0.02, by - q["body_r"] * 0.45, bl * 0.4, q["body_r"] * 0.45, q["belly"], gain=0.85)
    nod = math.sin(4 * math.pi * ph + 0.6) * q.get("nod", 0.6) if moving else 0.0
    neck0 = (bl * 0.42, by + q["body_r"] * 0.35)
    neck1 = (neck0[0] + q["neck"][0], neck0[1] + q["neck"][1] + nod)
    pic.cap(neck0, neck1, q["neck_r"][0], q["neck_r"][1], q["body_mat"])
    if q.get("mane"):
        q["mane"](pic, neck0, neck1, ph)
    q["head"](pic, neck1, ph, nod)
    if q.get("dress"):
        q["dress"](pic, by, bl, ph)
    one_leg("lh", True)
    one_leg("lf", True)
    if q.get("front_dress"):
        q["front_dress"](pic, by, bl, ph)
    return (round(-bl * 0.05), round(by + q["body_r"] * 0.85))


# ---------------------------------------------------------------- the mounts
M_COAT, M_DARK, M_MANE, M_HOOF, M_FHOOF, M_EYE, M_LEATHER, M_METAL, M_CLOTH, M_BELLY, M_HORN, M_FAR = range(1, 13)
M_PAW, M_GUM, M_TOOTH = range(13, 16)


def horse_head(size, eye=True):
    def head(pic, p, ph, nod):
        x, y = p
        pic.ell(x + size * 0.15, y + size * 0.1, size * 0.62, size * 0.5, M_COAT, rot=-0.3)
        pic.cap((x + size * 0.3, y - size * 0.05), (x + size * 1.35, y - size * 0.55), size * 0.42, size * 0.3, M_COAT)
        pic.ell(x - size * 0.05, y + size * 0.62, size * 0.16, size * 0.34, M_DARK, rot=0.2)       # ear
        if eye:
            pic.ell(x + size * 0.35, y + size * 0.15, size * 0.12, size * 0.12, M_EYE, flat=True)
    return head


def mane_of(mat, thick=1.0, hang=1.6):
    def mane(pic, a, b, ph):
        for i in range(5):
            t = i / 4
            x, y = a[0] + (b[0] - a[0]) * t - 1.2, a[1] + (b[1] - a[1]) * t + 1.0
            sw = math.sin(2 * math.pi * ph * 2 + i) * 0.4
            pic.cap((x, y + 0.8), (x - hang + sw, y - hang * 1.2), 1.2 * thick, 0.6 * thick, mat)
    return mane


def tail_of(mat, length=10.0, thick=1.6, droop=1.0):
    def tail(pic, p, ph, moving):
        sw = math.sin(2 * math.pi * ph * 2) * (1.2 if moving else 0.3)
        x, y = p
        mid = (x - length * 0.35, y - length * 0.15 * droop)
        end = (x - length * 0.45 + sw, y - length * 0.85 * droop)
        pic.cap((x + 0.5, y), mid, thick * 0.9, thick * 1.1, mat)
        pic.cap(mid, end, thick * 1.1, thick * 0.5, mat)
    return tail


def saddle_of(cloth=True):
    def dress(pic, by, bl, ph):
        top = by + 6.2
        if cloth:
            pic.poly([(-bl * 0.18, top - 1), (bl * 0.16, top - 1), (bl * 0.2, by - 2.5), (-bl * 0.24, by - 2.5)], M_CLOTH, 0.62)
        pic.ell(-bl * 0.02, top - 0.4, bl * 0.2, 1.6, M_LEATHER)
        pic.cap((-bl * 0.05, top - 1.5), (-bl * 0.05, by - 3.5), 0.45, 0.45, M_LEATHER, 0.6)    # girth strap
    return dress


def barding(pic, by, bl, ph):
    top = by + 6.5
    pic.poly([(-bl * 0.5, by + 2), (-bl * 0.3, top), (bl * 0.25, top), (bl * 0.52, by + 4.5), (bl * 0.5, by - 4.5),
              (bl * 0.25, by - 6.5), (-bl * 0.3, by - 6.5), (-bl * 0.55, by - 3)], M_CLOTH, 0.6)
    for i in range(5):
        x = -bl * 0.42 + i * bl * 0.2
        pic.ell(x, by - 5.4, 1.1, 1.3, M_METAL)
    pic.ell(-bl * 0.02, top + 0.2, bl * 0.2, 1.7, M_LEATHER)


def warg_head(size):
    def head(pic, p, ph, nod):
        x, y = p
        pic.ell(x + size * 0.1, y + size * 0.05, size * 0.7, size * 0.55, M_COAT)
        pic.cap((x + size * 0.4, y - size * 0.1), (x + size * 1.45, y - size * 0.35), size * 0.36, size * 0.2, M_COAT)
        pic.ell(x + size * 1.42, y - size * 0.32, size * 0.16, size * 0.14, M_DARK, flat=True)        # nose
        pic.poly([(x - size * 0.25, y + size * 0.4), (x + size * 0.05, y + size * 0.45), (x - size * 0.2, y + size * 1.05)], M_DARK, 0.55)
        pic.poly([(x + size * 0.12, y + size * 0.42), (x + size * 0.42, y + size * 0.42), (x + size * 0.2, y + size * 1.0)], M_COAT, 0.8)
        pic.ell(x + size * 0.5, y + size * 0.12, size * 0.11, size * 0.09, M_EYE, flat=True)
    return head


def elk_head(size):
    base = horse_head(size)

    def head(pic, p, ph, nod):
        x, y = p
        for side, g in ((1, M_FAR), (0, M_HORN)):
            o = -1.2 * side
            ax, ay = x + o, y + size * 0.55
            pic.cap((ax, ay), (ax - 3.5, ay + 6.5), 0.75, 0.6, g)
            pic.cap((ax - 3.5, ay + 6.5), (ax - 8.5, ay + 9.5), 0.6, 0.4, g)
            pic.cap((ax - 2.4, ay + 4.5), (ax + 1.8, ay + 9.0), 0.55, 0.35, g)
            pic.cap((ax - 5.5, ay + 7.8), (ax - 5.0, ay + 12.0), 0.5, 0.3, g)
        base(pic, p, ph, nod)
        pic.cap((x + size * 0.6, y - size * 0.45), (x + size * 0.75, y - size * 1.0), size * 0.18, size * 0.1, M_DARK)   # bell
    return head


def ghost_mane(pic, a, b, ph):
    for i in range(6):
        t = i / 5
        x, y = a[0] + (b[0] - a[0]) * t - 1, a[1] + (b[1] - a[1]) * t + 1.2
        sw = math.sin(2 * math.pi * ph * 2 + i * 0.9) * 1.4
        pic.cap((x, y + 0.6), (x - 4.5 + sw, y + 1.5 - i * 0.2), 1.3, 0.3, M_MANE)


# ---------------------------------------------------------------- the warg: a wolf, not a horse
# A wolf's own shape: a deep chest and a high, ruffed shoulder, a tucked waist, the back falling to lower hips, hind
# legs with a long hock, broad paws, a long low head carried forward with pricked ears, a heavy brush of a tail. It
# trots (the diagonal pairs together), its head low and steady.
TROT = {"lh": 0.0, "rf": 0.04, "rh": 0.5, "lf": 0.54}


def warg(pic, q, f, nf, moving=True):
    ph = f / nf if moving else 0.0
    bob = math.cos(4 * math.pi * ph) * 0.7 if moving else 0.0
    stride, lift = (13.0, 4.2) if moving else (0.0, 0.0)
    sh = (6.0, 21.5 + bob)                     # the shoulder's top (withers)
    hp = (-15.0, 18.0 + bob * 0.6)             # the hip
    chest = (4.5, 15.5 + bob)

    def leg(side, near):
        fore = side[1] == "f"
        m = M_COAT if near else M_FAR
        g = 1.0 if near else 0.72
        if moving:
            fx, fy = foot_at(TROT[side], stride, lift, duty=0.55)
        else:
            fx, fy = ((0.8 if side[0] == "l" else -0.8), 0.0)
        if fore:
            top = (sh[0] - 1.5 + (0.6 if near else -0.4), sh[1] - 6.0)
            foot = (top[0] + fx + 0.5, fy + 1.1)
            elbow = ik(top, (foot[0], foot[1] + 4.0), 6.5, top[1] - foot[1] - 4.0 - 0.5, -1)
            wrist = (foot[0] - 0.2, foot[1] + 3.6)
            pic.cap(top, elbow, 3.6, 2.0, m, g)
            pic.cap(elbow, wrist, 1.9, 1.4, m, g)
            pic.cap(wrist, (foot[0] + 0.4, foot[1]), 1.4, 1.3, m, g)
        else:
            top = (hp[0] + (0.6 if near else -0.4), hp[1] - 1.0)
            foot = (top[0] + fx - 0.5, fy + 1.1)
            hock = (foot[0] - 2.6, foot[1] + 6.0)
            knee = ik(top, hock, 7.5, 7.0, 1)
            pic.cap(top, knee, 4.4, 2.6, m, g)              # the haunch
            pic.cap(knee, hock, 2.3, 1.5, m, g)
            pic.cap(hock, (foot[0] + 0.3, foot[1] + 0.3), 1.5, 1.3, m, g)
        # a broad paw: the pad and the toes forward
        pic.ell(foot[0] + 1.3, foot[1] - 0.2, 2.2, 1.25, M_PAW if near else M_FAR, gain=g)
        pic.ell(foot[0] + 2.9, foot[1] - 0.35, 0.7, 0.55, M_DARK, flat=True)

    leg("rh", False)
    leg("rf", False)
    # The tail: a heavy brush that hangs from the rump and sways.
    sw = math.sin(2 * math.pi * ph * 2) * (1.0 if moving else 0.25)
    t0 = (hp[0] - 4.5, hp[1] + 3.0)
    t1 = (t0[0] - 3.6, t0[1] - 3.2)
    t2 = (t1[0] - 1.4 + sw, t1[1] - 7.0)
    pic.cap(t0, t1, 2.0, 3.1, M_MANE)
    pic.cap(t1, t2, 3.1, 1.6, M_MANE)
    pic.cap((t2[0] + 0.3, t2[1] + 1.4), (t2[0] - 0.2 + sw * 0.4, t2[1] - 0.6), 1.5, 0.7, M_DARK)
    # The body: hips, a tucked waist, the deep chest; then the ruff over the shoulders.
    pic.ell(hp[0], hp[1] - 0.5, 6.2, 5.4, M_COAT, rot=-0.15)
    pic.cap((hp[0] + 2.0, hp[1] - 1.2), (chest[0] - 2.0, chest[1] - 1.5), 4.4, 5.6, M_COAT)
    pic.ell(chest[0], chest[1], 7.4, 7.0, M_COAT, rot=0.25)
    pic.ell(chest[0] + 1.5, chest[1] - 4.2, 4.2, 3.0, M_BELLY, gain=0.85)          # the pale chest
    pic.cap((hp[0] + 3.5, hp[1] - 4.6), (chest[0] - 3.0, chest[1] - 6.2), 1.2, 1.8, M_BELLY, 0.7)
    # Its hackles standing over the shoulders.
    for i in range(6):
        x = sh[0] - 4.5 + i * 2.2
        y = sh[1] + 1.2 - abs(i - 2.2) * 0.5
        pic.cap((x, y - 1.5), (x - 1.6, y + 2.4 - (0.5 if i % 2 else 0.0)), 1.6, 0.5, M_MANE)
    # The neck, low and forward, the ruff round it, and the head.
    nod = math.sin(4 * math.pi * ph + 0.6) * 0.35 if moving else 0.0
    n0 = (sh[0] + 3.0, sh[1] - 3.5)
    n1 = (n0[0] + 6.5, n0[1] - 0.5 + nod)
    pic.cap(n0, n1, 5.6, 4.0, M_COAT)
    for i in range(5):
        x = n0[0] + 0.8 + i * 1.6
        pic.cap((x, n0[1] - 3.0 - i * 0.2), (x - 2.2, n0[1] - 7.5 + i * 0.4), 1.7, 0.6, M_MANE)     # throat ruff
    hx, hy = n1
    for ear, m in ((-1.2, M_FAR), (0.6, M_DARK)):
        pic.poly([(hx + ear - 1.4, hy + 3.0), (hx + ear + 1.6, hy + 3.2), (hx + ear - 0.6, hy + 7.6)], m, 0.55)
    pic.ell(hx + 0.8, hy + 0.8, 4.4, 3.6, M_COAT, rot=-0.12)                        # the skull
    pic.cap((hx + 3.0, hy + 0.6), (hx + 8.8, hy - 0.6), 2.5, 1.5, M_COAT)            # the muzzle
    pic.cap((hx + 3.0, hy - 1.6), (hx + 8.0, hy - 2.6), 1.5, 0.9, M_BELLY, 0.8)      # the lower jaw, pale
    pic.ell(hx + 9.0, hy - 0.3, 0.9, 0.8, M_DARK, flat=True)                         # the nose
    pic.poly([(hx + 5.0, hy - 1.2), (hx + 8.4, hy - 1.7), (hx + 8.2, hy - 2.1), (hx + 5.2, hy - 1.9)], M_GUM, 0.6)  # the bared lip
    pic.ell(hx + 6.4, hy - 1.75, 0.35, 0.5, M_TOOTH, flat=True)
    pic.ell(hx + 7.6, hy - 1.95, 0.3, 0.45, M_TOOTH, flat=True)
    pic.cap((hx + 1.4, hy + 2.0), (hx + 3.6, hy + 1.3), 0.6, 0.4, M_DARK, 0.6)        # the brow
    pic.ell(hx + 2.7, hy + 1.0, 0.75, 0.55, M_EYE, flat=True)
    # A rider's seat: a fur pad on a leather saddle, the girth under the chest.
    top = sh[1] + 0.6
    pic.poly([(sh[0] - 9.0, top - 1.2), (sh[0] - 1.5, top - 0.4), (sh[0] - 1.0, top - 5.0), (sh[0] - 9.5, top - 5.6)], M_CLOTH, 0.62)
    pic.ell(sh[0] - 5.2, top + 0.2, 4.8, 1.5, M_LEATHER)
    pic.cap((sh[0] - 4.0, top - 1.0), (chest[0] - 4.0, chest[1] - 6.0), 0.5, 0.5, M_LEATHER, 0.6)
    leg("lh", True)
    leg("lf", True)
    return (round(sh[0] - 5.2), round(top + 0.6))


H = dict(leg=20.0, body_r=7.6, body_len=30.0, thigh=10.0, thigh_r=3.4, shin_r=1.5, hoof=2.2, stride=11.0, lift=4.0,
         neck=(6.0, 9.0), neck_r=(4.2, 3.0), leg_mat=M_COAT, far_mat=M_FAR, hoof_mat=M_HOOF, far_hoof=M_FHOOF, bob=0.8)


def mount_plans():
    brown = ramp((58, 36, 26), (104, 66, 42), (148, 100, 64))
    out = {}
    out["pony"] = (dict(H, leg=14.0, body_r=7.0, body_len=24.0, thigh=7.0, thigh_r=3.2, shin_r=1.5, stride=8.0, lift=3.0,
                        neck=(4.5, 6.5), neck_r=(4.0, 3.0), head=horse_head(4.2), mane=mane_of(M_MANE, 1.3, 2.0),
                        tail=tail_of(M_MANE, 10, 2.0), dress=saddle_of(True), belly=None),
                   {M_COAT: ramp((70, 52, 38), (118, 92, 66), (160, 132, 98)), M_FAR: ramp((46, 34, 26), (74, 58, 44), (98, 78, 58)),
                    M_MANE: ramp((40, 30, 24), (70, 54, 40), (96, 78, 58)), M_DARK: ramp((34, 26, 22), (56, 44, 36), (76, 60, 48)),
                    M_HOOF: ramp((30, 26, 24), (52, 46, 42), (74, 66, 60)), M_FHOOF: ramp((22, 20, 20), (36, 32, 30), (50, 46, 42)),
                    M_EYE: ramp((12, 10, 12), (16, 12, 14), (24, 20, 22)), M_LEATHER: ramp((52, 30, 20), (92, 56, 34), (130, 84, 52)),
                    M_CLOTH: ramp((50, 58, 42), (78, 90, 62), (104, 120, 84))})
    out["palfrey"] = (dict(H, head=horse_head(5.0), mane=mane_of(M_MANE, 1.0, 1.6), tail=tail_of(M_MANE, 13, 1.7), dress=saddle_of(True)),
                      {M_COAT: brown, M_FAR: ramp((40, 26, 20), (70, 46, 32), (96, 66, 46)), M_MANE: ramp((22, 16, 14), (40, 30, 26), (58, 44, 38)),
                       M_DARK: ramp((22, 16, 14), (40, 30, 26), (58, 44, 38)), M_HOOF: ramp((30, 26, 24), (52, 46, 42), (74, 66, 60)),
                       M_FHOOF: ramp((22, 20, 20), (36, 32, 30), (50, 46, 42)), M_EYE: ramp((12, 10, 12), (16, 12, 14), (24, 20, 22)),
                       M_LEATHER: ramp((40, 24, 18), (74, 44, 28), (108, 68, 44)), M_CLOTH: ramp((70, 26, 26), (118, 44, 40), (156, 70, 60))})
    out["elk"] = (dict(H, leg=21.0, body_r=7.8, body_len=30.0, neck=(5.0, 8.0), head=elk_head(4.8), mane=mane_of(M_DARK, 1.4, 1.4),
                       tail=tail_of(M_DARK, 4, 1.4, 0.6), dress=saddle_of(True), belly=M_BELLY),
                  {M_COAT: ramp((62, 48, 34), (110, 86, 58), (150, 122, 86)), M_FAR: ramp((42, 32, 24), (70, 56, 40), (94, 76, 56)),
                   M_DARK: ramp((38, 28, 22), (64, 48, 36), (86, 66, 50)), M_BELLY: ramp((84, 72, 56), (128, 112, 88), (166, 150, 120)),
                   M_HORN: ramp((96, 84, 64), (156, 140, 110), (204, 190, 156)), M_HOOF: ramp((30, 26, 24), (52, 46, 42), (74, 66, 60)),
                   M_FHOOF: ramp((22, 20, 20), (36, 32, 30), (50, 46, 42)), M_EYE: ramp((12, 10, 12), (16, 12, 14), (24, 20, 22)),
                   M_LEATHER: ramp((40, 24, 18), (74, 44, 28), (108, 68, 44)), M_CLOTH: ramp((36, 54, 50), (58, 86, 78), (84, 116, 104)),
                   M_MANE: ramp((38, 28, 22), (64, 48, 36), (86, 66, 50))})
    out["warg"] = (dict(draw=warg, k=1.12),
                   {M_COAT: ramp((50, 50, 54), (88, 88, 92), (130, 128, 128)), M_FAR: ramp((30, 30, 34), (52, 52, 56), (74, 72, 74)),
                    M_MANE: ramp((40, 40, 44), (70, 70, 74), (112, 110, 110)), M_DARK: ramp((20, 18, 22), (34, 32, 36), (50, 48, 52)),
                    M_BELLY: ramp((96, 92, 86), (140, 136, 126), (178, 172, 160)), M_PAW: ramp((34, 32, 36), (58, 56, 60), (84, 82, 84)),
                    M_EYE: ramp((200, 150, 40), (236, 190, 60), (255, 226, 120)), M_GUM: ramp((70, 22, 26), (96, 32, 34), (120, 44, 44)),
                    M_TOOTH: ramp((190, 182, 160), (214, 206, 184), (234, 228, 210)),
                    M_LEATHER: ramp((40, 24, 18), (74, 44, 28), (108, 68, 44)), M_CLOTH: ramp((46, 34, 28), (74, 58, 46), (100, 82, 64))})
    out["destrier"] = (dict(H, leg=21.0, body_r=8.4, body_len=33.0, thigh_r=3.8, shin_r=1.7, neck=(6.0, 9.5), neck_r=(4.8, 3.4),
                            head=horse_head(5.4), mane=mane_of(M_MANE, 1.1, 1.8), tail=tail_of(M_MANE, 15, 1.9),
                            dress=barding, belly=None),
                       {M_COAT: ramp((22, 20, 26), (38, 36, 44), (60, 58, 68)), M_FAR: ramp((14, 12, 16), (26, 24, 30), (40, 38, 46)),
                        M_MANE: ramp((12, 10, 14), (24, 22, 28), (36, 34, 42)), M_DARK: ramp((12, 10, 14), (24, 22, 28), (36, 34, 42)),
                        M_HOOF: ramp((40, 40, 44), (70, 70, 76), (104, 104, 110)), M_FHOOF: ramp((26, 26, 30), (44, 44, 50), (64, 64, 70)),
                        M_EYE: ramp((120, 30, 24), (170, 48, 36), (210, 80, 60)), M_LEATHER: ramp((30, 18, 14), (56, 34, 24), (84, 54, 38)),
                        M_CLOTH: ramp((60, 18, 22), (96, 30, 34), (130, 48, 50)), M_METAL: ramp((70, 72, 80), (130, 132, 140), (190, 192, 198))})
    out["pale"] = (dict(H, leg=21.0, body_r=7.8, body_len=31.0, head=horse_head(5.0), mane=ghost_mane, tail=tail_of(M_MANE, 15, 2.2, 0.8),
                        dress=saddle_of(False), belly=None),
                   {M_COAT: ramp((120, 132, 150), (176, 190, 206), (228, 238, 246)), M_FAR: ramp((84, 96, 116), (124, 138, 158), (160, 174, 192)),
                    M_MANE: ramp((110, 170, 190), (160, 220, 230), (214, 250, 252)), M_DARK: ramp((90, 104, 124), (134, 148, 166), (176, 190, 206)),
                    M_HOOF: ramp((110, 170, 190), (160, 220, 230), (214, 250, 252)), M_FHOOF: ramp((84, 130, 150), (120, 170, 186), (160, 206, 216)),
                    M_EYE: ramp((60, 180, 200), (120, 230, 240), (200, 255, 255)), M_LEATHER: ramp((70, 76, 92), (106, 114, 132), (140, 150, 168))})
    return out


# ---------------------------------------------------------------- the pets
P_FUR, P_FAR, P_DARK, P_EYE, P_BELLY, P_BEAK, P_WING, P_BONE, P_GLOW, P_CORE, P_HALO = range(1, 12)


def small_quad(pic, f, nf, moving, p):
    """A cat, a dog, a ferret, a bone hound: `quad` at a pet's size with paws."""
    return quad(pic, p, f, nf, moving)


def cat_head(size):
    def head(pic, pt, ph, nod):
        x, y = pt
        pic.ell(x + size * 0.2, y + size * 0.15, size * 0.75, size * 0.62, P_FUR)
        pic.poly([(x - size * 0.35, y + size * 0.45), (x + size * 0.05, y + size * 0.6), (x - size * 0.25, y + size * 1.25)], P_DARK, 0.6)
        pic.poly([(x + size * 0.25, y + size * 0.55), (x + size * 0.65, y + size * 0.5), (x + size * 0.4, y + size * 1.2)], P_FUR, 0.85)
        pic.ell(x + size * 0.62, y + size * 0.2, size * 0.14, size * 0.16, P_EYE, flat=True)
        pic.ell(x + size * 0.85, y - size * 0.05, size * 0.22, size * 0.18, P_BELLY)
    return head


def dog_head(size, ear_down=True):
    def head(pic, pt, ph, nod):
        x, y = pt
        pic.ell(x + size * 0.15, y + size * 0.1, size * 0.7, size * 0.6, P_FUR)
        pic.cap((x + size * 0.4, y - size * 0.05), (x + size * 1.2, y - size * 0.25), size * 0.38, size * 0.26, P_FUR)
        pic.ell(x + size * 1.22, y - size * 0.2, size * 0.15, size * 0.13, P_DARK, flat=True)
        if ear_down:
            pic.cap((x - size * 0.1, y + size * 0.45), (x - size * 0.4, y - size * 0.3), size * 0.25, size * 0.2, P_DARK)
        else:
            pic.poly([(x - size * 0.3, y + size * 0.4), (x + size * 0.1, y + size * 0.5), (x - size * 0.25, y + size * 1.1)], P_DARK, 0.6)
        pic.ell(x + size * 0.45, y + size * 0.15, size * 0.12, size * 0.12, P_EYE, flat=True)
    return head


def skull_head(size):
    def head(pic, pt, ph, nod):
        x, y = pt
        pic.ell(x + size * 0.1, y + size * 0.1, size * 0.68, size * 0.58, P_BONE)
        pic.cap((x + size * 0.4, y - size * 0.1), (x + size * 1.25, y - size * 0.3), size * 0.32, size * 0.2, P_BONE)
        pic.ell(x + size * 0.35, y + size * 0.15, size * 0.2, size * 0.2, P_DARK, flat=True)                 # socket
        pic.ell(x + size * 0.38, y + size * 0.16, size * 0.08, size * 0.08, P_GLOW, flat=True, gain=1.6)
        for i in range(3):
            pic.ell(x + size * (0.7 + i * 0.2), y - size * 0.45, size * 0.06, size * 0.12, P_DARK, flat=True)
    return head


def ribs(pic, by, bl, ph):
    for i in range(5):
        x = -bl * 0.32 + i * bl * 0.16
        pic.cap((x, by + 2.2), (x - 0.8, by - 2.6), 0.55, 0.45, P_DARK, 0.5)


def quad_pet(scale, body, head, tail, pal, **kw):
    base = dict(leg=5.0 * scale, body_r=2.6 * scale, body_len=10.0 * scale, thigh=2.8 * scale, thigh_r=1.3 * scale,
                shin_r=0.65 * scale, hoof=0.6, stride=4.2 * scale, lift=1.8 * scale, neck=(2.0 * scale, 2.4 * scale),
                neck_r=(1.6 * scale, 1.3 * scale), leg_mat=P_FUR, far_mat=P_FAR, hoof_mat=None, paw=0.8 * scale,
                head=head, tail=tail, bob=0.35 * scale, nod=0.3, body_mat=P_FUR)
    base.update(kw)
    return ("quad", base, pal)


def bird(pic, f, nf, moving, b):
    """A raven or an owl: a hop on the ground (raven) or wings beating in the air (owl)."""
    ph = f / nf
    s = b["size"]
    if b.get("flies"):
        lift = 6.0 * s + (math.sin(2 * math.pi * ph) * 1.0 * s if moving else math.sin(2 * math.pi * ph) * 0.5 * s)
        flap = math.sin(2 * math.pi * ph * (2 if moving else 1))
    else:
        hop = abs(math.sin(2 * math.pi * ph)) if moving else 0.0
        lift = hop * 2.2 * s
        flap = 0.0
    y0 = 2.4 * s + lift
    if not b.get("flies"):
        for dx, m in ((0.2, P_FAR), (-0.4, P_BEAK)):
            pic.cap((dx * s, y0 - 1.0 * s), (dx * s + 0.2 * s, y0 - 2.4 * s), 0.25 * s, 0.22 * s, m)
            pic.cap((dx * s + 0.2 * s, y0 - 2.4 * s), (dx * s + 0.9 * s, y0 - 2.45 * s), 0.22 * s, 0.18 * s, m)
    if b.get("flies"):
        wy = y0 + 0.6 * s
        pic.poly([(-0.6 * s, wy), (0.8 * s, wy), (-1.5 * s, wy + 3.8 * s * flap), (-3.0 * s, wy + 3.4 * s * flap)], P_FAR, 0.5)
    up = b.get("upright")
    if up:
        # An owl stands upright: a tall body, the head on top, turning now and then in the idle.
        pic.ell(-0.2 * s, y0 + 0.6 * s, 1.6 * s, 2.0 * s, P_FUR)
        pic.ell(0.3 * s, y0 + 0.2 * s, 1.0 * s, 1.5 * s, P_BELLY, gain=0.9)
        pic.ell(-0.7 * s, y0 + 0.5 * s, 1.0 * s, 1.7 * s, P_WING, rot=0.15)
        turn = 0.0 if moving else (0.35 * s if f == 2 else 0.0)
        hx, hy = 0.1 * s - turn, y0 + 3.0 * s
        pic.ell(hx, hy, 1.4 * s, 1.2 * s, P_FUR)
        pic.ell(hx + 0.25 * s, hy - 0.1 * s, 1.05 * s, 0.95 * s, P_BELLY, flat=True, gain=1.3)
        blink = (not moving) and f == 3
        for ex in (-0.15, 0.65):
            pic.ell(hx + ex * s, hy + 0.05 * s, 0.24 * s, 0.08 * s if blink else 0.24 * s, P_EYE, flat=True)
        pic.poly([(hx + 0.15 * s, hy - 0.3 * s), (hx + 0.45 * s, hy - 0.3 * s), (hx + 0.3 * s, hy - 0.85 * s)], P_BEAK, 0.7)
        return
    pic.ell(0, y0, 2.0 * s, 1.5 * s, P_FUR, rot=0.35 if not b.get("flies") else 0.05)
    pic.ell(0.4 * s, y0 - 0.45 * s, 1.3 * s, 0.9 * s, P_BELLY, gain=0.9)
    pic.poly([(-1.6 * s, y0 + 0.2 * s), (-3.6 * s, y0 - 0.6 * s), (-3.2 * s, y0 + 0.4 * s)], P_DARK, 0.5)          # tail
    hx, hy = 1.5 * s, y0 + 1.5 * s
    if not moving and f in (1, 2):
        hx, hy = 2.0 * s, y0 + 0.6 * s - (0.5 * s if f == 2 else 0.0)
    pic.ell(hx, hy, 1.15 * s, 1.1 * s, P_FUR)
    if b.get("face"):
        pic.ell(hx + 0.35 * s, hy - 0.05 * s, 0.85 * s, 0.85 * s, P_BELLY, flat=True, gain=1.3)
        pic.ell(hx + 0.15 * s, hy + 0.1 * s, 0.22 * s, 0.22 * s, P_EYE, flat=True)
        pic.ell(hx + 0.75 * s, hy + 0.1 * s, 0.22 * s, 0.22 * s, P_EYE, flat=True)
        pic.poly([(hx + 0.4 * s, hy - 0.2 * s), (hx + 0.6 * s, hy - 0.2 * s), (hx + 0.5 * s, hy - 0.7 * s)], P_BEAK, 0.7)
    else:
        pic.poly([(hx + 0.8 * s, hy + 0.3 * s), (hx + 2.4 * s, hy - 0.2 * s), (hx + 0.8 * s, hy - 0.5 * s)], P_BEAK, 0.75)
        pic.ell(hx + 0.4 * s, hy + 0.25 * s, 0.2 * s, 0.2 * s, P_EYE, flat=True)
    wy = y0 + 0.4 * s
    if b.get("flies"):
        pic.poly([(-0.8 * s, wy), (0.9 * s, wy + 0.2 * s), (-1.0 * s, wy + 4.2 * s * flap + 0.3 * s), (-2.8 * s, wy + 3.6 * s * flap)], P_WING, 0.75)
    else:
        pic.ell(-0.5 * s, y0 + 0.1 * s, 1.6 * s, 0.9 * s, P_WING, rot=0.3)


def toad(pic, f, nf, moving, b):
    ph = f / nf
    s = b["size"]
    hop = max(0.0, math.sin(2 * math.pi * ph)) if moving else 0.0
    breathe = 0.12 * s * math.sin(2 * math.pi * ph * 2) if not moving else 0.0
    y0 = 1.8 * s + hop * 2.4 * s
    stretch = 1 + 0.3 * hop
    pic.cap((-1.6 * s, y0 - 0.6 * s), (-2.6 * s * stretch, 0.4 * s + hop * 0.5 * s), 0.7 * s, 0.5 * s, P_FAR)
    pic.ell(0, y0, 2.4 * s * stretch, (1.6 * s + breathe) / stretch, P_FUR)
    pic.ell(0.6 * s, y0 - 0.7 * s, 1.6 * s, 0.7 * s, P_BELLY, gain=0.9)
    for wx in (-1.0, 0.3, 1.2):
        pic.ell(wx * s, y0 + 0.7 * s, 0.35 * s, 0.25 * s, P_DARK, flat=True)
    pic.ell(1.3 * s, y0 + 1.1 * s, 0.55 * s, 0.5 * s, P_FUR)
    pic.ell(1.45 * s, y0 + 1.2 * s, 0.28 * s, 0.28 * s, P_EYE, flat=True, gain=1.4)
    pic.cap((-1.4 * s, y0 - 0.6 * s), (-1.9 * s * stretch, 0.3 * s), 0.75 * s, 0.55 * s, P_FUR)
    pic.cap((1.2 * s, y0 - 0.8 * s), (1.6 * s + hop * 0.8 * s, 0.3 * s), 0.45 * s, 0.35 * s, P_FUR)


def wisp(pic, f, nf, moving, b):
    ph = f / nf
    s = b["size"]
    y0 = 7.0 * s + math.sin(2 * math.pi * ph) * 1.0 * s
    for i in range(4):
        t = (ph + i / 4) % 1
        pic.ell(-1.2 * s - t * 2.5 * s, y0 - 0.5 * s + math.sin(2 * math.pi * (t + i * 0.3)) * 0.8 * s, (1 - t) * 0.9 * s + 0.2, (1 - t) * 0.9 * s + 0.2, P_GLOW, flat=True, gain=1.2)
    pic.ell(0, y0, 2.6 * s, 2.6 * s, P_HALO, flat=True, gain=0.4)
    pic.ell(0, y0, 1.9 * s, 1.9 * s, P_GLOW, gain=1.1)
    pic.ell(0.2 * s, y0 + 0.2 * s, 1.0 * s, 1.0 * s, P_CORE, flat=True, gain=1.7)


def pet_plans():
    eye = ramp((150, 140, 40), (210, 196, 70), (240, 230, 120))
    dark_eye = ramp((10, 8, 10), (16, 12, 14), (24, 20, 22))
    out = {}
    out["cat"] = quad_pet(1.0, None, cat_head(2.8), tail_of(P_FUR, 7.0, 0.8, -0.9), {
        P_FUR: ramp((54, 44, 40), (104, 82, 64), (150, 120, 90)), P_FAR: ramp((40, 32, 30), (70, 56, 46), (96, 78, 62)),
        P_DARK: ramp((34, 28, 26), (56, 46, 40), (78, 64, 54)), P_EYE: eye, P_BELLY: ramp((120, 104, 90), (170, 152, 132), (206, 190, 170))},
        stride=4.0, nod=0.2)
    out["dog"] = quad_pet(1.2, None, dog_head(2.6), tail_of(P_FUR, 5.5, 0.8, -0.4), {
        P_FUR: ramp((60, 46, 30), (112, 88, 56), (160, 130, 86)), P_FAR: ramp((42, 32, 22), (74, 58, 38), (100, 80, 54)),
        P_DARK: ramp((34, 24, 18), (58, 42, 30), (80, 60, 42)), P_EYE: dark_eye, P_BELLY: ramp((120, 100, 70), (170, 146, 104), (206, 184, 140))})
    out["ferret"] = quad_pet(1.0, None, dog_head(2.0, ear_down=False), tail_of(P_FUR, 6.0, 1.0, 0.3), {
        P_FUR: ramp((70, 56, 40), (126, 104, 74), (176, 150, 110)), P_FAR: ramp((50, 40, 30), (84, 70, 50), (114, 96, 70)),
        P_DARK: ramp((30, 24, 20), (52, 42, 34), (74, 60, 48)), P_EYE: dark_eye, P_BELLY: ramp((150, 136, 110), (196, 182, 152), (230, 220, 196))},
        leg=3.2, body_len=14.0, body_r=2.2, thigh=1.8, stride=3.6, neck=(2.2, 1.4), bob=0.5)
    out["bonehound"] = quad_pet(1.3, None, skull_head(2.4), tail_of(P_BONE, 6.0, 0.5, -0.2), {
        P_BONE: ramp((120, 108, 86), (178, 166, 136), (222, 212, 184)), P_FUR: ramp((120, 108, 86), (178, 166, 136), (222, 212, 184)),
        P_FAR: ramp((84, 76, 62), (124, 114, 94), (156, 146, 122)), P_DARK: ramp((30, 26, 24), (46, 40, 36), (62, 56, 50)),
        P_GLOW: ramp((70, 160, 150), (110, 220, 200), (190, 255, 240))},
        dress=ribs, body_r=2.2, thigh_r=0.9, shin_r=0.45, neck_r=(0.9, 0.8))
    out["raven"] = ("bird", dict(size=2.0), {
        P_FUR: ramp((20, 20, 28), (38, 38, 50), (62, 62, 80)), P_FAR: ramp((24, 22, 20), (44, 40, 36), (62, 56, 50)),
        P_BELLY: ramp((26, 26, 34), (44, 44, 58), (68, 68, 86)), P_DARK: ramp((14, 14, 20), (26, 26, 36), (40, 40, 52)),
        P_BEAK: ramp((30, 28, 30), (56, 52, 54), (84, 78, 80)), P_EYE: ramp((150, 140, 120), (200, 190, 170), (240, 230, 210)),
        P_WING: ramp((16, 16, 24), (32, 32, 44), (56, 56, 74))})
    out["owl"] = ("bird", dict(size=2.1, face=True, upright=True), {
        P_FUR: ramp((96, 72, 46), (150, 116, 76), (196, 160, 110)), P_FAR: ramp((70, 52, 34), (110, 84, 56), (146, 114, 78)),
        P_BELLY: ramp((180, 168, 146), (224, 214, 192), (246, 240, 226)), P_DARK: ramp((70, 52, 34), (110, 84, 56), (146, 114, 78)),
        P_BEAK: ramp((110, 96, 70), (160, 144, 110), (200, 186, 150)), P_EYE: ramp((12, 10, 12), (18, 14, 16), (28, 22, 24)),
        P_WING: ramp((84, 62, 40), (136, 104, 68), (180, 146, 100))})
    out["toad"] = ("toad", dict(size=2.0), {
        P_FUR: ramp((52, 62, 30), (90, 104, 50), (128, 142, 74)), P_FAR: ramp((36, 44, 22), (62, 74, 36), (86, 100, 50)),
        P_BELLY: ramp((120, 116, 70), (168, 162, 104), (204, 198, 140)), P_DARK: ramp((40, 34, 20), (66, 56, 34), (90, 78, 48)),
        P_EYE: ramp((170, 130, 30), (220, 176, 50), (250, 214, 100))})
    out["wisp"] = ("wisp", dict(size=1.7), {
        P_GLOW: ramp((70, 150, 130), (120, 210, 180), (190, 250, 226)), P_CORE: ramp((200, 250, 230), (230, 255, 244), (250, 255, 252)),
        P_HALO: ramp((40, 90, 84), (56, 120, 108), (70, 140, 126))})
    return out


def strip(draw, w, h, n, pal, moving=True, k=1.0):
    frames, extra = [], []
    for f in range(n):
        p = Pic(w, h, k)
        extra.append(draw(p, f, n, moving))
        frames.append(p.shrink(pal))
    return np.concatenate(frames, 1), extra


def mount_frame(plan, pal):
    def draw(p, f, n, moving):
        if "draw" in plan:
            x, y = plan["draw"](p, plan, f, n, moving)
        else:
            x, y = quad(p, dict(plan, body_mat=M_COAT), f, n, moving)
        k = MK * plan.get("k", 1.0)
        return [round(x * k, 2), round(y * k, 2)]
    return draw


def pet_frame(kind, plan):
    def draw(p, f, n, moving):
        if kind == "quad":
            quad(p, plan, f, n, moving)
        elif kind == "bird":
            bird(p, f, n, moving, plan)
        elif kind == "toad":
            toad(p, f, n, moving, plan)
        else:
            wisp(p, f, n, moving, plan)
        return None
    return draw


def write(out, key, walk, still, idle, meta):
    Image.fromarray(walk).save(os.path.join(out, key + "_walk.png"))
    Image.fromarray(still).save(os.path.join(out, key + ".png"))
    if idle is not None:
        Image.fromarray(idle).save(os.path.join(out, key + "_idle.png"))
    with open(os.path.join(out, key + "_walk.json"), "w") as fh:
        json.dump(meta, fh, separators=(", ", ": "))
        fh.write("\n")


def main():
    out = sys.argv[1]
    sheet = sys.argv[2] if len(sys.argv) > 2 else None
    rows = []
    MW, MH, N = 90, 78, 8
    for art, (plan, pal) in mount_plans().items():
        k = MK * plan.get("k", 1.0)
        walk, sad = strip(mount_frame(plan, pal), MW, MH, N, pal, k=k)
        still, s0 = strip(mount_frame(plan, pal), MW, MH, 1, pal, moving=False, k=k)
        meta = {"frames": N, "fps": FPS, "scale": SCALE, "saddle": sad, "saddle_still": s0[0], "veil": 1 if art == "pale" else 0}
        write(out, "mount_" + art, walk, still, None, meta)
        rows.append(("mount_" + art, walk, MW))
    PW, PH = 30, 26
    for art, (kind, plan, pal) in pet_plans().items():
        d = pet_frame(kind, plan)
        walk, _ = strip(d, PW, PH, N, pal)
        idle, _ = strip(d, PW, PH, 4, pal, moving=False) if kind in ("bird", "toad", "wisp") else strip(d, PW, PH, 1, pal, moving=False)
        if idle.shape[1] == PW:
            idle = np.concatenate([idle] * 4, 1)
        still = idle[:, :PW]
        meta = {"frames": N, "idle_frames": 4, "fps": FPS, "scale": SCALE, "glow": 1 if art == "wisp" else 0, "flies": 1 if art in ("owl", "wisp") else 0}
        write(out, "pet_" + art, walk, still, idle, meta)
        rows.append(("pet_" + art, walk, PW))
        rows.append(("pet_" + art + " idle", idle, PW))
    if sheet:
        sc = 4
        wmax = max(r[1].shape[1] for r in rows) * sc
        hs = [r[1].shape[0] * sc + 8 for r in rows]
        img = Image.new("RGBA", (wmax + 8, sum(hs)), (58, 66, 58, 255))
        y = 0
        for (name, st, _), hh in zip(rows, hs):
            im = Image.fromarray(st).resize((st.shape[1] * sc, st.shape[0] * sc), Image.NEAREST)
            img.alpha_composite(im, (4, y + 4))
            y += hh
        img.convert("RGB").save(sheet)


if __name__ == "__main__":
    main()
