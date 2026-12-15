#!/usr/bin/env bash
# Shared by the friends server kit's scripts (realm/playtest/server). Sourced, never run.
# HH_DRY=1 (every script's --dry-run): commands that change the system are printed as "DRY ..." instead of run.
# HH_CONF: the kit's settings file (default /etc/hordehearth/kit.conf, see kit.conf.example).
# The settings are read by the scripts that source this file:
# shellcheck disable=SC2034

HH_CONF="${HH_CONF:-/etc/hordehearth/kit.conf}"
HH_DRY="${HH_DRY:-0}"

say() { printf '%s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# Runs a command, or prints it in a dry run.
run() {
	if [ "$HH_DRY" = 1 ]; then
		printf 'DRY %s\n' "$*"
	else
		"$@"
	fi
}

# Runs a command as the server's account (root runs it through runuser; the account itself runs it directly).
as_user() {
	if [ "$(id -un)" = "$HH_USER" ]; then
		run "$@"
	else
		run runuser -u "$HH_USER" -- "$@"
	fi
}

# Loads the settings: the defaults below, then the file. Only HH_ lines are read, so the file cannot run commands.
load_conf() {
	HH_DOMAIN=hordeandhearth.duckdns.org
	HH_EMAIL=
	HH_TOKEN_FILE=/etc/hordehearth/duckdns.token
	HH_ROOT=/opt/realm
	HH_USER=realm
	HH_PORT=7700
	HH_FIELD_PORT=7800
	HH_FIELDS=0,1,2,3,4,5
	HH_SPARE=10
	HH_MONSTERS=20000
	HH_BACKUP_COPY_DIR=
	HH_BACKUP_COPY_KEEP=14
	HH_ACME_VERSION=3.1.1
	HH_PORTMAP=yes
	HH_REACH=public
	HH_CLOUD=
	local key val
	if [ -f "$HH_CONF" ]; then
		while IFS='=' read -r key val; do
			case "$key" in
			HH_DOMAIN | HH_EMAIL | HH_TOKEN_FILE | HH_ROOT | HH_USER | HH_PORT | HH_FIELD_PORT | HH_FIELDS | HH_SPARE | HH_MONSTERS | HH_BACKUP_COPY_DIR | HH_BACKUP_COPY_KEEP | HH_ACME_VERSION | HH_PORTMAP | HH_REACH | HH_CLOUD)
				val="${val%%#*}"
				val="${val%"${val##*[![:space:]]}"}"
				val="${val#\"}"
				val="${val%\"}"
				printf -v "$key" '%s' "$val"
				;;
			esac
		done <"$HH_CONF"
	fi
	case "$HH_DOMAIN" in *.duckdns.org) ;; *) die "HH_DOMAIN must be a DuckDNS name (NAME.duckdns.org), got '$HH_DOMAIN'" ;; esac
	[[ "$HH_PORT$HH_FIELD_PORT$HH_SPARE$HH_MONSTERS$HH_BACKUP_COPY_KEEP" =~ ^[0-9]+$ ]] || die "a port or count in $HH_CONF is not a whole number"
	[[ "$HH_FIELDS" =~ ^[0-5](,[0-5])*$ ]] || die "HH_FIELDS must be field numbers 0-5 separated by commas, got '$HH_FIELDS'"
	case "$HH_PORTMAP" in yes | no) ;; *) die "HH_PORTMAP must be yes or no, got '$HH_PORTMAP'" ;; esac
	case "$HH_REACH" in public | tailscale) ;; *) die "HH_REACH must be public or tailscale, got '$HH_REACH'" ;; esac
	case "$HH_CLOUD" in "" | oracle | direct) ;; *) die "HH_CLOUD must be empty, oracle or direct, got '$HH_CLOUD'" ;; esac
	[ -n "$HH_CLOUD" ] && [ "$HH_REACH" = tailscale ] && die "HH_CLOUD=$HH_CLOUD needs HH_REACH=public (a cloud machine has its own internet address)"
	# Over Tailscale nothing comes in through the router, so the port opener has nothing to do; nor on a cloud
	# machine, which has no router of its own (its ports are opened in its firewall instead).
	HH_PORTMAP_ON="$HH_PORTMAP"
	[ "$HH_REACH" = tailscale ] && HH_PORTMAP_ON=no
	[ -n "$HH_CLOUD" ] && HH_PORTMAP_ON=no
	HH_SUB="${HH_DOMAIN%.duckdns.org}"
	HH_ACME_HOME="$HH_ROOT/acme"
	HH_TLS_DIR="$HH_ROOT/tls"
	HH_CERT="$HH_TLS_DIR/fullchain.pem"
	HH_KEY="$HH_TLS_DIR/privkey.pem"
	# The UDP range: one port per field, then the spare ones.
	local n
	n=$(tr ',' '\n' <<<"$HH_FIELDS" | grep -c .)
	HH_UDP_FIRST="$HH_FIELD_PORT"
	HH_FIELDS_LAST=$((HH_FIELD_PORT + n - 1))
	HH_UDP_LAST=$((HH_FIELDS_LAST + HH_SPARE))
	if [ "$HH_SPARE" -gt 0 ]; then
		HH_SPARE_PORTS="$((HH_FIELDS_LAST + 1))-$HH_UDP_LAST"
	else
		HH_SPARE_PORTS=""
	fi
	HH_UDP_RANGE="$HH_UDP_FIRST-$HH_UDP_LAST"
	HH_INVITE_FILE="$HH_ROOT/data/invites.txt"
	HH_PORTMAP_STATUS="$HH_ROOT/portmap.status"
}

