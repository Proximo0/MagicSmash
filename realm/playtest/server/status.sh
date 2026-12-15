#!/usr/bin/env bash
# One look at the friends server: up or down, players online, the certificate's days left, the last backup, the
# DuckDNS name against this PC's internet address, whether the router opened the ports (and the hand steps if not),
# or with HH_REACH=tailscale the Tailscale address and whether Tailscale is up instead of the router, or with
# HH_REACH=playit the playit.gg agent, its claim and the two tunnels instead of the router, and the invite codes. Anyone on the PC may run it:
#   /opt/realm/kit/status.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
load_conf
problems=0
flag() { problems=$((problems + 1)); }

if systemctl is-active --quiet hordehearth.service 2>/dev/null; then
	svc=up
else
	svc=down
	flag
fi
health=$(curl -fsS --max-time 3 "http://127.0.0.1:$(awk -F' = ' '$1 == "metrics_port" { print $2 }' "$HH_ROOT/ops.conf" 2>/dev/null || echo 7790)/metrics" 2>/dev/null)
in_fields=$(awk '$1 == "realm_players" { print $2 }' <<<"$health")
connected=$(ss -Htn state established "( sport = :$HH_PORT )" 2>/dev/null | grep -c .)
if [ -n "$health" ]; then gw=answering; else gw="not answering"; [ "$svc" = up ] && flag; fi
say "server:      $svc (service hordehearth), gateway $gw, release $(cat "$HH_ROOT/current" 2>/dev/null || echo none)"
say "players:     $connected connected, ${in_fields:-0} in fields"

days=""
[ -f "$HH_CERT" ] && days=$(cert_days_left "$HH_CERT")
if [ -z "$days" ]; then
	say "certificate: none yet ($HH_CERT): run the install again (README.md step 2) and read its message"
	flag
else
	note=""
	[ "$days" -lt 20 ] && { note="  RENEWAL OVERDUE: journalctl -u hordehearth-cert"; flag; }
	[ -f "$HH_TLS_DIR/renewed" ] && note="$note  (a renewed one waits for an empty server)"
	say "certificate: $HH_DOMAIN, $days days left$note"
fi

newest=$(find "$HH_ROOT/backups" -maxdepth 1 -name 'realm-*.db' -printf '%T@ %f\n' 2>/dev/null | sort -n | tail -1)
if [ -z "$newest" ]; then
	say "backup:      none yet"
else
	age=$((($(date +%s) - ${newest%%.*}) / 60))
	count=$(find "$HH_ROOT/backups" -maxdepth 1 -name 'realm-*.db' | grep -c .)
	note=""
	[ "$age" -gt 120 ] && { note="  OLD: the hourly backup is failing (logs/realm.log, backup)"; flag; }
	say "backup:      ${newest#* }, $age min ago, $count kept$note"
fi
if [ -n "$HH_BACKUP_COPY_DIR" ]; then
	last=$(find "$HH_BACKUP_COPY_DIR" -mindepth 1 -maxdepth 1 -type d -name '20??-??-??' -printf '%f\n' 2>/dev/null | sort | tail -1)
	say "night copy:  ${last:-none yet} in $HH_BACKUP_COPY_DIR"
fi

dns=$(getent ahostsv4 "$HH_DOMAIN" 2>/dev/null | awk 'NR == 1 { print $1 }')
if [ "$HH_REACH" = tailscale ]; then
	# DuckDNS names the Tailscale address (duckdns.sh); the house's internet address does not matter.
	mine=$(tailscale_ip)
	where="this PC's Tailscale address is"
elif [ "$HH_REACH" = playit ]; then
	# DuckDNS names this PC's home address (duckdns.sh): what PCs at home reach it by.
	mine=$(lan_ip)
	where="this PC's home address is"
else
	mine=$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null)
	where="this PC is"
fi
if [ -z "$dns" ]; then
	say "duckdns:     $HH_DOMAIN does not resolve: README.md step 2"
	flag
elif [ -n "$mine" ] && [ "$dns" != "$mine" ]; then
	say "duckdns:     $HH_DOMAIN is $dns but $where $mine (the updater runs every 5 min)"
	flag
else
	say "duckdns:     $HH_DOMAIN is $dns"
fi
# The router's ports: hordehearth-portmap.service writes what the router said (realm-ops portmap).
pm() { grep -m1 "^$1=" "$HH_PORTMAP_STATUS" 2>/dev/null | cut -d= -f2-; }
local_ip=$(pm local_ip)
[ -n "$local_ip" ] || local_ip=$(hostname -I 2>/dev/null | awk '{ print $1 }')
hand="forward TCP $HH_PORT and UDP $HH_UDP_RANGE to $local_ip"
if [ "$HH_REACH" = tailscale ]; then
	# Friends come in over Tailscale: no router ports to check. Tailscale must be up for anyone to get in.
	ts_state=down
	if [ -n "$mine" ]; then
		if [ -n "${HH_TAILSCALE_IP:-}" ] || ! command -v tailscale >/dev/null || tailscale status >/dev/null 2>&1; then ts_state=up; fi
	fi
	say "reach:       tailscale (${mine:-no address}), tailscale $ts_state"
	if [ "$ts_state" != up ]; then
		say "             nobody can connect until Tailscale is up on this PC: sudo tailscale up (systemctl status tailscaled)"
		flag
	fi
