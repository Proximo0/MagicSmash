#!/usr/bin/env python3
"""The film plan: from a timeline of a bot run to the stretches worth filming, the passes that film them and the cut.

Python 3, standard library only. No engine, no ffmpeg. tools/film.sh is the user; it reads every plan it films, its
own and a given one, only through `frames`, and never works out a frame itself.

Three modes (each prints one line `FILM_PLAN FAIL <why>` to stdout and exits 1 on a failure):

  film_plan.py plan <timeline.txt> --seed=N --players=N --passes=N --max=S --part-max=S --after-end=S [--stills]
      Writes the plan as JSON on stdout. <timeline.txt> holds the `TL ` lines the autotest prints with --timeline
      (AutotestFilm.tl_line); every other line, and line ends of \\r\\n, are no fault. --max 0 = no cap.
  film_plan.py check <plan.json>
      Prints nothing and exits 0 for a good plan.
  film_plan.py frames <plan.json>
      Checks the plan as `check` does, then prints what film.sh films, one line each:
        pass <k> <draw> <quit> <until_end 0|1>      each pass: its --draw= value, its --quit= (0: it runs to the end of
                                                    the run), 1 when it holds the end of the run
        keep <k> <part file> <f> <g>                each kept window in film order: pass k's PNGs f to g (the numbers
                                                    of the movie writer's f<8 digits>.png)
        still <k> <nn>_<name> <frame>               each still in time order: pass k's PNG number `frame`

Times. Every time in a plan is World.time, the run's own seconds from its first step (through the intro, and on after
the win), in seconds. `wt_from` and `wt_to` are the HUD's clock (World.wave_time: it starts after the 2.5 s intro and
stops at the win; the bosses come at 300, 600 and 900), shown for the person who edits. The `--draw=` edges are
World.time too. A plan holds no frame number: every frame comes from `timeline` (the TL lines it was made from), which
says which World.time each frame has: frame f at or after a line (frame F, clock C) and before the next line has
C + (f - F) / 60, because every frame steps the World by 1/60 s, except the frames the boss-fall hit-stop slows, and
every slowed frame has a line of its own. A kept window from a to b is the frames from the first whose World.time is
a or later to the last whose World.time is b or earlier.

The plan file (JSON; times in seconds with three decimals, the `draw` edges with four; you may add keys):
  seed, players        what the run was played with
  part_max             the --part-max it was made with (seconds): a part longer than this must be one stretch
  after_end            seconds the finale pass runs on after the game over (the --after-end it was made with)
  t0                   the autotest's time minus World.time (the largest over the lines): a pass quits at t0 + a time
  end                  World.time of the game-over line (phase=3)
  won                  true when the run was won
  timeline             the TL lines, as a list of strings (one string with line ends is read too)
  stretches            each: name (a-z0-9_), from, to, wt_from, wt_to, keep (the kept windows [[a, b], ...]: a stretch
                       cut in the middle keeps two), part (k from 1), pass (k from 1), and holds_end (true when it
                       holds the run's end: the finale, or the stretch the finale merged into)
  stills               each: name, at (the first frame at or after it is the picture), pass
  passes               each: draw (`a-b[,c-d...]` for the autotest's --draw=), quit (the autotest's --quit= in its own
                       time; 0 when until_end), until_end (true: the pass plays on to the game over)
  parts                each: file (film_<k>_<name of its first stretch>.mp4), seconds (what the frames hold)
To film a part of a run by hand: copy a plan, keep its `timeline`, `seed`, `players`, `t0` and `end`, and write one
stretch, its pass, its part, the draw window of the pass (the kept window widened by DRAW_LEAD_FRAMES and DRAW_TAIL_FRAMES
frames, edges as film_plan.py plan would print them: copy a made plan's), then `tools/film.sh --plan=<file>`. A plan may
have no finale; `check` tells what it refuses.
"""
import bisect
import json
import re
import sys

