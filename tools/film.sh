#!/usr/bin/env bash
# tools/film.sh: films the current build. One bot run of four wizards (the autotest, seeded), played again in three
# engine processes side by side with the screen drawn only where the film wants it, cut into short MP4 films with
# sound, and stills of its big moments. Nothing is uploaded or sent.
#
# What it does:
#   0. a timeline pass (no drawing, no movie): the same run played to its end, printing a TL line (AutotestFilm) every
#      5 s of run time and at each change; tools/film_plan.py turns the lines into the stretches worth filming:
#      the first minute, the team shrine, each boss, the horde between them, the finale (to the results pages);
#   1. the film passes, one engine process each (--passes=3), every one playing the whole run again from the same seed
#      under its own empty save folder, with --write-movie, drawing only its own stretches (the hidden screen is a
#      flat picture that the movie writer packs in a fraction of the time). The TL lines of each pass must equal the
#      timeline's, line for line, or the pass "played another run" and the film fails;
#   2. the cut (ffmpeg): film_<k>_<name>.mp4 parts of at most --part-max seconds (a stretch is never broken), each
#      window faded in and out (picture and sound), scaled with nearest neighbour; with --stills one PNG of each big
#      moment, 3x scaled, and stills/sheet.png (every still at the game's own size, three to a row).
#
# Usage: tools/film.sh [--seed=7] [--players=4] [--out=build/film] [--passes=3] [--crf=28] [--scale=2] [--max=270]
#                      [--part-max=100] [--plan=<file>] [--plan-only] [--stills] [--keep-frames] [-h|--help]
#   --seed=N        the run's seed, 0 or more (default 7)
#   --players=N     wizards, 1 to 4 (default 4)
#   --out=DIR       where the films go (default build/film under the project; a relative DIR is relative to where you
#                   stand). It holds only what the tool writes: .gdignore, the parts, plan.json, timeline.txt, stills/;
#                   the tool clears its own old files there first and refuses a folder that holds anything else
#   --passes=N      engine processes side by side, 1 or more (default 3; the 4 cores of a PC hold 3 well)
#   --crf=N         x264 quality, 0 (best) to 51 (default 28); --scale=N the picture's size, 1 to 8 times 480x270 (default 2)
#   --max=S         seconds of film in all, 0 or more, 0 = no cap (default 270): the longest stretch is trimmed from its
#                   middle, a second at a time, keeping its first and last moments
#   --part-max=S    seconds a part holds at most, 1 or more (default 100)
#   --plan=FILE     film a plan (tools/film_plan.py describes it: the plan.json of an earlier run, edited) instead of
#                   making one; the file decides the seed, the players, the stretches, the parts and the passes, so it
#                   cannot be given with --seed, --players, --passes, --max, --part-max or --plan-only
#   --plan-only     make the timeline and the plan, write them to --out, film nothing
#   --stills        also write the stills
#   --keep-frames   keep the work folder (frames, sound, logs; about 1.5 GB a pass) and name it in the summary
#   Every number is a whole number.
#
# Summary lines (stdout; all else is in the logs of the work folder):
#   FILM ok parts=<n> seconds=<total, one decimal> size=<MB of the parts> took=<s> dir=<out> [stills=<n>] [frames=<work>]
#   FILM plan parts=<n> seconds=<total> passes=<n> took=<s> dir=<out>            (--plan-only)
#   FILM warning pass <k>: <engine ERROR line>                                    (before the summary, zero or more)
#   FILM FAIL <why>                                                               (the failing log's last 20 lines on stderr first)
# Exit codes: 0 ok, 1 a failure (the work folder is kept, the FAIL line names it), 2 a usage error.
#
# Needs: the engine ($GODOT, default godot), ffmpeg, python3 (or python), timeout, and xvfb-run when the PC has no
# display (DISPLAY empty; not on Windows, where the game opens a window and films in it). Run it from anywhere; it works
# on the project it sits in. The engine is started under tools/private_save.sh: your own save is never touched.
#
# Where things go: the work folder is `mktemp -d "${TMPDIR:-/tmp}/film.XXXXXX"`, outside the project (logs, frames, sound:
# PASS_DISK_MB free for each pass is required). It is deleted after a good film unless --keep-frames, and kept after a
# failure. How long: on this 4-core machine (5 Dec 2026, main 86a3e2e06, a second job beside it) the default film of seed 7
# took 23 minutes with --passes=2: the timeline pass 5.5 min (the run is 928 s of game time, played flat out), the film
# passes side by side 16 min (80 to 100 ms a drawn frame, 16 ms a hidden one; the pass with more drawn frames sets it),
# the cut 1.5 min; 228 s of film, 99 MB. On an idle machine --passes=3 is faster; --passes=1 uses one core.
#
# Two clocks. Every time in the plan, the logs and --draw= is World.time: the run's own seconds from its first step
# (the intro included, and on after the win). The HUD shows World.wave_time: it starts after the 2.5 s intro and stops
# at the win, and the bosses come at 300, 600 and 900 on it. A frame's number (the PNG of the movie writer) is not
# the clock: the boss-fall hit-stop slows a few frames, so the plan reads each frame's time from the timeline.
#
# Known limits:
#  - A hidden frame shows the HUD frozen over a black field (the HUD is a CanvasLayer: hiding the arena does not stop it
#    drawing, and the render loop is off), so a window is drawn from its first frame and its edges are the film's edges.
#  - A boss's name plate keeps its own clock whether the arena is drawn or not (measured); BOSS_LEAD_S still opens a boss
#    stretch before the gong and the MINUTE banner, 2.5 s before the boss itself.
#  - A shot the autotest takes outside a window (its --out shots, kept in the work folder) is the hidden screen; the
#    stills are cut from the passes' frames instead.
#  - The first results page is whole for about 1.6 s before the autotest turns to the damage page (its own page turn at
#    3.6 s: a person presses a key when ready); the damage page is shown for about 1.3 s. Raise RESULTS_S to see more of it.
#  - The Archlich's banner and plate come with its minute, 2.5 s before its line in the timeline (the other bosses' come
#    with the line), so a boss stretch opens BOSS_LEAD_S before the line to hold them, and its `lich_arrives` still is
#    taken before its line (STILL_ARRIVE_LICH_S in tools/film_plan.py).
#  - Passes do not share the machine kindly: with fewer than 4 cores give --passes=2.
set -uo pipefail

