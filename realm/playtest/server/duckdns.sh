#!/usr/bin/env bash
# Tells DuckDNS this PC's current internet address, so HH_DOMAIN keeps pointing here when the provider changes it.
# Run every 5 minutes by hordehearth-duckdns.timer. The token is read from HH_TOKEN_FILE (never from git or the
# command line, so it does not show in `ps`). DuckDNS works the address out from where the call comes from.
#   duckdns.sh [--dry-run]       HH_DUCKDNS_URL overrides the address of DuckDNS's update call (the kit's test).
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
[ "${1:-}" = --dry-run ] && HH_DRY=1
load_conf
url="${HH_DUCKDNS_URL:-https://www.duckdns.org/update}"
[ -r "$HH_TOKEN_FILE" ] || die "no DuckDNS token: put it in $HH_TOKEN_FILE (README.md, step 2)"
token=$(tr -d ' \r\n' <"$HH_TOKEN_FILE")
[[ "$token" =~ ^[0-9a-fA-F-]{20,64}$ ]] || die "$HH_TOKEN_FILE does not hold a DuckDNS token (it looks like 8-4-4-4-12 hex digits)"
if [ "$HH_DRY" = 1 ]; then
	say "DRY curl $url?domains=$HH_SUB&token=<from $HH_TOKEN_FILE>"
	exit 0
fi
# The token goes in through a config on stdin, not the command line.
answer=$(printf 'url = "%s?domains=%s&token=%s&ip="\n' "$url" "$HH_SUB" "$token" | curl -fsS --max-time 30 -K - 2>&1) || die "DuckDNS did not answer: $answer"
case "$answer" in
OK*) say "duckdns ok $HH_DOMAIN" ;;
*) die "DuckDNS said '$answer' (KO means the name or the token is wrong)" ;;
esac