# ----------------------------------------------------------------------------------------------------------------------
# The constants. Times in seconds of World.time unless the name says frames or ms.
FPS = 60                    # the film's and the run's frame rate (--fixed-fps 60, `-r 60`)
TL_EVERY_S = 5.0            # AutotestFilm.TL_EVERY_S: a timeline line every this many seconds (the unit tests' grid)
FIRST_MINUTE_S = 60.0       # the first_minute stretch is 0 to this: the door, the intro, the first minute of the horde
TEAM_LEAD_S = 6.0           # the team shrine stretch opens this long before the first fate lands: the paying and the reel's 3 s (Tuning team_reel)
TEAM_AFTER_S = 3.0          # and closes this long after the last landing of its chain
TEAM_CHAIN_S = 6.0          # a landing within this of the one before is in its chain (the next card lands 4.6 s later: Tuning fate_chain_gap 1.6 + team_reel 3.0)
BOSS_LEAD_S = 5.0           # a boss stretch opens this long before the boss's line: the gong and the MINUTE banner come 2.5 s before it (T3 Build 3, boss film), so this opens 2.5 s before them. No act card is up at a boss minute (the MINUTE banner replaces it), and the name plate keeps time while the arena is hidden (measured), so no longer lead is needed
BOSS_AFTER_S = 4.0          # and closes this long after the line where the boss turns back to `-`
BUSY_S = 20.0               # a horde stretch: the busiest this many seconds between two boss stretches
FINALE_LOSS_S = 20.0        # a lost run's finale opens this long before the game over when no boss was up
MERGE_GAP_S = 2.0           # stretches that overlap or lie closer than this merge into one
MIN_STRETCH_S = 6.0         # --max never trims a stretch below this
TRIM_STEP_S = 1.0           # --max takes this off the longest stretch, from its middle, at a time
QUIT_MARGIN_S = 1.0         # a pass quits this long after its last window ends; the finale stops this long before the run ends
CLOCK_SLACK_S = 0.0002      # two roundings of a %.4f clock (a slowed frame with no line of its own misses by about 0.015 s)
HIDDEN_MS = 16.0            # wall time of a frame the arena is hidden for (T3 Build 3: about 16 ms from the map film; the lead's passes 10 to 17)
DRAWN_MS = 80.0             # wall time of a drawn frame (T3 Build 3: about 77 ms from the boss film; the lead's passes 95 to 105 on a busier machine)
DRAW_LEAD_FRAMES = 0        # measured 0 (T3 Build 3): the first drawn frame of a window is already the right picture (the frame after a hidden one matches a film drawn all along)
DRAW_TAIL_FRAMES = 0        # measured 0 (T3 Build 3): the last frame inside a window is drawn whole, the frame after it is the flat hidden one
STILL_ARRIVE_S = 1.75       # `<boss>_arrives` this long after the boss's line: the banner is whole (5 Dec film, seed 7: the Bone Chandelier's was still sliding in at 1.0 s and whole at 1.75 and 2.0 s, the Ghost Writer's whole at 1.5 and 2.0 s and sliding out at 2.5 s)
STILL_ARRIVE_LICH_S = -1.5  # the Archlich's banner and plate come with its minute (wt 900), 2.5 s BEFORE its boss line, and are gone by the line: its `lich_arrives` is this after the line (T3 real film: the still 1.0 s after the line showed neither)
STILL_WON_S = 1.0           # `won` this long after the line where won turns true: the Archlich's fall
STILL_RESULTS_S = 2.5       # `results` this long after the game over line: the first results page has all four panels and its prompt (T3 Build 3: whole from 2.0 s on)
STILL_DAMAGE_S = 4.0        # `results_damage` this long after the game over line: the damage page is whole from 3.7 s on (the autotest turns the page at 3.6 s), its prompt on at 4.0 s (T3 Build 3)
EPS = 1e-6                  # float slack when a time given in decimals is compared with a frame's time

NAME_RE = re.compile(r"^[a-z0-9_]+$")
DRAW_RE = re.compile(r"^\d+(\.\d+)?-\d+(\.\d+)?(,\d+(\.\d+)?-\d+(\.\d+)?)*$")
INT_FIELDS = ("frame", "wave", "lvl", "foes", "slain", "fates", "phase")
FLOAT_FIELDS = ("t", "clock", "wt", "lull")
PH_GAMEOVER = 3


class PlanError(Exception):
    """A reason the plan cannot be made, or a plan or timeline is bad."""


