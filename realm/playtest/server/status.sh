#!/usr/bin/env bash
# One look at the friends server: up or down, players online, the certificate's days left, the last backup, the
# DuckDNS name against this PC's internet address, whether the router opened the ports (and the hand steps if not),
# or with HH_REACH=tailscale the Tailscale address and whether Tailscale is up instead of the router, or on a cloud
# machine (HH_CLOUD) the game's ports seen from the machine itself: listening, let in by the firewall (Oracle: the
# iptables rules, which only root may read) and reached at the internet address; and the invite codes. Anyone on the
# PC may run it (sudo for the firewall check):
#   sudo /opt/realm/kit/status.sh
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
else
	mine=$(public_ip)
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
elif [ -n "$HH_CLOUD" ]; then
	# A cloud machine: no router. The game's ports from the host side: the realm listens on them, the host firewall
	# lets them in, and the internet address answers on TCP (that last one goes out and back in through the cloud's
	# network, so its own firewall, Oracle's VCN security list, is in the way too; some clouds do not loop back).
	say "reach:       public cloud ($HH_CLOUD), internet address ${mine:-unknown}, no router (no port opener)"
	tcp_on=$(ss -Hltn "( sport = :$HH_PORT )" 2>/dev/null | grep -c .)
	fields_n=$((HH_FIELDS_LAST - HH_UDP_FIRST + 1))
	udp_on=$(ss -Hlun 2>/dev/null | awk -v a="$HH_UDP_FIRST" -v b="$HH_UDP_LAST" '{ n = split($4, p, ":"); if (p[n] + 0 >= a && p[n] + 0 <= b) c++ } END { print c + 0 }')
	if [ "$tcp_on" -gt 0 ] && [ "$udp_on" -ge "$fields_n" ]; then
		say "listening:   TCP $HH_PORT, UDP $udp_on of $HH_UDP_RANGE (the $fields_n fields' ones at least)"
	else
		say "listening:   TCP $HH_PORT $([ "$tcp_on" -gt 0 ] && echo yes || echo NO), UDP $udp_on of the $fields_n fields' ports: is the realm up? (journalctl -u hordehearth)"
		flag
	fi
	if [ "$HH_CLOUD" = oracle ]; then
		if [ "$(id -u)" != 0 ] && [ -z "${HH_IPTABLES:-}" ]; then
			say "firewall:    run with sudo to check the iptables rules"
		elif oracle_rules_ok; then
			say "firewall:    iptables lets TCP $HH_PORT and UDP $HH_UDP_RANGE in, ahead of the image's REJECT"
		else
			say "firewall:    iptables does NOT let the game in ahead of the REJECT: run the install again (sudo iptables -L INPUT -n --line-numbers)"
			flag
		fi
	fi
	if [ -n "$mine" ] && [ "$tcp_on" -gt 0 ]; then
		if timeout 4 bash -c "exec 3<>/dev/tcp/$mine/$HH_PORT" 2>/dev/null; then
			say "outside:     TCP $HH_PORT answers at $mine"
		else
			# Not counted as a problem: a cloud that does not loop back fails this with everything right.
			say "outside:     TCP $HH_PORT does not answer at $mine from here: the cloud's firewall (Oracle: the VCN security list,"
			say "             README.md, Server on Oracle Cloud) may lack the rules; try from home: nc -vz $HH_DOMAIN $HH_PORT"
		fi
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
