#!/bin/bash
# An exported Linux client drawn for real:  realm/smoke_client.sh CLIENT_DIR SERVER [SHOTS_DIR]
# CLIENT_DIR holds HordeAndHearth.x86_64 and librealm_godot.so as a player gets them; SERVER is a realm-server.
# Starts the server with 100 bots and 1 500 monsters, runs the client against it on OpenGL (under xvfb-run when
# there is no display: Mesa's software driver, whose texture limit is the 16,384 px the Steam Deck and every AMD
# and Intel driver have), three seconds at zoom 1, 2 and 4 with a screenshot each, with --verbose, because only then
# does the engine print what the graphics driver refuses. Fails unless the client's own CLIENT_FRAMES line says ok
# and the log has no "GL ERROR" (a refused texture: the monster atlas of Dec 2026 drew every monster as a black box
# and nothing else said so), no shader error and no script error.
# The screenshots and the client's log (client.log) are left in SHOTS_DIR (default: a new temp folder).
# Port: SMOKE_PORT (7795). Quiet: failures, then one summary line.
set -u
[ $# -ge 2 ] || { echo "usage: $0 CLIENT_DIR SERVER [SHOTS_DIR]"; exit 2; }
client_dir=$(cd "$1" && pwd) || { echo "REALM_SMOKE failed: no folder $1"; exit 1; }
server=$2
port="${SMOKE_PORT:-7795}"
work=$(mktemp -d)
# With no SHOTS_DIR the screenshots and the client's log go to a temp folder that is kept: the summary line names it.
shots="${3:-$(mktemp -d -t realm-smoke-XXXXXX)}"
pids=()
cleanup() {
	for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
	rm -rf "$work"
}
trap cleanup EXIT

fail() {
	echo "REALM_SMOKE failed: $1"
	exit 1
}

[ -x "$client_dir/HordeAndHearth.x86_64" ] || fail "no HordeAndHearth.x86_64 in $client_dir"
[ -x "$server" ] || fail "no server at $server"
mkdir -p "$shots" || fail "cannot make $shots"
shots=$(cd "$shots" && pwd)
runner=()
if [ -z "${DISPLAY:-}" ]; then
	command -v xvfb-run >/dev/null 2>&1 || fail "no display and no xvfb-run"
	runner=(xvfb-run -a -s "-screen 0 1440x810x24")
fi

"$server" --port="$port" --bots=100 --monsters=1500 --rally=0.3 --threads=2 --report=60 >"$work/server.log" 2>&1 &
pids+=($!)
sleep 1
kill -0 "${pids[0]}" 2>/dev/null || { tail -3 "$work/server.log"; fail "the server did not start"; }

log="$shots/client.log"
code=0
(cd "$client_dir" && timeout 180 "${runner[@]}" ./HordeAndHearth.x86_64 --rendering-driver opengl3 --verbose -- --server=127.0.0.1:"$port" --shots="$shots" --secs=3 --mute) >"$log" 2>&1 || code=$?
frames=$(grep -m1 "^CLIENT_FRAMES" "$log")
gl=$(grep -c "GL ERROR" "$log")
if [ "$gl" != 0 ]; then
	grep -m3 "GL ERROR" "$log" | cut -c1-300
	fail "the graphics driver refused something: $gl GL ERROR lines (log: $log)"
fi
if grep -qE "SHADER ERROR|Shader compilation failed|SCRIPT ERROR" "$log"; then
	grep -m3 -E "SHADER ERROR|Shader compilation failed|SCRIPT ERROR" "$log" | cut -c1-300
	fail "a shader or script error (log: $log)"
fi
grep -q "^Initialize godot-rust" "$log" || fail "the native module did not load (log: $log)"
if [ "$code" != 0 ] || [[ "$frames" != "CLIENT_FRAMES ok"* ]]; then
	echo "${frames:-no CLIENT_FRAMES line}"
	fail "the client exited $code (124 is the 180 s limit; log: $log)"
fi
for z in 1 2 4; do [ -s "$shots/zoom$z.png" ] || fail "no screenshot at zoom $z"; done
echo "REALM_SMOKE ok gl_errors=0 $(echo "$frames" | cut -d' ' -f3-) shots=$shots"
