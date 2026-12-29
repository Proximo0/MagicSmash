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
#                                       server or the core changed, does `server` (below); when only the module's own
#                                       code changed (realm/godot/src), relaunches the game
#   realm/dev/hot_loop.sh server        after a server-side Rust edit (realm/server, realm/core): rebuilds realm-server,
#                                       saves the running world, restarts the server on it; the game joins again by
#                                       itself, same hero, same place. When the client's copy of the simulation changed
#                                       too (realm/core, realm/godot/src, the protocol files of realm/server), the game
#                                       is relaunched as well, and still takes back its hero in the same world
#   realm/dev/hot_loop.sh rust-relaunch rebuild the whole module (realm/godot), install it, relaunch the game
#   realm/dev/hot_loop.sh stop          (the server saves its world first: HOT_KEEP_WORLD=1 start picks it up again)
# The game runs a module built with `--features hot-reload` (start builds and installs it; release builds and exports
# never have it). What is hot and what is not: docs/hot_reload.md.
# Env: HOT_KEEP_WORLD=1 (start on the world the last server saved, not a fresh one), HOT_DIR (state, default /tmp/hh_hot), HH_HOT_SHOTS (pictures, default $HOT_DIR/shots), GODOT (godot),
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
slog="$dir/server.log"
server_bin="$realm/target/release/realm-server"
# The dev world save the local server writes (on `quit` in world.sav.cmd, and on stop) and a restart loads back.
world="$dir/world.sav"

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

# The realm/server files the module compiles into the client's own simulation (the protocol, the lockstep, the
# prediction): a change there, like one in realm/core, means the client must be rebuilt and relaunched too.
shared_server() {
	local f
	for f in client lockstep predict wire mac lib world; do echo "$realm/server/src/$f.rs"; done
	echo "$realm/server/Cargo.toml"
}

# True when a source of the fixed layer (the module itself, the core, the server files it shares) is newer than
# bin/'s module: that needs a relaunch of the game, the hot look rules alone do not.
fixed_changed() {
	[ -f "$module" ] || return 0
	# shellcheck disable=SC2046 # one path per line, none with spaces
	[ -n "$(find "$godot_dir/src" "$godot_dir/Cargo.toml" "$realm/core" $(shared_server) \( -name '*.rs' -o -name Cargo.toml \) -newer "$module" -print -quit 2>/dev/null)" ]
}

# True when a source of the running realm-server (realm/server, realm/core) is newer than its binary.
server_changed() {
	[ -x "$server_bin" ] || return 0
	[ -n "$(find "$realm/server" "$realm/core" \( -name '*.rs' -o -name Cargo.toml \) -newer "$server_bin" -print -quit 2>/dev/null)" ]
}

# Starts the local realm-server in the background. $1 = resume: on the world saved in $world (else a fresh one).
# It writes its world to $world on `quit` in $world.cmd and when it stops.
start_server() {
	local more=()
	[ "${1:-}" = resume ] && more=(--resume="$world")
	[ -x "$server_bin" ] || (cd "$realm" && cargo build --release -q --bin realm-server) || die "cargo build realm-server"
	rm -f "$world.cmd"
	# shellcheck disable=SC2046 # the saved server flags, one per line
	"$server_bin" --port="$port" --bots=40 --monsters=2000 --threads=1 $(cat "$dir/server_args" 2>/dev/null) --save="$world" "${more[@]}" >>"$slog" 2>&1 &
	echo $! >"$dir/server.pid"
}

# Asks the server to save its world and stop; prints its HOT_SAVE line. Once the save is on disk (a new file renamed
# into place) the process is killed: its own teardown takes 1.5 s and holds the port. No save in 15 s: killed anyway.
stop_server() {
	alive server || { rm -f "$dir/server.pid"; return 0; }
	local pid t=0 from line=""
	pid=$(cat "$dir/server.pid")
	from=$(wc -l <"$slog")
	echo quit >"$world.cmd.new" && mv -f "$world.cmd.new" "$world.cmd"
	while kill -0 "$pid" 2>/dev/null && [ "$t" -lt 150 ]; do
		line=$(tail -n +"$((from + 1))" "$slog" | grep -m1 "^HOT_SAVE")
		[ -n "$line" ] && break
		sleep 0.02
		t=$((t + 1))
	done
	[ -z "$line" ] && line=$(tail -n +"$((from + 1))" "$slog" | grep -m1 "^HOT_SAVE")
	[ -z "$line" ] && echo "HOT_LOOP the server did not save its world in 15 s; stopped it (world not saved)"
	kill -9 "$pid" 2>/dev/null
	while kill -0 "$pid" 2>/dev/null; do sleep 0.02; done
	rm -f "$dir/server.pid" "$world.cmd"
	[ -n "$line" ] && echo "$line"
	return 0
}

