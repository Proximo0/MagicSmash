#!/usr/bin/env bash
# Horde & Hearth on a Linux PC, for playing on the friends server: downloads the newest Linux game from the GitHub
# release, checks its SHA-256, installs (or updates) it in ~/HordeAndHearth, and puts it in the applications menu and
# on the desktop. No root needed. Saved games and settings are not in that folder, so an update keeps them; the solo
# playtest kit in ~/HordeAndHearthPlaytest is never touched.
#
# Over SSH, from another PC:      ssh pc 'bash -s' < install_pc.sh
# or on the PC itself:            curl -fsSL https://github.com/Proximo0/MagicSmash/releases/download/hh-friends/install_pc.sh | bash
#
#   --server=HOST[:PORT]   write server.cfg for another server (default: the one the release names)
#   --direct               a PC on the server's own network: play straight to the server, not through its tunnel
#                          (drops server.cfg's connect line; /etc/hosts must map the server's name to its LAN address,
#                          e.g. "192.168.12.22 hordeandhearth.duckdns.org": the script says so if it does not)
#   --dest=DIR             another folder than ~/HordeAndHearth
#   --release=TAG          another release than hh-friends (the newest), e.g. hh-v0.2.0
#   --from=FILE            a Linux download already on this PC instead of the internet
#   --dry-run              print what it would do
set -euo pipefail
repo=Proximo0/MagicSmash
release=hh-friends
dest="$HOME/HordeAndHearth"
server="" from="" dry=0 direct=0
for a in "$@"; do
	case "$a" in
	--server=*) server="${a#*=}" ;;
	--dest=*) dest="${a#*=}" ;;
	--release=*) release="${a#*=}" ;;
	--from=*) from="${a#*=}" ;;
	--dry-run) dry=1 ;;
	--direct) direct=1 ;;
	-h | --help) sed -n '2,19p' "$0" 2>/dev/null || echo "see the top of install_pc.sh"; exit 0 ;;
	*) echo "install_pc.sh: unknown argument $a (try --help)" >&2; exit 2 ;;
	esac
done
say() { printf '%s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ "$release" =~ ^[A-Za-z0-9._-]+$ ]] || die "not a release tag: $release"
# Under sudo it would install into root's home: refuse.
[ "$(id -u)" != 0 ] || [ -z "${SUDO_USER:-}" ] || die "run it without sudo, as yourself (it installs in your home folder)"
dest="${dest%/}"
playtest="$HOME/HordeAndHearthPlaytest"
case "$dest" in "$playtest" | "$playtest"/*) die "$dest is the playtest kit's folder: pick another --dest" ;; esac
host="" port=7700
if [ -n "$server" ]; then
	host="${server%%:*}"
	[[ "$server" == *:* ]] && port="${server##*:}"
	[[ "$host" =~ ^[A-Za-z0-9.-]+$ && "$port" =~ ^[0-9]+$ ]] || die "not HOST or HOST:PORT: $server"
fi
for t in curl tar sha256sum; do command -v "$t" >/dev/null || die "$t is missing (sudo apt install curl tar coreutils)"; done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
tarball="$work/HordeAndHearth-linux.tar.gz"
if [ -n "$from" ]; then
	cp "$from" "$tarball"
else
	base="https://github.com/$repo/releases/download/$release"
	say "downloading $base/HordeAndHearth-linux.tar.gz"
	curl -fsSL --retry 3 -o "$tarball" "$base/HordeAndHearth-linux.tar.gz" || die "download failed (is there a release $release?)"
	curl -fsSL --retry 3 -o "$work/SHA256SUMS.txt" "$base/SHA256SUMS.txt" || die "no SHA256SUMS.txt in release $release"
	(cd "$work" && grep ' HordeAndHearth-linux.tar.gz$' SHA256SUMS.txt | sha256sum -c --quiet -) || die "the download does not match SHA256SUMS.txt"
fi
mkdir -p "$work/new"
tar -xzf "$tarball" -C "$work/new"
new="$work/new/horde-and-hearth"
{ [ -x "$new/HordeAndHearth.x86_64" ] && [ -f "$new/server.cfg" ]; } || die "the download is not the Linux game"
[ -z "$host" ] || printf '# Horde and Hearth: the server this copy of the game plays on (install_pc.sh --server).\nhost = %s\nport = %s\n' "$host" "$port" >"$new/server.cfg"
[ "$direct" = 0 ] || sed -i -e '/^connect = /d' -e '/^# The game connects through this tunnel/d' -e "/^# A PC on the server's own network/d" "$new/server.cfg"
cfg_host=$(awk -F' = ' '$1 == "host" { print $2 }' "$new/server.cfg")
cfg_dial=$(awk -F' = ' '$1 == "connect" { print $2 }' "$new/server.cfg")
# Played directly on the home network, the server's name must lead to its LAN address (the public name leads to a
# tunnel that only passes the tunnel's ports).
if [ "$direct" = 1 ]; then
	lan=$(getent ahostsv4 "$cfg_host" 2>/dev/null | awk 'NR == 1 { print $1 }' || true)
	case "$lan" in
	10.* | 192.168.* | 172.1[6-9].* | 172.2[0-9].* | 172.3[01].*) say "$cfg_host is $lan here: the game plays on the home network" ;;
	*) say "NOTE: $cfg_host is not a home-network address on this PC (${lan:-unknown}). Add the server's LAN address once:"
	   say "  echo '192.168.12.22 $cfg_host' | sudo tee -a /etc/hosts     (the server PC's address)" ;;
	esac
fi

# The menu entry's name: the usual one, unless it already starts the playtest kit (then this one gets its own).
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
entry=horde-and-hearth.desktop
if grep -qs "HordeAndHearthPlaytest" "$apps/$entry"; then entry=horde-and-hearth-friends.desktop; fi

if [ "$dry" = 1 ]; then
	say "DRY install the game into $dest (server $cfg_host${cfg_dial:+ through $cfg_dial})"
	say "DRY menu entry $apps/$entry and a desktop shortcut"
	say "PC_INSTALL dry-run $dest"
	exit 0
fi

# Swap the folders: the old copy goes only once the new one is in place.
mkdir -p "$(dirname "$dest")"
rm -rf "$dest.old"
[ -e "$dest" ] && mv "$dest" "$dest.old"
mv "$new" "$dest"
rm -rf "$dest.old"

desk=$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")
mkdir -p "$apps"
sed -e "s|@DIR@|$dest|g" "$dest/horde-and-hearth.desktop" >"$apps/$entry"
chmod +x "$apps/$entry"
if [ -d "$desk" ]; then
	cp "$apps/$entry" "$desk/$entry"
	chmod +x "$desk/$entry"
	# GNOME asks before it runs a desktop file it has not been told to trust (needs the desktop session; harmless without).
	gio set "$desk/$entry" metadata::trusted true 2>/dev/null || true
fi
if command -v update-desktop-database >/dev/null; then update-desktop-database "$apps" 2>/dev/null || true; fi
say "Horde & Hearth is in $dest, in the applications menu$([ -d "$desk" ] && echo " and on the desktop"); it plays on $cfg_host"
say "PC_INSTALL ok $dest server=$cfg_host${cfg_dial:+ connect=$cfg_dial}"
