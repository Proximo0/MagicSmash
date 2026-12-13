#!/usr/bin/env bash
# Render monsters of monsters.txt (name, KayKit pack, actions, env) to game-size strips, as the heroes are.
#   tools/char3d/build_monsters.sh <human body glb> <KayKit Characters/gltf dir> <out dir> <name> [name ...]
# then: python3 tools/char3d/import_sprites.py monsters <out dir>/strips realm/client/art
# An action "Walking_R=Running_A:8" renders the clip Running_A and writes it out as Walking_R (the importer takes any
# walking_* as the walk, any death_* as the death). env DISSOLVE=<action>: that strip dissolves (dissolve.py).
# Needs: python3 with `pip install bpy pillow numpy` (PY=<python> to name one).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
body=$1 packs=$2 out=$3; shift 3
only=" ${*} "
py=${PY:-python3}
mkdir -p "$out/strips"
while read -r name pack acts envs; do
  [ -n "$name" ] || continue
  [[ "$only" == *" $name "* ]] || continue
  raw="$out/raw_$name"
  env RACE=human RES=576 ORTHO=4.59 YAW=-70 ELEV=20 SAMPLES=24 $envs "$py" -I "$here/build_hero.py" -- "$body" "$packs/$pack.glb" "$raw" "$name" "$acts" > "$out/log_$name.txt" 2>&1
  FLIP=1 "$py" -I "$here/post.py" "$raw" "$out/strips" "enemy_$name" >> "$out/log_$name.txt" 2>&1
  for e in $envs; do
    case "$e" in DISSOLVE=*) "$py" -I "$here/dissolve.py" "$out/strips" "enemy_$name" "${e#DISSOLVE=}" >> "$out/log_$name.txt" 2>&1 ;; esac
  done
  echo "ok $name"
done < "$here/monsters.txt"