# ----------------------------------------------------------------------------------------------------------------------
# The timeline.
def parse_timeline(text) -> list:
    """The TL lines of a text (or a list of lines) as dicts. Other lines are skipped; a TL line with a field missing or
    not a number fails naming its line number."""
    lines = text.split("\n") if isinstance(text, str) else list(text)
    recs = []
    for n, raw in enumerate(lines, 1):
        line = raw.rstrip("\r\n").strip()
        if not line.startswith("TL "):
            continue
        fields = {}
        for tok in line.split()[1:]:
            if "=" in tok:
                k, v = tok.split("=", 1)
                fields[k] = v
        rec: dict = {"line_no": n, "text": line}
        for k in INT_FIELDS:
            if k not in fields:
                raise PlanError("timeline line %d: field %s is missing" % (n, k))
            if not re.fullmatch(r"-?\d+", fields[k]):
                raise PlanError("timeline line %d: field %s=%s is not a number" % (n, k, fields[k]))
            rec[k] = int(fields[k])
        for k in FLOAT_FIELDS:
            if k not in fields:
                raise PlanError("timeline line %d: field %s is missing" % (n, k))
            try:
                rec[k] = float(fields[k])
            except ValueError:
                raise PlanError("timeline line %d: field %s=%s is not a number" % (n, k, fields[k])) from None
        for k in ("up", "boss", "won"):
            if k not in fields:
                raise PlanError("timeline line %d: field %s is missing" % (n, k))
        m = re.fullmatch(r"(\d+)/(\d+)", fields["up"])
        if not m:
            raise PlanError("timeline line %d: field up=%s is not n/m" % (n, fields["up"]))
        rec["up"], rec["players"] = int(m.group(1)), int(m.group(2))
        if fields["won"] not in ("true", "false"):
            raise PlanError("timeline line %d: field won=%s is not true or false" % (n, fields["won"]))
        rec["won"] = fields["won"] == "true"
        rec["boss"] = fields["boss"]
        recs.append(rec)
    return recs


def check_timeline(recs: list) -> None:
    """Contract 3: each pair of consecutive lines (F, C), (F', C') has C' between C + (F' - F - 1) / 60 and
    C + (F' - F) / 60 within CLOCK_SLACK_S. Also: a gap of two frames or more is a whole number of frames
    short (0 or 1): a fraction of a frame short is a slowed frame that has no line of its own."""
    if not recs:
        raise PlanError("the timeline has no TL line")
    for a, b in zip(recs, recs[1:]):
        d = b["frame"] - a["frame"]
        if d <= 0:
            raise PlanError("timeline line %d: frame %d does not follow frame %d" % (b["line_no"], b["frame"], a["frame"]))
        hi = a["clock"] + d / FPS
        lo = a["clock"] + (d - 1) / FPS
        if not (lo - CLOCK_SLACK_S <= b["clock"] <= hi + CLOCK_SLACK_S):
            raise PlanError("timeline line %d: clock %.4f at frame %d is not within a frame of %.4f (frame %d plus %d frames): "
                            "a slowed frame has no line of its own?" % (b["line_no"], b["clock"], b["frame"], hi, a["frame"], d))
        if d >= 2:
            short = (hi - b["clock"]) * FPS
            if min(abs(short), abs(short - 1.0)) > CLOCK_SLACK_S * FPS:
                raise PlanError("timeline line %d: clock %.4f at frame %d is %.2f frames short of %.4f: a slowed frame has no "
                                "line of its own?" % (b["line_no"], b["clock"], b["frame"], short, hi))


class Clock:
    """World.time of every frame, from the timeline (Contract 3)."""

    def __init__(self, recs: list) -> None:
        self.frames = [r["frame"] for r in recs]
        self.clocks = [r["clock"] for r in recs]

    def time_of(self, f: int) -> float:
        i = max(0, bisect.bisect_right(self.frames, f) - 1)
        return self.clocks[i] + (f - self.frames[i]) / FPS

    def first_frame(self, t: float) -> int:
        """The first frame whose World.time is t or later."""
        lo, hi = self.frames[0] - 1000000, self.frames[-1] + 100000000
        while lo < hi:
            mid = (lo + hi) // 2
            if self.time_of(mid) >= t - EPS:
                hi = mid
            else:
                lo = mid + 1
        return max(lo, self.frames[0])  # the frames before the run's first step are not the World's

    def last_frame(self, t: float) -> int:
        """The last frame whose World.time is t or earlier."""
        lo, hi = self.frames[0] - 1000000, self.frames[-1] + 100000000
        while lo < hi:
            mid = (lo + hi + 1) // 2
            if self.time_of(mid) <= t + EPS:
                lo = mid
            else:
                hi = mid - 1
        return lo

    def draw_edges(self, f: int, g: int) -> tuple:
        """The --draw= edges of frames f to g: the start midway between the World.time of f - 1 and f, the end midway
        between g and g + 1 (never below 0: --draw= takes no sign)."""
        a = (self.time_of(f - 1) + self.time_of(f)) / 2.0
        b = (self.time_of(g) + self.time_of(g + 1)) / 2.0
        return round(max(0.0, a), 4), round(max(0.0, b), 4)