# ---- named defaults
TL_GUARD_S=1800        # --quit= of the pass that plays to the end of the run: only a guard against a hung run (a win takes about 950 s of run time)
RESULTS_S=6            # --quit-after-end=: seconds the pass runs on after the game over. The first results page is whole from 2.0 s, the
                       # damage page from 3.7 s (the autotest turns the page at 3.6 s), the damage still is taken 4.0 s in, and the film
                       # stops 1 s (QUIT_MARGIN_S of the plan) before the pass quits: 6 is the smallest whole number that holds both pages and the still
PASS_TIMEOUT_S=7200    # each engine process runs under `timeout` of this: a pass that takes longer is a hung one
PASS_DISK_MB=2000      # free disk a pass needs in the work folder (the passes of seed 7 used 1.3 to 1.5 GB each)
FADE_S=0.35            # each window fades in and out over this long, picture and sound
STILL_SCALE=3          # a still is the game's 480x270 picture scaled this many times, nearest neighbour

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ORIG_PWD="$PWD"
cd "$ROOT" || exit 1
GODOT="${GODOT:-godot}"
START=$SECONDS

usage_error() { echo "FILM FAIL $1"; exit 2; }

# ---- arguments
SEED=7; PLAYERS=4; OUT=""; PASSES=3; CRF=28; SCALE=2; MAXS=270; PART_MAX=100; PLAN=""; PLAN_ONLY=0; STILLS=0; KEEP=0
declare -A SEEN=()
seen() { [[ -n "${SEEN[$1]:-}" ]] && usage_error "$1 given twice"; SEEN[$1]=1; }
num() { # name value min max
	[[ "$2" =~ ^[0-9]+$ ]] || usage_error "$1=$2 is not a whole number"
	[[ ${#2} -le 9 ]] || usage_error "$1=$2 is too big"
	(( 10#$2 >= $3 )) || usage_error "$1=$2 is below $3"
	[[ -z "${4:-}" ]] || (( 10#$2 <= $4 )) || usage_error "$1=$2 is above $4"
}
for arg in "$@"; do
	case "$arg" in
		-h|--help) awk '/^# Usage:/{p=1} /^# Summary lines/{p=0} p{sub(/^# ?/, ""); print}' "${BASH_SOURCE[0]}"; exit 0 ;;
		--seed=*) seen --seed; SEED="${arg#*=}"; num --seed "$SEED" 0 ;;
		--players=*) seen --players; PLAYERS="${arg#*=}"; num --players "$PLAYERS" 1 4 ;;
		--out=*) seen --out; OUT="${arg#*=}"; [[ -n "$OUT" ]] || usage_error "--out= is empty" ;;
		--passes=*) seen --passes; PASSES="${arg#*=}"; num --passes "$PASSES" 1 ;;
		--crf=*) seen --crf; CRF="${arg#*=}"; num --crf "$CRF" 0 51 ;;
		--scale=*) seen --scale; SCALE="${arg#*=}"; num --scale "$SCALE" 1 8 ;;
		--max=*) seen --max; MAXS="${arg#*=}"; num --max "$MAXS" 0 ;;
		--part-max=*) seen --part-max; PART_MAX="${arg#*=}"; num --part-max "$PART_MAX" 1 ;;
		--plan=*) seen --plan; PLAN="${arg#*=}"; [[ -n "$PLAN" ]] || usage_error "--plan= is empty" ;;
		--plan-only) seen --plan-only; PLAN_ONLY=1 ;;
		--stills) seen --stills; STILLS=1 ;;
		--keep-frames) seen --keep-frames; KEEP=1 ;;
		*) usage_error "unknown argument $arg (tools/film.sh --help)" ;;
	esac
