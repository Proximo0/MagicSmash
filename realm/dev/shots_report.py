#!/usr/bin/env python3
"""The contact sheet and the change table for realm/dev/shots.sh. Fails (exit 1) only for a missing, blank or black
shot; a scene that changed a lot is only listed."""
import argparse
import json
import os
import re
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont

# A shot is blank when its grey levels hardly spread, black when almost all of it is near black.
BLANK_STDDEV = 3.0
BLACK_LEVEL = 8
BLACK_SHARE = 0.97
# What the game says it drew (facts.json) counts as changed when it falls by more than this share.
COUNT_DROP = 0.3
# "Changed a lot": this share of the small picture's pixels differs by more than DIFF_LEVEL (0..255, any channel),
# or the count of colours in it moved by more than COLOUR_SHIFT.
SMALL = (240, 135)
DIFF_LEVEL = 24
# Two runs of one build differ by 0.5% at most (29 Dec 2026, llvmpipe on llvmpipe).
CHANGED_SHARE = 0.02
COLOUR_SHIFT = 0.25
THUMB = (480, 270)
LABEL_H = 22


def scenes(only):
    """The scene names, read from the harness so there is one list."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "client", "tests", "scene_shots.gd")
    text = open(path, encoding="utf-8").read()
    names = re.findall(r'^\t\["(\w+)", \d+,', text, re.M) + re.findall(r'^const TOWN: Array = \["(\w+)"', text, re.M)
    return [n for n in names if not only or n in only]


def stats(img):
    grey = img.convert("L")
    hist = grey.histogram()
    n = sum(hist)
    mean = sum(i * c for i, c in enumerate(hist)) / n
    stddev = (sum(c * (i - mean) ** 2 for i, c in enumerate(hist)) / n) ** 0.5
    black = sum(hist[:BLACK_LEVEL]) / n
    small = img.convert("RGB").resize(SMALL, Image.NEAREST).point(lambda v: v & 0xF0)
    colours = len(small.getcolors(SMALL[0] * SMALL[1]))
    return stddev, black, colours


def changed_share(a, b):
    a = a.convert("RGB").resize(SMALL, Image.BOX)
    b = b.convert("RGB").resize(SMALL, Image.BOX)
    r, g, bl = ImageChops.difference(a, b).split()
    worst = ImageChops.lighter(ImageChops.lighter(r, g), bl)
    hist = worst.histogram()
    return sum(hist[DIFF_LEVEL + 1:]) / sum(hist)


def sheet(rows, path, columns):
    """rows: (label, picture or None)."""
    lines = (len(rows) + columns - 1) // columns
    out = Image.new("RGB", (columns * THUMB[0], lines * (THUMB[1] + LABEL_H)), (30, 30, 34))
    draw = ImageDraw.Draw(out)
    font = ImageFont.load_default(16)
    for i, (label, img) in enumerate(rows):
        x = i % columns * THUMB[0]
        y = i // columns * (THUMB[1] + LABEL_H)
        draw.text((x + 6, y + 2), label, fill=(240, 220, 160), font=font)
        if img is not None:
            out.paste(img.convert("RGB").resize(THUMB, Image.LANCZOS), (x, y + LABEL_H))
        else:
            draw.text((x + 180, y + 140), "NO SHOT", fill=(255, 80, 80), font=font)
    out.save(path, optimize=True)


def facts(folder):
    path = os.path.join(folder, "facts.json")
    if not folder or not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def count_text(now, was):
    """("animals 9 -> 0", True when a count fell a lot)."""
    parts, fell = [], False
    for key, n in now.items():
        n, old = int(n), was.get(key)
        if old is None:
            if n:
                parts.append("%s %d" % (key.replace("_", " "), n))
            continue
        old = int(old)
        if n or old:
            parts.append("%s %d -> %d" % (key.replace("_", " "), old, n) if n != old else "%s %d" % (key.replace("_", " "), n))
        fell = fell or (old > 0 and n < old * (1.0 - COUNT_DROP))
    return ", ".join(parts), fell


def load(folder, name):
    path = os.path.join(folder, name + ".png")
    return Image.open(path) if os.path.exists(path) else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--head", required=True)
    ap.add_argument("--base", default="")
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", default="")
    ap.add_argument("--note", default="")
    args = ap.parse_args()
    names = scenes([n for n in args.only.split(",") if n])
    broken, changed, table, head_rows, pairs = [], [], [], [], []
    now_facts, was_facts = facts(args.head), facts(args.base)
    for name in names:
        img = load(args.head, name)
        old = load(args.base, name) if args.base else None
        head_rows.append((name, img))
        verdict, share = "ok", ""
        counts, fell = count_text(now_facts.get(name, {}), was_facts.get(name, {}))
        if img is None:
            verdict = "MISSING"
            broken.append(name)
        else:
            stddev, black, colours = stats(img)
            if stddev < BLANK_STDDEV or black > BLACK_SHARE:
                verdict = "BLANK" if black <= BLACK_SHARE else "BLACK"
                broken.append(name)
            if old is not None:
                s = changed_share(old, img)
                share = "%.1f%%" % (s * 100)
                was = stats(old)[2]
                shift = (colours - was) / max(was, 1)
                if verdict == "ok" and (s > CHANGED_SHARE or abs(shift) > COLOUR_SHIFT):
                    verdict = "CHANGED" if shift > -COLOUR_SHIFT else "CHANGED, LOST COLOURS"
                    changed.append(name)
                if verdict == "ok" and fell:
                    verdict = "FEWER DRAWN"
                    changed.append(name)
                colours_txt = "%d -> %d" % (was, colours)
            else:
                colours_txt = str(colours)
                if args.base and verdict == "ok":
                    verdict = "new scene"
            table.append((name, share, colours_txt, counts, verdict))
            if old is not None:
                pairs += [("%s  BEFORE" % name, old), ("%s  AFTER  %s %s" % (name, share, "" if verdict == "ok" else verdict), img)]
        if img is None:
            table.append((name, "", "", counts, verdict))
    sheet(head_rows, os.path.join(args.out, "sheet.png"), 2)
    if pairs:
        # The scenes that changed come first.
        order = sorted(range(0, len(pairs), 2), key=lambda i: pairs[i][0].split()[0] not in changed)
        sheet([pairs[j] for i in order for j in (i, i + 1)], os.path.join(args.out, "compare.png"), 2)

    lines = ["## Screenshot checks", ""]
    if args.note:
        lines += [args.note, ""]
    if broken:
        lines += ["**Broken (missing, blank or black):** " + ", ".join(broken), ""]
    if args.base:
        lines += ["**Changed a lot:** " + (", ".join(changed) if changed else "none"), ""]
    lines += ["| scene | pixels changed | colours | drawn | verdict |", "| --- | --- | --- | --- | --- |"]
    lines += ["| %s | %s | %s | %s | %s |" % row for row in table]
    lines += ["", "Pictures: the `realm-shots` artifact (`sheet.png`, `compare.png`)."]
    text = "\n".join(lines) + "\n"
    open(os.path.join(args.out, "report.md"), "w", encoding="utf-8").write(text)
    print("\n".join("SHOT %-24s %6s %-11s %-34s %s" % row for row in table))
    print("SHOTS_REPORT scenes=%d broken=%d changed=%d" % (len(names), len(broken), len(changed)))
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
