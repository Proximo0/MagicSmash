#!/usr/bin/env bash
# One look at the friends server: up or down, players online, the certificate's days left, the last backup, the
# DuckDNS name against this PC's internet address, and the ports to forward. Anyone on the PC may run it:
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
	say "certificate: none yet ($HH_CERT): README.md step 4"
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
mine=$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null)
if [ -z "$dns" ]; then
	say "duckdns:     $HH_DOMAIN does not resolve: README.md step 2"
	flag
elif [ -n "$mine" ] && [ "$dns" != "$mine" ]; then
	say "duckdns:     $HH_DOMAIN is $dns but this PC is $mine on the internet (the updater runs every 5 min)"
	flag
else
	say "duckdns:     $HH_DOMAIN is $dns"
fi
say "router:      forward TCP $HH_PORT and UDP $HH_UDP_FIRST-$HH_UDP_LAST to this PC"
say "logs:        $HH_ROOT/logs/realm.log, journalctl -u hordehearth"
if [ "$problems" = 0 ]; then say "STATUS ok"; else say "STATUS problems=$problems"; fi
