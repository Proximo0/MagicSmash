#!/usr/bin/env bash
# Makes the server download for the host PC: HordeAndHearth-server-linux.tar.gz holding hordehearth-server/ = the
# friends server kit (realm/playtest/server: install.sh, status.sh, the systemd units, README.md) and host/, the
# realm's host package (CI's realm-host-linux: ops.conf, releases/V, the ops scripts).
#   server_pack.sh HOST_PACKAGE_DIR OUT_DIR
set -eu
pkg="${1:?server_pack.sh HOST_PACKAGE_DIR OUT_DIR}" out="${2:?}"
here=$(cd "$(dirname "$0")" && pwd)
kit="$here/../playtest/server"
{ [ -f "$pkg/current" ] && [ -f "$pkg/ops.conf" ]; } || { echo "server_pack.sh: $pkg is not a host package" >&2; exit 1; }
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
d="$stage/hordehearth-server"
mkdir -p "$d/systemd" "$out"
cp "$kit"/*.sh "$kit/README.md" "$kit/kit.conf.example" "$d/"
cp "$kit"/systemd/* "$d/systemd/"
cp -a "$pkg" "$d/host"
# A host package is programs, scripts and the config template: never a store, a backup, a key or a token.
rm -rf "$d/host/data" "$d/host/backups" "$d/host/logs"
if find "$d" \( -name '*.db' -o -name '*.pem' -o -name '*.key' -o -name '*token*' -o -name '*.secret' -o -name '*.admin' \) | grep -q .; then
	echo "server_pack.sh: a store, key or token file is in the package: refusing" >&2
	exit 1
fi
chmod +x "$d"/*.sh
tar -C "$stage" -czf "$out/HordeAndHearth-server-linux.tar.gz" hordehearth-server
echo "SERVER_PACK ok $out/HordeAndHearth-server-linux.tar.gz release $(cat "$pkg/current")"
