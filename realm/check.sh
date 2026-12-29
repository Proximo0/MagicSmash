#!/bin/bash
# realm check: the tests, then a 10 second (200 tick) --bench smoke with the in-process protocol B follower on
# THE FOOL'S ROAD, a 100 tick one on THE TOWER (walls, spitters, zones), and the dev world save (dev/resume_test.sh).
# Quiet: failures only, then one summary line.
set -u
cd "$(dirname "$0")"
. ./dev/fast_env.sh
log=$(mktemp)
# Open files: gateway/tests/world.rs puts 1000 heroes in a field at once (two sockets each and more); the usual
# soft limit of 1024 fails it with "Too many open files". Raise it as far as the hard limit allows, up to 16384.
hard=$(ulimit -Hn); [ "$hard" = unlimited ] && hard=16384
[ "$(ulimit -Sn)" != unlimited ] && [ "$(ulimit -Sn)" -lt 16384 ] && ulimit -Sn $(( hard < 16384 ? hard : 16384 )) 2>/dev/null
trap 'rm -f "$log"' EXIT

# Jobs: CARGO_BUILD_JOBS if set, else every core on CI, else 2 (local and station PCs stay responsive).
if [ -n "${CARGO_BUILD_JOBS:-}" ]; then jobs="$CARGO_BUILD_JOBS"
elif [ -n "${CI:-}" ]; then jobs=$(nproc 2>/dev/null || echo 2)
else jobs=2; fi
# GATES=0 skips the slow determinism gates (core/tests/gates.rs); the Windows job does that and a nightly runs them there.
skip=()
if [ "${GATES:-1}" = 0 ]; then
	skip=(-- --skip hash_equal_on_1_to_4_threads --skip a_run_of_the_bot_gates --skip a_lone_novice_kiting_bot --skip a_party_holds_the_middle_ring)
fi

# One compile: the tests build the release libraries and binaries; the build after them only fills in binaries
# no test target needed (a no-op otherwise) and its warnings are checked with the tests' own.
# cargo-nextest (Apache-2.0 OR MIT), when installed, runs the tests of all files at once instead of one file after
# another (674 tests: 607 s against 1065 s on a busy 4-core box). HH_NEXTEST=0 keeps cargo test.
test=(hh_cargo test --release -j"$jobs" -q)
if [ "${HH_NEXTEST:-1}" = 1 ] && cargo nextest --version >/dev/null 2>&1; then
	test=(hh_cargo nextest run --release --build-jobs "$jobs")
fi
if ! "${test[@]}" "${skip[@]}" >"$log" 2>&1; then
	# Each failing test's whole report (its panic, both sides of an assertion and what it printed), up to 60 lines a
	# test: `grep -A2` kept only "left:" of an assertion's values (27 Dec 2026), and a rare failure must carry its own
	# diagnosis. The first awk reads nextest's report, the second cargo test's. Then compile errors, if any.
	awk '/^ *(FAIL|TIMEOUT|SIG[A-Z]*) \[/ {on=1; n=0} /^ *(PASS|SLOW|SKIP|LEAK|START) \[|^ *Summary \[|^-{12}/ {on=0} on && n < 60 {print; n++}' "$log" | cut -c1-600 | head -200
	awk '/^---- .* stdout ----$/ {on=1; n=0} /^failures:$/ {on=0} on && n < 60 {print; n++}' "$log" | cut -c1-600 | head -200
	grep -A2 -E "error(\[|:)" "$log" | cut -c1-600 | head -40
	grep -E "FAILED" "$log" | head -20
	echo "REALM failed: cargo test"
	exit 1
fi
build_log=$(mktemp)
if ! hh_cargo build --release -j"$jobs" >"$build_log" 2>&1; then
	grep -A6 -E "^(error|warning)" "$build_log" | head -20
	rm -f "$build_log"
	echo "REALM failed: cargo build"
	exit 1
fi
cat "$build_log" >>"$log"
rm -f "$build_log"
tests=$(grep -Eo "[0-9]+ passed" "$log" | awk '{s += $1} END {print s + 0}')
if grep -q "^warning" "$log"; then
	grep -A4 "^warning" "$log" | head -20
	echo "REALM failed: warnings"
	exit 1
fi

if ! ./target/release/realm-server --bench --bots=300 --monsters=8000 --rally=0.3 --threads=2 --ticks=200 --warmup=40 --report=100 --follow >"$log" 2>&1; then
	tail -5 "$log"
	echo "REALM failed: bench"
	exit 1
fi
row=$(grep -E "^ +[0-9]+x[0-9]+ " "$log" | tail -1)
hash=$(echo "$row" | awk -F'|' '{print $NF}' | xargs)
if [[ "$hash" != ok* ]]; then
	echo "$row"
	echo "REALM failed: follower hash ($hash)"
	exit 1
fi
tick=$(echo "$row" | awk -F'|' '{print $2}' | xargs)

if ! ./target/release/realm-server --bench --field=4 --bots=300 --monsters=8000 --rally=0.3 --threads=2 --ticks=100 --warmup=40 --report=100 --follow >"$log" 2>&1; then
	tail -5 "$log"
	echo "REALM failed: tower bench"
	exit 1
fi
row=$(grep -E "^ +[0-9]+x[0-9]+ " "$log" | tail -1)
thash=$(echo "$row" | awk -F'|' '{print $NF}' | xargs)
if [[ "$thash" != ok* ]]; then
	echo "$row"
	echo "REALM failed: tower follower hash ($thash)"
	exit 1
fi
ttick=$(echo "$row" | awk -F'|' '{print $2}' | xargs)

# The dev world save (realm-server --save / --resume, hot_loop.sh server): save, restart, the same world back.
if ! dev/resume_test.sh >"$log" 2>&1; then
	tail -8 "$log"
	echo "REALM failed: dev world save (dev/resume_test.sh)"
	exit 1
fi
echo "REALM ok tests=$tests bench 300x8000 tick_ms=$tick follower=$hash tower_tick_ms=$ttick tower_follower=$thash resume=ok"
