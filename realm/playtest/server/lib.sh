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
	HH_TUNNEL_TCP=
	HH_TUNNEL_UDP=
	local key val
	if [ -f "$HH_CONF" ]; then
		while IFS='=' read -r key val; do
			case "$key" in
			HH_DOMAIN | HH_EMAIL | HH_TOKEN_FILE | HH_ROOT | HH_USER | HH_PORT | HH_FIELD_PORT | HH_FIELDS | HH_SPARE | HH_MONSTERS | HH_BACKUP_COPY_DIR | HH_BACKUP_COPY_KEEP | HH_ACME_VERSION | HH_PORTMAP | HH_REACH | HH_TUNNEL_TCP | HH_TUNNEL_UDP)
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
	case "$HH_REACH" in public | tailscale | playit) ;; *) die "HH_REACH must be public, tailscale or playit, got '$HH_REACH'" ;; esac
	local t
	for t in "$HH_TUNNEL_TCP" "$HH_TUNNEL_UDP"; do
		[ -z "$t" ] || tunnel_ok "$t" || die "a tunnel address in $HH_CONF is not HOST:PORT: '$t'"
	done
	# Over Tailscale or playit.gg nothing comes in through the router, so the port opener has nothing to do.
	HH_PORTMAP_ON="$HH_PORTMAP"
	[ "$HH_REACH" = public ] || HH_PORTMAP_ON=no
	HH_SUB="${HH_DOMAIN%.duckdns.org}"
	HH_ACME_HOME="$HH_ROOT/acme"
	HH_TLS_DIR="$HH_ROOT/tls"
	HH_CERT="$HH_TLS_DIR/fullchain.pem"
	HH_KEY="$HH_TLS_DIR/privkey.pem"
	# Every field, copy, vault and trial shares one UDP port (HH_SPARE of an older kit.conf is not used any more).
	HH_UDP_FIRST="$HH_FIELD_PORT"
	HH_UDP_LAST="$HH_FIELD_PORT"
	HH_UDP_RANGE="$HH_FIELD_PORT"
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

# A tunnel's address as playit.gg shows it: HOST:PORT (e.g. abc-def.gl.at.ply.gg:41234).
tunnel_ok() { [[ "$1" =~ ^[A-Za-z0-9.-]+:[0-9]{1,5}$ ]] && [ "${1##*:}" -gt 0 ] && [ "${1##*:}" -lt 65536 ]; }

# This PC's address on the home network (the one its default route leaves from), "" when there is none.
# HH_LAN_IP overrides it (tests).
lan_ip() {
	local ip="${HH_LAN_IP:-}"
	[ -n "$ip" ] || ip=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{ for (i = 1; i < NF; i++) if ($i == "src") { print $(i + 1); exit } }')
	[ -n "$ip" ] || ip=$(hostname -I 2>/dev/null | awk '{ print $1 }')
	[[ "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && printf '%s\n' "$ip"
	return 0
}

# The playit.gg agent (HH_REACH=playit): up, down or missing. HH_PLAYIT_STATE overrides it (tests).
playit_state() {
	if [ -n "${HH_PLAYIT_STATE:-}" ]; then
		printf '%s\n' "$HH_PLAYIT_STATE"
	elif ! command -v playit >/dev/null && ! systemctl cat playit.service >/dev/null 2>&1; then
		echo missing
	elif systemctl is-active --quiet playit.service 2>/dev/null; then
		echo up
	else
		echo down
	fi
}

# The newest claim link the playit agent printed (an agent not yet tied to an account prints one), "" when none.
# HH_PLAYIT_LOG overrides where it is read from (tests).
playit_claim_link() {
	{ if [ -n "${HH_PLAYIT_LOG:-}" ]; then cat "$HH_PLAYIT_LOG"; else journalctl -u playit.service --no-pager -n 400 2>/dev/null; fi; } |
		grep -oE 'https://playit\.gg/claim/[A-Za-z0-9_-]+' | tail -1
	return 0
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
	# Behind playit.gg the games are told the UDP tunnel's address (a game on the home network is told this PC's own:
	# the gateway sees its private address); else the DuckDNS name.
	local host="$HH_DOMAIN" udp_port=0 tcp_port=0
	if [ "$HH_REACH" = playit ] && [ -n "$HH_TUNNEL_UDP" ]; then
		host="${HH_TUNNEL_UDP%:*}"
		udp_port="${HH_TUNNEL_UDP##*:}"
	fi
	[ "$HH_REACH" = playit ] && [ -n "$HH_TUNNEL_TCP" ] && tcp_port="${HH_TUNNEL_TCP##*:}"
	set_conf "$conf" public_host "$host"
	if grep -q '^public_udp_port = ' "$conf"; then
		set_conf "$conf" public_udp_port "$udp_port"
		set_conf "$conf" public_tcp_port "$tcp_port"
	elif [ "$udp_port" != 0 ]; then
		die "this release's ops.conf has no public_udp_port: the playit tunnel needs a newer server release"
	fi
	set_conf "$conf" fields "$HH_FIELDS"
	set_conf "$conf" copies 1
	set_conf "$conf" field_port "$HH_FIELD_PORT"
	grep -q '^spare_ports = ' "$conf" && set_conf "$conf" spare_ports ""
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
