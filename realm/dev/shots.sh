#!/usr/bin/env bash
# Screenshot checks (docs/hot_reload.md "Screenshot checks"): one picture per scene of a fixed list (water, frogs,
# fireflies, storm, fog, rain, snow, ash, dusk, monsters, the town: realm/client/tests/scene_shots.gd), a contact
# sheet of them all, and with --base the same scenes from another commit beside them with what changed.
#   realm/dev/shots.sh [--out=DIR] [--base=REF] [--only=NAME,NAME] [--no-build]
# It fails only when a shot is missing, blank or black, or the game crashed or logged a script, shader or GL error.
# A scene that changed a lot is listed, never failed. DIR (default /tmp/hh_shots) gets head/*.png, sheet.png,
# report.md and, with --base, base/*.png and compare.png. Env: GODOT, PORT (7840), CARGO_BUILD_JOBS.
# Needs: a display or xvfb-run, python3 with Pillow (MIT-CMU licence).
set -u
realm="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-godot}"
port="${PORT:-7840}"
jobs="${CARGO_BUILD_JOBS:-2}"
out=/tmp/hh_shots; base=; only=; build=1
for a in "$@"; do
	case "$a" in
		--out=*) out=${a#*=} ;; --base=*) base=${a#*=} ;; --only=*) only=${a#*=} ;; --no-build) build=0 ;;
		*) echo "unknown $a"; exit 2 ;;
	esac
done
command -v sccache >/dev/null 2>&1 && export RUSTC_WRAPPER=sccache
python3 -c "import PIL" 2>/dev/null || { echo "SHOTS failed: python3 has no Pillow (apt install python3-pil)"; exit 1; }
mkdir -p "$out" || exit 1
out=$(cd "$out" && pwd)
rm -rf "$out/head" "$out/base" "$out/sheet.png" "$out/compare.png" "$out/report.md"
work=$(mktemp -d)
tree=
gw_pid=
cleanup() {
	[ -n "$gw_pid" ] && kill "$gw_pid" 2>/dev/null
	[ -n "$tree" ] && git -C "$realm" worktree remove --force "$tree" >/dev/null 2>&1
	rm -rf "$work"
}
trap cleanup EXIT

# The module into client/bin, the server and the gateway, the project imported. $1 = a realm/ folder, $2 = its log.
prepare() {
	local dir="$1" log="$2" target="${CARGO_TARGET_DIR:-}"
	if [ "$build" = 1 ]; then
		(cd "$dir/godot" && cargo build --release -q -j"$jobs") >"$log" 2>&1 || return 1
		(cd "$dir" && cargo build --release -q -j"$jobs" --bin realm-server --bin realm-gateway) >>"$log" 2>&1 || return 1
		cp "${target:-$dir/godot/target}/release/librealm_godot.so" "$dir/client/bin/" || return 1
	fi
	# A fresh clone's first import does its work and then aborts while quitting: the second is clean.
	timeout 360 "$GODOT" --headless --path "$dir/client" --import >>"$log" 2>&1 || timeout 360 "$GODOT" --headless --path "$dir/client" --import >>"$log" 2>&1
}

