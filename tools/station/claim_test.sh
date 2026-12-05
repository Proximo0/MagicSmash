#!/usr/bin/env bash
# Test of the station's claim: one watching station per clone. (4 Dec 2026: the Linux PC ran two loops in one clone; each
# checked out the newest main under the other's running jobs, and a boss seed parsed files the import had not seen.)
# A bare repository stands in for GitHub, one clone is the station, its job is the `world` stub, and a `sleep` stands in
# for another live station. Prints CLAIM ok when everything held. About 30 s: CI's `tools` row runs it.
set -uo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
T=$(mktemp -d); trap 'kill "${live:-0}" 2>/dev/null; rm -rf "$T"' EXIT
export STATION_QUEUE_STUB=1 TMPDIR="$T" GIT_TERMINAL_PROMPT=0 STATION_NAME=pc STATION_POLL=1 STATION_PUBLISH_SLEEP=0
fails=0
check() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; sed 's/^/         | /' "$T/out"; fails=$((fails + 1)); fi; }
# watch SECS [ARGS...]: the station watches for at most SECS s (its pid in $T/pid, its output in $T/out, its exit code in $T/rc)
watch() {
  local secs=$1; shift
  ( cd "$T/pc" && timeout "$secs" bash -c 'echo $$ >"$1"; shift; exec bash tools/station/station.sh --watch "$@"' _ "$T/pid" "$@" \
    >"$T/out" 2>&1; echo $? >"$T/rc" )
}
holder() { head -1 "$claim" 2>/dev/null; }

git init -q --bare -b main "$T/origin.git"
mkdir -p "$T/seed/tools/station/jobs"
cp "$REPO"/tools/station/{queue_lib.sh,queue.sh,station.sh,roles.txt} "$T/seed/tools/station/"
cp "$REPO"/tools/station/jobs/*.sh "$T/seed/tools/station/jobs/"
( cd "$T/seed" && git init -q -b main && git remote add origin "$T/origin.git" && git add -A \
  && git -c user.name=t -c user.email=t@t commit -qm seed && git -c push.negotiate=false push -q origin HEAD:main )
git clone -q "$T/origin.git" "$T/pc"
claim="$(cd "$T/pc" && cd "$(git rev-parse --git-dir)" && pwd)/station_last.claim"
sleep 300 & live=$!

watch 8 --no-push world
check "a free clone: the station takes the claim and runs" '[ "$(holder)" = "$(cat "$T/pid")" ] && grep -q "^STATION PASS jobs=1" "$T/out"'

echo "$live" >"$claim"
watch 20 --no-push world
check "a claim a live station touched minutes ago: this one ends at once (exit 0), runs nothing, leaves the claim" \
  '[ "$(cat "$T/rc")" = 0 ] && grep -q "another station (pid $live) watches this clone" "$T/out" && ! grep -q "^STATION " "$T/out" && [ "$(holder)" = "$live" ]'

touch -d "10 minutes ago" "$claim"; rm -f "$T/pc/.git/station_last"
watch 8 --no-push world
check "the same claim untouched for 10 minutes: taken over" '[ "$(holder)" = "$(cat "$T/pid")" ] && grep -q "^STATION " "$T/out"'

bash -c 'exit 0' & dead=$!; wait "$dead"
echo "$dead" >"$claim"; rm -f "$T/pc/.git/station_last"
watch 8 --no-push world
check "a claim whose pid is gone (a reboot): taken" '[ "$(holder)" = "$(cat "$T/pid")" ] && grep -q "^STATION PASS jobs=1" "$T/out"'

# An exec restart keeps the pid: the claim is still this station's.
( cd "$T/pc" && timeout 8 bash -c 'echo $$ >"$1"; echo $$ >"$2"; exec bash tools/station/station.sh --watch --no-push world' _ "$T/pid" "$claim" \
  >"$T/out" 2>&1 )
check "a restart (exec, same pid) keeps its claim and runs" '[ "$(holder)" = "$(cat "$T/pid")" ] && ! grep -q "another station" "$T/out"'

# A pushing station's heartbeat keeps the claim fresh.
rm -f "$claim"
( cd "$T/pc" && STATION_HEARTBEAT_SECS=1 timeout 12 bash -c 'echo $$ >"$1"; exec bash tools/station/station.sh --watch world' _ "$T/pid" \
  >"$T/out" 2>&1 ) &
w=$!
for _ in $(seq 40); do [ -s "$claim" ] && [ "$(holder)" = "$(cat "$T/pid" 2>/dev/null)" ] && break; sleep 0.25; done
sleep 1; touch -d "10 minutes ago" "$claim"; sleep 4
check "the heartbeat touches its claim while the station runs" '[ -n "$(find "$claim" -maxdepth 0 -mmin -1)" ] && [ "$(holder)" = "$(cat "$T/pid")" ]'
wait "$w" 2>/dev/null

if [ $fails = 0 ]; then echo "CLAIM ok"; else echo "CLAIM FAILED $fails"; exit 1; fi
