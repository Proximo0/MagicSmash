#!/usr/bin/env bash
# Makes the Linux download: HordeAndHearth-linux.tar.gz holding the folder horde-and-hearth/ (the release export, its
# native module, server.cfg, the launcher, the menu entry and the icon).
#   pack.sh EXPORT_DIR OUT_DIR HOST [PORT] [CONNECT]   (CONNECT: a tunnel's HOST:PORT to dial, see server_cfg.sh)
# EXPORT_DIR holds HordeAndHearth.x86_64 (+ .pck if not embedded) and librealm_godot.so (CI's realm-client-linux).
set -eu
src="${1:?pack.sh EXPORT_DIR OUT_DIR HOST [PORT] [CONNECT]}" out="${2:?}" host="${3:?}" port="${4:-7700}" dial="${5:-}"
here=$(cd "$(dirname "$0")" && pwd)
{ [ -f "$src/HordeAndHearth.x86_64" ] && [ -f "$src/librealm_godot.so" ]; } || { echo "pack.sh: $src lacks the game or its module" >&2; exit 1; }
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
d="$stage/horde-and-hearth"
mkdir -p "$d" "$out"
cp -a "$src"/. "$d/"
"$here/../server_cfg.sh" "$host" "$port" "$dial" >"$d/server.cfg"
cp "$here/horde-and-hearth.sh" "$here/install-desktop.sh" "$here/horde-and-hearth.desktop" "$here/README.txt" "$d/"
# The icon: the game's own app icon when the client has one (realm/client/art/app_icon*.png, the largest), else the
# Flatpak's.
icon="$here/../flatpak/icons/io.github.proximo0.HordeAndHearth.png"
big=$(find "$here/../../client/art" -maxdepth 1 -name 'app_icon*.png' -printf '%s %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)
[ -n "$big" ] && icon="$big"
cp "$icon" "$d/icon.png"
chmod +x "$d/HordeAndHearth.x86_64" "$d/horde-and-hearth.sh" "$d/install-desktop.sh"
# Nothing secret may ride along: no key, no store, no token.
if find "$d" \( -name '*.key' -o -name '*privkey*' -o -name '*.db' -o -name '*token*' -o -name '*.secret' \) | grep -q .; then
	echo "pack.sh: a key, store or token file is in the export: refusing" >&2
	exit 1
fi
tar -C "$stage" -czf "$out/HordeAndHearth-linux.tar.gz" horde-and-hearth
echo "PACK ok $out/HordeAndHearth-linux.tar.gz server=$host:$port${dial:+ connect=$dial}"
