#!/usr/bin/env bash
# CI's sims-horde row: tools/run_sims.sh sim_horde, and when it fails, a second look before it fails the row. The sims
# run again with the budget lifted (SIM_BUDGET_SCALE=100); a row still over its budget then needs main's commit
# (SIMS_BASE) measured on this same runner, and tools/sims_ab.py decides: its header says why (GitHub's runners differ
# about 1.5 times in speed) and the rule (main over the budget too, and this commit at most 10% dearer). Where main
# fits the budget, or there is no SIMS_BASE (all zeros: a new branch), the budget alone decides, as before.
# Usage: SIMS_BASE=<commit> [SIMS_AB_TOLERANCE=0.10] tools/sims_horde_ci.sh. Prints the sims' lines, then SIMS_AB lines.
set -uo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d "${RUNNER_TEMP:-/tmp}/sims_ab.XXXXXX")
BASE_DIR="$TMP/base"
cleanup() {
  if [ -d "$BASE_DIR" ]; then git worktree remove --force "$BASE_DIR" >/dev/null 2>&1 || true; fi
  rm -rf "${TMP:?}"
}
trap cleanup EXIT
tools/run_sims.sh sim_horde | tee "$TMP/first.log"
[ "${PIPESTATUS[0]}" -eq 0 ] && exit 0
tol="${SIMS_AB_TOLERANCE:-0.10}"
echo "SIMS_AB the first run failed: measuring again with the budget lifted"
SIM_BUDGET_SCALE=100 tools/run_sims.sh sim_horde >"$TMP/again.log" 2>&1
grep -E '^SIM ' "$TMP/again.log" | sed 's/^/again: /'
python3 tools/sims_ab.py --first "$TMP/first.log" --again "$TMP/again.log" --tolerance "$tol"
code=$?
[ "$code" -ne 3 ] && exit "$code"
base="${SIMS_BASE:-}"
if [[ -z "$base" || "$base" =~ ^0+$ ]]; then
  echo "SIMS_AB fails: no base commit to measure on this runner (SIMS_BASE)"
  exit 1
fi
if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
  git fetch -q --no-tags --depth=1 origin "$base" || { echo "SIMS_AB fails: cannot fetch the base commit $base"; exit 1; }
fi
git worktree add -q --detach "$BASE_DIR" "$base" || { echo "SIMS_AB fails: cannot check out the base commit $base"; exit 1; }
echo "SIMS_AB measuring the base commit $(git rev-parse --short "$base^{commit}") on this runner, budget lifted"
(cd "$BASE_DIR" && SIM_BUDGET_SCALE=100 tools/run_sims.sh sim_horde) >"$TMP/base.log" 2>&1
grep -E '^SIM ' "$TMP/base.log" | sed 's/^/base: /'
python3 tools/sims_ab.py --first "$TMP/first.log" --again "$TMP/again.log" --base "$TMP/base.log" --tolerance "$tol"