def fmt_quit(q: float) -> str:
    return "0" if not q else "%.3f" % q


def _r3(x: float) -> float:
    return round(x + 0.0, 3)


def _window_str(edges: list) -> str:
    return ",".join("%.4f-%.4f" % (a, b) for a, b in edges)


def _parse_draw(s: str) -> list:
    if not isinstance(s, str) or not DRAW_RE.match(s):
        raise PlanError("a pass's draw '%s' is not a-b[,c-d...]" % (s,))
    out = []
    for w in s.split(","):
        a, b = w.split("-")
        if float(a) > float(b):
            raise PlanError("a pass's draw window '%s' starts after it ends" % w)
        out.append((float(a), float(b)))
    return out


def _merge_frames(wins: list) -> list:
    """Frame windows (a, b), merged where they meet (the next starts no later than one frame after the end)."""
    out: list = []
    for a, b in sorted(wins):
        if out and a <= out[-1][1] + 1:
            out[-1][1] = max(out[-1][1], b)
        else:
            out.append([a, b])
    return [(a, b) for a, b in out]


def _estimate(clock: Clock, passd: dict, t0: float, last_frame: int) -> float:
    """Wall milliseconds a pass takes: its drawn frames times DRAWN_MS, its other frames to its quit times HIDDEN_MS."""
    drawn = 0
    for a, b in _parse_draw(passd["draw"]):
        drawn += max(0, clock.last_frame(b) - clock.first_frame(a) + 1)
    if passd["until_end"] or not passd["quit"]:
        total = last_frame + 1
    else:
        total = clock.first_frame(passd["quit"] - t0) + 1
    return drawn * DRAWN_MS + max(0, total - drawn) * HIDDEN_MS


