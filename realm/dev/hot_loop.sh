#!/bin/bash
# Live edit loop for the Horde & Hearth client (docs/hot_reload.md). One game runs in the background with the
# dev watcher on (HH_HOT_RELOAD=1, realm/client/dev/hot_reload.gd): save a .gd or .gdshader under realm/client
# and the running game reloads it and writes a screenshot to the shots folder. No relaunch.
#
#   realm/dev/hot_loop.sh start [field|shell] [-- extra game flags]   start the game (field: a local realm-server
#                                       with 40 bots, the field client on it; shell: the title screen)
#   realm/dev/hot_loop.sh wait          block until the next HOT_SHOT line, print it (after you save a file)
#   realm/dev/hot_loop.sh shot [label]  screenshot now (no change needed), print its path
#   realm/dev/hot_loop.sh log           the game's last 30 log lines
#   realm/dev/hot_loop.sh rust          rebuild the Rust module (realm/godot), swap it in, relaunch the game
#                                       (Rust cannot be swapped under a running game: docs/hot_reload.md)
#   realm/dev/hot_loop.sh stop
# Env: HOT_DIR (state, default /tmp/hh_hot), HH_HOT_SHOTS (pictures, default $HOT_DIR/shots), GODOT (godot),
#      HOT_PORT (7795). No DISPLAY: runs under xvfb-run. Prints one line per command: HOT_LOOP ... | HOT_SHOT ...
set -u
realm="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-godot}"
dir="${HOT_DIR:-/tmp/hh_hot}"
shots="${HH_HOT_SHOTS:-$dir/shots}"
port="${HOT_PORT:-7795}"
mkdir -p "$dir" "$shots"
log="$dir/game.log"

die() { echo "HOT_LOOP failed: $1"; exit 1; }
alive() { [ -f "$dir/$1.pid" ] && kill -0 "$(cat "$dir/$1.pid")" 2>/dev/null; }

# Waits for a HOT_SHOT line after line $1 of the log; prints it.
wait_shot() {
	local from="$1" secs="${2:-30}" t=0 line
	while [ "$t" -lt $((secs * 10)) ]; do
		line=$(tail -n +"$((from + 1))" "$log" 2>/dev/null | grep -m1 "^HOT_SHOT")
		if [ -n "$line" ]; then
			tail -n +"$((from + 1))" "$log" | grep -E "^HOT_RELOAD (ok|failed|needs)|SCRIPT ERROR|Parse Error" | head -5
			echo "$line"
			return 0
		fi
		alive game || die "the game stopped (realm/dev/hot_loop.sh log)"
		sleep 0.1
		t=$((t + 1))
	done
	die "no screenshot in ${secs}s"
}

start_game() {
	local mode="$1"
	shift
	local args=(--mute "$@")
	if [ "$mode" = field ]; then
		if ! alive server; then
			[ -x "$realm/target/release/realm-server" ] || (cd "$realm" && cargo build --release -q --bin realm-server) || die "cargo build realm-server"
			"$realm/target/release/realm-server" --port="$port" --bots=40 --monsters=2000 --threads=1 >"$dir/server.log" 2>&1 &
			echo $! >"$dir/server.pid"
			sleep 0.5
		fi
		args=(--server=127.0.0.1:"$port" "${args[@]}")
	fi
	echo "$mode" >"$dir/mode"
	printf '%s\n' "${args[@]}" >"$dir/args"
	local run=()
	[ -z "${DISPLAY:-}" ] && run=(xvfb-run -a -s "-screen 0 1440x810x24")
	HH_HOT_RELOAD=1 HH_HOT_SHOTS="$shots" setsid "${run[@]}" "$GODOT" --path "$realm/client" --rendering-driver opengl3 -- "${args[@]}" >"$log" 2>&1 &
	echo $! >"$dir/game.pid"
	local t=0
	until grep -q "^HOT_RELOAD watching" "$log" 2>/dev/null; do
		sleep 0.1
		t=$((t + 1))
		[ "$t" -gt 600 ] && die "the watcher did not start in 60 s (realm/dev/hot_loop.sh log)"
		alive game || die "the game stopped (realm/dev/hot_loop.sh log)"
	done
}

stop_game() {
	if alive game; then
		# setsid: the pid leads its own group (xvfb-run, Xvfb and Godot); stop them all.
		kill -- -"$(cat "$dir/game.pid")" 2>/dev/null || kill "$(cat "$dir/game.pid")" 2>/dev/null
	fi
	rm -f "$dir/game.pid"
}

cmd="${1:-}"
shift || true
case "$cmd" in
start)
	mode="${1:-field}"
	shift || true
	[ "${1:-}" = "--" ] && shift
	stop_game
	t0=$(date +%s.%N)
	start_game "$mode" "$@"
	# Give the field a moment to join and draw, then the first picture.
	sleep "${HOT_SETTLE:-3}"
	n=$(wc -l <"$log")
	echo "start" >"$shots/shoot"
	wait_shot "$n" >/dev/null
	echo "HOT_LOOP started mode=$mode secs=$(echo "$(date +%s.%N) - $t0" | bc) shots=$shots log=$log"
	;;
wait)
	n=$(wc -l <"$log")
	wait_shot "$n" "${1:-60}"
	;;
shot)
	alive game || die "no game running (start first)"
	n=$(wc -l <"$log")
	echo "${1:-shot}" >"$shots/shoot"
	wait_shot "$n"
	;;
log)
	tail -30 "$log"
	;;
rust)
	t0=$(date +%s.%N)
	(cd "$realm/godot" && cargo build --release -q) >"$dir/rust.log" 2>&1 || { tail -20 "$dir/rust.log"; die "cargo build (realm/godot)"; }
	stop_game
	# A new file, then a rename: never write over a module a process has mapped (Linux) or loaded (Windows).
	cp "$realm/godot/target/release/librealm_godot.so" "$realm/client/bin/.librealm_godot.so.new"
	mv -f "$realm/client/bin/.librealm_godot.so.new" "$realm/client/bin/librealm_godot.so"
	mode=$(cat "$dir/mode" 2>/dev/null || echo field)
	mapfile -t args <"$dir/args"
	extra=()
	for a in "${args[@]}"; do case "$a" in --server=* | --mute) ;; *) extra+=("$a") ;; esac; done
	start_game "$mode" "${extra[@]}"
	sleep "${HOT_SETTLE:-3}"
	n=$(wc -l <"$log")
	echo "rust" >"$shots/shoot"
	line=$(wait_shot "$n" | tail -1)
	echo "$line"
	echo "HOT_LOOP rust relaunched secs=$(echo "$(date +%s.%N) - $t0" | bc)"
	;;
stop)
	stop_game
	if alive server; then kill "$(cat "$dir/server.pid")"; fi
	rm -f "$dir/server.pid"
	echo "HOT_LOOP stopped"
	;;
*)
	sed -n '2,17p' "$0"
	exit 2
	;;
esac
