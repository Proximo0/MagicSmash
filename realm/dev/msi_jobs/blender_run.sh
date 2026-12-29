#!/bin/bash
# Runs a tools/char3d script with whichever Blender this PC has:  blender_run.sh SCRIPT.py [argument ...]
# The script reads its arguments after "--", which both ways give it:
#   the blender program:  blender -b --python SCRIPT -- args      ($BLENDER, on PATH, or /snap/bin)
#   the bpy module:       python -I SCRIPT -- args                ($HH_BPY_PYTHON, or python3 with bpy)
# HH_BPY_PYTHON, when set, wins. "blender_run.sh --which" only says which one would run.
set -u
blender=""
python=""
if [ -n "${HH_BPY_PYTHON:-}" ]; then
	python=$HH_BPY_PYTHON
else
	for c in "${BLENDER:-}" "$(command -v blender || true)" /snap/bin/blender; do
		[ -n "$c" ] && [ -x "$c" ] && { blender=$c; break; }
	done
	[ -n "$blender" ] || { python3 -c 'import bpy' >/dev/null 2>&1 && python=python3; }
fi
[ -n "$blender$python" ] || { echo "no Blender here: install it (or set BLENDER, or HH_BPY_PYTHON to a python with bpy)" >&2; exit 3; }
if [ "${1:-}" = --which ]; then
	[ -n "$blender" ] && echo "blender program: $blender" || echo "bpy module: $python"
	exit 0
fi
script=$1
shift
if [ -n "$blender" ]; then
	# Without --python-exit-code Blender exits 0 after a script's error.
	exec "$blender" -b --factory-startup --python-exit-code 1 --python "$script" -- "$@"
fi
exec "$python" -I "$script" -- "$@"