# ----------------------------------------------------------------------------------------------------------------------
class Context:
    """Everything a plan is made of but the passes: the stretches (found, merged, trimmed), the parts and the stills."""

    def __init__(self, text, seed: int, players: int, max_s: float, part_max: float, after_end: float, stills: bool) -> None:
        recs = parse_timeline(text)
        check_timeline(recs)
        ends = [i for i, r in enumerate(recs) if r["phase"] == PH_GAMEOVER]
        if not ends:
            raise PlanError("the timeline has no game over line (phase=3): the run did not end")
        self.end_i = ends[0]
        self.recs = recs[: self.end_i + 1]
        self.clock = Clock(self.recs)
        self.seed, self.players, self.max_s, self.part_max, self.after_end = seed, players, max_s, part_max, after_end
        self.end = self.recs[-1]["clock"]
        self.won = self.recs[-1]["won"]
        self.t0 = max(r["t"] - r["clock"] for r in self.recs)
        self.final_to = _r3(self.end + after_end - QUIT_MARGIN_S)
        self.last_frame = self.recs[-1]["frame"] + int(round(after_end * FPS))
        self.bosses = self._bosses()
        self.stretches = self._trim(self._merge(self._find()))
        self.part_of = self._parts()
        self.stills = self._stills() if stills else []
        for sl in self.stills:
            sl["stretch"] = self._stretch_of(sl["at"])
        self.use_stills = stills

    # ---- finding
    def _bosses(self) -> list:
        out: list = []
        cur = None
        for i, r in enumerate(self.recs):
            if cur is not None and r["boss"] != cur["key"]:
                if r["phase"] == PH_GAMEOVER and not r["won"] and r["boss"] == "-":
                    break  # the boss is still up at the game over (it leaves with the run)
                cur["depart"], cur["depart_i"] = r["clock"], i
                out.append(cur)
                cur = None
            if cur is None and r["boss"] != "-":
                cur = {"key": r["boss"], "arrive": r["clock"], "arrive_i": i, "depart": None, "depart_i": None}
        if cur is not None:
            out.append(cur)
        return out

    def _find(self) -> list:
        recs, end = self.recs, self.end
        st: list = []

        def add(name, a, b, **kw):
            a, b = max(0.0, a), min(b, self.final_to)
            st.append(dict(name=name, **{"from": _r3(a), "to": _r3(b)}, holds_end=False, opens_at_boss=False, **kw))

        add("first_minute", 0.0, FIRST_MINUTE_S)
        landings = []
        prev = 0
        for r in recs:
            if r["fates"] > prev:
                landings.append(r["clock"])
            prev = r["fates"]
        if landings:
            last = landings[0]
            for c in landings[1:]:
                if c - last <= TEAM_CHAIN_S:
                    last = c
                else:
                    break
            add("team_shrine", landings[0] - TEAM_LEAD_S, last + TEAM_AFTER_S)
        finale_from = end - FINALE_LOSS_S
        replaced = None
        if self.bosses:
            lb = self.bosses[-1]
            fell_on_win = lb["depart_i"] is not None and recs[lb["depart_i"]]["won"] and not recs[lb["depart_i"] - 1]["won"]
            if lb["depart"] is None or fell_on_win:
                replaced = lb
                finale_from = lb["arrive"] - BOSS_LEAD_S
        for b in self.bosses:
            if b is not replaced:
                add(b["key"], b["arrive"] - BOSS_LEAD_S, b["depart"] + BOSS_AFTER_S)
                st[-1]["opens_at_boss"] = True
        add("finale", finale_from, self.final_to)
        st[-1]["holds_end"] = True
        st[-1]["opens_at_boss"] = replaced is not None
        # the horde: the busiest BUSY_S between two stretches that open at a boss
        st.sort(key=lambda s: s["from"])
        openers = [s for s in st if s["opens_at_boss"]]
        for a, b in zip(openers, openers[1:]):
            g0, g1 = a["to"], b["from"]
            if g1 - g0 < BUSY_S:
                continue
            best = None
            for r in recs:
                s0 = r["clock"]
                if s0 < g0 or s0 + BUSY_S > g1 + EPS:
                    continue
                foes = [x["foes"] for x in recs if s0 <= x["clock"] <= s0 + BUSY_S + EPS]
                tot, n = sum(foes), len(foes)
                if best is None or tot * best[2] > best[1] * n:
                    best = (s0, tot, n)
            if best is not None:
                st.append(dict(name="horde", holds_end=False, opens_at_boss=False,
                               **{"from": _r3(best[0]), "to": _r3(best[0] + BUSY_S)}))
        return st

    @staticmethod
    def _merge(st: list) -> list:
        st = sorted(st, key=lambda s: (s["from"], s["to"]))
        out: list = []
        for s in st:
            if out and s["from"] - out[-1]["to"] < MERGE_GAP_S:
                out[-1]["to"] = max(out[-1]["to"], s["to"])
                out[-1]["holds_end"] = out[-1]["holds_end"] or s["holds_end"]
            else:
                out.append(dict(s))
        return out

    def _trim(self, st: list) -> list:
        removed = [0.0] * len(st)
        if self.max_s and self.max_s > 0:
            while True:
                lens = [s["to"] - s["from"] - r for s, r in zip(st, removed)]
                if sum(lens) <= self.max_s + 1e-9:
                    break
                i = max(range(len(st)), key=lambda k: (lens[k], -k))
                if lens[i] <= MIN_STRETCH_S + 1e-9:
                    mn = sum(min(s["to"] - s["from"], MIN_STRETCH_S) for s in st)
                    raise PlanError("--max=%g is below the shortest film this plan can make (%.1f s)" % (self.max_s, mn))
                removed[i] += min(TRIM_STEP_S, lens[i] - MIN_STRETCH_S)
        for s, r in zip(st, removed):
            if r > 0:
                mid = (s["from"] + s["to"]) / 2.0
                s["keep"] = [[s["from"], _r3(mid - r / 2.0)], [_r3(mid + r / 2.0), s["to"]]]
            else:
                s["keep"] = [[s["from"], s["to"]]]
            s["keep_frames"] = [(self.clock.first_frame(a), self.clock.last_frame(b)) for a, b in s["keep"]]
            for (a, b), (f, g) in zip(s["keep"], s["keep_frames"]):
                if g < f:
                    raise PlanError("the window %.3f-%.3f of stretch '%s' holds no frame" % (a, b, s["name"]))
            s["seconds"] = sum(g - f + 1 for f, g in s["keep_frames"]) / FPS
            s["wt_from"] = _r3(self.wt_at(s["from"]))
            s["wt_to"] = _r3(self.wt_at(s["to"]))
        return st

    def wt_at(self, t: float) -> float:
        """The HUD's clock at World.time t: the wt of the last line at or before t, plus the seconds since that line when
        that line is in the fight and the run is not won."""
        i = bisect.bisect_right([r["clock"] for r in self.recs], t + EPS) - 1
        if i < 0:
            return 0.0
        r = self.recs[i]
        return r["wt"] + ((t - r["clock"]) if r["phase"] == 1 and not r["won"] else 0.0)

    # ---- parts, stills
    def _parts(self) -> list:
        part_of, cur, cur_len = [], 0, 0.0
        for s in self.stretches:
            if cur and cur_len + s["seconds"] <= self.part_max + 1e-9 and s["seconds"] <= self.part_max:
                cur_len += s["seconds"]
            else:
                cur += 1
                cur_len = s["seconds"]
            part_of.append(cur)
        return part_of

    def _stills(self) -> list:
        recs, out = self.recs, []
        if self.after_end < max(STILL_RESULTS_S, STILL_DAMAGE_S) + QUIT_MARGIN_S + (DRAW_TAIL_FRAMES + 1) / FPS:
            raise PlanError("--after-end=%g is too short for the results stills (they come %g and %g s after the game over, "
                            "and the pass quits %g s before the end)" % (self.after_end, STILL_RESULTS_S, STILL_DAMAGE_S, QUIT_MARGIN_S))
        for b in self.bosses:
            out.append((b["arrive"] + (STILL_ARRIVE_LICH_S if b["key"] == "lich" else STILL_ARRIVE_S), "%s_arrives" % b["key"]))
            fall = b["depart"] if b["depart"] is not None else self.end
            out.append(((b["arrive"] + fall) / 2.0, "%s_fight" % b["key"]))
        won = [r for r in recs if r["won"]]
        if won:
            out.append((won[0]["clock"] + STILL_WON_S, "won"))
        out.append((self.end + STILL_RESULTS_S, "results"))
        out.append((self.end + STILL_DAMAGE_S, "results_damage"))
        out.sort(key=lambda x: x[0])
        return [{"name": n, "at": _r3(at)} for at, n in out]

    def _stretch_of(self, at: float) -> int:
        idx = 0
        for i, s in enumerate(self.stretches):
            if s["from"] <= at + EPS:
                idx = i
        return idx

    # ---- passes
    def _group(self, lo: int, hi: int) -> dict:
        wins = []
        for s in self.stretches[lo:hi]:
            for f, g in s["keep_frames"]:
                wins.append((f - DRAW_LEAD_FRAMES, g + DRAW_TAIL_FRAMES))
        keeps = [kf for s in self.stretches[lo:hi] for kf in s["keep_frames"]]
        for sl in self.stills:
            if lo <= sl["stretch"] < hi:
                f = self.clock.first_frame(sl["at"])
                if not any(a <= f <= b for a, b in keeps):
                    wins.append((f - DRAW_LEAD_FRAMES, f + DRAW_TAIL_FRAMES))
        merged = _merge_frames(wins)
        edges = [self.clock.draw_edges(a, b) for a, b in merged]
        until_end = any(s["holds_end"] for s in self.stretches[lo:hi])
        quit_t = 0.0 if until_end else _r3(self.t0 + edges[-1][1] + QUIT_MARGIN_S)
        return {"draw": _window_str(edges), "quit": quit_t, "until_end": until_end}

    def group_estimate(self, lo: int, hi: int) -> float:
        return _estimate(self.clock, self._group(lo, hi), self.t0, self.last_frame)

    def _cut(self, passes: int) -> list:
        n = len(self.stretches)
        k = max(1, min(passes, n))
        est = {(a, b): self.group_estimate(a, b) for a in range(n) for b in range(a + 1, n + 1)}
        inf = float("inf")
        best = [[inf] * (n + 1) for _ in range(k + 1)]
        arg = [[0] * (n + 1) for _ in range(k + 1)]
        best[0][0] = 0.0
        for j in range(1, k + 1):
            for i in range(j, n + 1):
                for m in range(j - 1, i):
                    v = max(best[j - 1][m], est[(m, i)])
                    if v < best[j][i] - 1e-9:
                        best[j][i], arg[j][i] = v, m
        bounds, i = [n], n
        for j in range(k, 0, -1):
            i = arg[j][i]
            bounds.append(i)
        bounds.reverse()
        return bounds

    def plan(self, passes: int) -> dict:
        bounds = self._cut(passes)
        pass_of = []
        passes_out = []
        for k, (a, b) in enumerate(zip(bounds, bounds[1:]), 1):
            passes_out.append(self._group(a, b))
            pass_of += [k] * (b - a)
        stretches = []
        for s, k, part in zip(self.stretches, pass_of, self.part_of):
            stretches.append({"name": s["name"], "from": s["from"], "to": s["to"], "wt_from": s["wt_from"], "wt_to": s["wt_to"],
                              "keep": s["keep"], "part": part, "pass": k, "holds_end": s["holds_end"]})
        parts = []
        for k in range(1, max(self.part_of) + 1):
            members = [s for s, p in zip(self.stretches, self.part_of) if p == k]
            parts.append({"file": "film_%d_%s.mp4" % (k, members[0]["name"]), "seconds": _r3(sum(m["seconds"] for m in members))})
        stills = [{"name": sl["name"], "at": sl["at"], "pass": pass_of[sl["stretch"]]} for sl in self.stills]
        return {"seed": self.seed, "players": self.players, "part_max": self.part_max, "after_end": self.after_end,
                "t0": _r3(self.t0), "end": _r3(self.end), "won": self.won,
                "timeline": [r["text"] for r in self.recs], "stretches": stretches, "stills": stills,
                "passes": passes_out, "parts": parts}


