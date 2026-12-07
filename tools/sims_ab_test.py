#!/usr/bin/env python3
"""Self-test of tools/sims_ab.py: no engine, no network. Prints failures, then SIMS_AB_TESTS passed=N failed=M, and
exits 1 on a failure. Run: python3 tools/sims_ab_test.py"""
import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sims_ab  # noqa: E402

LIFTED = 400000


def line(name, cost, budget=4000, ok=None, tail="enemies>=260 of cap 260"):
    """One tools/run_sims.sh row as sim_horde prints it; ok defaults to the budget's verdict."""
    ok = cost <= budget if ok is None else ok
    return "SIM %s %s us_per_step=%d cpu (budget %d, stopwatch %d) %s" % (
        name, "PASS" if ok else "FAIL", cost, budget, cost, tail)


def run(*rows):
    return sims_ab.parse("\n".join(list(rows) + ["SIM survival_2p INFO survived=8:00 first_life_lost=never over=False",
        "SIMS passed=1 failed=1 total=2"]))


class Parse(unittest.TestCase):
    def test_reads_cost_budget_and_verdict(self):
        rows = run(line("horde_peak_cost_4p", 3150), line("horde_vigil_star2_4p", 4100))
        self.assertEqual(rows["horde_peak_cost_4p"], (True, 3150.0, 4000.0))
        self.assertEqual(rows["horde_vigil_star2_4p"], (False, 4100.0, 4000.0))
        self.assertNotIn("survival_2p", rows)

    def test_a_crash_line_has_no_cost(self):
        rows = sims_ab.parse("SIM sim_horde FAIL ended without printing its SIMS totals (crash, script error or timeout)")
        self.assertEqual(rows["sim_horde"], (False, None, None))


class Decide(unittest.TestCase):
    def test_measured_again_inside_the_budget_passes_without_main(self):
        lines, code = sims_ab.decide(run(line("a", 4100)), run(line("a", 3980, LIFTED)))
        self.assertEqual(code, 0, lines)
        self.assertIn("SIMS_AB passed=1 failed=0", lines)

    def test_still_over_the_budget_asks_for_main(self):
        lines, code = sims_ab.decide(run(line("a", 4100)), run(line("a", 4050, LIFTED)))
        self.assertEqual(code, 3, lines)

    def test_a_slow_runner_passes_when_main_is_over_the_budget_too(self):
        # The 7 Dec 2026 case: main 4150 on the same runner, this commit 4050.
        lines, code = sims_ab.decide(run(line("a", 4100)), run(line("a", 4050, LIFTED)), run(line("a", 4150, LIFTED)))
        self.assertEqual(code, 0, lines)
        self.assertTrue(any("slow runner" in x for x in lines), lines)

    def test_main_inside_the_budget_on_this_runner_fails_the_row(self):
        # The budget alone decides where main fits it: a commit cannot creep past the line 10% at a time.
        lines, code = sims_ab.decide(run(line("a", 4100)), run(line("a", 4080, LIFTED)), run(line("a", 3900, LIFTED)))
        self.assertEqual(code, 1, lines)

    def test_the_cheaper_of_its_two_runs_counts(self):
        # Noise only ever adds: 4900 then 4300 against main's 4150 is +3.6%, not +18%.
        lines, code = sims_ab.decide(run(line("a", 4300)), run(line("a", 4900, LIFTED)), run(line("a", 4150, LIFTED)))
        self.assertEqual(code, 0, lines)

    def test_more_than_the_tolerance_over_main_fails(self):
        lines, code = sims_ab.decide(run(line("a", 4700)), run(line("a", 4650, LIFTED)), run(line("a", 4150, LIFTED)))
        self.assertEqual(code, 1, lines)
        lines, code = sims_ab.decide(run(line("a", 4700)), run(line("a", 4650, LIFTED)), run(line("a", 4150, LIFTED)),
            tolerance=0.15)
        self.assertEqual(code, 0, lines)

    def test_another_condition_failing_is_never_excused(self):
        # Too few enemies: FAIL even with the budget lifted.
        lines, code = sims_ab.decide(run(line("a", 4100)), run(line("a", 3000, LIFTED, ok=False,
            tail="enemies>=100 of cap 260")), run(line("a", 4150, LIFTED)))
        self.assertEqual(code, 1, lines)

    def test_a_crash_or_a_missing_row_fails(self):
        crash = sims_ab.parse("SIM sim_horde FAIL ended without printing its SIMS totals (crash, script error or timeout)")
        self.assertEqual(sims_ab.decide(crash, crash, crash)[1], 1)
        self.assertEqual(sims_ab.decide(run(line("a", 4100)), run(line("b", 3000, LIFTED)))[1], 1)
        self.assertEqual(sims_ab.decide(run(line("a", 4100)), run(line("a", 4050, LIFTED)), run(line("b", 4150, LIFTED)))[1], 1)

    def test_a_failed_run_without_a_failed_row_fails(self):
        lines, code = sims_ab.decide(run(line("a", 3000)), run(line("a", 3000, LIFTED)))
        self.assertEqual(code, 1, lines)

    def test_rows_that_passed_the_first_run_are_left_alone(self):
        lines, code = sims_ab.decide(run(line("a", 3000), line("b", 4100)), run(line("a", 9000, LIFTED),
            line("b", 3990, LIFTED)))
        self.assertEqual(code, 0, lines)

    def test_main_reads_files(self):
        with tempfile.TemporaryDirectory() as d:
            paths = []
            for name, text in (("first", line("a", 4100)), ("again", line("a", 4050, LIFTED)),
                               ("base", line("a", 4150, LIFTED))):
                paths.append(os.path.join(d, name))
                with open(paths[-1], "w", encoding="utf-8") as f:
                    f.write(text + "\n")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                self.assertEqual(sims_ab.main(["--first", paths[0], "--again", paths[1]]), 3)
                self.assertEqual(sims_ab.main(["--first", paths[0], "--again", paths[1], "--base", paths[2]]), 0)


if __name__ == "__main__":
    result = unittest.TextTestRunner(stream=io.StringIO(), verbosity=0).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    for case, trace in result.failures + result.errors:
        print("FAIL %s\n%s" % (case.id(), trace))
    bad = len(result.failures) + len(result.errors)
    print("SIMS_AB_TESTS passed=%d failed=%d" % (result.testsRun - bad, bad))
    sys.exit(1 if bad else 0)