# This PC's Tailscale IPv4 address (100.x.y.z), "" when Tailscale is not up. `tailscale ip -4` first, else the
# tailscale0 interface's address (it needs no access to the Tailscale daemon). HH_TAILSCALE_IP overrides both (tests).
tailscale_ip() {
	local ip=""
	if [ -n "${HH_TAILSCALE_IP:-}" ]; then
		ip="$HH_TAILSCALE_IP"
	else
		command -v tailscale >/dev/null && ip=$(tailscale ip -4 2>/dev/null | head -1)
		[ -n "$ip" ] || ip=$(ip -4 -o addr show dev tailscale0 2>/dev/null | awk '{ sub("/.*", "", $4); print $4; exit }')
	fi
	[[ "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && printf '%s\n' "$ip"
	return 0
}

# This PC's internet address as the internet sees it ("" when it cannot be asked). HH_PUBLIC_IP overrides it (tests).
public_ip() {
	local ip="${HH_PUBLIC_IP:-}"
	[ -n "$ip" ] || ip=$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null)
	[[ "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && printf '%s\n' "$ip"
	return 0
}

# Whether one of this PC's own network interfaces holds the address $1 (a server rented with a public address on it,
# no router in front). HH_LOCAL_IPS (addresses separated by spaces) stands in for the interfaces (tests).
has_own_ip() {
	local ips="${HH_LOCAL_IPS:-}"
	[ -n "$ips" ] || ips=$(ip -4 -o addr show 2>/dev/null | awk '{ sub("/.*", "", $4); print $4 }')
	[ -n "$1" ] && tr ' ' '\n' <<<"$ips" | grep -qxF -- "$1"
}

# The iptables program (HH_IPTABLES: a stand-in, for the kit's test).
ipt() { "${HH_IPTABLES:-iptables}" "$@"; }

# The game's rules in the host firewall of an Oracle Cloud machine, one a line (iptables -A form without the chain):
# Oracle's Ubuntu images keep their own rules in /etc/iptables/rules.v4 and end INPUT with a REJECT, so ufw is left
# off there and these go in just before that REJECT. The comment marks them as the kit's.
oracle_rules() {
	printf '%s\n' "-p tcp -m state --state NEW -m tcp --dport $HH_PORT -m comment --comment hordehearth -j ACCEPT" \
		"-p udp -m udp --dport $HH_UDP_FIRST:$HH_UDP_LAST -m comment --comment hordehearth -j ACCEPT"
}

# The number of INPUT's first REJECT or DROP rule ("" when there is none: nothing to go before).
first_reject() { ipt -L INPUT -n --line-numbers 2>/dev/null | awk '$2 == "REJECT" || $2 == "DROP" { print $1; exit }'; }

# Whether INPUT lets the game's ports in ahead of its first REJECT or DROP (the kit's rules or anyone's).
oracle_rules_ok() {
	local listed n want at
	listed=$(ipt -S INPUT 2>/dev/null) || return 1
	n=$(awk '/^-A INPUT .*-j (REJECT|DROP)/ { print NR; exit }' <<<"$listed")
	for want in "tcp .*--dport $HH_PORT " "udp .*--dport $HH_UDP_FIRST:$HH_UDP_LAST "; do
		at=$(grep -nE -- "^-A INPUT -p $want.*-j ACCEPT" <<<"$listed" | head -1 | cut -d: -f1)
		[ -n "$at" ] || return 1
		[ -z "$n" ] || [ "$at" -lt "$n" ] || return 1
	done
}

# A systemd unit of the kit with this PC's settings filled in: render_unit FILE > /etc/systemd/system/NAME.
render_unit() {
	sed -e "s|@ROOT@|$HH_ROOT|g" -e "s|@USER@|$HH_USER|g" -e "s|@TCP@|$HH_PORT|g" -e "s|@UDP@|$HH_UDP_RANGE|g" "$1"
}

# A fresh invite code: 8 letters and digits that cannot be mixed up (no 0 O 1 I L), as ABCD-EFGH.
new_invite_code() {
	local c
	c=$(LC_ALL=C tr -dc 'ABCDEFGHJKMNPQRSTUVWXYZ23456789' </dev/urandom | head -c 8)
	printf '%s-%s\n' "${c:0:4}" "${c:4:4}"
}

# The invite codes in a file (one a line; blank lines and # comments are not codes).
invite_codes() { grep -vE '^[[:space:]]*(#|$)' "$1" 2>/dev/null | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }

# The program folder of the release that runs (releases/<current>).
release_dir() { printf '%s/releases/%s\n' "$HH_ROOT" "$(cat "$HH_ROOT/current" 2>/dev/null)"; }

# Sets `key = value` in an ops.conf (the line is replaced; ops.conf lists every key once).
set_conf() {
	local file="$1" key="$2" val="$3"
	grep -q "^$key = " "$file" || die "$file has no setting $key (an older host package?)"
	if [ "$HH_DRY" = 1 ]; then
		printf 'DRY ops.conf %s = %s\n' "$key" "$val"
		return
	fi
	local tmp
	tmp=$(mktemp)
	awk -v k="$key" -v v="$val" '$0 ~ "^" k " = " { print k " = " v; next } { print }' "$file" >"$tmp" && cat "$tmp" >"$file"
	rm -f "$tmp"
}

# Puts the kit's settings into the realm's ops.conf (docs/realm/ops.md): the public name, the certificate, the ports,
# the public flood limits. The invite file only when the realm-gateway of this release knows --invite-file.
configure_ops() {
	local conf="$1" gateway="$2"
	set_conf "$conf" bind 0.0.0.0
	set_conf "$conf" port "$HH_PORT"
	set_conf "$conf" public_host "$HH_DOMAIN"
	set_conf "$conf" fields "$HH_FIELDS"
	set_conf "$conf" copies 1
	set_conf "$conf" field_port "$HH_FIELD_PORT"
	set_conf "$conf" spare_ports "$HH_SPARE_PORTS"
	set_conf "$conf" monsters "$HH_MONSTERS"
	set_conf "$conf" dev_login no
	set_conf "$conf" plain no
	set_conf "$conf" tls_dev_cert no
	set_conf "$conf" tls_cert "$HH_CERT"
	set_conf "$conf" tls_key "$HH_KEY"
	set_conf "$conf" log_dir logs
	set_conf "$conf" flood_conn_per_ip 20
	set_conf "$conf" flood_conn_rate 10
	set_conf "$conf" flood_pkt_rate 100
	set_conf "$conf" flood_udp_rate 400
	# ops.conf has the invite_file setting from the release that brings the friends login (realm-gateway
	# --invite-file); an older one has neither.
	if [ -x "$gateway" ] && "$gateway" --help 2>/dev/null | grep -q -- '--invite-file' && grep -q '^invite_file = ' "$conf"; then
		set_conf "$conf" invite_file data/invites.txt
		HH_INVITES=1
	else
		grep -q '^invite_file = ' "$conf" && set_conf "$conf" invite_file ""
		HH_INVITES=0
	fi
}

# Days until a PEM certificate runs out ("" when it cannot be read).
cert_days_left() {
	local end
	end=$(openssl x509 -enddate -noout -in "$1" 2>/dev/null | cut -d= -f2) || return 0
	[ -n "$end" ] || return 0
	echo $((($(date -d "$end" +%s) - $(date +%s)) / 86400))
}
