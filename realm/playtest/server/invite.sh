#!/usr/bin/env bash
# The friends server's invite codes (a new account needs one; the realm reads the file at each sign-up, so a change
# counts at once, no restart). Run as root (sudo) or as the server's account:
#   sudo /opt/realm/kit/invite.sh            list the codes
#   sudo /opt/realm/kit/invite.sh new        add a fresh code and print it (send it to a friend)
#   sudo /opt/realm/kit/invite.sh remove CODE
# One code may be shared by many friends; remove it once they all have accounts (their accounts stay).
#   sudo /opt/realm/kit/invite.sh password NAME
#                                            a friend forgot her password: her next sign-in sets a new one
#                                            (realm-gateway admin reset-password; docs/realm/ops.md, Friends server login)
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
load_conf
f="$HH_INVITE_FILE"
[ -w "$f" ] || [ -w "$(dirname "$f")" ] || die "cannot write $f: run it with sudo"
case "${1:-list}" in
list)
	if [ -s "$f" ] && invite_codes "$f" | grep -q .; then invite_codes "$f"; else say "no invite codes (add one: $0 new)"; fi
	;;
new)
	code=$(new_invite_code)
	printf '%s\n' "$code" >>"$f"
	[ "$(id -u)" = 0 ] && chown "$HH_USER:$HH_USER" "$f"
	chmod 640 "$f"
	say "INVITE $code"
	;;
remove)
	code="${2:?invite.sh remove CODE}"
	invite_codes "$f" | grep -qxF -- "$code" || die "no such code: $code"
	tmp=$(mktemp)
	grep -vxF -- "$code" "$f" >"$tmp"
	cat "$tmp" >"$f"
	rm -f "$tmp"
	say "removed $code"
	;;
password)
	name="${2:?invite.sh password NAME}"
	port=$(awk -F' = ' '$1 == "admin_port" { print $2 }' "$HH_ROOT/ops.conf" 2>/dev/null)
	gw="$(release_dir)/realm-gateway"
	[ -x "$gw" ] || die "no realm-gateway in $(release_dir)"
	as_user "$gw" admin --connect="127.0.0.1:${port:-7701}" --token-file="$HH_ROOT/data/realm.db.admin" reset-password "$name"
	;;
*) sed -n '2,11p' "$0"; exit 2 ;;
esac
