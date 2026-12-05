#!/usr/bin/env python3
"""Tests for tools/film_plan.py: no engine, no ffmpeg.

Run: python3 tools/film_plan_test.py   (prints failures, then "FILM_PLAN_TESTS passed=N failed=M"; exit 1 on a failure)
Every number a rule gives comes from the module's constants, so a constant can move without a test changing. The
timelines are made by `sim` below: a run played frame by frame at --fixed-fps 60, a TL line on every 5th second, on
every change and on every frame the hit-stop slowed (three after each boss's fall), as AutotestFilm prints them.
"""
import io
import itertools
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import film_plan as fp  # noqa: E402

FRAME = 1.0 / fp.FPS
AFTER = int(max(fp.STILL_RESULTS_S, fp.STILL_DAMAGE_S) + fp.QUIT_MARGIN_S) + 2  # a --after-end that leaves room for the stills
T_OFFSET = 5.4833  # the autotest's t minus World.time: the title and the lobby come first
F0 = 331  # the frame of the first TL line (the run's first step), as in a real timeline
KEYS = {1: "chandelier", 2: "ghostwriter", 3: "lich"}


class Sim:
    """A played run: `lines` (TL text), `truth` (frame -> World.time of every frame), the frame of each boss's fall."""

    def __init__(self, end=400.0, bosses=(), fates=(), won=False, foes=None, players=4, down=(), drop_slow_lines=0,
                 drop_slow_every_line=False, f0=F0):
        self.lines: list = []
        self.truth: dict = {}
        self.fall_frames: list = []
        self.end = end
        foes = foes or (lambda c: 50)
        c, f, nxt, prev, slow_left, cur_step = FRAME, f0, 0.0, None, 0, FRAME
        falls = [b for (_a, b, _k) in bosses]
        dropped = 0
        while True:
            self.truth[f] = c
            boss = "-"
            for (a, b, k) in bosses:
                if a <= c < b:
                    boss = k
            slain = sum(1 for b in falls if b <= c)
            nfates = sum(1 for x in fates if x <= c)
            phase = 0 if c < 2.5 else (1 if c < end else 3)
            is_won = won and c >= falls[-1]
            wt = 0.0 if phase == 0 else max(0.0, (min(c, falls[-1] if is_won else c)) - 2.5)
            alive = players - (1 if 50 <= c < 60 and down else 0)
            key = (boss, slain, nfates, phase, is_won)
            slowed = cur_step < FRAME * 0.5
            grid = c >= nxt
            if grid:
                nxt = (int(c // fp.TL_EVERY_S) + 1) * fp.TL_EVERY_S
            if grid or key != prev or slowed:
                emit = True
                if slowed and not (grid or key != prev) and (drop_slow_every_line or dropped < drop_slow_lines):
                    dropped += 1
                    emit = False
                if emit:
                    self.lines.append(
                        "TL t=%.1f frame=%d clock=%.4f wave=%d wt=%.1f lvl=3 up=%d/%d foes=%d boss=%s slain=%d fates=%d phase=%d "
                        "won=%s lull=0.0" % (c + T_OFFSET, f, c, 1 + int(wt // 60), wt, alive, players, foes(c), boss, slain,
                                             nfates, phase, str(is_won).lower()))
            prev = key
            if phase == 3:
                break
            for b in falls:  # the frame a boss falls on has a full step; the next three are slowed
                if c - cur_step < b <= c:
                    slow_left = 3
                    self.fall_frames.append((f, b))
            cur_step = FRAME * 0.08 if slow_left > 0 else FRAME
            slow_left = max(0, slow_left - 1)
            c, f = c + cur_step, f + 1
        self.text = "\n".join(self.lines) + "\n"


def win_sim(**kw) -> Sim:
    """A win: bosses at wt 300, 600, 900 (clock + 2.5), each falling 40 s later; the Lich's fall is the win."""
    bosses = [(302.5, 342.5, KEYS[1]), (602.5, 642.5, KEYS[2]), (902.5, 942.5, KEYS[3])]
    return Sim(end=944.6, bosses=bosses, won=True, fates=kw.pop("fates", (120.0,)), **kw)


def plan_of(sim_or_text, **kw) -> dict:
    text = sim_or_text.text if isinstance(sim_or_text, Sim) else sim_or_text
    args = dict(seed=7, players=4, passes=3, max_s=0, part_max=100, after_end=AFTER, stills=False)
    args.update(kw)
    return fp.build_plan(text, **args)


def by_name(plan: dict, name: str) -> dict:
    return [s for s in plan["stretches"] if s["name"] == name][0]


def names(plan: dict) -> list:
    return [s["name"] for s in plan["stretches"]]


def seconds_of(st: dict) -> float:
    return sum(b - a for a, b in st["keep"])


class TimelineTest(unittest.TestCase):
    def test_non_tl_lines_and_crlf_are_no_fault(self) -> None:
        s = Sim(end=30.0)
        text = "shot title_intro fps=9.0\r\n" + s.text.replace("\n", "\r\n") + "shot results\r\nERROR: x\r\n"
        recs = fp.parse_timeline(text)
        self.assertEqual(len(recs), len(s.lines))
        self.assertEqual(recs[0]["frame"], F0)

    def test_a_tl_line_with_a_field_missing_fails_with_its_line_number(self) -> None:
        s = Sim(end=30.0)
        lines = s.lines[:]
        lines[2] = lines[2].replace(" fates=0", "")
        text = "shot a\nshot b\n" + "\n".join(lines) + "\n"
        with self.assertRaises(fp.PlanError) as cm:
            fp.parse_timeline(text)
        self.assertIn("line 5", str(cm.exception))
        self.assertIn("fates", str(cm.exception))

    def test_a_tl_field_that_is_not_a_number_fails(self) -> None:
        s = Sim(end=30.0)
        lines = s.lines[:]
        lines[1] = re.sub(r"foes=\d+", "foes=many", lines[1])
        with self.assertRaises(fp.PlanError) as cm:
            fp.parse_timeline("\n".join(lines))
        self.assertIn("line 2", str(cm.exception))

    def test_a_solo_run_parses(self) -> None:
        s = Sim(end=60.0, players=1)
        recs = fp.parse_timeline(s.text)
        self.assertEqual((recs[0]["up"], recs[0]["players"]), (1, 1))
        plan = plan_of(s)
        self.assertEqual(plan["players"], 4, "the plan holds what it was told, not what the lines say")

    def test_no_game_over_fails(self) -> None:
        s = Sim(end=100.0)
        text = "\n".join(l for l in s.lines if "phase=3" not in l)
        with self.assertRaises(fp.PlanError) as cm:
            plan_of(text)
        self.assertIn("game over", str(cm.exception))

    def test_no_tl_line_at_all_fails(self) -> None:
        with self.assertRaises(fp.PlanError):
            plan_of("shot a\nshot b\n")

    def test_clock_matches_every_frame_through_a_boss_fall(self) -> None:
        s = win_sim()
        recs = fp.parse_timeline(s.text)
        fp.check_timeline(recs)
        clock = fp.Clock(recs)
        self.assertEqual(len(s.fall_frames), 3)
        for f in range(recs[0]["frame"], recs[-1]["frame"] + 1):
            self.assertAlmostEqual(clock.time_of(f), s.truth[f], delta=2 * fp.CLOCK_SLACK_S, msg="frame %d" % f)

    def test_three_slowed_lines_follow_each_fall_and_the_frames_after_map_later(self) -> None:
        s = win_sim()
        recs = fp.parse_timeline(s.text)
        ff = s.fall_frames[0][0]  # the frame of the fall
        around = [r for r in recs if ff <= r["frame"] <= ff + 4]
        self.assertEqual([r["frame"] for r in around], [ff, ff + 1, ff + 2, ff + 3])
        clock = fp.Clock(recs)
        # 2.76 frames later than a clock that had stepped fully through the hit-stop
        full = clock.time_of(ff) + 10 * FRAME
        self.assertAlmostEqual(clock.time_of(ff + 10), full - 3 * 0.92 * FRAME, delta=2 * fp.CLOCK_SLACK_S)

    def test_three_missing_slowed_lines_fail_the_check_naming_a_line(self) -> None:
        s = win_sim(drop_slow_every_line=True)
        recs = fp.parse_timeline(s.text)
        with self.assertRaises(fp.PlanError) as cm:
            fp.check_timeline(recs)
        self.assertRegex(str(cm.exception), r"line \d+")

    def test_one_missing_slowed_line_fails_the_check_too(self) -> None:
        s = win_sim(drop_slow_lines=1)
        with self.assertRaises(fp.PlanError):
            fp.check_timeline(fp.parse_timeline(s.text))

    def test_frames_that_run_backwards_fail(self) -> None:
        s = Sim(end=30.0)
        lines = s.lines[:]
        lines[1], lines[2] = lines[2], lines[1]
        with self.assertRaises(fp.PlanError):
            fp.check_timeline(fp.parse_timeline("\n".join(lines)))

    def test_a_frame_is_found_from_its_own_time(self) -> None:
        s = win_sim()
        clock = fp.Clock(fp.parse_timeline(s.text))
        fall = s.fall_frames[2][0]
        for f in list(range(fall - 3, fall + 8)) + [F0, F0 + 1, 5000, 20000]:
            t = clock.time_of(f)
            self.assertEqual(clock.first_frame(t), f, "first frame at or after the time of frame %d" % f)
            self.assertEqual(clock.last_frame(t), f, "last frame at or before the time of frame %d" % f)
            self.assertEqual(clock.first_frame(t + 0.001), f + 1)
            self.assertEqual(clock.last_frame(t - 0.001), f - 1)

    def test_two_frames_apart_with_the_clock_going_back_fails(self) -> None:
        s = Sim(end=30.0)
        lines = s.lines[:]
        i = 3
        bad = re.sub(r"frame=\d+", "frame=%d" % (fp.parse_timeline(lines[i - 1])[0]["frame"] + 1), lines[i])
        bad = re.sub(r"clock=[\d.]+", "clock=%.4f" % (fp.parse_timeline(lines[i - 1])[0]["clock"] - 0.5), bad)
        lines[i] = bad
        with self.assertRaises(fp.PlanError):
            fp.check_timeline(fp.parse_timeline("\n".join(lines)))

    def test_first_and_last_frame_are_read_the_autotest_way(self) -> None:
        s = win_sim()
        clock = fp.Clock(fp.parse_timeline(s.text))
        fall = s.fall_frames[0][0] - 1
        for f in range(fall - 4, fall + 8):
            for g in range(f, f + 4):
                a = (s.truth[f - 1] + s.truth[f]) / 2.0
                b = (s.truth[g] + s.truth[g + 1]) / 2.0
                first = min(k for k in s.truth if s.truth[k] >= a)
                last = max(k for k in s.truth if s.truth[k] <= b)
                self.assertEqual((first, last), (f, g), "the truth's own edges")
                self.assertEqual((clock.first_frame(a), clock.last_frame(b)), (f, g))

    def test_draw_edges_give_back_the_frames_next_to_slowed_frames(self) -> None:
        s = win_sim()
        clock = fp.Clock(fp.parse_timeline(s.text))
        fall = s.fall_frames[1][0] - 1
        for f in range(fall - 5, fall + 8):
            for g in range(f, f + 6):
                a, b = clock.draw_edges(f, g)
                first = min(k for k in s.truth if s.truth[k] >= a)
                last = max(k for k in s.truth if s.truth[k] <= b)
                self.assertEqual((first, last), (f, g), "frames %d-%d, edges %.4f-%.4f" % (f, g, a, b))
                self.assertGreaterEqual(a, 0.0)


class StretchTest(unittest.TestCase):
    def test_a_win_has_its_stretches_in_order(self) -> None:
        s = win_sim()
        plan = plan_of(s)
        self.assertEqual(names(plan), ["first_minute", "team_shrine", "chandelier", "horde", "ghostwriter", "horde", "finale"])
        fm = by_name(plan, "first_minute")
        self.assertEqual((fm["from"], fm["to"]), (0.0, fp.FIRST_MINUTE_S))
        ch = by_name(plan, "chandelier")
        self.assertAlmostEqual(ch["from"], 302.5 - fp.BOSS_LEAD_S, delta=FRAME)
        self.assertAlmostEqual(ch["to"], 342.5 + fp.BOSS_AFTER_S, delta=FRAME)
        gw = by_name(plan, "ghostwriter")
        self.assertAlmostEqual(gw["from"], 602.5 - fp.BOSS_LEAD_S, delta=FRAME)
        for a, b in zip(plan["stretches"], plan["stretches"][1:]):
            self.assertLessEqual(a["to"], b["from"], "time order, no overlap")
            self.assertGreaterEqual(b["from"] - a["to"], fp.MERGE_GAP_S, "closer ones were merged")

    def test_the_finale_replaces_the_last_boss_and_ends_after_the_results(self) -> None:
        s = win_sim()
        plan = plan_of(s, after_end=AFTER + 1)
        fin = by_name(plan, "finale")
        self.assertAlmostEqual(fin["from"], 902.5 - fp.BOSS_LEAD_S, delta=FRAME)
        self.assertAlmostEqual(fin["to"], plan["end"] + AFTER + 1 - fp.QUIT_MARGIN_S, delta=0.002)
        self.assertNotIn("lich", names(plan))
        self.assertTrue(plan["won"])
        self.assertTrue(plan["passes"][-1]["until_end"])
        self.assertEqual(plan["passes"][-1]["quit"], 0)
        self.assertEqual(fin["pass"], len(plan["passes"]))

    def test_end_is_the_game_over_lines_clock_and_t0_the_largest_t_minus_clock(self) -> None:
        s = win_sim()
        plan = plan_of(s)
        self.assertAlmostEqual(plan["end"], s.end, delta=FRAME)
        self.assertGreaterEqual(plan["t0"], T_OFFSET)
        self.assertLessEqual(plan["t0"], T_OFFSET + 0.06)

    def test_horde_is_the_busiest_stretch_between_two_boss_stretches(self) -> None:
        busy_from = 450.0
        s = win_sim(foes=lambda c: 200 if busy_from <= c < busy_from + fp.BUSY_S else 40)
        plan = plan_of(s)
        hordes = [x for x in plan["stretches"] if x["name"] == "horde"]
        self.assertEqual(len(hordes), 2)
        self.assertAlmostEqual(hordes[0]["from"], busy_from, delta=fp.TL_EVERY_S)
        self.assertAlmostEqual(hordes[0]["to"] - hordes[0]["from"], fp.BUSY_S, delta=0.01)
        ch, gw = by_name(plan, "chandelier"), by_name(plan, "ghostwriter")
        self.assertGreaterEqual(hordes[0]["from"], ch["to"])
        self.assertLessEqual(hordes[0]["to"], gw["from"])
        self.assertEqual(hordes[0]["from"], round(hordes[0]["from"], 3))
        # a tie goes to the earliest: flat foes put the horde at the first line that fits
        flat = plan_of(win_sim(foes=lambda c: 77))
        h0 = [x for x in flat["stretches"] if x["name"] == "horde"][0]
        first_fit = min(r["clock"] for r in fp.parse_timeline(win_sim(foes=lambda c: 77).text) if r["clock"] >= ch["to"])
        self.assertAlmostEqual(h0["from"], first_fit, delta=0.01)

    def test_no_horde_in_a_gap_shorter_than_busy(self) -> None:
        bosses = [(302.5, 342.5, KEYS[1]), (342.5 + fp.BOSS_AFTER_S + fp.BOSS_LEAD_S + fp.BUSY_S - 1, 700.0, KEYS[2])]
        # the second boss arrives so soon that the gap between the stretches is under BUSY_S
        s = Sim(end=760.0, bosses=bosses)
        plan = plan_of(s)
        self.assertNotIn("horde", names(plan))

    def test_a_wipe_during_the_first_boss_makes_the_finale_open_at_its_arrival(self) -> None:
        s = Sim(end=330.0, bosses=[(302.5, 10000.0, KEYS[1])])
        plan = plan_of(s)
        self.assertNotIn("chandelier", names(plan))
        fin = by_name(plan, "finale")
        self.assertAlmostEqual(fin["from"], 302.5 - fp.BOSS_LEAD_S, delta=FRAME)
        self.assertAlmostEqual(fin["to"], plan["end"] + AFTER - fp.QUIT_MARGIN_S, delta=0.002)
        self.assertFalse(plan["won"])
        self.assertTrue(plan["passes"][-1]["until_end"])

    def test_a_wipe_after_a_boss_fell_opens_the_finale_before_the_game_over(self) -> None:
        s = Sim(end=480.0, bosses=[(302.5, 342.5, KEYS[1])])
        plan = plan_of(s)
        self.assertIn("chandelier", names(plan))
        self.assertAlmostEqual(by_name(plan, "finale")["from"], plan["end"] - fp.FINALE_LOSS_S, delta=0.002)

    def test_a_loss_before_any_boss(self) -> None:
        s = Sim(end=150.0)
        plan = plan_of(s)
        self.assertEqual(names(plan), ["first_minute", "finale"])
        self.assertAlmostEqual(by_name(plan, "finale")["from"], 150.0 - fp.FINALE_LOSS_S, delta=0.01)

    def test_a_short_loss_clamps_the_finale_to_the_run(self) -> None:
        s = Sim(end=8.0)
        plan = plan_of(s)
        self.assertGreaterEqual(plan["stretches"][0]["from"], 0.0)
        for st in plan["stretches"]:
            self.assertGreaterEqual(st["from"], 0.0)

    def test_a_run_with_no_fate_has_no_team_shrine(self) -> None:
        plan = plan_of(win_sim(fates=()))
        self.assertNotIn("team_shrine", names(plan))

    def test_a_fate_makes_the_team_shrine_stretch(self) -> None:
        plan = plan_of(win_sim(fates=(120.0,)))
        ts = by_name(plan, "team_shrine")
        self.assertAlmostEqual(ts["from"], 120.0 - fp.TEAM_LEAD_S, delta=2 * FRAME)
        self.assertAlmostEqual(ts["to"], 120.0 + fp.TEAM_AFTER_S, delta=2 * FRAME)

    def test_a_chain_of_fates_is_one_stretch_to_the_last_landing_of_its_chain(self) -> None:
        gap = fp.TEAM_CHAIN_S - 1.0
        fates = (100.0, 100.0 + gap, 100.0 + 2 * gap, 100.0 + 2 * gap + fp.TEAM_CHAIN_S + 10.0)
        plan = plan_of(win_sim(fates=fates))
        ts = by_name(plan, "team_shrine")
        self.assertAlmostEqual(ts["from"], 100.0 - fp.TEAM_LEAD_S, delta=2 * FRAME)
        self.assertAlmostEqual(ts["to"], 100.0 + 2 * gap + fp.TEAM_AFTER_S, delta=2 * FRAME, msg="the fourth card is another chain")
        self.assertEqual(names(plan).count("team_shrine"), 1)

    def test_close_stretches_merge_into_the_earlier_name(self) -> None:
        land = fp.FIRST_MINUTE_S + fp.TEAM_LEAD_S + fp.MERGE_GAP_S / 2.0
        plan = plan_of(win_sim(fates=(land,)))
        self.assertNotIn("team_shrine", names(plan))
        fm = by_name(plan, "first_minute")
        self.assertAlmostEqual(fm["to"], land + fp.TEAM_AFTER_S, delta=2 * FRAME)
        self.assertEqual(fm["from"], 0.0)

    def test_overlapping_stretches_merge(self) -> None:
        plan = plan_of(win_sim(fates=(fp.FIRST_MINUTE_S - 1.0,)))
        self.assertNotIn("team_shrine", names(plan))
        self.assertAlmostEqual(by_name(plan, "first_minute")["to"], fp.FIRST_MINUTE_S - 1.0 + fp.TEAM_AFTER_S, delta=2 * FRAME)

    def test_stretches_just_past_the_merge_gap_stay_apart(self) -> None:
        land = fp.FIRST_MINUTE_S + fp.TEAM_LEAD_S + fp.MERGE_GAP_S + 1.0
        plan = plan_of(win_sim(fates=(land,)))
        self.assertIn("team_shrine", names(plan))

    def test_wt_across_the_intro_and_after_the_win(self) -> None:
        s = win_sim()
        recs = fp.parse_timeline(s.text)
        plan = plan_of(s)
        fm = by_name(plan, "first_minute")
        self.assertEqual(fm["wt_from"], 0.0)
        self.assertAlmostEqual(fm["wt_to"], fp.FIRST_MINUTE_S - 2.5, delta=0.05, msg="the intro is not on the HUD's clock")
        fin = by_name(plan, "finale")
        won_line = [r for r in recs if r["won"]][0]
        self.assertAlmostEqual(fin["wt_to"], won_line["wt"], delta=0.001, msg="the HUD's clock stops at the win")
        ch = by_name(plan, "chandelier")
        self.assertAlmostEqual(ch["wt_from"], 300.0 - fp.BOSS_LEAD_S, delta=0.05)


class TrimPartsTest(unittest.TestCase):
    def setUp(self) -> None:
        self.sim = win_sim()
        self.full = plan_of(self.sim)

    def total(self, plan: dict) -> float:
        return sum(seconds_of(s) for s in plan["stretches"])

    def test_max_zero_trims_nothing_and_a_roomy_max_neither(self) -> None:
        for mx in (0, 100000):
            plan = plan_of(self.sim, max_s=mx)
            for s in plan["stretches"]:
                self.assertEqual(len(s["keep"]), 1)
                self.assertAlmostEqual(s["keep"][0][0], s["from"], delta=0.0011)

    def test_trimming_takes_the_middle_of_the_longest_first(self) -> None:
        longest = max(self.full["stretches"], key=lambda s: s["to"] - s["from"])
        cap = self.total(self.full) - 0.5 * fp.TRIM_STEP_S  # one step is needed, no more
        plan = plan_of(self.sim, max_s=cap)
        tr = [s for s in plan["stretches"] if s["name"] == longest["name"] and s["from"] == longest["from"]][0]
        self.assertEqual(len(tr["keep"]), 2)
        mid = (tr["from"] + tr["to"]) / 2.0
        hole = (tr["keep"][0][1], tr["keep"][1][0])
        self.assertAlmostEqual((hole[0] + hole[1]) / 2.0, mid, delta=0.01)
        self.assertAlmostEqual(hole[1] - hole[0], fp.TRIM_STEP_S, delta=0.01)
        self.assertAlmostEqual(tr["keep"][0][0], tr["from"], delta=0.0011, msg="the first moment is kept")
        self.assertAlmostEqual(tr["keep"][1][1], tr["to"], delta=0.0011, msg="the last moment is kept")
        others = [s for s in plan["stretches"] if s is not tr]
        self.assertTrue(all(len(s["keep"]) == 1 for s in others))

    def test_trimming_stops_at_the_cap_and_evens_out_the_longest(self) -> None:
        cap = self.total(self.full) - 100.0
        plan = plan_of(self.sim, max_s=cap)
        self.assertLessEqual(self.total(plan), cap + 0.05)
        self.assertGreater(self.total(plan), cap - fp.TRIM_STEP_S - 0.05)
        lens = [s["to"] - s["from"] - self.hole(s) for s in plan["stretches"]]
        for s, n in zip(plan["stretches"], lens):
            if self.hole(s):
                self.assertGreaterEqual(n, max(lens) - fp.TRIM_STEP_S - 0.01, "only the longest is trimmed")

    def hole(self, s: dict) -> float:
        return (s["keep"][1][0] - s["keep"][0][1]) if len(s["keep"]) == 2 else 0.0

    def test_trimming_never_goes_below_min_stretch(self) -> None:
        mn = sum(min(s["to"] - s["from"], fp.MIN_STRETCH_S) for s in self.full["stretches"])
        plan = plan_of(self.sim, max_s=mn + 0.5)
        for s in plan["stretches"]:
            self.assertGreaterEqual(seconds_of(s), min(s["to"] - s["from"], fp.MIN_STRETCH_S) - 0.01)
        self.assertLessEqual(self.total(plan), mn + 0.5 + 0.05)

    def test_the_last_step_is_clipped_to_the_floor(self) -> None:
        mn = sum(min(s["to"] - s["from"], fp.MIN_STRETCH_S) for s in self.full["stretches"])
        plan = plan_of(self.sim, max_s=mn + 0.05)  # each stretch ends a fraction of a step above the floor
        for s in plan["stretches"]:
            self.assertGreaterEqual(s["keep"][-1][1] - s["keep"][0][0] - self.hole(s), min(s["to"] - s["from"], fp.MIN_STRETCH_S) - 0.002)

    def test_a_cap_below_the_floor_fails_naming_the_shortest_film(self) -> None:
        mn = sum(min(s["to"] - s["from"], fp.MIN_STRETCH_S) for s in self.full["stretches"])
        with self.assertRaises(fp.PlanError) as cm:
            plan_of(self.sim, max_s=int(mn) - 1)
        self.assertIn("is below the shortest film this plan can make", str(cm.exception))
        self.assertIn("%.1f" % mn, str(cm.exception))

    def test_parts_take_stretches_while_they_fit(self) -> None:
        plan = plan_of(self.sim, part_max=100)
        for k, part in enumerate(plan["parts"], 1):
            members = [s for s in plan["stretches"] if s["part"] == k]
            self.assertTrue(members)
            self.assertEqual(part["file"], "film_%d_%s.mp4" % (k, members[0]["name"]))
            self.assertAlmostEqual(part["seconds"], sum(seconds_of(s) for s in members), delta=0.1)
            if len(members) > 1:
                self.assertLessEqual(part["seconds"], 100 + 0.02)
        order = [s["part"] for s in plan["stretches"]]
        self.assertEqual(order, sorted(order), "consecutive stretches in a part")
        self.assertEqual(order[0], 1)

    def test_a_next_stretch_that_would_overflow_starts_a_part(self) -> None:
        lens = [seconds_of(s) for s in self.full["stretches"]]
        pm = int(lens[0] + lens[1]) + 1  # the first two fit, the third does not (a third is far over)
        plan = plan_of(self.sim, part_max=pm)
        self.assertEqual(plan["stretches"][0]["part"], plan["stretches"][1]["part"] if lens[0] + lens[1] <= pm else 1)
        # greedy: each part is as full as it can be
        for k in range(1, len(plan["parts"])):
            first_next = [s for s in plan["stretches"] if s["part"] == k + 1][0]
            self.assertGreater(plan["parts"][k - 1]["seconds"] + seconds_of(first_next), pm - 0.02)

    def test_a_stretch_over_part_max_is_a_part_alone(self) -> None:
        longest = max(seconds_of(s) for s in self.full["stretches"])
        plan = plan_of(self.sim, part_max=int(longest) - 5)
        big = [s for s in plan["stretches"] if seconds_of(s) > int(longest) - 5]
        self.assertTrue(big)
        for s in big:
            self.assertEqual(len([x for x in plan["stretches"] if x["part"] == s["part"]]), 1)

    def test_part_max_one_makes_a_part_a_stretch(self) -> None:
        plan = plan_of(self.sim, part_max=1)
        self.assertEqual(len(plan["parts"]), len(plan["stretches"]))
        self.assertEqual([s["part"] for s in plan["stretches"]], list(range(1, len(plan["stretches"]) + 1)))


class PassTest(unittest.TestCase):
    def test_one_pass_holds_everything_and_quits_at_the_end(self) -> None:
        plan = plan_of(win_sim(), passes=1)
        self.assertEqual(len(plan["passes"]), 1)
        self.assertTrue(plan["passes"][0]["until_end"])
        self.assertEqual({s["pass"] for s in plan["stretches"]}, {1})

    def test_fewer_stretches_than_passes_gives_one_pass_a_stretch(self) -> None:
        plan = plan_of(Sim(end=150.0), passes=9)
        self.assertEqual(len(plan["passes"]), len(plan["stretches"]))
        self.assertEqual([s["pass"] for s in plan["stretches"]], list(range(1, len(plan["stretches"]) + 1)))

    def test_passes_are_runs_of_consecutive_stretches(self) -> None:
        plan = plan_of(win_sim(), passes=3)
        order = [s["pass"] for s in plan["stretches"]]
        self.assertEqual(order, sorted(order))
        self.assertEqual(set(order), {1, 2, 3})

    def test_the_cut_has_the_smallest_slowest_pass_of_every_cut(self) -> None:
        for sim in (win_sim(), win_sim(fates=(100.0, 104.6, 109.2)), Sim(end=480.0, bosses=[(302.5, 342.5, KEYS[1])])):
            ctx = fp.Context(sim.text, seed=7, players=4, max_s=0, part_max=100, after_end=8, stills=True)
            n = len(ctx.stretches)
            for passes in (1, 2, 3, 4):
                plan = ctx.plan(passes)
                got = max(fp.plan_estimates(plan))
                k = min(passes, n)
                best = None
                for cuts in itertools.combinations(range(1, n), k - 1):
                    bounds = [0] + list(cuts) + [n]
                    worst = max(ctx.group_estimate(a, b) for a, b in zip(bounds, bounds[1:]))
                    best = worst if best is None else min(best, worst)
                self.assertAlmostEqual(got, best, delta=1e-6, msg="n=%d passes=%d" % (n, passes))

    def test_a_pass_quits_after_its_last_drawn_window_and_never_early(self) -> None:
        plan = plan_of(win_sim(), passes=3, stills=True)
        for p in plan["passes"][:-1]:
            self.assertFalse(p["until_end"])
            last_end = max(float(w.split("-")[1]) for w in p["draw"].split(","))
            self.assertAlmostEqual(p["quit"], plan["t0"] + last_end + fp.QUIT_MARGIN_S, delta=0.002)
            self.assertGreaterEqual(p["quit"], plan["t0"] + last_end + fp.QUIT_MARGIN_S - 0.002)
        last = plan["passes"][-1]
        self.assertEqual((last["until_end"], last["quit"]), (True, 0))

    def test_draw_windows_are_the_kept_windows_widened_and_read_back_right(self) -> None:
        s = win_sim()
        recs = fp.parse_timeline(s.text)
        clock = fp.Clock(recs)
        plan = plan_of(s, passes=3, max_s=120, stills=True)
        for k, p in enumerate(plan["passes"], 1):
            drawn = []
            for w in p["draw"].split(","):
                a, b = (float(x) for x in w.split("-"))
                self.assertEqual(w.count("."), 2)
                self.assertEqual(len(w.split("-")[0].split(".")[1]), 4)
                drawn.append((min(f for f in s.truth if s.truth[f] >= a), max(f for f in s.truth if s.truth[f] <= b)))
            wins = []
            for st in plan["stretches"]:
                if st["pass"] == k:
                    for a, b in st["keep"]:
                        wins.append((clock.first_frame(a) - fp.DRAW_LEAD_FRAMES, clock.last_frame(b) + fp.DRAW_TAIL_FRAMES))
            for sl in plan["stills"]:
                if sl["pass"] == k:
                    f = clock.first_frame(sl["at"])
                    wins.append((f - fp.DRAW_LEAD_FRAMES, f + fp.DRAW_TAIL_FRAMES))
            for a, b in wins:
                b = min(b, max(s.truth))  # the sim's frames end at the game over; the finale runs on past it
                self.assertTrue(any(da <= a and b <= db for da, db in drawn), "pass %d: window %d-%d not drawn" % (k, a, b))
            for da, db in drawn:
                self.assertTrue(any(a <= db and da <= b for a, b in wins) or da <= recs[0]["frame"], "a drawn window nobody asked for")

    def test_the_estimate_is_drawn_frames_times_drawn_ms_plus_the_rest_times_hidden_ms(self) -> None:
        s = win_sim()
        plan = plan_of(s, passes=3)
        recs = fp.parse_timeline(plan["timeline"])
        clock = fp.Clock(recs)
        for p, est in zip(plan["passes"], fp.plan_estimates(plan)):
            drawn = sum(clock.last_frame(float(w.split("-")[1])) - clock.first_frame(float(w.split("-")[0])) + 1
                        for w in p["draw"].split(","))
            if p["until_end"]:
                total = recs[-1]["frame"] + int(round(plan["after_end"] * fp.FPS)) + 1
            else:
                total = clock.first_frame(p["quit"] - plan["t0"]) + 1
            self.assertAlmostEqual(est, drawn * fp.DRAWN_MS + (total - drawn) * fp.HIDDEN_MS, delta=1e-6)

    def test_windows_that_meet_after_widening_merge(self) -> None:
        plan = plan_of(win_sim(), passes=1)
        for p in plan["passes"]:
            wins = [tuple(float(x) for x in w.split("-")) for w in p["draw"].split(",")]
            for a, b in zip(wins, wins[1:]):
                self.assertLess(a[1], b[0])


class StillTest(unittest.TestCase):
    def test_no_stills_without_the_flag(self) -> None:
        self.assertEqual(plan_of(win_sim())["stills"], [])

    def test_the_stills_of_a_win(self) -> None:
        s = win_sim()
        plan = plan_of(s, stills=True)
        by = {x["name"]: x for x in plan["stills"]}
        self.assertEqual(list(by), ["chandelier_arrives", "chandelier_fight", "ghostwriter_arrives", "ghostwriter_fight",
                                    "lich_arrives", "lich_fight", "won", "results", "results_damage"])
        self.assertAlmostEqual(by["chandelier_arrives"]["at"], 302.5 + fp.STILL_ARRIVE_S, delta=FRAME)
        self.assertAlmostEqual(by["chandelier_fight"]["at"], (302.5 + 342.5) / 2.0, delta=FRAME)
        self.assertAlmostEqual(by["lich_arrives"]["at"], 902.5 + fp.STILL_ARRIVE_LICH_S, delta=FRAME, msg="the Archlich's banner comes first")
        self.assertAlmostEqual(by["ghostwriter_arrives"]["at"], 602.5 + fp.STILL_ARRIVE_S, delta=FRAME)
        self.assertAlmostEqual(by["won"]["at"], 942.5 + fp.STILL_WON_S, delta=FRAME)
        self.assertAlmostEqual(by["results"]["at"], plan["end"] + fp.STILL_RESULTS_S, delta=FRAME)
        self.assertAlmostEqual(by["results_damage"]["at"], plan["end"] + fp.STILL_DAMAGE_S, delta=FRAME)
        times = [x["at"] for x in plan["stills"]]
        self.assertEqual(times, sorted(times))

    def test_the_stills_of_a_wipe_in_a_boss_fight(self) -> None:
        s = Sim(end=330.0, bosses=[(302.5, 10000.0, KEYS[1])])
        plan = plan_of(s, stills=True)
        by = {x["name"]: x for x in plan["stills"]}
        self.assertEqual(list(by), ["chandelier_arrives", "chandelier_fight", "results", "results_damage"])
        self.assertAlmostEqual(by["chandelier_fight"]["at"], (302.5 + plan["end"]) / 2.0, delta=FRAME)

    def test_a_still_lies_in_a_drawn_window_of_its_pass_with_room(self) -> None:
        for kw in (dict(), dict(max_s=100), dict(max_s=60, passes=2)):
            s = win_sim()
            clock = fp.Clock(fp.parse_timeline(s.text))
            plan = plan_of(s, stills=True, **kw)
            fp.check_plan(plan)
            for sl in plan["stills"]:
                f = clock.first_frame(sl["at"])
                p = plan["passes"][sl["pass"] - 1]
                ok = False
                for w in p["draw"].split(","):
                    a, b = (float(x) for x in w.split("-"))
                    fa, fb = clock.first_frame(a), clock.last_frame(b)
                    ok = ok or (fa + fp.DRAW_LEAD_FRAMES <= f and f <= fb - fp.DRAW_TAIL_FRAMES)
                self.assertTrue(ok, "%s at frame %d" % (sl["name"], f))

    def test_a_still_in_a_trimmed_hole_gets_a_window_of_its_own(self) -> None:
        s = win_sim()
        clock = fp.Clock(fp.parse_timeline(s.text))
        full = plan_of(s, stills=True)
        total = sum(seconds_of(x) for x in full["stretches"])
        plan = plan_of(s, stills=True, max_s=total - 60)
        fight = [x for x in plan["stills"] if x["name"] == "chandelier_fight"][0]
        f = clock.first_frame(fight["at"])
        in_keep = False
        for st in plan["stretches"]:
            for a, b in st["keep"]:
                in_keep = in_keep or clock.first_frame(a) <= f <= clock.last_frame(b)
        if in_keep:  # the trim did not reach that stretch: trim harder
            plan = plan_of(s, stills=True, max_s=total - 150)
            fight = [x for x in plan["stills"] if x["name"] == "chandelier_fight"][0]
            f = clock.first_frame(fight["at"])
        fp.check_plan(plan)
        p = plan["passes"][fight["pass"] - 1]
        wins = [tuple(float(x) for x in w.split("-")) for w in p["draw"].split(",")]
        self.assertTrue(any(clock.first_frame(a) <= f - fp.DRAW_LEAD_FRAMES and f + fp.DRAW_TAIL_FRAMES <= clock.last_frame(b)
                            for a, b in wins))

    def test_too_short_an_after_end_for_the_results_stills_fails(self) -> None:
        with self.assertRaises(fp.PlanError):
            plan_of(win_sim(), stills=True, after_end=max(fp.STILL_RESULTS_S, fp.STILL_DAMAGE_S) - 0.5)


class FramesCheckTest(unittest.TestCase):
    def setUp(self) -> None:
        self.sim = win_sim()
        self.clock = fp.Clock(fp.parse_timeline(self.sim.text))
        self.plan = plan_of(self.sim, stills=True, max_s=150)

    def lines(self, plan=None) -> list:
        return fp.frames_lines(plan or self.plan)

    def test_frames_print_passes_then_keeps_then_stills(self) -> None:
        out = self.lines()
        kinds = [l.split()[0] for l in out]
        self.assertEqual(kinds, sorted(kinds, key={"pass": 0, "keep": 1, "still": 2}.get))
        passes = [l.split() for l in out if l.startswith("pass ")]
        self.assertEqual(len(passes), len(self.plan["passes"]))
        for k, (w, p) in enumerate(zip(passes, self.plan["passes"]), 1):
            self.assertEqual(w[:3], ["pass", str(k), p["draw"]])
            self.assertEqual(w[3], "%s" % fp.fmt_quit(p["quit"]))
            self.assertEqual(w[4], "1" if p["until_end"] else "0")
        keeps = [l.split() for l in out if l.startswith("keep ")]
        wins = [(st["pass"], st["part"], a, b) for st in self.plan["stretches"] for a, b in st["keep"]]
        self.assertEqual(len(keeps), len(wins))
        for kp, (ps, part, a, b) in zip(keeps, wins):
            self.assertEqual(kp[1], str(ps))
            self.assertEqual(kp[2], self.plan["parts"][part - 1]["file"])
            self.assertEqual((int(kp[3]), int(kp[4])), (self.clock.first_frame(a), self.clock.last_frame(b)))
        stills = [l.split() for l in out if l.startswith("still ")]
        self.assertEqual(len(stills), len(self.plan["stills"]))
        for i, (st, sl) in enumerate(zip(stills, self.plan["stills"]), 1):
            self.assertEqual(st[2], "%02d_%s" % (i, sl["name"]))
            self.assertEqual(int(st[3]), self.clock.first_frame(sl["at"]))
            self.assertEqual(st[1], str(sl["pass"]))

    def test_keep_lines_are_in_film_order(self) -> None:
        out = [l.split() for l in self.lines() if l.startswith("keep ")]
        files = [o[2] for o in out]
        self.assertEqual(files, sorted(files, key=lambda f: int(f.split("_")[1])))
        for part in self.plan["parts"]:
            fs = [(int(o[3]), int(o[4])) for o in out if o[2] == part["file"]]
            self.assertEqual(fs, sorted(fs), "time order within a part")
            frames = sum(g - f + 1 for f, g in fs)
            self.assertAlmostEqual(frames / fp.FPS, part["seconds"], delta=0.03)

    def test_a_good_plan_checks(self) -> None:
        fp.check_plan(self.plan)
        fp.check_plan(plan_of(self.sim, passes=1))
        fp.check_plan(plan_of(Sim(end=150.0), passes=2, stills=True))

    def test_a_plan_survives_json(self) -> None:
        again = json.loads(json.dumps(self.plan))
        fp.check_plan(again)
        self.assertEqual(self.lines(again), self.lines())

    def test_check_refuses_a_still_outside_every_drawn_window(self) -> None:
        bad = json.loads(json.dumps(self.plan))
        p = bad["passes"][bad["stills"][0]["pass"] - 1]
        bad["stills"][0]["at"] = max(float(w.split("-")[1]) for w in p["draw"].split(",")) + 20.0
        with self.assertRaises(fp.PlanError) as cm:
            fp.check_plan(bad)
        self.assertIn(bad["stills"][0]["name"], str(cm.exception))

    def test_check_refuses_a_kept_window_outside_the_drawn_ones(self) -> None:
        bad = json.loads(json.dumps(self.plan))
        bad["passes"][0]["draw"] = "1.0000-2.0000"
        bad["passes"][0]["quit"] = 100000.0
        with self.assertRaises(fp.PlanError) as cm:
            fp.check_plan(bad)
        self.assertIn("stretch", str(cm.exception))

    def test_check_refuses_a_window_that_has_no_room_for_the_lead_and_tail(self) -> None:
        bad = json.loads(json.dumps(self.plan))
        st = [s for s in bad["stretches"] if s["pass"] == 1][0]
        a, b = st["keep"][0]
        fa, fb = self.clock.first_frame(a), self.clock.last_frame(b)
        e0, e1 = self.clock.draw_edges(fa - fp.DRAW_LEAD_FRAMES + 1, fb + fp.DRAW_TAIL_FRAMES)
        if fp.DRAW_LEAD_FRAMES == 0:
            self.skipTest("DRAW_LEAD_FRAMES is 0: no room is asked for at the start")
        others = [w for w in bad["passes"][0]["draw"].split(",")][1:]
        bad["passes"][0]["draw"] = ",".join(["%.4f-%.4f" % (e0, e1)] + others)
        with self.assertRaises(fp.PlanError):
            fp.check_plan(bad)

    def test_check_refuses_a_part_over_part_max_that_is_not_one_stretch(self) -> None:
        bad = json.loads(json.dumps(self.plan))
        bad["part_max"] = 5
        multi = [p for p in range(1, len(bad["parts"]) + 1) if len([s for s in bad["stretches"] if s["part"] == p]) > 1]
        if not multi:
            bad["stretches"][1]["part"] = bad["stretches"][0]["part"]
        with self.assertRaises(fp.PlanError):
            fp.check_plan(bad)

    def test_check_refuses_a_pass_that_quits_before_its_last_window_ends(self) -> None:
        bad = json.loads(json.dumps(self.plan))
        bad["passes"][0]["quit"] = 1.0
        with self.assertRaises(fp.PlanError) as cm:
            fp.check_plan(bad)
        self.assertIn("quit", str(cm.exception))

    def test_check_refuses_a_finale_in_no_pass_that_runs_to_the_end(self) -> None:
        bad = json.loads(json.dumps(self.plan))
        bad["passes"][-1]["until_end"] = False
        bad["passes"][-1]["quit"] = bad["end"] + 100.0
        with self.assertRaises(fp.PlanError) as cm:
            fp.check_plan(bad)
        self.assertIn("finale", str(cm.exception))

    def test_check_refuses_a_bad_timeline(self) -> None:
        bad = json.loads(json.dumps(self.plan))
        bad["timeline"] = [l for l in bad["timeline"] if "slain=1 fates=1 phase=1 won=false" not in l or "boss=-" not in l]
        bad["timeline"][10] = bad["timeline"][10].replace("frame=", "frame=9")
        with self.assertRaises(fp.PlanError):
            fp.check_plan(bad)

    def test_a_hand_plan_with_no_finale_checks_and_frames(self) -> None:
        clock = self.clock
        a, b = 30.0, 40.0
        fa, fb = clock.first_frame(a), clock.last_frame(b)
        e0, e1 = clock.draw_edges(fa - fp.DRAW_LEAD_FRAMES, fb + fp.DRAW_TAIL_FRAMES)
        t0 = self.plan["t0"]
        hand = {"seed": 7, "players": 4, "part_max": 100, "t0": t0, "end": self.plan["end"], "won": True,
                "timeline": self.plan["timeline"],
                "stretches": [{"name": "my_ten_seconds", "from": a, "to": b, "wt_from": 27.5, "wt_to": 37.5, "keep": [[a, b]],
                               "part": 1, "pass": 1}],
                "stills": [{"name": "mine", "at": 35.0, "pass": 1}],
                "passes": [{"draw": "%.4f-%.4f" % (e0, e1), "quit": round(t0 + e1 + fp.QUIT_MARGIN_S, 3), "until_end": False}],
                "parts": [{"file": "film_1_my_ten_seconds.mp4", "seconds": round((fb - fa + 1) / fp.FPS, 3)}]}
        fp.check_plan(hand)
        out = fp.frames_lines(hand)
        self.assertEqual(out[1], "keep 1 film_1_my_ten_seconds.mp4 %d %d" % (fa, fb))
        self.assertTrue(out[2].startswith("still 1 01_mine "))

    def test_a_timeline_given_as_one_text_is_read_too(self) -> None:
        plan = json.loads(json.dumps(self.plan))
        plan["timeline"] = "\n".join(plan["timeline"])
        fp.check_plan(plan)

    def test_a_keep_window_with_no_frame_in_it_is_refused(self) -> None:
        bad = json.loads(json.dumps(self.plan))
        a = bad["stretches"][0]["keep"][0][0]
        bad["stretches"][0]["keep"][0] = [a + 0.0001 if False else 30.001, 30.002]
        with self.assertRaises(fp.PlanError):
            fp.frames_lines(bad)


class CliTest(unittest.TestCase):
    def run_cli(self, *args: str) -> subprocess.CompletedProcess:
        return subprocess.run([sys.executable, os.path.join(HERE, "film_plan.py")] + list(args), capture_output=True, text=True)

    def test_plan_check_frames_round_trip(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tl = os.path.join(tmp, "timeline.txt")
            s = win_sim()
            with open(tl, "w", encoding="utf-8") as fh:
                fh.write("shot a\n" + s.text + "shot results\n")
            r = self.run_cli("plan", tl, "--seed=7", "--players=4", "--passes=3", "--max=0", "--part-max=100", "--after-end=%d" % AFTER, "--stills")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            plan = json.loads(r.stdout)
            self.assertEqual((plan["seed"], plan["players"], plan["part_max"]), (7, 4, 100))
            pf = os.path.join(tmp, "plan.json")
            with open(pf, "w", encoding="utf-8") as fh:
                fh.write(r.stdout)
            c = self.run_cli("check", pf)
            self.assertEqual((c.returncode, c.stdout, c.stderr), (0, "", ""))
            f = self.run_cli("frames", pf)
            self.assertEqual(f.returncode, 0)
            self.assertEqual(f.stdout.splitlines(), fp.frames_lines(plan))

    def test_a_failure_is_one_line_and_exit_1(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tl = os.path.join(tmp, "t.txt")
            with open(tl, "w", encoding="utf-8") as fh:
                fh.write("TL t=1.0 frame=3 clock=0.1\n")
            r = self.run_cli("plan", tl, "--seed=7", "--players=4", "--passes=3", "--max=0", "--part-max=100", "--after-end=%d" % AFTER)
            self.assertEqual(r.returncode, 1)
            self.assertTrue(r.stdout.startswith("FILM_PLAN FAIL "), r.stdout)
            self.assertEqual(len(r.stdout.strip().splitlines()), 1)
            pf = os.path.join(tmp, "p.json")
            with open(pf, "w", encoding="utf-8") as fh:
                fh.write("{not json")
            for mode in ("check", "frames"):
                r = self.run_cli(mode, pf)
                self.assertEqual(r.returncode, 1)
                self.assertTrue(r.stdout.startswith("FILM_PLAN FAIL "), r.stdout)
            r = self.run_cli("check", os.path.join(tmp, "nonexistent.json"))
            self.assertEqual(r.returncode, 1)
            self.assertTrue(r.stdout.startswith("FILM_PLAN FAIL "))

    def test_a_bad_mode_is_a_failure_line(self) -> None:
        r = self.run_cli("bogus")
        self.assertEqual(r.returncode, 1)
        self.assertTrue(r.stdout.startswith("FILM_PLAN FAIL "))

    def test_the_cap_failure_text(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tl = os.path.join(tmp, "t.txt")
            with open(tl, "w", encoding="utf-8") as fh:
                fh.write(win_sim().text)
            r = self.run_cli("plan", tl, "--seed=7", "--players=4", "--passes=3", "--max=3", "--part-max=100", "--after-end=%d" % AFTER)
            self.assertEqual(r.returncode, 1)
            self.assertRegex(r.stdout, r"^FILM_PLAN FAIL --max=3 is below the shortest film this plan can make \(\d+\.\d s\)$")


class RealTimelineTest(unittest.TestCase):
    """The timeline of the real seed 7 run with four wizards (tools/film_fixtures), made by tools/film.sh on 5 Dec 2026 (main 86a3e2e06)."""

    PATH = os.path.join(HERE, "film_fixtures", "timeline_seed7_p4.txt")

    def setUp(self) -> None:
        with open(self.PATH, encoding="utf-8") as fh:
            self.text = fh.read()

    def test_the_run_is_a_clean_timeline_with_three_boss_falls_of_three_slowed_lines_each(self) -> None:
        recs = fp.parse_timeline(self.text)
        fp.check_timeline(recs)
        self.assertEqual(recs[-1]["phase"], fp.PH_GAMEOVER)
        self.assertEqual([r["boss"] for a, r in zip(recs, recs[1:]) if r["boss"] != a["boss"] and a["boss"] == "-"],
                         ["chandelier", "ghostwriter", "lich"])
        falls = [i for i, (a, b) in enumerate(zip(recs, recs[1:])) if a["boss"] != "-" and b["boss"] == "-"]
        self.assertEqual(len(falls), 3)
        for i in falls:
            run = [r["frame"] for r in recs[i + 1: i + 5]]
            self.assertEqual(run, [recs[i + 1]["frame"] + k for k in range(4)], "the fall's line and three slowed ones")
            self.assertGreater(recs[i + 5]["frame"] - recs[i + 4]["frame"], 1, "then a normal frame, no line of its own")

    def test_the_stretches_it_gives_by_name_and_in_order(self) -> None:
        plan = plan_of(self.text, stills=True, max_s=0)
        fp.check_plan(plan)
        self.assertEqual(names(plan), ["first_minute", "team_shrine", "chandelier", "horde", "ghostwriter", "horde", "finale"])
        self.assertTrue(plan["won"])
        self.assertEqual(plan["players"], 4)
        self.assertEqual([x["name"] for x in plan["stills"]], ["chandelier_arrives", "chandelier_fight", "ghostwriter_arrives",
                         "ghostwriter_fight", "lich_arrives", "lich_fight", "won", "results", "results_damage"])

    def test_the_default_film_is_capped_and_checks(self) -> None:
        plan = plan_of(self.text, stills=True, max_s=270, passes=3)
        fp.check_plan(plan)
        self.assertLessEqual(sum(seconds_of(s) for s in plan["stretches"]), 270.0 + 0.05)
        self.assertEqual(len(plan["passes"]), 3)
        self.assertTrue(fp.frames_lines(plan))


if __name__ == "__main__":
    out = io.StringIO()
    suite = unittest.TestSuite()
    for case in (TimelineTest, StretchTest, TrimPartsTest, PassTest, StillTest, FramesCheckTest, CliTest, RealTimelineTest):
        suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(stream=out, verbosity=0).run(suite)
    failed = len(result.failures) + len(result.errors)
    if failed:
        print(out.getvalue())
    print("FILM_PLAN_TESTS passed=%d failed=%d" % (result.testsRun - failed, failed))
    sys.exit(1 if failed else 0)