elif [ "$HH_REACH" = playit ]; then
	# Friends come in through the playit.gg tunnels: the agent must run and be claimed, and the realm must know both.
	ag=$(playit_state)
	say "reach:       playit.gg, agent $ag (service playit)"
	case "$ag" in
	up) ;;
	missing) say "             the playit agent is not installed: sudo install.sh --reach=playit"; flag ;;
	*) say "             nobody from outside can connect until it runs: sudo systemctl enable --now playit (journalctl -u playit)"; flag ;;
	esac
	claim=$(playit_claim_link)
	if [ -n "$claim" ] && [ -z "$HH_TUNNEL_TCP$HH_TUNNEL_UDP" ]; then
		say "             not tied to an account yet? open $claim (or: sudo playit setup)"
	fi
	if [ -n "$HH_TUNNEL_TCP" ] && [ -n "$HH_TUNNEL_UDP" ]; then
		say "tunnels:     TCP $HH_TUNNEL_TCP -> 127.0.0.1:$HH_PORT, UDP $HH_TUNNEL_UDP -> 127.0.0.1:$HH_FIELD_PORT"
		# What the running gateway was told (ops.conf): the UDP tunnel, or players' fields go nowhere.
		told=$(awk -F' = ' '$1 == "public_host" || $1 == "public_udp_port" { printf "%s%s", sep, $2; sep = ":" }' "$HH_ROOT/ops.conf" 2>/dev/null)
		if [ "$told" != "$HH_TUNNEL_UDP" ]; then
			say "             the realm tells games ${told:-nothing}, not the UDP tunnel: sudo $HH_ROOT/kit/set-public.sh --tcp=$HH_TUNNEL_TCP --udp=$HH_TUNNEL_UDP"
			flag
		fi
		for t in "$HH_TUNNEL_TCP" "$HH_TUNNEL_UDP"; do
			getent ahostsv4 "${t%:*}" >/dev/null 2>&1 || { say "             ${t%:*} does not resolve (a typo, or the tunnel was deleted on playit.gg)"; flag; }
		done
	else
		say "tunnels:     not set: make them on playit.gg (TCP -> 127.0.0.1:$HH_PORT, UDP -> 127.0.0.1:$HH_FIELD_PORT), then"
		say "             sudo $HH_ROOT/kit/set-public.sh --tcp=HOST:PORT --udp=HOST:PORT"
		flag
	fi
elif [ "$HH_PORTMAP" != yes ]; then
	say "ports:       by hand (HH_PORTMAP=no): in the router, $hand"
elif [ ! -f "$HH_PORTMAP_STATUS" ]; then
	say "ports:       no word from the router yet (journalctl -u hordehearth-portmap)"
	flag
else
	state=$(pm state) t=$(pm time)
	age=$(($(date +%s) - ${t:-0}))
	ext=$(pm external_ip)
	case "$state" in
	mapped) say "ports:       open on the router by $(pm method) (TCP $(pm tcp), UDP $(pm udp)), lease $(pm lease) s, checked $((age / 60)) min ago" ;;
	*)
		why=$(pm problem)
		[ -n "$why" ] || why=$(pm failed)
		say "ports:       NOT all open ($state): $why"
		say "             once, by hand, in the router's page (often 192.168.1.1 or 192.168.0.1): switch UPnP on, or $hand"
		say "             (and reserve $local_ip for this PC: \"DHCP reservation\"). Then: sudo systemctl restart hordehearth-portmap"
		flag
		;;
	esac
	[ "$age" -gt 7200 ] && { say "             the port opener has not written for $((age / 60)) min: systemctl status hordehearth-portmap"; flag; }
	if [ "$(pm external_private)" = yes ]; then
		say "             the router's internet address $ext is a private one: another router sits in front (open the ports there too) or the provider shares addresses (CGNAT: only the provider can help)"
		flag
	elif [ -n "$ext" ] && [ -n "$mine" ] && [ "$ext" != "$mine" ]; then
		say "             the router says it is $ext but the internet sees $mine: probably the provider's CGNAT; friends cannot reach this PC"
		flag
	fi
fi
if [ -r "$HH_INVITE_FILE" ]; then
	say "invites:     $(invite_codes "$HH_INVITE_FILE" | grep -c .) code(s) (sudo $HH_ROOT/kit/invite.sh)"
elif grep -q '^invite_file = .' "$HH_ROOT/ops.conf" 2>/dev/null; then
	say "invites:     on (sudo $HH_ROOT/kit/invite.sh lists them)"
fi
say "logs:        $HH_ROOT/logs/realm.log, journalctl -u hordehearth"
if [ "$problems" = 0 ]; then say "STATUS ok"; else say "STATUS problems=$problems"; fi
