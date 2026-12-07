#!/usr/bin/env python3
"""Decides CI's sims-horde row once its first run failed (tools/sims_horde_ci.sh runs the sims; this reads their lines).

GitHub's runners differ in speed: from 4 to 7 Dec 2026, 16 of 43 runs of the row landed on machines about 1.5 times
slower, where horde_vigil_star2_4p read 3650 to 4200 us of CPU a step against its 4000 us budget with no code change
(main's own runs failed it twice). A row that failed the first run passes only if, measured again with its budget
lifted (SIM_BUDGET_SCALE=100), it holds every other condition and either
  - its cost is now inside the budget (the sim's own rule: the cheapest window counts, noise only ever adds), or
  - main, measured on this same runner right after, is over the budget too, and this commit (the cheaper of its two
    runs) costs at most the tolerance (default 10%) more than main there.
It never fails a row the budget passed, and where main fits the budget on the runner, the budget alone decides.

Usage: sims_ab.py --first FILE --again FILE [--base FILE] [--tolerance 0.10]
Prints one "SIMS_AB <row> ..." line per failed row and one "SIMS_AB passed=N failed=M" line.
Exit 0: every failed row passes. Exit 1: a row fails. Exit 3: a row needs main's cost on this runner (no --base).
"""
import argparse
import re
import sys

ROW = re.compile(r"^SIM (\S+) (PASS|FAIL)\b(.*)$")
COST = re.compile(r"us_per_step=(\d+(?:\.\d+)?)")
BUDGET = re.compile(r"\(budget (\d+(?:\.\d+)?)")


def parse(text):
    """Row name -> (passed, cost_us or None, budget_us or None), from tools/run_sims.sh lines."""
    rows = {}
    for line in text.splitlines():
        m = ROW.match(line.strip())
        if not m:
            continue
        cost = COST.search(m.group(3))
        budget = BUDGET.search(m.group(3))
        rows[m.group(1)] = (m.group(2) == "PASS", float(cost.group(1)) if cost else None,
            float(budget.group(1)) if budget else None)
    return rows


def decide(first, again, base=None, tolerance=0.10):
    """Returns (lines, code): code 0 every failed row passes, 1 a row fails, 3 a row needs main's cost."""
    lines = []
    passed = failed = 0
    need_base = False
    for name, (ok, cost, budget) in first.items():
        if ok:
            continue
        if cost is None or budget is None:
            lines.append("SIMS_AB %s fails: no cost and budget in its line (a crash, or a row that times nothing)" % name)
            failed += 1
            continue
        if name not in again:
            lines.append("SIMS_AB %s fails: missing when measured again" % name)
            failed += 1
            continue
        ok2, cost2, _ = again[name]
        if not ok2 or cost2 is None:
            lines.append("SIMS_AB %s fails: a condition other than its time budget fails when measured again" % name)
            failed += 1
            continue
        if cost2 <= budget:
            lines.append("SIMS_AB %s passes: %.0f then %.0f us against a budget of %.0f" % (name, cost, cost2, budget))
            passed += 1
            continue
        if base is None:
            need_base = True
            lines.append("SIMS_AB %s: %.0f then %.0f us against a budget of %.0f; needs main on this runner" % (
                name, cost, cost2, budget))
            continue
        if name not in base or base[name][1] is None:
            lines.append("SIMS_AB %s fails: %.0f us against a budget of %.0f, and main has no such row" % (
                name, cost2, budget))
            failed += 1
            continue
        cost_main = base[name][1]
        cost_head = min(cost, cost2)
        change = cost_head / cost_main - 1.0
        if cost_main > budget and change <= tolerance:
            lines.append("SIMS_AB %s passes: a slow runner, main %.0f us is over the budget of %.0f too, this commit "
                "%.0f (%+.1f%%, at most %+.0f%%)" % (name, cost_main, budget, cost_head, 100.0 * change, 100.0 * tolerance))
            passed += 1
        else:
            why = ("costs %+.1f%% against main's %.0f us, more than %+.0f%%" % (100.0 * change, cost_main, 100.0 * tolerance)
                if change > tolerance else "main fits the budget on this runner at %.0f us" % cost_main)
            lines.append("SIMS_AB %s fails: %.0f us against a budget of %.0f; %s" % (name, cost_head, budget, why))
            failed += 1
    if passed + failed == 0 and not need_base:
        lines.append("SIMS_AB fails: the first run failed, but no row of it did (an import or a tool error)")
        failed = 1
    if failed:
        lines.append("SIMS_AB passed=%d failed=%d" % (passed, failed))
        return lines, 1
    if need_base:
        return lines, 3
    lines.append("SIMS_AB passed=%d failed=0" % passed)
    return lines, 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--first", required=True)
    ap.add_argument("--again", required=True)
    ap.add_argument("--base")
    ap.add_argument("--tolerance", type=float, default=0.10)
    a = ap.parse_args(argv)
    with open(a.first, encoding="utf-8") as f:
        first = parse(f.read())
    with open(a.again, encoding="utf-8") as f:
        again = parse(f.read())
    base = None
    if a.base:
        with open(a.base, encoding="utf-8") as f:
            base = parse(f.read())
    lines, code = decide(first, again, base, a.tolerance)
    print("\n".join(lines))
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