done
if [[ -n "$PLAN" ]]; then
	for a in --seed --players --passes --max --part-max --plan-only; do
		[[ -z "${SEEN[$a]:-}" ]] || usage_error "--plan decides the seed, the players, the passes, the stretches and the parts: it cannot be given with $a"
	done
	[[ "$PLAN" == /* || "$PLAN" =~ ^[A-Za-z]:[/\\] ]] || PLAN="$ORIG_PWD/$PLAN"
	[[ -f "$PLAN" ]] || usage_error "--plan file does not exist: $PLAN"
fi
if [[ -z "$OUT" ]]; then OUT="$ROOT/build/film"
elif [[ "$OUT" != /* && ! "$OUT" =~ ^[A-Za-z]:[/\\] ]]; then OUT="$ORIG_PWD/$OUT"; fi
OUT="${OUT%/}"

# ---- the programs
PY=""
for p in python3 python; do command -v "$p" >/dev/null 2>&1 && { PY="$p"; break; }; done
command -v "$GODOT" >/dev/null 2>&1 || { echo "FILM FAIL $GODOT not found on PATH"; exit 1; }
command -v ffmpeg >/dev/null 2>&1 || { echo "FILM FAIL ffmpeg not found on PATH"; exit 1; }
[[ -n "$PY" ]] || { echo "FILM FAIL python3 not found on PATH"; exit 1; }
command -v timeout >/dev/null 2>&1 || { echo "FILM FAIL timeout not found on PATH"; exit 1; }
DISP=()
case "$(uname -s)" in
	MINGW*|MSYS*|CYGWIN*) ;; # the game opens a window and films in it
	*) if [[ -z "${DISPLAY:-}" ]]; then
		command -v xvfb-run >/dev/null 2>&1 || { echo "FILM FAIL no display and no xvfb-run"; exit 1; }
		DISP=(xvfb-run -a -s "-screen 0 1440x810x24")
	fi ;;
esac

# ---- processes and the way out
WORK=""; PIDS=(); OK=0
descendants() { local c; for c in $(pgrep -P "$1" 2>/dev/null); do descendants "$c"; echo "$c"; done; }
stop_all() { # our own engine processes and everything under them, never anyone else's
	local p all=() q left=()
	for p in ${PIDS[@]+"${PIDS[@]}"}; do
		while read -r q; do [[ -n "$q" ]] && all+=("$q"); done < <(descendants "$p")
		all+=("$p")
	done
	(( ${#all[@]} )) || return 0
	kill "${all[@]}" 2>/dev/null
	for _ in 1 2 3 4 5 6 7 8; do
		left=(); for q in "${all[@]}"; do kill -0 "$q" 2>/dev/null && left+=("$q"); done
		(( ${#left[@]} )) || break
		sleep 0.5
	done
	(( ${#left[@]} )) && kill -9 "${left[@]}" 2>/dev/null
	wait 2>/dev/null
	PIDS=()
	return 0
}
fail() { # why [log to tail]
	stop_all
	[[ -n "${2:-}" && -f "${2:-}" ]] && tail -n 20 "$2" >&2
	echo "FILM FAIL $1${WORK:+ (work folder kept: $WORK)}"
	exit 1
}
on_exit() {
	stop_all
	[[ -n "$WORK" && $OK == 1 && $KEEP == 0 ]] && rm -rf "$WORK"
	return 0
}
trap on_exit EXIT
trap 'fail "interrupted"' INT TERM

# ---- the out folder: only ours, or nothing
[[ ! -e "$OUT" || -d "$OUT" ]] || usage_error "--out=$OUT is not a folder"
PLAN_COPY=""
if [[ -d "$OUT" ]]; then
	for f in "$OUT"/* "$OUT"/.[!.]*; do
		[[ -e "$f" ]] || continue
		n="${f##*/}"
		case "$n" in
			.gdignore|plan.json|timeline.txt|film_[0-9]*.mp4) ;;
			stills) if [[ ! -d "$f" ]] || find "$f" -mindepth 1 ! -name '*.png' | grep -q .; then echo "FILM FAIL --out=$OUT holds other files"; exit 1; fi ;;
			*) echo "FILM FAIL --out=$OUT holds other files"; exit 1 ;;
		esac
	done
