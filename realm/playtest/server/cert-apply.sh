#!/usr/bin/env bash
# Restarts the realm on a renewed certificate (the gateway reads it when it starts). Run by hordehearth-cert-apply.timer
# every 10 minutes, as root: it does something only when cert.sh marked tls/renewed, and then waits for a moment
# when nobody is connected, at most 6 hours (a stop banks every hero in a field first, so even then nothing is lost).
#   cert-apply.sh [--dry-run]
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
[ "${1:-}" = --dry-run ] && HH_DRY=1
load_conf
mark="$HH_TLS_DIR/renewed"
[ -f "$mark" ] || exit 0
online=$(ss -Htn state established "( sport = :$HH_PORT )" 2>/dev/null | grep -c .)
age=$(($(date +%s) - $(stat -c %Y "$mark")))
if [ "$online" -gt 0 ] && [ "$age" -lt 21600 ]; then
	say "cert-apply: a new certificate waits; $online connected, trying again later"
	exit 0
fi
run systemctl restart hordehearth.service
run rm -f "$mark"
say "cert-apply: the realm restarted on the new certificate ($online were connected)"
