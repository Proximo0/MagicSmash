#!/bin/bash
# realm client check: builds the native module (realm/godot) into realm/client/bin, builds the server, starts
# a server with 300 bots and 8 000 monsters and a lossy relay in front of it (5% loss, 80 ms delay, 20 ms
# jitter, each way), then runs realm/client/tests/follow_test.gd twice at once, straight to the server and
# through the relay: 400 ticks each, every hash check must pass. Before that it runs the field client's
# pieces with no server (tests/field_test.gd), the soundtrack (tests/music_test.gd) and the shell (title, login, hero builder, town, bank, smith,
# merchants, jeweller, trainer, sheet, bag, settings, a field gate and back, tests/shell_test.gd) against a
# real realm-gateway; after it, when a display or xvfb-run is there, the real client as the bot for a second at
# zoom 1, 2 and 4 (screenshots in SHOTS_DIR, default a temp dir; the shell's screens in SHELL_SHOTS_DIR), whose log
# must hold no shader, script or GL error (a texture the graphics driver refused).
# Quiet: failures, then one summary line.
# Ports: SERVER_PORT (7791) and RELAY_PORT (7792). GODOT picks the Godot binary (default godot).
#
# TLS PATH, NOT YET RUN ON ANY MACHINE (written where Godot was not installed): the first station run proves it.
# It counts as proven only when ALL of these hold in one run:
#   1. "$work/gateway.log" has "realm-gateway: TLS with the dev certificate" and the LISTEN line ends "tls=on"
#      (this script fails with "the gateway is not on TLS" otherwise).
#   2. SHELL_TEST ok, in particular its checks "a ticket hands her to the field client", "the field client joined
#      with the ticket and ran 40 ticks" and "walking out of the gate ends the outing": the login can only pass over
#      TLS (a TLS gateway answers plain text with REFUSED), the join only with the ticket key's HELLO proof and an
#      authenticated WELCOME, and the walk out only with sealed INPUTs (StreamPeerTLS, TLSOptions.client with the
#      --dev-cert file, RealmLink.connect_with_ticket with the 16-byte key).
#   3. No "secure connection ... refused", "certificate is not for" or "cannot read the dev certificate" in the
#      output (GwLink.last_error, shown as the login screen's error).
# If 2 fails with "the gateway's certificate is not for 127.0.0.1", Godot's mbedtls did not match the dev
# certificate's IP name: run the shell with --gateway=localhost:PORT and report it.
set -u
command -v sccache >/dev/null 2>&1 && export RUSTC_WRAPPER=sccache
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
SERVER_PORT="${SERVER_PORT:-7791}"
RELAY_PORT="${RELAY_PORT:-7792}"
if [ -n "${CARGO_BUILD_JOBS:-}" ]; then jobs="$CARGO_BUILD_JOBS"; elif [ -n "${CI:-}" ]; then jobs=$(nproc 2>/dev/null || echo 2); else jobs=2; fi
work=$(mktemp -d)
pids=()
cleanup() {
	for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
	rm -rf "$work"
}
trap cleanup EXIT

fail() {
	echo "REALM_CLIENT failed: $1"
	exit 1
}

# The native module, with no warnings, copied where realm/client/realm.gdextension looks for it.
if ! (cd godot && cargo build --release -j"$jobs") >"$work/build.log" 2>&1; then
	grep -A6 -E "^(error|warning)" "$work/build.log" | head -20
	fail "cargo build (realm/godot)"
fi
if grep -q "^warning" "$work/build.log"; then
	grep -A4 "^warning" "$work/build.log" | head -20
	fail "build warnings (realm/godot)"
fi
if ! (cd godot && cargo test --release -j"$jobs" -q) >"$work/test.log" 2>&1; then
	grep -E "panicked|FAILED|error(\[|:)" "$work/test.log" | head -20
	fail "cargo test (realm/godot)"
fi
cp godot/target/release/librealm_godot.so client/bin/ || fail "copy the module"
# The look rules (godot/show) on their own, and the dev-only hot swap (feature hot-reload: builds realm-show as its
# own library and swaps it in, docs/hot_reload.md). After the copy above: a feature build must never be the module
# that is installed or shipped.
if ! (cd godot && cargo test --release -j"$jobs" -q -p realm-show && cargo test --release -j"$jobs" -q --features hot-reload show::) >"$work/hot.log" 2>&1; then
	grep -E "panicked|FAILED|error(\[|:)" "$work/hot.log" | head -20
	fail "cargo test (realm/godot show, hot-reload)"
fi
if ! cargo build --release -j"$jobs" >"$work/build.log" 2>&1; then
	grep -A6 -E "^(error|warning)" "$work/build.log" | head -20
	fail "cargo build (realm)"
