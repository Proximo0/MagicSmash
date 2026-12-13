#!/usr/bin/env bash
# Heroes by look (README "Looks"): every race x class of looks_classes.txt as a body without head or cloak, then the
# head and cloak tiles of each race, then the game's files.
#   tools/char3d/build_looks.sh bodies <bodies dir> <KayKit gltf dir> <raw root> [race ...]   (each race x class; a folder with meta.json is kept)
#   tools/char3d/build_looks.sh emotes <bodies dir> <KayKit gltf dir> <raw root> [race ...]   (each race x class's emotes, EMOTE_ACTS, into emote_<race>_<class>)
#   tools/char3d/build_looks.sh tiles  <bodies dir> <KayKit gltf dir> <raw root> [race ...]   (buckets, then heads and cloaks; a folder with meta.json is kept,
#                                           and when buckets.json grew only its new turns are rendered into it)
#   tools/char3d/build_looks.sh import <raw root> <realm/client/art>
# env: PY (a python with bpy), THREADS (render threads a job, 2), JOBS (jobs at once, 2), ONLY_CLASS (one class of the list)
# Needs python3 with pillow and numpy for the import. Bodies come from the station job `script=charbody race=<race>`;
# the halfling's is the human's reshaped (reshape_body.py).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
py=${PY:-python3}
mode=$1; shift
common="RES=576 ORTHO=4.59 YAW=-70 ELEV=20 SAMPLES=24 THREADS=${THREADS:-2}"
run() { # <log> <env...> -- <args...>: one build_hero.py job, kept only when it ends well
  local log=$1; shift
  local envs=()
  while [ "$1" != "--" ]; do envs+=("$1"); shift; done
  shift
  if env $common "${envs[@]}" "$py" -I "$here/build_hero.py" -- "$@" > "$log" 2>&1; then echo "ok ${envs[*]} $4"; else echo "FAILED ${envs[*]} $4 (see $log)"; rm -f "$3/meta.json"; fi
}
wait_slot() { while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-2}" ]; do wait -n || true; done; }
if [ "$mode" = import ]; then
  python3 -I "$here/looks_post.py" import "$1" "$1/buckets.json" "$2"
  exit
fi
bodies=$1 packs=$2 root=$3; shift 3
races=${*:-human elf dwarf orc halfling}
# The town's emotes (realm/client/town/town_emotes.gd, in its order) on clips of the pack; build_hero.py EMOTES bends them.
EMOTE_ACTS=${EMOTE_ACTS:-Emote_wave=Idle:8,Emote_bow=Idle:8,Emote_cheer=Cheer:8,Emote_dance=Jump_Full_Short:8,Emote_laugh=Idle:8,Emote_kneel=Sit_Floor_Down:6,Emote_salute=Idle:6,Emote_weep=Idle:8}
mkdir -p "$root"
if [ "$mode" = bodies ]; then
  for r in $races; do
    while read -r kit pack acts; do
      [ -n "$kit" ] || continue
      [ -z "${ONLY_CLASS:-}" ] || [ "$ONLY_CLASS" = "$kit" ] || continue
      raw="$root/body_${r}_$kit"
      [ -f "$raw/meta.json" ] && continue
      wait_slot
      run "$root/log_body_${r}_$kit.txt" PARTS=body RACE=$r -- "$bodies/$r.glb" "$packs/$pack.glb" "$raw" "$kit" "$acts" &
    done < "$here/looks_classes.txt"
  done
  wait
elif [ "$mode" = emotes ]; then
  for r in $races; do
    while read -r kit pack acts; do
      [ -n "$kit" ] || continue
      [ -z "${ONLY_CLASS:-}" ] || [ "$ONLY_CLASS" = "$kit" ] || continue
      raw="$root/emote_${r}_$kit"
      [ -f "$raw/meta.json" ] && continue
      wait_slot
      run "$root/log_emote_${r}_$kit.txt" PARTS=body RACE=$r -- "$bodies/$r.glb" "$packs/$pack.glb" "$raw" "$kit" "$EMOTE_ACTS" &
    done < "$here/looks_classes.txt"
  done
  wait
elif [ "$mode" = tiles ]; then
  python3 -I "$here/looks_post.py" buckets "$root" "$root/buckets.json"
  count() { python3 -I -c 'import json, sys; print(len(json.load(open(sys.argv[1]))[sys.argv[2]]))' "$root/buckets.json" "$1"; }
  done_to() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["buckets"])' "$1/meta.json" 2>/dev/null || echo 0; }
  heads=$(count head) backs=$(count back)
  for r in $races; do
    first=1
    while read -r kit pack acts; do
      [ -n "$kit" ] || continue
      raw="$root/heads_${r}_$kit"
      only=gear; [ $first = 1 ] && only=all
      first=0
      # A class with nothing on its head renders nothing and says so in its meta.json (the first class carries the
      # bare head, the hair and the faces). A folder that has every turn is kept; one from before the list grew
      # gets the new turns only.
      from=$(done_to "$raw")
      [ "$from" -ge "$heads" ] && continue
      wait_slot
      run "$root/log_heads_${r}_$kit.txt" PARTS=heads RACE=$r ONLY=$only BUCKETS="$root/buckets.json" BUCKET_FROM=$from -- "$bodies/$r.glb" "$packs/$pack.glb" "$raw" "$kit" "Idle:1" &
    done < "$here/looks_classes.txt"
    from=$(done_to "$root/cloaks_$r")
    [ "$from" -ge "$backs" ] && continue
    wait_slot
    run "$root/log_cloaks_$r.txt" PARTS=cloaks RACE=$r BUCKETS="$root/buckets.json" BUCKET_FROM=$from -- "$bodies/$r.glb" "$packs/Rogue.glb" "$root/cloaks_$r" novice "Idle:1" &
  done
  wait
fi
