#!/usr/bin/env bash
# Gear layers for heroes (gear_layers.py, README "Gear layers"): every race x class of looks_classes.txt as her body
# alone, each armour set's layer (0 the kit's own outfit, then gear_sets.py NAMES) and each weapon layer (gear_sets.py
# ARMS), the same poses and frames; then gear_post.py fits them to the game's strips.
#   tools/char3d/gear_build.sh render <bodies dir> <KayKit gltf dir> <raw root> [race ...]   (a folder with meta.json is kept)
#   tools/char3d/gear_build.sh import <raw root> <realm/client/art>
# env: PY (a python with bpy), THREADS (2), JOBS (2), SAMPLES (8), ONLY_CLASS (one class kit), EMOTES=1 (the emotes too)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
py=${PY:-python3}
mode=$1; shift
if [ "$mode" = import ]; then
  python3 -I "$here/gear_post.py" "$1" "$2"
  exit
fi
bodies=$1 packs=$2 root=$3; shift 3
races=${*:-human elf dwarf orc halfling}
EMOTE_ACTS=${EMOTE_ACTS:-Emote_wave=Idle:8,Emote_bow=Idle:8,Emote_cheer=Cheer:8,Emote_dance=Jump_Full_Short:8,Emote_laugh=Idle:8,Emote_kneel=Sit_Floor_Down:6,Emote_salute=Idle:6,Emote_weep=Idle:8}
common="RES=576 ORTHO=4.59 YAW=-70 ELEV=20 SAMPLES=${SAMPLES:-8} THREADS=${THREADS:-2} PARTS=body"
mkdir -p "$root"
run() { # <dir> <env...> -- <race> <pack> <kit> <acts>
  local d=$1; shift
  local envs=()
  while [ "$1" != "--" ]; do envs+=("$1"); shift; done
  shift
  [ -f "$d/meta.json" ] && return 0
  if env $common "${envs[@]}" RACE=$1 "$py" -I "$here/build_hero.py" -- "$bodies/$1.glb" "$packs/$2.glb" "$d" "$3" "$4" > "$d.log" 2>&1; then echo "ok $d"; else echo "FAILED $d (see $d.log)"; rm -f "$d/meta.json"; fi
}
wait_slot() { while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-2}" ]; do wait -n || true; done; }
for r in $races; do
  while read -r kit pack acts; do
    [ -n "$kit" ] || continue
    [ -z "${ONLY_CLASS:-}" ] || [ "$ONLY_CLASS" = "$kit" ] || continue
    [ "${EMOTES:-0}" = 1 ] && acts="$acts,$EMOTE_ACTS"
    arms=$(python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import gear_sets as g; print(" ".join(g.ARMS[sys.argv[2]][1:]))' "$here" "$kit")
    wait_slot; run "$root/gbase_${r}_$kit" LAYER=base -- "$r" "$pack" "$kit" "$acts" &
    wait_slot; run "$root/gset_${r}_${kit}_0" LAYER=set -- "$r" "$pack" "$kit" "$acts" &
    k=1
    for s in cloth leather mail plate; do
      wait_slot; run "$root/gset_${r}_${kit}_$k" LAYER=set SET=$s -- "$r" "$pack" "$kit" "$acts" &
      k=$((k + 1))
    done
    wait_slot; run "$root/gwpn_${r}_${kit}_0" LAYER=weapon -- "$r" "$pack" "$kit" "$acts" &
    j=1
    for w in $arms; do
      wait_slot; run "$root/gwpn_${r}_${kit}_$j" LAYER=weapon WEAPON=$w -- "$r" "$pack" "$kit" "$acts" &
      j=$((j + 1))
    done
  done < "$here/looks_classes.txt"
done
wait
