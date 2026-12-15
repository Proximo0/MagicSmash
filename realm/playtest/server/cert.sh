#!/usr/bin/env bash
# The server's TLS certificate: a free Let's Encrypt certificate for HH_DOMAIN, proven through DuckDNS's DNS (a TXT
# record set with the DuckDNS token: the DNS-01 challenge), so no web server and no port 80 are needed. acme.sh does the
# work; it lives in HH_ROOT/acme and runs as the server's account.
#   cert.sh issue     the first certificate (install.sh runs it once the token is there), copied to HH_ROOT/tls
#   cert.sh renew     what hordehearth-cert.timer runs daily: renews when 30 days or fewer are left
#   cert.sh show      the certificate's name and end date
#   --dry-run         prints the acme.sh commands instead
# A renewed certificate is copied to HH_ROOT/tls and marked (tls/renewed); cert-apply.sh restarts the realm with it when
# nobody is playing (the old one stays valid for 30 more days, so there is no hurry).
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
cmd="${1:-renew}"
[ "${2:-}" = --dry-run ] || [ "${1:-}" = --dry-run ] && HH_DRY=1
[ "$cmd" = --dry-run ] && cmd=renew
load_conf
acme="$HH_ACME_HOME/acme.sh"
[ "$HH_DRY" = 1 ] || [ -x "$acme" ] || die "acme.sh is not in $HH_ACME_HOME: run install.sh"
a=("$acme" --home "$HH_ACME_HOME" --config-home "$HH_ACME_HOME/data" --server letsencrypt)

install_cert() {
	# acme.sh copies the key and the full chain into tls/ and runs the reload command after every new certificate.
	run "${a[@]}" --install-cert -d "$HH_DOMAIN" --ecc \
		--key-file "$HH_KEY" --fullchain-file "$HH_CERT" \
		--reloadcmd "chmod 600 '$HH_KEY'; touch '$HH_TLS_DIR/renewed'"
}

case "$cmd" in
issue)
	[ -r "$HH_TOKEN_FILE" ] || die "no DuckDNS token: put it in $HH_TOKEN_FILE (README.md, step 2)"
	if [ "$HH_DRY" = 1 ]; then
		say "DRY DuckDNS_Token=<from $HH_TOKEN_FILE> ${a[*]} --issue --dns dns_duckdns -d $HH_DOMAIN --keylength ec-256"
	else
		token=$(tr -d ' \r\n' <"$HH_TOKEN_FILE")
		# acme.sh keeps the token in its own data folder (readable by this account only) for the renewals.
		code=0
		DuckDNS_Token="$token" "${a[@]}" --issue --dns dns_duckdns -d "$HH_DOMAIN" --keylength ec-256 || code=$?
		# 2 is "the certificate is still good, nothing to do".
		[ "$code" = 0 ] || [ "$code" = 2 ] || die "acme.sh could not get a certificate for $HH_DOMAIN (exit $code; is the token right?)"
	fi
	install_cert
	say "cert ok $HH_DOMAIN"
	;;
renew)
	# --cron renews every certificate with 30 days or fewer left and runs its reload command.
	run "${a[@]}" --cron
	;;
show)
	if [ -f "$HH_CERT" ]; then
		say "$(openssl x509 -noout -subject -enddate -in "$HH_CERT")"
		say "days left: $(cert_days_left "$HH_CERT")"
	else
		say "no certificate yet at $HH_CERT"
	fi
	;;
*) die "cert.sh issue | renew | show [--dry-run]" ;;
esac
