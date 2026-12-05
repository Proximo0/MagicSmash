class_name AutotestFilm
extends RefCounted
## The rules of the autotest's three film flags (--timeline, --draw=, --quit-after-end=), kept here so that a unit
## test reaches them without a running game; the autotest keeps the state. tools/film.sh and tools/film_plan.py
## are the users: the timeline lines are the plan's only input, and every frame number in it comes from `frame=`.

## A timeline line on the first frame at or after each multiple of this many seconds of World.time.
const TL_EVERY_S := 5.0
## Frames still drawn after the arena is hidden: the movie writer packs the picture that stays, so it must be the flat
## hidden scene (a flat picture packs in a fraction of the time) and not the last frame of the fight.
const HIDDEN_DRAWN_FRAMES := 3
## The PNG number (the movie writer's f<8 digits>.png, from 0, one every frame drawn or not) of a frame minus
## Engine.get_process_frames() on that frame: `frame=` of a TL line is the process frame count plus this.
## Proved on a short film (--write-movie, --fixed-fps 60, --draw=20-25): the TL line of clock 20.0000 says frame=1530, the
## first drawn arena (146 KB) is f00001530.png and f00001529.png is the 3.5 KB flat hidden picture, so the number is the
## process frame count itself: the movie writer's first PNG (f00000000.png) is process frame 0.
const MOVIE_FRAME_OFFSET := 0
## One frame's World step at --fixed-fps 60.
const FRAME_S := 1.0 / 60.0
## A hit-stop frame steps 0.08 of a frame, a full one 1: anything under half is slowed.
const SLOW_BELOW := 0.5


## True for a number made of digits with at most one "." followed by digits: no sign, no space, no exponent.
static func _is_number(s: String) -> bool:
	if s.is_empty():
		return false
	var parts: PackedStringArray = s.split(".")
	if parts.size() > 2:
		return false
	for p: String in parts:
		if p.is_empty() or not p.is_valid_int() or p.begins_with("+") or p.begins_with("-"):
			return false
	return true


## "" for a good --draw value ("none" is good), else why it is bad.
static func windows_error(spec: String) -> String:
	if spec == "none":
		return ""
	if spec.is_empty():
		return "empty"
	for win: String in spec.split(","):
		if win.is_empty():
			return "an empty window"
		var ab: PackedStringArray = win.split("-")
		if ab.size() != 2:
			return "window '%s' is not FROM-TO" % win
		for n: String in ab:
			if not _is_number(n):
				return "'%s' is not a number (digits, at most one '.')" % n
		if float(ab[0]) > float(ab[1]):
			return "window '%s' starts after it ends" % win
	return ""


## [[from, to], ...] as floats; [] for "none" and for a bad spec.
static func parse_windows(spec: String) -> Array:
	var out: Array = []
	if spec == "none" or not windows_error(spec).is_empty():
		return out
	for win: String in spec.split(","):
		var ab: PackedStringArray = win.split("-")
		out.append([float(ab[0]), float(ab[1])])
	return out


## Whether the arena is drawn: the run is over (the results are always drawn) or the clock is inside a window.
static func drawn(windows: Array, clock: float, run_over: bool) -> bool:
	if run_over:
		return true
	for win: Array in windows:
		if clock >= float(win[0]) and clock <= float(win[1]):
			return true
	return false


## Whether the render loop runs: the arena is drawn, or fewer than HIDDEN_DRAWN_FRAMES + 1 frames have passed since it was hidden
## (`hidden_frames` counts the hidden frame itself as 1).
static func render_on(shown: bool, hidden_frames: int) -> bool:
	return shown or hidden_frames <= HIDDEN_DRAWN_FRAMES


## Seconds for --quit-after-end=; -1.0 for a bad value (the flag is then ignored).
static func parse_after_end(spec: String) -> float:
	if not _is_number(spec):
		return -1.0
	return float(spec)


## Whether the run has been over for `after_end` seconds on the arena's results clock (game_over_t); false while after_end < 0.
static func quit_due(after_end: float, game_over: bool, game_over_t: float) -> bool:
	return after_end >= 0.0 and game_over and game_over_t >= after_end


## The next multiple of TL_EVERY_S above `clock`.
static func tl_next_at(clock: float) -> float:
	return (floorf(clock / TL_EVERY_S) + 1.0) * TL_EVERY_S


## The Bestiary key of the boss up, or "-".
static func _boss_key(w: World) -> String:
	if w.boss == null:
		return "-"
	return str(Bestiary.KINDS[w.boss.type][Bestiary.K_KEY])


## Changes exactly when boss, slain, fates, phase or won changes.
static func tl_key(w: World) -> String:
	return "%s|%d|%d|%d|%s" % [_boss_key(w), w.liches_slain, w.record.fates.size(), w.phase, str(w.won)]


## Whether the hit-stop slowed this frame (`delta` is the autotest's own _process delta, scaled by Engine.time_scale).
static func slowed(delta: float) -> bool:
	return delta < FRAME_S * SLOW_BELOW


## The timeline line (docs: the header of tools/film.sh and the docstring of tools/film_plan.py).
static func tl_line(t: float, frame: int, w: World) -> String:
	var up := 0
	for p: World.Player in w.players.values():
		if p.alive and not p.down:
			up += 1
	return "TL t=%.1f frame=%d clock=%.4f wave=%d wt=%.1f lvl=%d up=%d/%d foes=%d boss=%s slain=%d fates=%d phase=%d won=%s lull=%.1f" % [
		t, frame, w.time, w.wave, w.wave_time, w.party_level, up, w.players.size(), w.enemies.size(), _boss_key(w),
		w.liches_slain, w.record.fates.size(), w.phase, str(w.won), w.lull_left]