def build_plan(text, seed: int, players: int, passes: int, max_s: float, part_max: float, after_end: float, stills: bool) -> dict:
    return Context(text, seed, players, max_s, part_max, after_end, stills).plan(passes)


def plan_estimates(plan: dict) -> list:
    """Each pass's estimate in ms, read back from the plan file."""
    recs = parse_timeline(plan["timeline"])
    clock = Clock(recs)
    last = recs[-1]["frame"] + int(round(float(plan.get("after_end", 0)) * FPS))
    return [_estimate(clock, p, float(plan["t0"]), last) for p in plan["passes"]]


# ----------------------------------------------------------------------------------------------------------------------
def _need(plan: dict, key: str):
    if not isinstance(plan, dict) or key not in plan:
        raise PlanError("the plan has no `%s`" % key)
    return plan[key]


def check_plan(plan: dict) -> None:
    """Raises PlanError for a plan that cannot be filmed (what `check` and `frames` refuse)."""
    for k in ("timeline", "t0", "stretches", "stills", "passes", "parts", "part_max"):
        _need(plan, k)
    tl = plan["timeline"]
    recs = parse_timeline(tl)
    check_timeline(recs)
    clock = Clock(recs)
    t0 = float(plan["t0"])
    passes = plan["passes"]
    if not passes:
        raise PlanError("the plan has no pass")
    drawn: list = []
    for k, p in enumerate(passes, 1):
        for key in ("draw", "quit", "until_end"):
            if key not in p:
                raise PlanError("pass %d has no `%s`" % (k, key))
        wins = _parse_draw(p["draw"])
        frames = []
        for a, b in wins:
            fa = -10 ** 9 if a == 0.0 else clock.first_frame(a)  # nothing is hidden before the run starts
            frames.append((fa, clock.last_frame(b)))
        drawn.append(frames)
        if p["until_end"]:
            if p["quit"]:
                raise PlanError("pass %d runs to the end of the run: its quit must be 0" % k)
        else:
            if not p["quit"] or float(p["quit"]) < t0 + wins[-1][1] - 1e-6:
                raise PlanError("pass %d quits (%s) before its last window ends (%.4f + t0 %.3f)" % (k, p["quit"], wins[-1][1], t0))

    def covered(k: int, f: int, g: int) -> bool:
        return any(da + DRAW_LEAD_FRAMES <= f and g + DRAW_TAIL_FRAMES <= db for da, db in drawn[k - 1])

    parts = plan["parts"]
    members: dict = {}
    for s in plan["stretches"]:
        name = s.get("name", "")
        if not isinstance(name, str) or not NAME_RE.match(name):
            raise PlanError("stretch name '%s' is not a-z0-9_" % (name,))
        k, part = s.get("pass"), s.get("part")
        if not isinstance(k, int) or not 1 <= k <= len(passes):
            raise PlanError("stretch '%s' is in pass %s, which does not exist" % (name, k))
        if not isinstance(part, int) or not 1 <= part <= len(parts):
            raise PlanError("stretch '%s' is in part %s, which does not exist" % (name, part))
        if not s.get("keep"):
            raise PlanError("stretch '%s' keeps no window" % name)
        secs = 0.0
        for a, b in s["keep"]:
            f, g = clock.first_frame(float(a)), clock.last_frame(float(b))
            if g < f:
                raise PlanError("the window %s-%s of stretch '%s' holds no frame" % (a, b, name))
            if not covered(k, f, g):
                raise PlanError("the window %s-%s of stretch '%s' is not inside a drawn window of pass %d with room for %d frames "
                                "before and %d after" % (a, b, name, k, DRAW_LEAD_FRAMES, DRAW_TAIL_FRAMES))
            secs += (g - f + 1) / FPS
        members.setdefault(part, []).append(secs)
        if (s.get("holds_end") or name == "finale") and not passes[k - 1]["until_end"]:
            raise PlanError("the stretch '%s' is in pass %d, which does not run to the end of the run (until_end)" % (name, k))
    for part, secs in members.items():
        if len(secs) > 1 and sum(secs) > float(plan["part_max"]) + 1e-6:
            raise PlanError("part %d is %.1f s, over part_max %g, and holds %d stretches" % (part, sum(secs), plan["part_max"], len(secs)))
    for k in range(1, len(parts) + 1):
        if k not in members:
            raise PlanError("part %d holds no stretch" % k)
    for sl in plan["stills"]:
        name, k = sl.get("name", ""), sl.get("pass")
        if not isinstance(name, str) or not NAME_RE.match(name):
            raise PlanError("still name '%s' is not a-z0-9_" % (name,))
        if not isinstance(k, int) or not 1 <= k <= len(passes):
            raise PlanError("still '%s' is in pass %s, which does not exist" % (name, k))
        f = clock.first_frame(float(sl["at"]))
        if not covered(k, f, f):
            raise PlanError("the still '%s' (frame %d) is not inside a drawn window of pass %d with room for %d frames before and "
                            "%d after" % (name, f, k, DRAW_LEAD_FRAMES, DRAW_TAIL_FRAMES))


