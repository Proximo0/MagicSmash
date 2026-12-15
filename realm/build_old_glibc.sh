#!/bin/bash
# The Linux programs for an older glibc with no container:  realm/build_old_glibc.sh [FLOOR=2.31] [OUT_DIR]
# CI's `linux` job builds inside the Steam Linux Runtime 3 ("sniper") SDK image (glibc 2.31), pulled from Valve's
# registry. This is the way that needs neither: cargo-zigbuild (MIT) links with zig (MIT), which carries the symbol
# versions of every glibc and links against the one asked for (target x86_64-unknown-linux-gnu.FLOOR), so a program
# built on Ubuntu 24.04 (glibc 2.39) starts on Debian 11, Ubuntu 22.04 and in the sniper runtime. CI's `linux-zig`
# job runs it when `linux` fails (.github/workflows/realm.yml); on a PC it is the way to make a build to hand out.
# It builds the three workspaces (realm, realm/godot, realm/store), copies the native module and every program into
# OUT_DIR (default ../build/realm-linux-glibcFLOOR) and holds each file to FLOOR with realm/glibc_check.sh.
# Needs cargo, and cargo-zigbuild and zig on PATH: `pip install -r realm/zigbuild.requirements.txt` brings both, at
# the versions CI pins. The target folders are target/x86_64-unknown-linux-gnu/, beside the plain build's.
# REALM_TRIPLE=aarch64-unknown-linux-gnu builds for ARM64 instead (the friends server on an Oracle Cloud Ampere VM,
# CI's `linux-arm64`; on an x86 PC it cross-builds, `rustup target add aarch64-unknown-linux-gnu` first), and
# REALM_SERVER_ONLY=1 skips the native module (realm/godot): the server programs only.
# Quiet: failures, then one summary line.
set -u
cd "$(dirname "$0")"
floor="${1:-2.31}"
out="${2:-../build/realm-linux-glibc$floor}"
triple="${REALM_TRIPLE:-x86_64-unknown-linux-gnu}"
[[ "$triple" =~ ^(x86_64|aarch64)-unknown-linux-gnu$ ]] || { echo "REALM_OLD_GLIBC failed: REALM_TRIPLE must be x86_64- or aarch64-unknown-linux-gnu"; exit 1; }
workspaces=(. godot store)
[ "${REALM_SERVER_ONLY:-0}" = 1 ] && workspaces=(. store)
if [ -n "${CARGO_BUILD_JOBS:-}" ]; then jobs="$CARGO_BUILD_JOBS"; elif [ -n "${CI:-}" ]; then jobs=$(nproc 2>/dev/null || echo 2); else jobs=2; fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail() {
	echo "REALM_OLD_GLIBC failed: $1"
	exit 1
}

command -v cargo-zigbuild >/dev/null 2>&1 || fail "cargo-zigbuild is not on PATH (pip install -r realm/zigbuild.requirements.txt)"
zig_v=$(zig version 2>/dev/null || python3 -m ziglang version 2>/dev/null) || fail "zig is not on PATH (pip install -r realm/zigbuild.requirements.txt)"

for ws in "${workspaces[@]}"; do
	if ! (cd "$ws" && cargo zigbuild --release -j"$jobs" --target "$triple.$floor") >"$work/build.log" 2>&1; then
		grep -A6 -E "^(error|warning)" "$work/build.log" | head -20
		fail "cargo zigbuild (realm/$ws)"
	fi
	if grep -q "^warning" "$work/build.log"; then
		grep -A4 "^warning" "$work/build.log" | head -20
		fail "build warnings (realm/$ws)"
	fi
done

mkdir -p "$out" || fail "cannot make $out"
files=()
for f in "target/$triple/release"/realm-* "store/target/$triple/release"/realm-*; do
	# The programs only: no .d files, no folders.
	[ -f "$f" ] && [ -x "$f" ] && [[ "$(basename "$f")" != *.* ]] || continue
	cp "$f" "$out/" || fail "copy $f"
	files+=("$out/$(basename "$f")")
done
if [ "${REALM_SERVER_ONLY:-0}" != 1 ]; then
	cp "godot/target/$triple/release/librealm_godot.so" "$out/" || fail "copy the module"
	files+=("$out/librealm_godot.so")
fi
[ "${#files[@]}" -ge 5 ] || fail "only ${#files[@]} files built"

check=$(./glibc_check.sh "$floor" "${files[@]}")
if [ $? != 0 ]; then
	echo "$check"
	fail "a file asks for a glibc newer than $floor"
fi
echo "REALM_OLD_GLIBC ok triple=$triple floor=$floor files=${#files[@]} newest_asked=$(echo "$check" | grep -Eo 'newest=[^ ]+' | cut -d= -f2) zig=$zig_v out=$out"
