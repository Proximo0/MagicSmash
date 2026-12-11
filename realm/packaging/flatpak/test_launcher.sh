#!/bin/sh
# Checks horde-and-hearth.sh without Flatpak or the game: a stand-in program prints the arguments it was given.
# One line: LAUNCHER_TESTS ok|FAIL. Run it with any POSIX shell (sh test_launcher.sh; SH=busybox\ sh to try another).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sh_cmd=${SH:-sh}
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/app/lib/horde-and-hearth" "$t/app/share/horde-and-hearth" "$t/config" "$t/empty"
printf '#!/bin/sh\nfor a in "$@"; do printf "[%%s]" "$a"; done\nprintf "\\n"\n' > "$t/app/lib/horde-and-hearth/HordeAndHearth.x86_64"
chmod +x "$t/app/lib/horde-and-hearth/HordeAndHearth.x86_64"
n=0
bad=0

# want NAME EXPECTED [launcher arguments...]; the environment is set by the caller through CONF and GW.
want() {
	name=$1
	expected=$2
	shift 2
	n=$((n + 1))
	got=$(HH_ROOT="$t/app" XDG_CONFIG_HOME="${CONF:-$t/empty}" HH_GATEWAY="${GW:-}" $sh_cmd "$here/horde-and-hearth.sh" "$@" 2>/dev/null)
	if [ "$got" != "$expected" ]; then
		bad=$((bad + 1))
		echo "FAIL $name: got $got, want $expected" >&2
	fi
}

want "no address at all: the client's own default" "[--]"
printf '# packed by build_repo.sh\n\n  play.example.org:7700  \n' > "$t/app/share/horde-and-hearth/gateway.conf"
want "the packed address" "[--][--gateway=play.example.org:7700]"
want "engine arguments stay before the --" "[--headless][--][--gateway=play.example.org:7700]" --headless
want "game arguments follow ours, so a typed gateway wins" "[--verbose][--][--gateway=play.example.org:7700][--gateway=other:1][--dev=X]" --verbose -- --gateway=other:1 --dev=X
want "a later -- is the game's own" "[--][--gateway=play.example.org:7700][a][--][b]" -- a -- b
printf 'home.example.net:7701 # mine\n' > "$t/config/gateway.conf"
CONF="$t/config" want "the player's file beats the packed one" "[--][--gateway=home.example.net:7701]"
CONF="$t/config" GW="10.0.0.5:7700" want "HH_GATEWAY beats both" "[--][--gateway=10.0.0.5:7700]"
printf '# nothing here\n\n' > "$t/config/gateway.conf"
CONF="$t/config" want "a player's file with no address falls through" "[--][--gateway=play.example.org:7700]"
GW='bad host;rm' want "not an address: dropped, not passed on" "[--]"
GW='--plain' want "an option is not an address" "[--]"
printf 'x\n' > "$t/app/share/horde-and-hearth/gateway-cert.pem"
want "a packed certificate is named to the (debug) client" "[--][--gateway=play.example.org:7700][--dev-cert=$t/app/share/horde-and-hearth/gateway-cert.pem]"
: > "$t/app/share/horde-and-hearth/gateway-cert.pem"
want "an empty certificate file is none" "[--][--gateway=play.example.org:7700]"

if [ "$bad" = 0 ]; then
	echo "LAUNCHER_TESTS ok n=$n"
else
	echo "LAUNCHER_TESTS FAIL n=$n failed=$bad"
	exit 1
fi