def frames_lines(plan: dict) -> list:
    """What film.sh films, as `frames` prints it (the plan is checked first)."""
    check_plan(plan)
    clock = Clock(parse_timeline(plan["timeline"]))
    out = []
    for k, p in enumerate(plan["passes"], 1):
        out.append("pass %d %s %s %d" % (k, p["draw"], fmt_quit(float(p["quit"])), 1 if p["until_end"] else 0))
    order = sorted(range(len(plan["stretches"])), key=lambda i: (plan["stretches"][i]["part"], i))
    for i in order:
        s = plan["stretches"][i]
        for a, b in s["keep"]:
            out.append("keep %d %s %d %d" % (s["pass"], plan["parts"][s["part"] - 1]["file"], clock.first_frame(float(a)),
                                            clock.last_frame(float(b))))
    for n, sl in enumerate(sorted(plan["stills"], key=lambda x: float(x["at"])), 1):
        out.append("still %d %02d_%s %d" % (sl["pass"], n, sl["name"], clock.first_frame(float(sl["at"]))))
    return out


# ----------------------------------------------------------------------------------------------------------------------
def _arg(args: list, name: str, default=None, cast=float):
    for a in args:
        if a.startswith("--%s=" % name):
            try:
                return cast(a.split("=", 1)[1])
            except ValueError:
                raise PlanError("--%s=%s is not a number" % (name, a.split("=", 1)[1])) from None
    if default is None:
        raise PlanError("--%s= is missing" % name)
    return default


