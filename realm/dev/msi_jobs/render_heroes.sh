#!/bin/bash
# An example MSI job: renders the hero sprites of tools/char3d/classes.txt (every class) for the races given.
#   msi-job.txt:  realm/dev/msi_jobs/render_heroes.sh human elf dwarf        (default: human)
# Bodies come from the station-results branch, the weapons and poses from the KayKit Adventurers pack (CC0), cloned once
# into ~/.cache/hh-assets. Needs Blender (or bpy) and python3 with numpy and Pillow. Cycles renders on the CPU; HH_JOBS
# heroes at once (default: a quarter of the cores). The finished strips, sheets and logs go to $HH_JOB_OUT.
set -euo pipefail
root=$(cd "$(dirname "$0")/../../.." && pwd)
here=$root/realm/dev/msi_jobs
out=${HH_JOB_OUT:?HH_JOB_OUT is not set}
jobs=${HH_JOBS:-$(($(nproc) / 4))}
[ "$jobs" -ge 1 ] || jobs=1
races=("${@:-human}")
[[ " ${races[*]} " =~ ^(\ (human|elf|dwarf|orc))+\ $ ]] || { echo "HEROES failed: races are human elf dwarf orc"; exit 2; }
"$here/blender_run.sh" --which
python3 -c 'import numpy, PIL' || { echo "HEROES failed: python3 needs numpy and Pillow (sudo apt-get install python3-numpy python3-pil)"; exit 3; }

pack=${HH_KAYKIT:-$HOME/.cache/hh-assets/kaykit-character-pack-adventures-1.0}
if [ ! -d "$pack" ]; then
	mkdir -p "$(dirname "$pack")"
	git clone -q --depth 1 https://github.com/KayKit-Game-Assets/kaykit-character-pack-adventures-1.0 "$pack"
fi
grep -qi CC0 "$pack/LICENSE.txt" || { echo "HEROES failed: the KayKit pack's licence is not CC0"; exit 3; }
anims=$(find "$pack" -type d -path '*Characters/gltf' | head -1)
[ -n "$anims" ] || { echo "HEROES failed: no Characters/gltf in the pack"; exit 3; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git -C "$root" fetch -q --depth 1 origin station-results
for race in "${races[@]}"; do
	glb=$(git -C "$root" ls-tree -r --name-only FETCH_HEAD | grep -E "^work/[^/]+/art/[a-z]+-$race\.glb$" | tail -1 || true)
	[ -n "$glb" ] || { echo "HEROES failed: no body for $race on station-results"; exit 3; }
	git -C "$root" show "FETCH_HEAD:$glb" >"$work/$race.glb"
done

one() { # race kit pack actions
	local race=$1 kit=$2 pack_name=$3 acts=$4 raw="$work/raw_$1_$2"
	if RACE=$race RES=576 ORTHO=4.59 YAW=-70 ELEV=20 SAMPLES=24 "$here/blender_run.sh" "$root/tools/char3d/build_hero.py" \
		"$work/$race.glb" "$anims/$pack_name.glb" "$raw" "$kit" "$acts" >"$out/log_${race}_$kit.txt" 2>&1 &&
		FLIP=1 python3 "$root/tools/char3d/post.py" "$raw" "$out/${race}_$kit" "hero_${race}_$kit" >>"$out/log_${race}_$kit.txt" 2>&1; then
		echo "ok $race $kit"
	else
		echo "FAILED $race $kit"
		tail -5 "$out/log_${race}_$kit.txt"
		return 1
	fi
}
export -f one
export work out here root anims
list=$work/list
for race in "${races[@]}"; do
	while read -r kit pack_name acts; do
		[ -n "$kit" ] && echo "$race $kit $pack_name $acts"
	done <"$root/tools/char3d/classes.txt"
done >"$list"
start=$SECONDS
rc=0
xargs -P "$jobs" -L 1 bash -c 'one "$@"' one <"$list" || rc=1
echo "HEROES $([ $rc = 0 ] && echo ok || echo failed) heroes=$(wc -l <"$list") at_once=$jobs seconds=$((SECONDS - start))"
exit $rc
