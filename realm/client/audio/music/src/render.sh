#!/bin/bash
# Renders the Horde & Hearth soundtrack: the hh_*.py songs with chipforge (pip install its wheel, or
# PYTHONPATH to a copy), then OGG Vorbis (quality 2, about 96 kbit/s stereo) into the folder above, where the
# client's Music autoload (audio/music.gd) loads them. REPORTS=dir keeps chipforge's reports and piano rolls.
# Quiet: failures, then one summary line.
set -eu
cd "$(dirname "$0")"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
songs=(title town field wood marsh peaks tower edge boss death)
for s in "${songs[@]}"; do python3 "hh_$s.py" "$out" >"$out/$s.log" 2>&1 & done
wait
for s in "${songs[@]}"; do
	[ -s "$out/hh_$s.wav" ] || { tail -8 "$out/$s.log"; echo "MUSIC_RENDER failed: hh_$s"; exit 1; }
	# 1.5 dB under chipforge's -1 dBFS ceiling: Vorbis overshoots a peak by up to about 1 dB when it is decoded.
	ffmpeg -v error -y -i "$out/hh_$s.wav" -map_metadata -1 -af volume=-1.5dB -c:a libvorbis -q:a 2 "../hh_$s.ogg"
done
if [ -n "${REPORTS:-}" ]; then mkdir -p "$REPORTS"; cp -r "$out"/. "$REPORTS"/; fi
echo "MUSIC_RENDER ok songs=${#songs[@]} kb=$(du -ck ../hh_*.ogg | tail -1 | cut -f1)"