def _load_plan(path: str) -> dict:
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except OSError as e:
        raise PlanError("cannot read %s: %s" % (path, e.strerror)) from None
    except ValueError as e:
        raise PlanError("%s is not valid JSON: %s" % (path, e)) from None


def main(argv: list) -> int:
    try:
        if len(argv) < 2 or argv[0] not in ("plan", "check", "frames"):
            raise PlanError("usage: film_plan.py plan <timeline.txt> --seed=N --players=N --passes=N --max=S --part-max=S "
                            "--after-end=S [--stills] | check <plan.json> | frames <plan.json>")
        mode, path, rest = argv[0], argv[1], argv[2:]
        if mode == "plan":
            try:
                with open(path, encoding="utf-8", errors="replace") as fh:
                    text = fh.read()
            except OSError as e:
                raise PlanError("cannot read %s: %s" % (path, e.strerror)) from None
            plan = build_plan(text, _arg(rest, "seed", cast=int), _arg(rest, "players", cast=int), _arg(rest, "passes", cast=int),
                              _arg(rest, "max"), _arg(rest, "part-max"), _arg(rest, "after-end"), "--stills" in rest)
            print(json.dumps(plan, indent=1))
        elif mode == "check":
            check_plan(_load_plan(path))
        else:
            for line in frames_lines(_load_plan(path)):
                print(line)
        return 0
    except PlanError as e:
        print("FILM_PLAN FAIL %s" % e)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
