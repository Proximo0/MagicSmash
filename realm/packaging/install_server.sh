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
#   --reach=tailscale|public    how friends get in (kept in kit.conf as HH_REACH; public the first time): tailscale for
#                               an internet line that lets nothing in (README.md, Friends over Tailscale)
#   --cloud=oracle              an Oracle Cloud VM (README.md, Server on Oracle Cloud): no router, no port opener; the
#                               ports go into its iptables rules (ufw stays off). --cloud=direct: another machine that
#                               holds its internet address itself (found on its own too). Kept in kit.conf as HH_CLOUD
#   --kit=REF                   the kit's scripts (realm/playtest/server) from this branch or commit of the repository
#                               instead of the ones in the download (a kit fix before its release; the programs stay)
#   --release=TAG               another release than hh-friends (the newest), e.g. hh-v0.2.0
#   --from=FILE                 a server download already on this PC instead of the internet
#   --dry-run                   print every change instead of making it
# The download is the one for this PC's processor (uname -m): HordeAndHearth-server-linux.tar.gz on x86_64,
# HordeAndHearth-server-linux-arm64.tar.gz on aarch64 (an Oracle Cloud Ampere VM, a Raspberry Pi 4 or 5 on 64 bits).
set -euo pipefail
repo=Proximo0/MagicSmash
release=hh-friends
from="" kit="" cloud="" dry=0 pass=()
for a in "$@"; do
	case "$a" in
	--release=*) release="${a#*=}" ;;
	--from=*) from="${a#*=}" ;;
	--kit=*) kit="${a#*=}" ;;
	--dry-run) dry=1; pass+=("$a") ;;
	--cloud=*) cloud="${a#*=}"; pass+=("$a") ;;
	--domain=* | --email=* | --reach=* | --enable-ufw) pass+=("$a") ;;
	-h | --help) sed -n '2,32p' "$0" 2>/dev/null || echo "see the top of install_server.sh"; exit 0 ;;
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
# The server download for this processor (HH_ARCH stands in for uname -m: the kit's test).
case "${HH_ARCH:-$(uname -m)}" in
x86_64 | amd64) tarball=HordeAndHearth-server-linux.tar.gz ;;
aarch64 | arm64) tarball=HordeAndHearth-server-linux-arm64.tar.gz ;;
*) die "no server build for this processor ($(uname -m)): there are x86_64 and aarch64 ones" ;;
esac
tty_ok() { [ -r /dev/tty ] && [ -w /dev/tty ] && { : </dev/tty; } 2>/dev/null; }

# The tools the kit needs (Ubuntu or Debian). Oracle Cloud keeps its firewall in iptables (saved by
# netfilter-persistent) instead of ufw.
need=()
pkgs=(curl tar openssl iproute2 ufw ca-certificates)
for t in curl tar openssl ss awk runuser sha256sum; do command -v "$t" >/dev/null || need+=("$t"); done
if [ "$cloud" = oracle ]; then
	pkgs=(curl tar openssl iproute2 iptables iptables-persistent ca-certificates)
	for t in iptables netfilter-persistent; do command -v "$t" >/dev/null || need+=("$t"); done
else
	command -v ufw >/dev/null || need+=(ufw)
fi
if [ "${#need[@]}" -gt 0 ]; then
	if [ "$dry" = 1 ]; then
		say "DRY apt-get install ${pkgs[*]} (missing: ${need[*]})"
	else
		command -v apt-get >/dev/null || die "missing ${need[*]} and this PC has no apt-get"
		# A fresh cloud machine runs its first updates on boot: wait for apt's lock instead of failing on it.
		apt=(apt-get -o DPkg::Lock::Timeout=600 -qq)
		DEBIAN_FRONTEND=noninteractive "${apt[@]}" update
		# iptables-persistent asks whether to save the rules now: no (the install saves them itself).
		echo 'iptables-persistent iptables-persistent/autosave_v4 boolean false' | debconf-set-selections 2>/dev/null || true
		echo 'iptables-persistent iptables-persistent/autosave_v6 boolean false' | debconf-set-selections 2>/dev/null || true
		DEBIAN_FRONTEND=noninteractive "${apt[@]}" install -y "${pkgs[@]}" >/dev/null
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
	cp "$from" "$work/$tarball"
	say "server download: $from"
else
	base="https://github.com/$repo/releases/download/$release"
	say "downloading $base/$tarball"
	curl -fsSL --retry 3 -o "$work/$tarball" "$base/$tarball" || die "download failed (is there a release $release, with $tarball in it?)"
	curl -fsSL --retry 3 -o "$work/SHA256SUMS.txt" "$base/SHA256SUMS.txt" || die "no SHA256SUMS.txt in release $release"
	grep -q " $tarball\$" "$work/SHA256SUMS.txt" || die "SHA256SUMS.txt of $release does not list $tarball"
	(cd "$work" && grep " $tarball\$" SHA256SUMS.txt | sha256sum -c --quiet -) || die "the download does not match SHA256SUMS.txt"
fi
tar -xzf "$work/$tarball" -C "$work"
[ -x "$work/hordehearth-server/install.sh" ] || die "the download has no hordehearth-server/install.sh"
if [ -n "$kit" ]; then
	# The kit's scripts from the repository at $kit over the download's (HH_KIT_BASE: another copy, for the kit's test).
	src="${HH_KIT_BASE:-https://raw.githubusercontent.com/$repo/$kit}/realm/playtest/server"
	say "kit scripts from $src"
	d="$work/hordehearth-server"
	for f in lib.sh install.sh duckdns.sh cert.sh cert-apply.sh nightly.sh prestart.sh status.sh invite.sh README.md kit.conf.example \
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
