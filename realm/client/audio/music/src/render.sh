#!/bin/sh
# Plays the ten pieces from the instrument recordings and encodes them to ../hh_*.ogg (44.1 kHz stereo Vorbis).
# Needs python3 with numpy and scipy, ffmpeg with libvorbis, and the recordings (./fetch_samples.sh first).
# Usage: ./render.sh [piece ...]   all ten when none is named, e.g. ./render.sh title boss
# The WAVs go to $HH_MUSIC_OUT (a temporary folder when unset, removed afterwards).
set -eu
cd "$(dirname "$0")"
pieces="${*:-title town field wood marsh peaks tower edge boss death}"
out="${HH_MUSIC_OUT:-}"
if [ -z "$out" ]; then
	out="$(mktemp -d)"
	trap 'rm -rf "$out"' EXIT
fi
mkdir -p "$out"
n=0
for p in $pieces; do
	python3 "hh_$p.py" "$out" >"$out/hh_$p.log" 2>&1 || { cat "$out/hh_$p.log"; echo "MUSIC_RENDER FAIL piece=$p"; exit 1; }
	ffmpeg -v error -y -i "$out/hh_$p.wav" -map_metadata -1 -c:a libvorbis -q:a "${HH_MUSIC_Q:-3}" "../hh_$p.ogg"
	n=$((n + 1))
done
kb=$(du -ck ../hh_*.ogg | tail -1 | cut -f1)
echo "MUSIC_RENDER ok songs=$n kb=$kb"
