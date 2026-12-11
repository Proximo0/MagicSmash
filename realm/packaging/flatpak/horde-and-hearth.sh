#!/bin/sh
# Starts the Horde & Hearth client inside its Flatpak and tells it which gateway to knock on.
#
# The client takes its gateway from the command line only (`-- --gateway=host:port`, realm/client/main.gd) and
# knocks on 127.0.0.1:7700 without one. Here the address comes from, first found:
#   1. HH_GATEWAY                          (a test: flatpak run --env=HH_GATEWAY=host:port APP)
#   2. $XDG_CONFIG_HOME/gateway.conf       (the player's own: ~/.var/app/APP/config/gateway.conf)
#   3. /app/share/horde-and-hearth/gateway.conf   (what build_repo.sh packed: the store's server)
# A file holds one line, `host:port`; empty lines and lines that start with # are skipped.
#
# TLS is the client's own business (realm/client/ui/gw_link.gd): a release build checks the gateway's certificate
# against the trusted roots and nothing here can change that. Only a debug build (the playtest kit) reads
# --dev-cert, which this script passes when build_repo.sh packed the server's own certificate (DEV_CERT).
#
# Arguments before a `--` go to the engine, those after it to the game, as with the program itself; a
# `--gateway=` typed by hand comes last, so it wins.
# POSIX sh on purpose: the runtime's minimal base no longer promises bash.
set -eu

root="${HH_ROOT:-/app}"
share="$root/share/horde-and-hearth"

# Prints the first address in the file $1; fails when it holds none.
hh_gateway_from() {
	while read -r word _rest || [ -n "${word:-}" ]; do
		word="${word%%#*}"
		if [ -n "$word" ]; then
			printf '%s\n' "$word"
			return 0
		fi
		word=""
	done < "$1"
	return 1
}

gw="${HH_GATEWAY:-}"
if [ -z "$gw" ]; then
	for f in "${XDG_CONFIG_HOME:-$HOME/.config}/gateway.conf" "$share/gateway.conf"; do
		if [ -r "$f" ] && gw=$(hh_gateway_from "$f"); then
			break
		fi
		gw=""
	done
fi
# host or host:port in plain letters, digits, dots and dashes; anything else is not an address.
case "$gw" in
	"") ;;
	*[!A-Za-z0-9.:-]* | -*)
		echo "horde-and-hearth: not a gateway address: '$gw' (want host:port); knocking on the built-in one" >&2
		gw=""
		;;
esac

cert=""
if [ -s "$share/gateway-cert.pem" ]; then
	cert="$share/gateway-cert.pem"
fi

n=$#
split=0
for a in "$@"; do
	if [ "$split" = 0 ] && [ "$a" = "--" ]; then
		split=1
		set -- "$@" --
		[ -z "$gw" ] || set -- "$@" "--gateway=$gw"
		[ -z "$cert" ] || set -- "$@" "--dev-cert=$cert"
		continue
	fi
	set -- "$@" "$a"
done
shift "$n"
if [ "$split" = 0 ]; then
	set -- "$@" --
	[ -z "$gw" ] || set -- "$@" "--gateway=$gw"
	[ -z "$cert" ] || set -- "$@" "--dev-cert=$cert"
fi

exec "$root/lib/horde-and-hearth/HordeAndHearth.x86_64" "$@"
