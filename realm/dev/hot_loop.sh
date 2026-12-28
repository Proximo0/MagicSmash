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
#   realm/dev/hot_loop.sh rust          after a Rust edit: when only the look rules changed (realm/godot/show), builds
#                                       that small library and swaps it into the running game, no relaunch; when the
#                                       fixed layer changed (realm/godot/src, realm/core, realm/server), relaunches
#   realm/dev/hot_loop.sh rust-relaunch rebuild the whole module (realm/godot), install it, relaunch the game
#   realm/dev/hot_loop.sh stop
# The game runs a module built with `--features hot-reload` (start builds and installs it; release builds and exports
# never have it). What is hot and what is not: docs/hot_reload.md.
# Env: HOT_DIR (state, default /tmp/hh_hot), HH_HOT_SHOTS (pictures, default $HOT_DIR/shots), GODOT (godot),
#      HOT_PORT (7795), HOT_SERVER_ARGS (more realm-server flags, e.g. "--level=4" for a NOVICE hero, "--field=2").
#      No DISPLAY: runs under xvfb-run. Prints one line per command: HOT_LOOP ... | HOT_SHOT ...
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

godot_dir="$realm/godot"
module="$realm/client/bin/librealm_godot.so"
built="$godot_dir/target/release/librealm_godot.so"

# Builds the module with hot-reload on and installs it if it differs from the one in bin/. A new file, then a
# rename: never write over a module a process has mapped (Linux) or loaded (Windows). Call only with the game stopped.
install_module() {
	(cd "$godot_dir" && cargo build --release -q --features hot-reload) >"$dir/rust.log" 2>&1 || { tail -20 "$dir/rust.log"; die "cargo build (realm/godot)"; }
	if ! cmp -s "$built" "$module"; then
		cp "$built" "$module.new" && mv -f "$module.new" "$module"
	fi
	touch "$module" # newer than the sources it was built from (fixed_changed)
}

# True when a source of the fixed layer (the module itself, the core, the server's client) is newer than bin/'s
# module: that needs a relaunch, the hot look rules alone do not.
fixed_changed() {
	[ -f "$module" ] || return 0
	[ -n "$(find "$godot_dir/src" "$godot_dir/Cargo.toml" "$realm/core" "$realm/server" \( -name '*.rs' -o -name Cargo.toml \) -newer "$module" -print -quit 2>/dev/null)" ]
}

relaunch() {
	local t0="$1"
	stop_game
	install_module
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
}

start_game() {
	local mode="$1"
	shift
	local args=(--mute "$@")
	if [ "$mode" = field ]; then
		if ! alive server; then
			[ -x "$realm/target/release/realm-server" ] || (cd "$realm" && cargo build --release -q --bin realm-server) || die "cargo build realm-server"
			# shellcheck disable=SC2086 # HOT_SERVER_ARGS is a list of flags
			"$realm/target/release/realm-server" --port="$port" --bots=40 --monsters=2000 --threads=1 ${HOT_SERVER_ARGS:-} >"$dir/server.log" 2>&1 &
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
	install_module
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
	alive game || die "no game running (start first)"
	if fixed_changed; then
		echo "HOT_LOOP rust: the fixed layer changed (realm/godot/src, core or server), relaunching"
		relaunch "$t0"
		exit 0
	fi
	# Only the look rules: build realm-show as its own library (its own target dir, so the module's build never
	# writes over it) and hand it to the running game.
	(cd "$godot_dir" && cargo build --release -q -p realm-show --features export --target-dir target/hot) >"$dir/rust.log" 2>&1 || {
		grep -A8 -E "^error" "$dir/rust.log" | head -30
		die "cargo build (realm/godot/show); the game keeps the old rules"
	}
	t1=$(date +%s.%N)
	mkdir -p "$dir/rust"
	lib="$dir/rust/librealm_show.so"
	cp "$godot_dir/target/hot/release/librealm_show.so" "$lib.new" && mv -f "$lib.new" "$lib"
	n=$(wc -l <"$log")
	echo "$lib" >"$shots/.swap_rust" && mv -f "$shots/.swap_rust" "$shots/swap_rust"
	wait_shot "$n" || exit 1
	t2=$(date +%s.%N)
	echo "HOT_LOOP rust swapped compile_secs=$(echo "$t1 - $t0" | bc) swap_shot_secs=$(echo "$t2 - $t1" | bc) secs=$(echo "$t2 - $t0" | bc)"
	;;
rust-relaunch)
	alive game || die "no game running (start first)"
	relaunch "$(date +%s.%N)"
	;;
stop)
	stop_game
	if alive server; then kill "$(cat "$dir/server.pid")"; fi
	rm -f "$dir/server.pid"
	echo "HOT_LOOP stopped"
	;;
*)
	sed -n '2,19p' "$0"
	exit 2
	;;
esac