# Films $1 (a realm/ folder) into $2. Its own user folder, so no saved setting changes a picture.
film() {
	local dir="$1" to="$2" runner=() code=0 bins
	bins="${CARGO_TARGET_DIR:-$dir/target}/release"
	mkdir -p "$to"
	rm -rf "$work/user" "$work/gw.db"*
	"$bins/realm-gateway" --db="$work/gw.db" --dev-cert --dev-login --dev-grant --bind=127.0.0.1 --port=0 --field-port=0 --fields=0 --monsters=0 >"$to/gateway.log" 2>&1 &
	gw_pid=$!
	for _ in $(seq 1 50); do grep -q LISTEN "$to/gateway.log" && break; sleep 0.2; done
	local addr
	addr=$(grep -m1 -o "tcp=[^ ]*" "$to/gateway.log" | cut -d= -f2)
	[ -n "$addr" ] || { tail -5 "$to/gateway.log"; return 1; }
	[ -z "${DISPLAY:-}" ] && runner=(xvfb-run -a -s "-screen 0 960x540x24")
	XDG_DATA_HOME="$work/user" timeout 300 "${runner[@]}" "$GODOT" --path "$dir/client" --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 30 --disable-vsync --verbose \
		-s res://tests/scene_shots.gd -- --out="$to" --server-bin="$bins/realm-server" --gateway="$addr" --dev-cert="$work/gw.db.dev-cert.pem" --port="$port" --only="$only" >"$to/godot.log" 2>&1 || code=$?
	kill "$gw_pid" 2>/dev/null; wait "$gw_pid" 2>/dev/null; gw_pid=
	if grep -qE "GL ERROR|SHADER ERROR|Shader compilation failed|SCRIPT ERROR" "$to/godot.log"; then
		grep -m5 -E -A2 "GL ERROR|SHADER ERROR|Shader compilation failed|SCRIPT ERROR" "$to/godot.log" | cut -c1-200
		return 1
	fi
	if [ "$code" != 0 ] || ! grep -q "^SCENE_SHOTS ok" "$to/godot.log"; then
		grep -E "^SCENE_SHOTS|^ERROR" "$to/godot.log" | head -5
		echo "the client exited $code (124 is the 300 s limit; log: $to/godot.log)"
		return 1
	fi
}

start=$(date +%s)
prepare "$realm" "$work/build.log" || { grep -E -A6 "^error" "$work/build.log" | head -20; tail -3 "$work/build.log"; echo "SHOTS failed: build"; exit 1; }
built=$(date +%s)
bad=0
film "$realm" "$out/head" || bad=1
filmed=$(date +%s)

compare=()
note=""
if [ -n "$base" ]; then
	repo=$(git -C "$realm" rev-parse --show-toplevel)
	tree="$work/base"
	# The base is filmed by today's scene list, so only the game differs.
	if git -C "$repo" worktree add -q --detach "$tree" "$base" 2>"$work/base.log" && [ -d "$tree/realm/client" ]; then
		cp "$realm/client/tests/scene_shots.gd" "$tree/realm/client/tests/"
		# The imported pictures too: importing them all from nothing takes over a minute, and Godot redoes the ones
		# whose source differs.
		if [ -d "$realm/client/.godot" ]; then
			cp -a --reflink=auto "$realm/client/.godot" "$tree/realm/client/.godot"
			(cd "$realm/client" && git ls-files -z --others --exclude-standard -- '*.import' | xargs -0 -r cp -a --parents -t "$tree/realm/client")
		fi
		base_build=$build
		if git -C "$realm" diff --quiet "$base" -- '*.rs' '*Cargo.toml' '*Cargo.lock'; then
			# No Rust changed: this build's programs are the base's too.
			mkdir -p "$tree/realm/target/release"
			bins="${CARGO_TARGET_DIR:-$realm/target}/release"
			cp "$bins/realm-server" "$bins/realm-gateway" "$tree/realm/target/release/" && cp "$realm/client/bin/librealm_godot.so" "$tree/realm/client/bin/"
			base_build=0
		elif [ -z "${CARGO_TARGET_DIR:-}" ]; then
			# A copy of this tree's target folders, so the crates from outside are not compiled again.
			for t in target godot/target; do
				[ -d "$realm/$t" ] && cp -a --reflink=auto "$realm/$t" "$tree/realm/$t"
			done
		fi
		if build=$base_build prepare "$tree/realm" "$work/base.log" && film "$tree/realm" "$out/base" >"$work/base.film" 2>&1; then
			compare=(--base="$out/base")
		else
			note="The base ($base) could not be filmed, so nothing was compared: $(grep -m1 -E "^error|SCENE_SHOTS|SCRIPT ERROR" "$work/base.film" "$work/base.log" 2>/dev/null | cut -c1-200)"
		fi
	else
		note="The base ($base) could not be checked out, so nothing was compared."
	fi
fi

python3 "$realm/dev/shots_report.py" --head="$out/head" --out="$out" --only="$only" --note="$note" "${compare[@]}" || bad=1
echo "SHOTS $([ $bad = 0 ] && echo ok || echo failed) build_s=$((built - start)) film_s=$((filmed - built)) total_s=$(($(date +%s) - start)) out=$out"
exit $bad
