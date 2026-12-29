#!/bin/bash
# Commits an MSI job's results to a branch of its own, for .github/workflows/msi-job.yml (artifacts cannot be downloaded
# from the cloud, so they come back through git):
#   realm/dev/msi_publish.sh RESULT_DIR msi-results/<job>
# RESULT_DIR holds status.txt, log.txt and out/ (realm/dev/msi_job.sh). Each run adds a commit holding only that run's
# files. The repository is public, so whatever is sent here is public too. A file over 50 MB, or past 300 MB in all, is
# left out and named in status.txt. Needs GH_TOKEN (contents: write); HH_REMOTE overrides the address (for a test).
set -euo pipefail
[ $# = 2 ] || { echo "usage: msi_publish.sh RESULT_DIR BRANCH" >&2; exit 2; }
src=$(cd "$1" && pwd)
branch=$2
[[ "$branch" == msi-results/?* ]] || { echo "MSI_RESULTS refused: branch $branch" >&2; exit 2; }
remote=${HH_REMOTE:-https://github.com/${GITHUB_REPOSITORY:-Proximo0/MagicSmash}.git}
max_file=$((50 * 1024 * 1024))
max_all=$((300 * 1024 * 1024))
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A repository of its own, so nothing the job did to the checkout (hooks, settings) reaches the push.
g() { git -C "$work/repo" -c core.hooksPath=/dev/null "$@"; }
git init -q "$work/repo"
# The token goes to git through the environment, never into a file or a command line.
if [ -n "${GH_TOKEN:-}" ]; then
	export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraheader
	GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 -w0)"
	export GIT_CONFIG_VALUE_0
fi
if g fetch -q --depth 1 "$remote" "refs/heads/$branch" 2>/dev/null; then
	g update-ref HEAD FETCH_HEAD
fi

total=0
count=0
left_out=()
mkdir -p "$work/repo"
for f in status.txt log.txt; do [ -f "$src/$f" ] && cp "$src/$f" "$work/repo/$f"; done
if [ -d "$src/out" ]; then
	while IFS= read -r -d '' f; do
		size=$(stat -c %s "$src/out/$f")
		if [ "$size" -gt "$max_file" ] || [ $((total + size)) -gt "$max_all" ]; then
			left_out+=("$f ($size bytes)")
			continue
		fi
		total=$((total + size))
		count=$((count + 1))
		mkdir -p "$work/repo/out/$(dirname "$f")"
		cp "$src/out/$f" "$work/repo/out/$f"
	done < <(cd "$src/out" && find . -type f -printf '%P\0' | sort -z)
fi
for f in "${left_out[@]}"; do echo "left out, too large: $f" >>"$work/repo/status.txt"; done

# The new commit's tree is this run's files only (the index starts empty).
g add -f -A
g -c user.name=msi-runner -c user.email=41898282+github-actions[bot]@users.noreply.github.com \
	commit -q --allow-empty -m "MSI job results: ${branch#msi-results/} (${GITHUB_SHA:-by hand})"
g push -q "$remote" "HEAD:refs/heads/$branch"
echo "MSI_RESULTS pushed branch=$branch files=$count bytes=$total left_out=${#left_out[@]}"
