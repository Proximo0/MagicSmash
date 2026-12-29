#!/usr/bin/env bash
# Films a party of four pilots (client/tests/pilot.gd: real clients played through their own inputs) from one
# hero's screen at 1920x1080, with the game's sound. docs/realm/ops.md "Party pilots".
#   ./film_party.sh --scene=field|moon|trial|descent [--secs=240] [--view=1..6] [--out=DIR] [--display=:93] [--port=7731]
#       [--field=1] [--monsters=4000] [--levels=2] [--seed=7] [--lead-secs=0 (film only after this many s in the field)]
#       [--moon-kills=400] [--slow=0.25] [--plan=delve|shrine (the leader's first errand)]
#       [--lantern=PX (a lantern, THE BESET LANTERN, set down PX east of the first hero into the field)]
#       [--stair=PX (THE DESCENT's crypt stair set down PX east of the first hero into the field)]
#       [--heroes=1..4 (the party's size: the KNIGHT leads, then the PRIEST, the MAGE, the ARCHER; default 4)]
#       [--hour=H (the sky's hour, 0..24: 3.6 dawn, 12 noon, 19 dusk, 22 night)] [--weather=clear|rain|storm|fog|wind|snow|ash]
#       [--director=1 (the view hero frames the shot with the zoom keys: close in the calm, wide for a pack, a boss
#        or an event; 0 leaves the zoom alone)]
# --heroes=1 in a field: the lone pilot drinks early, heals in quiet zones, banks at waystones, takes back her
# gravestone, goes to rites, camps and gathering nodes, and goes out again after a fall.
# --slow=K: the gateway and every client run under libfaketime at K times the wall's pace (LIBFAKETIME, default the
# Ubuntu package's path), so a box that draws 6 frames a second at 1920x1080 still films 6/K a second of play: the
# screen is grabbed at 24 x K frames a second and played back at 24. Every timer, tick, sound and shader slows alike
# (nothing in the game is changed), and the sound the view hero recorded is already in the game's time.
# field: a dev gateway (--dev-cert --dev-login --dev-grant, a fresh database), four heroes made, levelled and geared in
#        town by the debug menu, a party formed by the PARTY panel and called to --field.
# moon:  as field, with the gateway's --moon-kills (default 400): the Blood Moon rises once the realm has slain that many.
# trial: the --view hero alone in THE CLASS TRIAL (the gateway route; the others are not started).
# descent: the KNIGHT alone walks to --field's crypt stair, goes down into THE DESCENT, takes a blessing each rest and
#        climbs THE WAY UP once --floors (default 2) are cleared.
# The view pilot runs on an Xvfb screen; the others headless at nice 10 (still played by their inputs). Needs ffmpeg
# and Xvfb. Writes DIR/film.mp4 (H.264 + AAC), DIR/<hero>/pilot.json and the logs; prints FILM_PARTY ok|FAIL ...
set -u
cd "$(dirname "$0")"
scene=field; secs=240; view=1; out=/tmp/film_party; disp=:93; port=7731; field=1; monsters=4000; levels=2; seed=7; lead_secs=0; moon_kills=400; slow=1; plan=delve; lantern=; heroes=4; floors=2; stair=; hour=; weather=; director=1
for a in "$@"; do
	case "$a" in
		--scene=*) scene=${a#*=} ;; --secs=*) secs=${a#*=} ;; --view=*) view=${a#*=} ;; --out=*) out=${a#*=} ;;
		--display=*) disp=${a#*=} ;; --port=*) port=${a#*=} ;; --field=*) field=${a#*=} ;; --monsters=*) monsters=${a#*=} ;;
		--levels=*) levels=${a#*=} ;; --seed=*) seed=${a#*=} ;; --lead-secs=*) lead_secs=${a#*=} ;; --moon-kills=*) moon_kills=${a#*=} ;; --slow=*) slow=${a#*=} ;; --plan=*) plan=${a#*=} ;; --lantern=*) lantern=${a#*=} ;; --heroes=*) heroes=${a#*=} ;; --floors=*) floors=${a#*=} ;; --stair=*) stair=${a#*=} ;;
		--hour=*) hour=${a#*=} ;; --weather=*) weather=${a#*=} ;; --director=*) director=${a#*=} ;;
		*) echo "unknown $a"; exit 2 ;;
	esac
done
GODOT=${GODOT:-godot}
LIBFAKETIME=${LIBFAKETIME:-/usr/lib/x86_64-linux-gnu/faketime/libfaketimeMT.so.1}
slowed=()
if [ "$slow" != 1 ]; then
	[ -f "$LIBFAKETIME" ] || { echo "FILM_PARTY FAIL --slow needs libfaketime ($LIBFAKETIME)"; exit 1; }
	slowed=(env LD_PRELOAD="$LIBFAKETIME" FAKETIME="+0 x$slow" FAKETIME_NO_CACHE=1)
fi
uptime_s() { cut -d' ' -f1 /proc/uptime; }
mkdir -p "$out"; out=$(cd "$out" && pwd)
pids=()
fail() { echo "FILM_PARTY FAIL $*"; cleanup; exit 1; }
cleanup() {
	[ -n "${ff_pid:-}" ] && kill -INT "$ff_pid" 2>/dev/null
	for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
	sleep 1
	for p in "${pids[@]}"; do kill -9 "$p" 2>/dev/null; done
}
trap cleanup EXIT

# The party: class, name. KNIGHT leads; PRIEST heals; MAGE and ARCHER deal damage.
classes=(1 4 2 3); names=(BRAND ASHA ORRIN WREN)
lead_name=BRAND
[[ "$heroes" =~ ^[1-4]$ ]] || { echo "FILM_PARTY FAIL --heroes is 1 to 4"; exit 2; }
followers=$(IFS=,; echo "${names[*]:1:$((heroes - 1))}")

