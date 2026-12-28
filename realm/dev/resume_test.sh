#!/bin/bash
# The dev world save of the bare realm-server, end to end with the real binary (no game): save on command, stop,
# start again with --resume on the same world (same tick, same hash), and a fresh world with a reason when the save
# is from another build (state version) or another field. hot_loop.sh server stands on this (docs/hot_reload.md).
# Needs target/release/realm-server. Quiet: failures, then one line: RESUME_TEST ok|failed ...
set -u
realm="$(cd "$(dirname "$0")/.." && pwd)"
bin="$realm/target/release/realm-server"
[ -x "$bin" ] || { echo "RESUME_TEST failed: no $bin (cargo build --release first)"; exit 1; }
d=$(mktemp -d)
port=$((40000 + $$ % 20000))
pid=""
trap '[ -n "$pid" ] && kill -9 "$pid" 2>/dev/null; rm -rf "$d"' EXIT
fail() {
	echo "--- server log"
	tail -5 "$d/log"
	echo "RESUME_TEST failed: $1"
	exit 1
}

# Starts the server (extra flags in "$@"), its log from now on in $d/log.
run() {
	: >"$d/log"
	"$bin" --port="$port" --bots=8 --monsters=600 --report=0 --save="$d/w.sav" "$@" >>"$d/log" 2>&1 &
	pid=$!
}
# Waits (at most $2 s) for a line matching $1 in the log; prints it.
await() {
	local t=0 line
	while [ "$t" -lt $(("${2:-20}" * 20)) ]; do
		line=$(grep -m1 -E "$1" "$d/log")
		[ -n "$line" ] && { echo "$line"; return 0; }
		kill -0 "$pid" 2>/dev/null || { grep -m1 -E "$1" "$d/log"; return $?; }
		sleep 0.05
		t=$((t + 1))
	done
	return 1
}
# Asks for save-and-quit; prints the HOT_SAVE line once the server has stopped.
quit() {
	echo quit >"$d/w.sav.cmd"
	local t=0
	while kill -0 "$pid" 2>/dev/null && [ "$t" -lt 400 ]; do sleep 0.05; t=$((t + 1)); done
	kill -0 "$pid" 2>/dev/null && fail "the server did not stop on quit"
	pid=""
	grep "^HOT_SAVE" "$d/log" | tail -1
}
field() { echo "$1" | grep -oE "$2=[^ ]+" | cut -d= -f2; }

# 1. A fresh world (no save yet) runs, saves on `save`, and keeps running.
run --resume="$d/w.sav"
await "^HOT_RESUME fresh: no saved world" >/dev/null || fail "no fresh start line without a save"
sleep 1
echo save >"$d/w.sav.cmd"
await "^HOT_SAVE path" >/dev/null || fail "no save on the save command"
kill -0 "$pid" 2>/dev/null || fail "the server stopped on a plain save"
sleep 0.5
s1=$(quit) || fail "no save on quit"
t1=$(field "$s1" tick)
h1=$(field "$s1" hash)
[ "${t1:-0}" -gt 0 ] || fail "saved at tick 0 ($s1)"

# 2. Resumed: the very world saved (tick and hash), and it goes on from there.
run --resume="$d/w.sav"
r=$(await "^HOT_RESUME (ok|fresh)") || fail "no resume line"
[ "$(field "$r" tick)" = "$t1" ] && [ "$(field "$r" hash)" = "$h1" ] || fail "resumed $r, saved tick=$t1 hash=$h1"
sleep 0.5
s2=$(quit) || fail "no save on the second quit"
[ "$(field "$s2" tick)" -gt "$t1" ] || fail "the resumed world did not go on ($s2)"
cp "$d/w.sav" "$d/good.sav"

# 3. A save from another build (its state version) or of another field: a fresh world, and the line says why.
printf '\x00\x00\x00\x00' | dd of="$d/w.sav" bs=1 seek=8 count=4 conv=notrunc 2>/dev/null
run --resume="$d/w.sav"
await "^HOT_RESUME fresh: .*state version" >/dev/null || fail "an old state version was not refused with its reason"
quit >/dev/null
cp "$d/good.sav" "$d/w.sav"
run --resume="$d/w.sav" --field=1
await "^HOT_RESUME fresh: .*field 0" >/dev/null || fail "a save of another field was not refused with its reason"
quit >/dev/null

echo "RESUME_TEST ok saved_tick=$t1 hash=$h1 resumed_to_tick=$(field "$s2" tick)"
