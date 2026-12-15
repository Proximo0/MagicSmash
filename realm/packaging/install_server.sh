#!/usr/bin/env bash
# Horde & Hearth friends server, in one go: downloads the newest server build from the GitHub release, checks its
# SHA-256, and runs its install.sh (realm/playtest/server/README.md): /opt/realm, systemd (on boot, restart on a
# crash, a graceful stop banks heroes), the router's ports opened by UPnP, DuckDNS, the Let's Encrypt certificate,
# hourly and nightly backups, ufw rules, status.sh, and the first invite code (printed). Run again to update: the
# store, the settings and the invite codes are kept.
#
# From another PC, over SSH (-t: it asks for the sudo password and, the first time, the DuckDNS token):
#   ssh -t hp 'curl -fsSL https://github.com/Proximo0/MagicSmash/releases/download/hh-friends/install_server.sh -o /tmp/hh-install.sh && sudo bash /tmp/hh-install.sh --domain=NAME.duckdns.org'
# or with this file at hand:  ssh hp 'sudo bash -s -- --domain=NAME.duckdns.org' < install_server.sh
# (that form cannot ask for anything: put the token in /etc/hordehearth/duckdns.token first, and sudo must not ask
# for a password).
#
#   --domain=NAME.duckdns.org   the first time (kept in /etc/hordehearth/kit.conf after)
#   --email=ADDRESS             optional, for Let's Encrypt
#   --enable-ufw                also switch the firewall on (SSH stays allowed)
#   --reach=playit|tailscale|public   how friends get in (kept in kit.conf as HH_REACH; public the first time). For an
#                               internet line that lets nothing in (CGNAT, T-Mobile Home Internet): playit (free
#                               playit.gg tunnels, friends need nothing: README.md, Friends behind CGNAT: playit.gg)
#                               or tailscale (every player runs Tailscale: README.md, Friends over Tailscale)
#   --kit=REF                   the kit's scripts (realm/playtest/server) from this branch or commit of the repository
#                               instead of the ones in the download (a kit fix before its release; the programs stay)
#   --release=TAG               another release than hh-friends (the newest), e.g. hh-v0.2.0
#   --from=FILE                 a server download already on this PC instead of the internet
#   --dry-run                   print every change instead of making it
set -euo pipefail
repo=Proximo0/MagicSmash
release=hh-friends
from="" kit="" dry=0 pass=()
for a in "$@"; do
	case "$a" in
	--release=*) release="${a#*=}" ;;
	--from=*) from="${a#*=}" ;;
	--kit=*) kit="${a#*=}" ;;
	--dry-run) dry=1; pass+=("$a") ;;
	--domain=* | --email=* | --reach=* | --enable-ufw) pass+=("$a") ;;
	-h | --help) sed -n '2,28p' "$0" 2>/dev/null || echo "see the top of install_server.sh"; exit 0 ;;
	*) echo "install_server.sh: unknown argument $a (try --help)" >&2; exit 2 ;;
	esac