fi

# Import the client project (the pictures, and the extension list Godot loads the module from). On a fresh
# clone the first import does its work and then Godot aborts while quitting; the second one is clean.
# 360 s: a busy station (ubuntu at 3 lanes with the playtest server, 25 Nov 19:53) ran past 120 s on a fresh import.
import() { (timeout 360 "$GODOT" --headless --path client --import >"$work/import.log" 2>&1) 2>/dev/null; }
import || true
if ! import || [ ! -f client/.godot/extension_list.cfg ]; then
	grep -E "ERROR" "$work/import.log" | head -10
	fail "godot --import"
fi

# The art gallery: every picture in client/art at game size over each field'"'"'s ground colour, with a 56 px ruler,
# in the shots folder (art_gallery.png, its row names in art_gallery.txt).
gallery_dir="${SHOTS_DIR:-$work/shots}"
mkdir -p "$gallery_dir"
gallery=$(timeout 120 "$GODOT" --headless --path client -s res://tests/art_gallery.gd -- --out="$gallery_dir/art_gallery.png" 2>&1 | grep -m1 "^ART_GALLERY")
if [[ "$gallery" != "ART_GALLERY ok"* ]]; then
	echo "${gallery:-ART_GALLERY printed nothing}"
	fail "art gallery"
fi

# A script error ends the part of the test it is in without a failed check, so the log is read for one too (the
# sound part had stopped at its first line since it was written, unseen, until 12 Dec 2026).
field_log=$(timeout 120 "$GODOT" --headless --path client -s res://tests/field_test.gd 2>&1)
field=$(echo "$field_log" | grep -m1 "^FIELD_TEST")
if [[ "$field" != "FIELD_TEST ok"* ]] || echo "$field_log" | grep -q "SCRIPT ERROR"; then
	echo "${field:-FIELD_TEST printed nothing}"
	echo "$field_log" | grep -m3 -A2 "SCRIPT ERROR"
	fail "field test"
fi

# The soundtrack in the real tree, no server: every track in turn, the crossfades, the death sting, the music
# volume at 0 and --mute's silence (tests/music_test.gd).
music=$(timeout 120 "$GODOT" --headless --path client -s res://tests/music_test.gd 2>&1 | grep -m1 "^MUSIC_TEST")
if [[ "$music" != "MUSIC_TEST ok"* ]]; then
	echo "${music:-MUSIC_TEST printed nothing}"
	fail "music test"
fi

# Where the game connects with no --gateway: server.cfg beside the game, else the build's default (tests/server_cfg_test.gd).
server_cfg=$(timeout 60 "$GODOT" --headless --path client -s res://tests/server_cfg_test.gd 2>&1 | grep -m1 "^SERVER_CFG_TEST")
if [[ "$server_cfg" != "SERVER_CFG_TEST ok"* ]]; then
	echo "${server_cfg:-SERVER_CFG_TEST printed nothing}"
	fail "server.cfg test"
fi

# The shell against a real gateway (dev login and a starter kit for a new hero): every screen once, with a
# screenshot of each when there is somewhere to draw. Over TLS: the gateway makes a dev certificate beside its
# store and the (debug) client trusts exactly that file (docs/realm/wire.md, "Transport security"); bound to
# 127.0.0.1, the name the client checks against the certificate.
# With an invite file (the friends server's login): the shell test signs a friend in with a password and a code,
# and the dev login it then uses is still served to this PC.
echo "FRIENDS-TEST-1" >"$work/invites.txt"
./target/release/realm-gateway --db="$work/shell.db" --dev-cert --dev-login --dev-grant --invite-file="$work/invites.txt" --bind=127.0.0.1 --port=0 --field-port=0 --fields=0 --monsters=300 >"$work/gateway.log" 2>&1 &
pids+=($!)
for _ in $(seq 1 50); do grep -q LISTEN "$work/gateway.log" && break; sleep 0.2; done
gw_addr=$(grep -m1 -o "tcp=[^ ]*" "$work/gateway.log" | cut -d= -f2)
[ -n "$gw_addr" ] || { echo "gateway.log:"; tail -20 "$work/gateway.log" | cut -c1-300; fail "the gateway did not start"; }
grep -q "tls=on" "$work/gateway.log" || fail "the gateway is not on TLS"
shell_runner=()
if [ -z "${DISPLAY:-}" ] && command -v xvfb-run >/dev/null 2>&1; then shell_runner=(xvfb-run -a -s "-screen 0 1440x810x24"); fi
shell_shots="${SHELL_SHOTS_DIR:-$work/shell_shots}"
if [ -n "${DISPLAY:-}" ] || [ ${#shell_runner[@]} -gt 0 ]; then
	timeout 480 "${shell_runner[@]}" "$GODOT" --path client -s res://tests/shell_test.gd -- --gateway="$gw_addr" --dev-cert="$work/shell.db.dev-cert.pem" --invite=FRIENDS-TEST-1 --shots="$shell_shots" >"$work/shell.log" 2>&1; echo "exit=$?" >>"$work/shell.log"
else
	timeout 480 "$GODOT" --headless --path client -s res://tests/shell_test.gd -- --gateway="$gw_addr" --dev-cert="$work/shell.db.dev-cert.pem" --invite=FRIENDS-TEST-1 >"$work/shell.log" 2>&1; echo "exit=$?" >>"$work/shell.log"
fi
shell_line=$(grep -E "^SHELL_TEST|^  FAILED" "$work/shell.log" | tr '\n' ' ')
if [[ "$shell_line" != *"SHELL_TEST ok"* ]]; then
	echo "${shell_line:-SHELL_TEST printed nothing}"
	# Why: the exit code (124 is the 480 s timeout), Godot's errors, and the last lines it and the gateway printed.
	echo "shell test $(tail -1 "$work/shell.log") | $(grep -E "ERROR|error|refused|Segmentation|crash" "$work/shell.log" | grep -v ALSA | head -4 | cut -c1-200 | tr '\n' ';') | last: $(grep -v "^exit=" "$work/shell.log" | tail -3 | cut -c1-200 | tr '\n' ';') | gateway: $(tail -2 "$work/gateway.log" | cut -c1-200 | tr '\n' ';')"
	fail "shell test"
fi

# A brand-new player from the title to her first kill with ENTER and one click (tests/onboard_test.gd), against the
# same gateway: its ONBOARD line (clicks, screens, seconds) goes in the summary.
timeout 240 "${shell_runner[@]}" "$GODOT" --path client -s res://tests/onboard_test.gd -- --gateway="$gw_addr" --dev-cert="$work/shell.db.dev-cert.pem" >"$work/onboard.log" 2>&1
onboard_test=$(grep -E "^ONBOARD_TEST|^  FAILED" "$work/onboard.log" | tr '\n' ' ')
if [[ "$onboard_test" != *"ONBOARD_TEST ok"* ]]; then
	echo "${onboard_test:-ONBOARD_TEST printed nothing}$(grep -m1 '^ONBOARD ' "$work/onboard.log")"
	fail "onboarding test"
fi
onboard=$(grep -m1 "^ONBOARD " "$work/onboard.log" | cut -d' ' -f2-5 | tr ' ' ',')

./target/release/realm-server --port="$SERVER_PORT" --bots=300 --monsters=8000 --rally=0.3 --threads=2 --report=60 >"$work/server.log" 2>&1 &
pids+=($!)
./target/release/realm-loadtest --relay="$RELAY_PORT" --to=127.0.0.1:"$SERVER_PORT" --loss=0.05 --delay-ms=80 --jitter-ms=20 --seed=7 >"$work/relay_proc.log" 2>&1 &
pids+=($!)

run_test() {
	timeout 120 "$GODOT" --headless --path client -s res://tests/follow_test.gd -- --server=127.0.0.1:"$1" --ticks=400 --timeout=90 >"$work/$2.log" 2>&1
	echo $? >"$work/$2.rc"
}
run_test "$SERVER_PORT" direct &
direct=$!
run_test "$RELAY_PORT" relay &
relay=$!
wait "$direct" "$relay"

line() { grep -m1 "^FOLLOW_TEST" "$work/$1.log"; }
field() { line "$1" | grep -Eo "$2=[^ ]+" | head -1 | cut -d= -f2-; }
bad=0
for t in direct relay; do
	if [ "$(cat "$work/$t.rc")" != 0 ]; then
		echo "$t: $(line "$t" || true)"
		grep -E "ERROR|SCRIPT ERROR" "$work/$t.log" | head -5
		bad=1
	fi
done
if ! kill -0 "${pids[0]}" 2>/dev/null; then
	tail -3 "$work/server.log"
	fail "the server stopped"
fi
[ "$bad" = 0 ] || fail "follow test"

# The real client, drawing: the bot plays one second at each zoom, a screenshot each. Needs somewhere to draw.
shots="skipped (no display)"
runner=()
if [ -z "${DISPLAY:-}" ] && command -v xvfb-run >/dev/null 2>&1; then runner=(xvfb-run -a -s "-screen 0 1440x810x24"); fi
if [ -n "${DISPLAY:-}" ] || [ ${#runner[@]} -gt 0 ]; then
	shots_dir="${SHOTS_DIR:-$work/shots}"
	mkdir -p "$shots_dir"
	# --verbose: only then does the engine print what the graphics driver refuses ("GL ERROR").
	if ! timeout 120 "${runner[@]}" "$GODOT" --path client --rendering-driver opengl3 --verbose -- --server=127.0.0.1:"$SERVER_PORT" --shots="$shots_dir" --secs=1 --mute >"$work/shots.log" 2>&1; then
		grep -E "CLIENT_FRAMES|ERROR|SCRIPT ERROR" "$work/shots.log" | grep -v ALSA | head -6
		fail "scripted client"
	fi
	for z in 1 2 4; do [ -s "$shots_dir/zoom$z.png" ] || fail "no screenshot at zoom $z"; done
	# A texture the driver refuses still counts its figures and draws each one as a black box (the monster atlas of
	# Dec 2026, 5,506 x 16,789 px against Mesa's 16,384): the run passes on numbers alone, so the log has to be clean.
	if grep -q "GL ERROR" "$work/shots.log"; then
		grep -m3 "GL ERROR" "$work/shots.log" | cut -c1-300
		fail "the scripted client logged $(grep -c "GL ERROR" "$work/shots.log") GL errors"
	fi
	# A shader that does not compile still draws (with Godot's fallback: every figure the whole atlas) and still
	# counts its figures, so the run passes on numbers alone: the log has to be clean of shader and script errors.
	if grep -qE "SHADER ERROR|Shader compilation failed|SCRIPT ERROR" "$work/shots.log"; then
		grep -E -B4 "SHADER ERROR|SCRIPT ERROR" "$work/shots.log" | head -12
		fail "the scripted client logged a shader or script error"
	fi
	# The floor stains' texture on this renderer (tests/splat_bench.gd --check, read back): a stamp is kept, the next
	# adds to it, a fade turn takes a step off, a strip that comes into the square is wiped and nothing else is.
	splat=$(timeout 120 "${runner[@]}" "$GODOT" --path client --rendering-driver opengl3 -s res://tests/splat_bench.gd -- --check 2>&1 | grep -m1 "^SPLAT_CHECK")
	if [[ "$splat" != "SPLAT_CHECK ok"* ]]; then
		echo "${splat:-SPLAT_CHECK printed nothing}"
		fail "floor stains"
	fi
	# The heroes' looks on this renderer (tests/looks_check.gd, read back): every race and class as the hero shader
	# draws her, pixel for pixel what the bridge composes for the town and the lists.
	looks=$(timeout 240 "${runner[@]}" "$GODOT" --path client --rendering-driver opengl3 -s res://tests/looks_check.gd 2>&1 | grep -m1 "^LOOKS_CHECK")
	if [[ "$looks" != "LOOKS_CHECK ok"* ]]; then
		echo "${looks:-LOOKS_CHECK printed nothing}"
		fail "hero looks"
	fi
	shots="zoom 1/2/4 $(grep -m1 -Eo 'monsters_drawn=[0-9]+' "$work/shots.log") gl_errors=0 stains=ok looks=$(echo "$looks" | grep -Eo 'figures=[0-9]+' | cut -d= -f2)"
fi

# The relay reports every 10 s: its last line covers the whole test (to the server / to the clients).
d_hash=$(line direct | grep -Eo "passed=[0-9]+ failed=[0-9]+")
r_hash=$(line relay | grep -Eo "passed=[0-9]+ failed=[0-9]+")
echo "REALM_CLIENT ok $(echo "$gallery" | grep -Eo "sprites=[0-9]+" | sed 's/sprites/gallery_sprites/') $(echo "$field" | grep -Eo "checks=[0-9]+" | sed 's/checks/field_test_checks/') $(echo "$music" | grep -Eo "checks=[0-9]+" | sed 's/checks/music_test_checks/') $(echo "$shell_line" | grep -Eo "checks=[0-9]+" | sed 's/checks/shell_test_checks/') $(echo "$shell_line" | grep -Eo "shots=[0-9]+" | sed 's/shots/shell_shots/') onboard: $onboard shots: $shots | server 300x8000 direct: hashes $d_hash sim_ms=$(field direct sim_ms) in_kb_s=$(field direct in_kb_s) stall_ms_max=$(field direct stall_ms_max) | relay 5% loss 80+-20 ms: hashes $r_hash in_kb_s=$(field relay in_kb_s) stall_ms_max=$(field relay stall_ms_max) mispredicts=$(field relay mispredicts) lost=$(grep RELAY "$work/relay_proc.log" | tail -1 | grep -Eo "[0-9.]+%" | paste -sd/ -)"