Xvfb "$disp" -screen 0 1920x1080x24 -nolisten tcp >"$out/xvfb.log" 2>&1 &
pids+=($!)
sleep 1

db="$out/gw.db"; rm -f "$db"*
moon=(); [ "$scene" = moon ] && moon=(--moon-kills="$moon_kills")
[ -n "$lantern" ] && moon+=(--lantern="$lantern")
[ -n "$stair" ] && moon+=(--stair="$stair")
"${slowed[@]}" ./target/release/realm-gateway --db="$db" --dev-cert --dev-login --dev-grant --bind=127.0.0.1 --port="$port" --field-port=$((port + 100)) --fields="$field" --monsters="$monsters" --threads=1 --seed="$seed" "${moon[@]}" >"$out/gateway.log" 2>&1 &
pids+=($!)
for _ in $(seq 1 50); do grep -q LISTEN "$out/gateway.log" 2>/dev/null && break; sleep 0.2; done
grep -q LISTEN "$out/gateway.log" || fail "the gateway did not start"
[ "$scene" = descent ] && heroes=1
mode=party; [ "$scene" = trial ] && mode=trial; [ "$scene" = descent ] && mode=descent; [ "$scene" != trial ] && [ "$scene" != descent ] && [ "$heroes" = 1 ] && mode=solo
conn=(--gateway=127.0.0.1:"$port" --dev-cert="$db.dev-cert.pem" --mode="$mode")

others=()
for i in $(seq 0 $((heroes - 1))); do
	c=${classes[$i]}; n=${names[$i]}
	args=("${conn[@]}" --floors="$floors" --class="$c" --name="$n" --secs="$secs" --field="$field" --levels="$levels" --seed=$((seed * 10 + i)) --out="$out/${n,,}")
	if [ "$c" = 1 ]; then args+=(--lead --party="$followers" --plan="$plan"); else args+=(--party="$lead_name"); fi
	if [ "$c" = "$view" ]; then
		[ -n "$hour" ] && args+=(--hour="$hour")
		[ -n "$weather" ] && args+=(--weather="$weather")
		[ "$director" = 1 ] && args+=(--director)
		DISPLAY="$disp" "${slowed[@]}" "$GODOT" --path client --rendering-driver opengl3 -s res://tests/pilot.gd -- "${args[@]}" --window="${WINDOW:-1920x1080}" ${VIEW_EXTRA:-} --record="$out/sound.wav" >"$out/${n,,}.log" 2>&1 &
		view_pid=$!; view_name=${n,,}
		pids+=($view_pid)
	elif [ "$scene" != trial ]; then
		nice -n 10 "${slowed[@]}" "$GODOT" --headless --path client -s res://tests/pilot.gd -- "${args[@]}" >"$out/${n,,}.log" 2>&1 &
		pids+=($!); others+=($!)
	fi
	sleep 1
done
[ -n "${view_pid:-}" ] || fail "no hero of class $view"

# The camera starts when the view hero is in the field (and --lead-secs later).
for _ in $(seq 1 $(python3 -c "print(int(600 / $slow))")); do grep -q "PILOT_ROW field_in" "$out/$view_name.log" && break; kill -0 "$view_pid" 2>/dev/null || break; sleep 0.5; done
grep -q "PILOT_ROW field_in" "$out/$view_name.log" || fail "the view hero never reached the field ($(tail -3 "$out/$view_name.log" | tr '\n' ' '))"
sleep "$(python3 -c "print($lead_secs / $slow)")"
v_up=$(uptime_s)
grab_fps=$(python3 -c "print(round(24 * $slow, 3))")
nice -n 5 ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -framerate "$grab_fps" -video_size 1920x1080 -i "$disp" -c:v libx264 -preset ultrafast -crf 14 "$out/raw.mkv" </dev/null &
ff_pid=$!
wait "$view_pid"
kill -INT "$ff_pid" 2>/dev/null; wait "$ff_pid" 2>/dev/null; ff_pid=""
for p in "${others[@]}"; do wait "$p" 2>/dev/null; done

# The sound: its first sample's wall time is in record_t0.txt; cut it to the video's start.
# The picture back to the game's pace (24 a second); the sound is in the game's time already, from the uptime
# (unslowed) at which it began, so it is cut by the wall time between them times the slowing.
a_up=$(sed -n 2p "$out/$view_name/record_t0.txt" 2>/dev/null || echo "")
vf="setpts=PTS*$slow,fps=24"
if [ -s "$out/sound.wav" ] && [ -n "$a_up" ]; then
	off=$(python3 -c "print(max(0.0, ($v_up - $a_up) * $slow))")
	ffmpeg -loglevel error -y -i "$out/raw.mkv" -ss "$off" -i "$out/sound.wav" -map 0:v -map 1:a -vf "$vf" -c:v libx264 -preset medium -crf 20 -pix_fmt yuv420p -c:a aac -b:a 160k -shortest -movflags +faststart "$out/film.mp4" || fail "mux"
else
	ffmpeg -loglevel error -y -i "$out/raw.mkv" -vf "$vf" -c:v libx264 -preset medium -crf 20 -pix_fmt yuv420p -movflags +faststart "$out/film.mp4" || fail "encode"
fi
len=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out/film.mp4")
echo "FILM_PARTY ok scene=$scene secs=${len%.*} view=$view_name out=$out/film.mp4 $(grep -h '^PILOT ' "$out"/*.log | awk '{print $3"/"$4"/"$7"/"$8"/"$9}' | tr '\n' ' ')"