# Waits for a line matching $2 in file $1 after line $3 (at most $4 s); prints it.
wait_line() {
	local file="$1" pat="$2" from="$3" secs="${4:-30}" t=0 line
	while [ "$t" -lt $((secs * 20)) ]; do
		line=$(tail -n +"$((from + 1))" "$file" 2>/dev/null | grep -m1 -E "$pat")
		[ -n "$line" ] && { echo "$line"; return 0; }
		sleep 0.05
		t=$((t + 1))
	done
	return 1
}

# The server-side hot restart: build, save the world, restart the server on it, the game joins again.
server_restart() {
	local t0="$1" relaunch_game=0 t1 t2 t3 n from line
	fixed_changed && relaunch_game=1
	(cd "$realm" && cargo build --release -q --bin realm-server) >"$dir/rust.log" 2>&1 || {
		grep -A8 -E "^error" "$dir/rust.log" | head -30
		die "cargo build realm-server; the server and the game keep running the old code"
	}
	if [ "$relaunch_game" = 1 ]; then
		(cd "$godot_dir" && cargo build --release -q --features hot-reload) >>"$dir/rust.log" 2>&1 || {
			grep -A8 -E "^error" "$dir/rust.log" | head -30
			die "cargo build (realm/godot); the server and the game keep running the old code"
		}
	fi
	t1=$(date +%s.%N)
	from=$(wc -l <"$slog")
	stop_server
	start_server resume
	line=$(wait_line "$slog" "^HOT_RESUME" "$from" 30) || die "the new server did not start (realm/dev/hot_loop.sh log; $slog)"
	echo "$line"
	t2=$(date +%s.%N)
	if [ "$relaunch_game" = 1 ]; then
		echo "HOT_LOOP server: the client's simulation changed too (realm/core, realm/godot/src or a shared realm/server file); relaunching the game on the kept world"
		stop_game
		install_module
		mode=$(cat "$dir/mode" 2>/dev/null || echo field)
		mapfile -t args <"$dir/args"
		extra=()
		for a in "${args[@]}"; do case "$a" in --server=* | --mute) ;; *) extra+=("$a") ;; esac; done
		start_game "$mode" "${extra[@]}"
		sleep "${HOT_SETTLE:-3}"
	else
		n=$(wc -l <"$log")
		echo relink >"$shots/relink"
		wait_line "$log" "^HOT_RELINK joined" "$n" 30 || die "the game did not join the restarted server in 30 s (realm/dev/hot_loop.sh log)"
		sleep 0.3
	fi
	t3=$(date +%s.%N)
	n=$(wc -l <"$log")
	echo "server" >"$shots/shoot"
	wait_shot "$n" | tail -1
	echo "HOT_LOOP server restarted compile_secs=$(echo "$t1 - $t0" | bc) save_resume_secs=$(echo "$t2 - $t1" | bc) rejoin_secs=$(echo "$t3 - $t2" | bc) secs=$(echo "$(date +%s.%N) - $t0" | bc) game_relaunched=$relaunch_game"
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
			# shellcheck disable=SC2086 # HOT_SERVER_ARGS is a list of flags
			printf '%s\n' ${HOT_SERVER_ARGS:-} >"$dir/server_args"
			: >"$slog"
			if [ "${HOT_KEEP_WORLD:-0}" = 1 ]; then start_server resume; else rm -f "$world" && start_server; fi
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
	if alive server && server_changed; then
		echo "HOT_LOOP rust: the server or the core changed, restarting the server on the saved world (hot_loop.sh server)"
		server_restart "$t0"
		exit 0
	fi
	if fixed_changed; then
		echo "HOT_LOOP rust: the module's own code changed (realm/godot/src), relaunching the game"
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
server)
	t0=$(date +%s.%N)
	alive server || die "no local server running (start field first)"
	alive game || die "no game running (start field first)"
	server_restart "$t0"
	;;
rust-relaunch)
	alive game || die "no game running (start first)"
	relaunch "$(date +%s.%N)"
	;;
stop)
	stop_game
	stop_server
	echo "HOT_LOOP stopped"
	;;
*)
	sed -n '2,27p' "$0"
	exit 2
	;;
esac
