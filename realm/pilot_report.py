#!/usr/bin/env python3
"""Sums party pilot runs (client/tests/pilot.gd, film_party.sh): python3 pilot_report.py RUN_DIR... [--md]

A run dir holds one folder per hero with pilot.json. Prints, by role: minutes in the field, damage taken and
healing received a minute, downs, raises given and taken, potions, dodges and missed warnings; the monsters and
attacks that hurt most; the wipes (every hero of a run down at once) and where they fell; the delve's legs; the
curse shrine; frames a second of the hero on screen. Ends with one line: PILOT_REPORT runs= heroes= wipes=.
"""
import json
import os
import sys
from collections import Counter, defaultdict


def load(run):
    heroes = []
    for name in sorted(os.listdir(run)):
        p = os.path.join(run, name, "pilot.json")
        if os.path.isfile(p):
            with open(p) as f:
                heroes.append(json.load(f))
    return heroes


def downs_of(h):
    """(start, end) wall-time spans she lay downed or fallen, and where she went down."""
    spans, start, where = [], None, None
    end_t = max([r["wall"] for r in h["rows"]] or [0])
    for r in h["rows"]:
        if r["what"] == "down":
            start, where = r["wall"], (r.get("x"), r.get("y"), r.get("near", {}))
        elif r["what"] == "up" and start is not None:
            spans.append((start, r["wall"], where))
            start = None
    if start is not None:
        spans.append((start, end_t, where))
    return spans


def wipes(heroes):
    """Moments every hero of the run was down at once: [(wall, where)]."""
    spans = [downs_of(h) for h in heroes]
    if len(spans) < 2 or any(not s for s in spans):
        return []
    out = []
    for s0, e0, w0 in spans[0]:
        lo, hi = s0, e0
        ok = True
        for other in spans[1:]:
            hit = [(max(lo, s), min(hi, e)) for s, e, _ in other if s < hi and e > lo]
            if not hit:
                ok = False
                break
            lo, hi = max(h[0] for h in hit), min(h[1] for h in hit)
        if ok and lo < hi:
            out.append((lo, w0))
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        print(__doc__)
        return 2
    role = defaultdict(Counter)
    role_min = Counter()
    hit_by = Counter()
    skills = defaultdict(Counter)
    wipe_rows, legs, shrines, fps, heroes_n = [], [], [], [], 0
    for run in args:
        hs = load(run)
        heroes_n += len(hs)
        for h in hs:
            s, r = h["stats"], h["role"]
            mins = max(float(s.get("field_secs", 0)) / 60.0, 0.01)
            role_min[r] += mins
            for k in ("damage_taken", "healed", "downs", "raises_given", "raised_by_ally", "potions", "dodges",
                      "missed_warnings", "kites", "regroups_called", "secs_low", "secs_fighting"):
                role[r][k] += float(s.get(k, 0))
            role[r]["heroes"] += 1
            for k, v in s.get("hit_by", {}).items():
                hit_by[k] += v
            for k, v in s.get("skills", {}).items():
                skills[h["class"]][k] += v
            if h.get("lead"):
                legs += [(os.path.basename(run.rstrip("/")), l) for l in s.get("legs", [])]
                shrines += [(os.path.basename(run.rstrip("/")), r2["what"], r2["t"]) for r2 in h["rows"] if r2["what"].startswith("shrine") or r2["what"] == "to_shrine"]
            if "X11" in str(s.get("display", "")):
                fps.append((h["name"], s.get("fps_p50"), s.get("display")))
        for t, where in wipes(hs):
            wipe_rows.append((os.path.basename(run.rstrip("/")), where))
    print("| role | heroes | minutes | taken /min | healed /min | downs /10 min | raises given | raised | potions /10 min | dodges /min | missed | low (<35%) share |")
    print("|---|---|---|---|---|---|---|---|---|---|---|---|")
    for r in sorted(role):
        c, m = role[r], role_min[r]
        print(f"| {r} | {int(c['heroes'])} | {m:.1f} | {c['damage_taken'] / m:.0f} | {c['healed'] / m:.0f} | {c['downs'] / m * 10:.1f} | "
              f"{int(c['raises_given'])} | {int(c['raised_by_ally'])} | {c['potions'] / m * 10:.1f} | {c['dodges'] / m:.1f} | "
              f"{int(c['missed_warnings'])} | {c['secs_low'] / (m * 60):.0%} |")
    total = sum(hit_by.values()) or 1
    print("\nWhat hurt most (share of all damage taken):")
    for k, v in hit_by.most_common(12):
        print(f"- {k}: {v / total:.0%}")
    print("\nSkills pressed:", "; ".join(f"{c}: " + ", ".join(f"{k} {v}" for k, v in sk.most_common()) for c, sk in sorted(skills.items())))
    print("\nWipes:", len(wipe_rows))
    for run, w in wipe_rows:
        near = ", ".join(f"{k} {v}" for k, v in sorted((w[2] or {}).items(), key=lambda kv: -kv[1])[:4]) if w else ""
        print(f"- {run}: at {w[0]},{w[1]} ({near})" if w else f"- {run}")
    if legs:
        print("\nDelve legs reached (run, zone, secs since the last):", "; ".join(f"{r} {l['leg']} {l['secs']}" for r, l in legs))
    if shrines:
        print("Curse shrine:", "; ".join(f"{r} {w} at {t}s" for r, w, t in shrines))
    if fps:
        print("Frames a second on screen (field, game time):", "; ".join(f"{n} {f} ({d})" for n, f, d in fps))
    print(f"PILOT_REPORT runs={len(args)} heroes={heroes_n} wipes={len(wipe_rows)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