done
say() { printf '%s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ "$release" =~ ^[A-Za-z0-9._-]+$ ]] || die "not a release tag: $release"
[ -z "$kit" ] || [[ "$kit" =~ ^[A-Za-z0-9._/-]+$ ]] || die "not a branch or commit: $kit"
if [ "$dry" = 0 ] && [ "$(id -u)" != 0 ]; then
	[ -f "$0" ] && exec sudo bash "$0" "$@"
	die "run it as root (sudo bash -s ...)"
fi
tty_ok() { [ -r /dev/tty ] && [ -w /dev/tty ] && { : </dev/tty; } 2>/dev/null; }

# The tools the kit needs (Ubuntu or Debian).
need=()
for t in curl tar openssl ss awk runuser sha256sum; do command -v "$t" >/dev/null || need+=("$t"); done
command -v ufw >/dev/null || need+=(ufw)
if [ "${#need[@]}" -gt 0 ]; then
	if [ "$dry" = 1 ]; then
		say "DRY apt-get install curl tar openssl iproute2 ufw ca-certificates (missing: ${need[*]})"
	else
		command -v apt-get >/dev/null || die "missing ${need[*]} and this PC has no apt-get"
		DEBIAN_FRONTEND=noninteractive apt-get update -qq
		DEBIAN_FRONTEND=noninteractive apt-get install -y -qq curl tar openssl iproute2 ufw ca-certificates >/dev/null
	fi
fi

# The DuckDNS name and token, asked for the first time when someone is at the keyboard (the token is read without
# showing it and goes only into /etc/hordehearth/duckdns.token, readable by root and the server's account).
conf=/etc/hordehearth/kit.conf
token=/etc/hordehearth/duckdns.token
have_domain=0
for a in "${pass[@]}"; do [[ "$a" == --domain=* ]] && have_domain=1; done
if [ ! -f "$conf" ] && [ "$have_domain" = 0 ]; then
	tty_ok || die "first install: give --domain=NAME.duckdns.org"
	read -r -p "Your DuckDNS name (the part before .duckdns.org): " sub </dev/tty
	sub="${sub%.duckdns.org}"
	[[ "$sub" =~ ^[a-z0-9-]+$ ]] || die "not a DuckDNS name: $sub"
	pass+=("--domain=$sub.duckdns.org")
fi
if [ ! -s "$token" ]; then
	if [ "$dry" = 1 ]; then
		say "DRY ask for the DuckDNS token and write $token (mode 600)"
	elif tty_ok; then
		say "Paste your DuckDNS token (top of duckdns.org once signed in; it is not shown while you paste), then Enter:"
		read -r -s tok </dev/tty
		echo
		[[ "$tok" =~ ^[0-9a-f-]{36}$ ]] || die "that does not look like a DuckDNS token (8-4-4-4-12 letters and digits)"
		mkdir -p /etc/hordehearth
		(umask 077 && printf '%s\n' "$tok" >"$token")
		unset tok
	else
		say "No DuckDNS token in $token yet and nobody to ask: the server installs, then waits for it (README step 2)."
	fi
fi

# The download, checked against the release's SHA256SUMS.txt.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ -n "$from" ]; then
	cp "$from" "$work/HordeAndHearth-server-linux.tar.gz"
	say "server download: $from"
else
	base="https://github.com/$repo/releases/download/$release"
	say "downloading $base/HordeAndHearth-server-linux.tar.gz"
	curl -fsSL --retry 3 -o "$work/HordeAndHearth-server-linux.tar.gz" "$base/HordeAndHearth-server-linux.tar.gz" || die "download failed (is there a release $release?)"
	curl -fsSL --retry 3 -o "$work/SHA256SUMS.txt" "$base/SHA256SUMS.txt" || die "no SHA256SUMS.txt in release $release"
	(cd "$work" && grep ' HordeAndHearth-server-linux.tar.gz$' SHA256SUMS.txt | sha256sum -c --quiet -) || die "the download does not match SHA256SUMS.txt"
fi
tar -xzf "$work/HordeAndHearth-server-linux.tar.gz" -C "$work"
[ -x "$work/hordehearth-server/install.sh" ] || die "the download has no hordehearth-server/install.sh"
if [ -n "$kit" ]; then
	# The kit's scripts from the repository at $kit over the download's (HH_KIT_BASE: another copy, for the kit's test).
	src="${HH_KIT_BASE:-https://raw.githubusercontent.com/$repo/$kit}/realm/playtest/server"
	say "kit scripts from $src"
	d="$work/hordehearth-server"
	for f in lib.sh install.sh duckdns.sh cert.sh cert-apply.sh nightly.sh prestart.sh status.sh invite.sh set-public.sh README.md kit.conf.example \
		systemd/hordehearth.service systemd/hordehearth-portmap.service systemd/hordehearth-duckdns.service systemd/hordehearth-duckdns.timer \
		systemd/hordehearth-cert.service systemd/hordehearth-cert.timer systemd/hordehearth-cert-apply.service systemd/hordehearth-cert-apply.timer \
		systemd/hordehearth-nightly.service systemd/hordehearth-nightly.timer; do
		curl -fsSL --retry 3 -o "$d/$f.new" "$src/$f" || die "no $f at $src (is $kit a branch or commit of $repo?)"
		mv "$d/$f.new" "$d/$f"
	done
	chmod +x "$d"/*.sh
fi
code=0
"$work/hordehearth-server/install.sh" "${pass[@]}" || code=$?
[ "$code" = 0 ] || die "install.sh stopped (exit $code): read the message above, fix it and run this again"
if [ "$dry" = 0 ] && [ -x /opt/realm/kit/status.sh ]; then
	say ""
	/opt/realm/kit/status.sh || true
fi