fi

# ---- checks done: import, the work folder
"$ROOT/tools/import.sh" >/dev/null 2>&1 || { echo "FILM FAIL tools/import.sh failed"; exit 1; }
WORK="$(mktemp -d "${TMPDIR:-/tmp}/film.XXXXXX")" || { echo "FILM FAIL no work folder"; exit 1; }
WORK="$(cd "$WORK" && pwd)"
STEPS="$WORK/steps.txt"
step() { echo "$(( SECONDS - START )) s: $*" >>"$STEPS"; }
[[ -z "$PLAN" ]] || cp "$PLAN" "$WORK/given_plan.json"
mkdir -p "$OUT" || fail "cannot make $OUT"
: >"$OUT/.gdignore"
rm -rf "$OUT/stills" "$OUT/plan.json" "$OUT/timeline.txt" "$OUT"/film_[0-9]*.mp4
if [[ -n "$PLAN" ]]; then
	read -r SEED PLAYERS < <("$PY" -c 'import json,sys; d=json.load(open(sys.argv[1])); print(int(d["seed"]), int(d["players"]))' "$WORK/given_plan.json" 2>/dev/null) \
		|| fail "plan: $PLAN has no usable seed and players"
fi

# ---- engine runs
launch() { # k logfile rcfile -- command...
	local log="$1" rcf="$2"; shift 2
	( "$@" >"$log" 2>&1; echo "$?" >"$rcf" ) &
	PIDS+=("$!")
}
engine() { # <extra engine args (audio or movie)> -- <autotest flags>
	local extra=() flags=() seen_dd=0 a
	for a in "$@"; do
		if [[ $seen_dd == 0 && "$a" == "--" ]]; then seen_dd=1; continue; fi
		if [[ $seen_dd == 0 ]]; then extra+=("$a"); else flags+=("$a"); fi
	done
	"$ROOT/tools/private_save.sh" timeout "$PASS_TIMEOUT_S" ${DISP[@]+"${DISP[@]}"} "$GODOT" --path "$ROOT" --resolution 480x270 \
		--fixed-fps 60 --disable-vsync "${extra[@]}" -- --autotest --players="$PLAYERS" --seat-heroes --seed="$SEED" "${flags[@]}"
}
tl_lines() { grep -E '^TL ' "$1"; }
scan_log() { # k log: fails on a script error or a bad flag; prints warnings for other engine errors
	local k="$1" log="$2" line
	grep -q 'SCRIPT ERROR' "$log" && fail "pass $k: SCRIPT ERROR in the engine log" "$log"
	grep -q '^autotest: bad' "$log" && fail "pass $k: $(grep -m1 '^autotest: bad' "$log")" "$log"
	while IFS= read -r line; do
		[[ -n "$line" ]] && echo "FILM warning pass $k: $line"
	done < <(grep -E '^ERROR: ' "$log" | grep -v -e 'resources still in use at exit' -e 'status < 0' -e 'ERR_CANT_OPEN' | sort -u)
}
wait_for() { # pass numbers...: waits for each pass's rc file; the first failure stops them all
	local pending=("$@") k left rc
	while (( ${#pending[@]} )); do
		left=()
		for k in "${pending[@]}"; do
			if [[ -f "$WORK/pass$k.rc" ]]; then
				rc="$(cat "$WORK/pass$k.rc")"
				if [[ "$rc" == 124 ]]; then fail "pass $k timed out after $PASS_TIMEOUT_S s" "$WORK/pass$k.log"
				elif [[ "$rc" != 0 ]]; then fail "pass $k exited with code $rc" "$WORK/pass$k.log"; fi
				date +%s >"$WORK/pass$k.end"
			else left+=("$k"); fi
		done
		pending=(${left[@]+"${left[@]}"})
		(( ${#pending[@]} )) && sleep 1
	done
}

# ---- 0. the timeline pass
AFTER_END="$RESULTS_S"
if [[ -z "$PLAN" ]]; then
	date +%s >"$WORK/pass0.start"
	launch "$WORK/pass0.log" "$WORK/pass0.rc" engine --audio-driver Dummy -- --timeline --draw=none --quit="$TL_GUARD_S" \
		--quit-after-end="$AFTER_END" --out="$WORK/timeline_shots"
	wait_for 0
	step "timeline pass done"
	scan_log 0 "$WORK/pass0.log"
	grep -E '^(TL|shot) ' "$WORK/pass0.log" >"$WORK/timeline.txt"
	grep -q '^TL .* phase=3 ' "$WORK/timeline.txt" || fail "the run did not end before --quit=$TL_GUARD_S" "$WORK/pass0.log"
	tl_lines "$WORK/timeline.txt" >"$WORK/ref_tl.txt"
fi

# ---- 1. the plan
if [[ -z "$PLAN" ]]; then
	PLAN_ARGS=(--seed="$SEED" --players="$PLAYERS" --passes="$PASSES" --max="$MAXS" --part-max="$PART_MAX" --after-end="$AFTER_END")
	(( STILLS )) && PLAN_ARGS+=(--stills)
	"$PY" "$ROOT/tools/film_plan.py" plan "$WORK/timeline.txt" "${PLAN_ARGS[@]}" >"$WORK/plan.json"
	rc=$?
	[[ $rc == 0 ]] || fail "plan: $(sed 's/^FILM_PLAN FAIL //' "$WORK/plan.json" | head -n 1)"
	cp "$WORK/timeline.txt" "$OUT/timeline.txt"
else
	cp "$WORK/given_plan.json" "$WORK/plan.json"
	"$PY" -c 'import json,sys; t=json.load(open(sys.argv[1]))["timeline"]; print("\n".join(t) if isinstance(t, list) else t)' "$WORK/plan.json" \
		| grep -E '^TL ' >"$WORK/ref_tl.txt"
fi
"$PY" "$ROOT/tools/film_plan.py" frames "$WORK/plan.json" >"$WORK/frames.txt"
rc=$?
[[ $rc == 0 ]] || fail "plan: $(sed 's/^FILM_PLAN FAIL //' "$WORK/frames.txt" | head -n 1)"
cp "$WORK/plan.json" "$OUT/plan.json"
step "plan made"
NPASS=$(grep -c '^pass ' "$WORK/frames.txt")
PARTS=()
while IFS= read -r f; do PARTS+=("$f"); done < <(awk '$1=="keep" && !s[$3]++ {print $3}' "$WORK/frames.txt")
TOTAL_S="$(awk '$1=="keep" {n += $5 - $4 + 1} END {printf "%.1f", n / 60}' "$WORK/frames.txt")"
if (( PLAN_ONLY )); then
	OK=1
	echo "FILM plan parts=${#PARTS[@]} seconds=$TOTAL_S passes=$NPASS took=$(( SECONDS - START )) dir=$OUT"
	exit 0
fi

# ---- 2. the film passes, side by side
FREE_MB="$(df -Pm "$WORK" | awk 'NR == 2 {print $4}')"
NEED_MB=$(( NPASS * PASS_DISK_MB ))
(( FREE_MB >= NEED_MB )) || fail "not enough disk: $FREE_MB MB free, $NEED_MB MB needed in $WORK"
PASS_KS=()
while read -r _ k draw quit until_end; do
	mkdir -p "$WORK/pass$k"
	flags=(--timeline --draw="$draw")
	if [[ "$until_end" == 1 ]]; then flags+=(--quit="$TL_GUARD_S" --quit-after-end="$AFTER_END"); else flags+=(--quit="$quit"); fi
	flags+=(--out="$WORK/pass${k}_shots")
	date +%s >"$WORK/pass$k.start"
	launch "$WORK/pass$k.log" "$WORK/pass$k.rc" engine --write-movie "$WORK/pass$k/f.png" -- "${flags[@]}"
	PASS_KS+=("$k")
done < <(grep '^pass ' "$WORK/frames.txt")
wait_for "${PASS_KS[@]}"
step "film passes done"
for k in "${PASS_KS[@]}"; do
	log="$WORK/pass$k.log"
	scan_log "$k" "$log"
	tl_lines "$log" >"$WORK/pass$k.tl"
	n="$(wc -l <"$WORK/pass$k.tl")"
	(( n > 0 )) || fail "pass $k printed no timeline line" "$log"
	first="$(awk 'NR == FNR {a[NR] = $0; next} a[FNR] != $0 {print FNR; exit}' "$WORK/ref_tl.txt" "$WORK/pass$k.tl")"
	if [[ -n "$first" ]]; then
		clock="$(sed -n "${first}p" "$WORK/ref_tl.txt" | sed -n 's/.* clock=\([0-9.]*\) .*/\1/p')"
		fail "pass $k played another run (first difference at clock ${clock:-?})" "$log"
	fi
	if awk -v k="$k" '$1 == "pass" && $2 == k && $5 == 1 {f = 1} END {exit !f}' "$WORK/frames.txt"; then
		grep -q '^TL .* phase=3 ' "$WORK/pass$k.tl" || fail "pass $k: the run did not end before --quit=$TL_GUARD_S" "$log"
	fi
done
step "passes checked"

# ---- 3. the cut
(( STILLS )) && mkdir -p "$OUT/stills"
FILTER_FADE="$FADE_S"
W=$(( 480 * SCALE )); H=$(( 270 * SCALE ))
for part in "${PARTS[@]}"; do
	inputs=(); filt=""; n=0
	while read -r _ k _ f g; do
		count=$(( g - f + 1 ))
		dur="$(awk -v c="$count" 'BEGIN {printf "%.5f", c / 60}')"
		fo="$(awk -v d="$dur" -v x="$FILTER_FADE" 'BEGIN {v = d - x; if (v < 0) v = 0; printf "%.5f", v}')"
		ss="$(awk -v f="$f" 'BEGIN {printf "%.5f", f / 60}')"
		inputs+=(-framerate 60 -start_number "$f" -i "$WORK/pass$k/f%08d.png" -ss "$ss" -t "$dur" -i "$WORK/pass$k/f.wav")
		filt+="[$(( 2 * n )):v]trim=end_frame=$count,setpts=PTS-STARTPTS,scale=$W:$H:flags=neighbor,fade=t=in:st=0:d=$FILTER_FADE,fade=t=out:st=$fo:d=$FILTER_FADE,format=yuv420p[v$n];"
		filt+="[$(( 2 * n + 1 )):a]asetpts=PTS-STARTPTS,afade=t=in:st=0:d=$FILTER_FADE,afade=t=out:st=$fo:d=$FILTER_FADE[a$n];"
		n=$(( n + 1 ))
	done < <(awk -v p="$part" '$1 == "keep" && $3 == p' "$WORK/frames.txt")
	for (( i = 0; i < n; i++ )); do filt+="[v$i][a$i]"; done
	filt+="concat=n=$n:v=1:a=1[v][a]"
	ffmpeg -nostdin -y -loglevel error "${inputs[@]}" -filter_complex "$filt" -map "[v]" -map "[a]" \
		-c:v libx264 -preset medium -crf "$CRF" -pix_fmt yuv420p -r 60 -c:a aac -b:a 128k -movflags +faststart \
		"$OUT/$part" >"$WORK/cut_$part.log" 2>&1 || fail "ffmpeg could not cut $part" "$WORK/cut_$part.log"
done
step "parts cut"
NSTILLS=0
if (( STILLS )); then
	SW=$(( 480 * STILL_SCALE )); SH=$(( 270 * STILL_SCALE ))
	sheet_in=()
	while read -r _ k name frame; do
		png="$WORK/pass$k/$(printf 'f%08d.png' "$frame")"
		ffmpeg -nostdin -y -loglevel error -i "$png" -vf "scale=$SW:$SH:flags=neighbor" -frames:v 1 -update 1 "$OUT/stills/$name.png" \
			>"$WORK/still_$name.log" 2>&1 || fail "ffmpeg could not make still $name" "$WORK/still_$name.log"
		sheet_in+=(-i "$png")
		NSTILLS=$(( NSTILLS + 1 ))
	done < <(grep '^still ' "$WORK/frames.txt")
	if (( NSTILLS )); then
		sf=""; for (( i = 0; i < NSTILLS; i++ )); do sf+="[$i:v]"; done
		sf+="concat=n=$NSTILLS:v=1:a=0,tile=3x$(( (NSTILLS + 2) / 3 ))"
		ffmpeg -nostdin -y -loglevel error "${sheet_in[@]}" -filter_complex "$sf" -frames:v 1 -update 1 "$OUT/stills/sheet.png" \
			>"$WORK/still_sheet.log" 2>&1 || fail "ffmpeg could not make the sheet" "$WORK/still_sheet.log"
	fi
	step "stills made"
fi
SIZE_MB="$(cat "$OUT"/film_[0-9]*.mp4 | wc -c | awk '{printf "%.1f", $1 / 1048576}')"
OK=1
line="FILM ok parts=${#PARTS[@]} seconds=$TOTAL_S size=$SIZE_MB took=$(( SECONDS - START )) dir=$OUT"
(( STILLS )) && line+=" stills=$NSTILLS"
(( KEEP )) && line+=" frames=$WORK"
echo "$line"
