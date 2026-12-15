#!/usr/bin/env bash
# Horde & Hearth friends server: installs or updates the realm on this Linux PC (Ubuntu or Debian, systemd), run as root:
#   sudo ./install.sh --domain=NAME.duckdns.org [--email=YOU@EXAMPLE.COM] [--reach=public|tailscale] [--cloud=oracle|direct]
#                     [--enable-ufw] [--dry-run]
# What it does (README.md has the whole story):
#   1. settings: /etc/hordehearth/kit.conf (made from kit.conf.example the first time; --domain/--email/--reach fill
#      it and are kept for the next runs). --reach=tailscale: friends come in over Tailscale, not through the router.
#      --cloud=oracle: an Oracle Cloud machine (README.md, Server on Oracle Cloud): no router, the ports go into its
#      iptables rules instead of ufw. --cloud=direct: any other machine with its internet address on itself (found on
#      its own too); --cloud= (empty) goes back to a home PC behind a router
#   2. the account HH_USER and HH_ROOT; the realm's programs from host/ beside this script (a first install copies the
#      whole host folder, an update installs and switches to the new release: the store and backups are kept)
#   3. ops.conf: public name, certificate, ports, the public flood limits, invite codes (the first one is made and
#      printed when the file has none; kit/invite.sh makes more)
#   4. systemd: hordehearth.service (starts on boot, restarts on a crash, stops gracefully), hordehearth-portmap.service
#      (opens the ports on the router by UPnP or NAT-PMP while the realm runs) and four timers: DuckDNS every 5 min,
#      certificate renewal daily, apply a renewed certificate when nobody plays, nightly drill and copy
#   5. acme.sh (pinned), then, if the DuckDNS token file exists: the DuckDNS update and the first certificate
#   6. the firewall (ufw): allow TCP HH_PORT and the UDP range (on tailscale0 only with --reach=tailscale), nothing
#      else; --enable-ufw also switches ufw on. On Oracle Cloud: iptables ACCEPT rules before the image's REJECT,
#      saved with netfilter-persistent
#   7. starts (or restarts) the realm once a certificate is there
# --dry-run prints every change instead of making it (it still reads this folder and the settings).
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
domain="" email="" reach="" cloud="-" enable_ufw=0 pkg="$here/host"
for arg in "$@"; do
	case "$arg" in
	--domain=*) domain="${arg#*=}" ;;
	--email=*) email="${arg#*=}" ;;
	--enable-ufw) enable_ufw=1 ;;
	--dry-run) HH_DRY=1 ;;
	--package=*) pkg="${arg#*=}" ;;
	--reach=*) reach="${arg#*=}" ;;
	--cloud=*) cloud="${arg#*=}" ;;
	-h | --help) sed -n '2,23p' "$0"; exit 0 ;;
	*) die "unknown argument $arg (try --help)" ;;
	esac
done
export HH_DRY
case "$reach" in "" | public | tailscale) ;; *) die "--reach must be public or tailscale, got '$reach'" ;; esac
case "$cloud" in - | "" | oracle | direct) ;; *) die "--cloud must be oracle or direct (or empty for a home PC), got '$cloud'" ;; esac
[ "$cloud" = oracle ] && [ "$enable_ufw" = 1 ] && die "--enable-ufw is not for Oracle Cloud: its image keeps its own iptables rules (ufw would fight them)"
[ "$HH_DRY" = 1 ] || [ "$(id -u)" = 0 ] || die "run it as root: sudo $0 $*"
[ "$HH_DRY" = 1 ] || command -v systemctl >/dev/null || die "this PC has no systemd"
{ [ -f "$pkg/current" ] && [ -d "$pkg/releases" ]; } || die "no host package at $pkg (it comes in the server download beside this script)"
version=$(cat "$pkg/current")
[ -x "$pkg/releases/$version/realm-ops" ] || die "the host package at $pkg has no releases/$version/realm-ops"
for tool in curl openssl ss awk runuser; do
	command -v "$tool" >/dev/null && continue
	[ "$HH_DRY" = 1 ] || die "$tool is missing (sudo apt install curl openssl iproute2)"
	say "DRY note: $tool is missing on this PC (a real install stops here)"
done

# 1. Settings.
step() { say ""; say "== $*"; }
step "settings ($HH_CONF)"
if [ ! -f "$HH_CONF" ]; then
	[ -n "$domain" ] || die "first install: give --domain=NAME.duckdns.org (README.md step 1)"
	run mkdir -p "$(dirname "$HH_CONF")"
	if [ "$HH_DRY" = 1 ]; then
		say "DRY write $HH_CONF from kit.conf.example with HH_DOMAIN=$domain HH_EMAIL=$email"
		HH_CONF="$here/kit.conf.example"
	else
		sed -e "s|^HH_DOMAIN=.*|HH_DOMAIN=$domain|" -e "s|^HH_EMAIL=.*|HH_EMAIL=$email|" "$here/kit.conf.example" >"$HH_CONF"
		chmod 644 "$HH_CONF"
	fi
elif [ -n "$domain$email" ]; then
	[ -n "$domain" ] && run sed -i "s|^HH_DOMAIN=.*|HH_DOMAIN=$domain|" "$HH_CONF"
	[ -n "$email" ] && run sed -i "s|^HH_EMAIL=.*|HH_EMAIL=$email|" "$HH_CONF"
fi
if [ -n "$reach" ]; then
	# Kept in kit.conf, so a later run without --reach (an update) stays on it. A kit.conf from before HH_REACH gets
	# the line added.
	if [ "$HH_DRY" = 1 ]; then
		say "DRY kit.conf HH_REACH=$reach"
	elif grep -q '^HH_REACH=' "$HH_CONF"; then
		sed -i "s|^HH_REACH=.*|HH_REACH=$reach|" "$HH_CONF"
	else
		printf '\n# How friends reach this PC: public (the router) or tailscale (kit.conf.example says more).\nHH_REACH=%s\n' "$reach" >>"$HH_CONF"
	fi
fi
if [ "$cloud" != - ]; then
	# The same for HH_CLOUD (kit.conf.example says more).
	if [ "$HH_DRY" = 1 ]; then
		say "DRY kit.conf HH_CLOUD=$cloud"
	elif grep -q '^HH_CLOUD=' "$HH_CONF"; then
		sed -i "s|^HH_CLOUD=.*|HH_CLOUD=$cloud|" "$HH_CONF"
	else
		printf '\n# A cloud machine with its own internet address: oracle or direct; empty for a home PC (kit.conf.example says more).\nHH_CLOUD=%s\n' "$cloud" >>"$HH_CONF"
	fi
fi
load_conf
[ "$HH_DRY" = 1 ] && [ -n "$domain" ] && HH_DOMAIN="$domain"
if [ "$HH_DRY" = 1 ] && [ -n "$reach" ]; then
	HH_REACH="$reach"
	HH_PORTMAP_ON="$HH_PORTMAP"
	[ "$reach" = tailscale ] && HH_PORTMAP_ON=no
fi
if [ "$HH_DRY" = 1 ] && [ "$cloud" != - ]; then
	HH_CLOUD="$cloud"
	[ -n "$cloud" ] && HH_PORTMAP_ON=no
fi
[ -n "$HH_CLOUD" ] && [ "$HH_REACH" = tailscale ] && die "--cloud=$HH_CLOUD needs --reach=public (a cloud machine has its own internet address)"
if [ "$HH_REACH" = public ] && [ -z "$HH_CLOUD" ]; then
	# A machine that holds its internet address itself has no router in front: nothing for the port opener to do.
	pub=$(public_ip)
	if has_own_ip "$pub"; then
		say "this PC holds its internet address $pub itself (no router in front): no port opener; kit.conf HH_CLOUD=direct"
		HH_CLOUD=direct
		HH_PORTMAP_ON=no
		if [ "$HH_DRY" != 1 ]; then
			if grep -q '^HH_CLOUD=' "$HH_CONF"; then
				sed -i "s|^HH_CLOUD=.*|HH_CLOUD=direct|" "$HH_CONF"
			else
				printf '\n# A cloud machine with its own internet address: oracle or direct; empty for a home PC (kit.conf.example says more).\nHH_CLOUD=direct\n' >>"$HH_CONF"
			fi
		fi
	fi
fi
say "name $HH_DOMAIN, folder $HH_ROOT, account $HH_USER, TCP $HH_PORT, UDP $HH_UDP_FIRST-$HH_UDP_LAST, reach $HH_REACH${HH_CLOUD:+ cloud $HH_CLOUD}"
ts_ip=""
if [ "$HH_REACH" = tailscale ]; then
	ts_ip=$(tailscale_ip)
	if [ -z "$ts_ip" ]; then
		[ "$HH_DRY" = 1 ] || die "reach=tailscale but Tailscale is not up on this PC: install it (curl -fsSL https://tailscale.com/install.sh | sh), sudo tailscale up, then run this again"
		say "DRY note: Tailscale is not up on this PC (a real install stops here)"
		ts_ip="100.x.y.z"
	fi
	say "Tailscale: this PC is $ts_ip; $HH_DOMAIN will point there"
fi

# 2. Account, folders, programs.
step "account and folders"
if ! id "$HH_USER" >/dev/null 2>&1; then
	run useradd --system --home-dir "$HH_ROOT" --shell /usr/sbin/nologin "$HH_USER"
fi
run mkdir -p "$HH_ROOT"
if [ -f "$HH_TOKEN_FILE" ]; then
	# Only root and the server's account may read the token.
	run chown "root:$HH_USER" "$HH_TOKEN_FILE"
	run chmod 640 "$HH_TOKEN_FILE"
fi
step "programs (release $version)"
was_running=0
systemctl is-active --quiet hordehearth.service 2>/dev/null && was_running=1
if [ ! -f "$HH_ROOT/current" ]; then
	run cp -a "$pkg/." "$HH_ROOT/"
	run mkdir -p "$HH_ROOT/data" "$HH_ROOT/backups" "$HH_ROOT/logs"
else
	old=$(cat "$HH_ROOT/current")
	if [ "$old" = "$version" ]; then
		say "release $version is installed already"
	else
		# install copies the release folder in; switch takes a verified backup of the store first and refuses a
		# release that cannot read it (docs/realm/ops.md, Release and rollback). The store and backups stay.
		[ -d "$HH_ROOT/releases/$version" ] || run "$pkg/releases/$version/realm-ops" install "$pkg/releases/$version" --root="$HH_ROOT"
		run chown -R "$HH_USER:$HH_USER" "$HH_ROOT/releases/$version"
		as_user "$HH_ROOT/releases/$version/realm-ops" switch "$version" --root="$HH_ROOT" || die "switch to $version refused (the realm keeps $old)"
	fi
	# The scripts beside ops.conf come with the package; ops.conf itself is kept.
	for f in "$pkg"/*; do
		case "$(basename "$f")" in ops.conf | current | previous | releases | data | backups | logs) ;; *) run cp -a "$f" "$HH_ROOT/" ;; esac
	done
fi
run mkdir -p "$HH_ROOT/kit" "$HH_TLS_DIR"
run cp -a "$here/lib.sh" "$here/duckdns.sh" "$here/cert.sh" "$here/cert-apply.sh" "$here/nightly.sh" "$here/prestart.sh" "$here/status.sh" "$here/invite.sh" "$here/README.md" "$HH_ROOT/kit/"
[ -n "$HH_BACKUP_COPY_DIR" ] && run mkdir -p "$HH_BACKUP_COPY_DIR" && run chown "$HH_USER:$HH_USER" "$HH_BACKUP_COPY_DIR"

# 3. ops.conf.
step "ops.conf"
gateway="$pkg/releases/$version/realm-gateway"
conf="$HH_ROOT/ops.conf"
[ "$HH_DRY" = 1 ] && [ ! -f "$conf" ] && conf="$pkg/ops.conf"
configure_ops "$conf" "$gateway"
if [ "$HH_INVITES" = 1 ]; then
	say "invite codes: on ($HH_INVITE_FILE)"
	if ! invite_codes "$HH_INVITE_FILE" | grep -q .; then
		first=$(new_invite_code)
		if [ "$HH_DRY" = 1 ]; then
			say "DRY write $HH_INVITE_FILE with a first invite code"
		else
			mkdir -p "$(dirname "$HH_INVITE_FILE")"
			printf '# Invite codes, one a line: a new account needs one (kit/invite.sh new | remove CODE).\n%s\n' "$first" >"$HH_INVITE_FILE"
			chmod 640 "$HH_INVITE_FILE"
			say "FIRST INVITE CODE: $first   (send it to your friends; sudo $HH_ROOT/kit/invite.sh new makes more)"
		fi
	else
		say "invite codes: $(invite_codes "$HH_INVITE_FILE" | grep -c .) kept (sudo $HH_ROOT/kit/invite.sh lists them)"
	fi
else
	say "invite codes: this release's gateway has no --invite-file yet; the next install after it does turns them on"
fi
run chown -R "$HH_USER:$HH_USER" "$HH_ROOT"
run chmod 700 "$HH_TLS_DIR" "$HH_ROOT/data"
run chmod 755 "$HH_ROOT" "$HH_ROOT/kit"

# 4. systemd.
step "systemd units"
for unit in "$here"/systemd/*; do
	name=$(basename "$unit")
	if [ "$HH_DRY" = 1 ]; then
		say "DRY write /etc/systemd/system/$name"
	else
		render_unit "$unit" >"/etc/systemd/system/$name"
	fi
done
run systemctl daemon-reload
run systemctl enable hordehearth.service hordehearth-duckdns.timer hordehearth-cert.timer hordehearth-cert-apply.timer hordehearth-nightly.timer
run systemctl start hordehearth-duckdns.timer hordehearth-cert.timer hordehearth-cert-apply.timer hordehearth-nightly.timer
if [ "$HH_PORTMAP_ON" = yes ]; then
	run systemctl enable hordehearth-portmap.service
else
	run systemctl disable --now hordehearth-portmap.service
fi

# 5. acme.sh and the certificate.
step "certificate (Let's Encrypt through DuckDNS)"
if [ ! -x "$HH_ACME_HOME/acme.sh" ]; then
	src=/tmp/hordehearth-acme
	[ "$HH_DRY" = 1 ] || src=$(mktemp -d)
	run curl -fsSL -o "$src/acme.tar.gz" "https://github.com/acmesh-official/acme.sh/archive/refs/tags/$HH_ACME_VERSION.tar.gz"
	run tar -xzf "$src/acme.tar.gz" -C "$src"
	run chown -R "$HH_USER:$HH_USER" "$src"
	args=(--install --home "$HH_ACME_HOME" --config-home "$HH_ACME_HOME/data" --nocron --noprofile)
	[ -n "$HH_EMAIL" ] && args+=(--accountemail "$HH_EMAIL")
	# acme.sh installs from its own folder.
	if [ "$HH_DRY" = 1 ]; then
		say "DRY (cd $src/acme.sh-$HH_ACME_VERSION && runuser -u $HH_USER -- ./acme.sh ${args[*]})"
	else
		(cd "$src/acme.sh-$HH_ACME_VERSION" && runuser -u "$HH_USER" -- env HOME="$HH_ROOT" ./acme.sh "${args[@]}") || die "acme.sh did not install"
	fi
	run rm -rf "$src"
fi
token_ok=0
[ -r "$HH_TOKEN_FILE" ] && token_ok=1
if [ "$token_ok" = 1 ]; then
	as_user "$HH_ROOT/kit/duckdns.sh" || say "WARNING: the DuckDNS update failed (see above); the certificate needs the token to be right"
	if [ ! -f "$HH_CERT" ]; then
		as_user env HOME="$HH_ROOT" "$HH_ROOT/kit/cert.sh" issue || die "no certificate yet: fix the message above and run install.sh again"
	else
		say "certificate there, $(cert_days_left "$HH_CERT") days left (renewed by hordehearth-cert.timer)"
	fi
else
	say "no DuckDNS token in $HH_TOKEN_FILE yet: README.md step 2, then run install.sh again"
fi

# 6. Firewall.
if [ "$HH_CLOUD" = oracle ]; then
	step "firewall (iptables, Oracle Cloud)"
	# Oracle's Ubuntu image rejects everything but SSH (/etc/iptables/rules.v4, last rule of INPUT a REJECT). The
	# game's rules go in just before that REJECT (taken out first, so a second run does not add them twice) and are
	# saved so they come back on boot. The cloud's own firewall, the VCN security list, is opened in the Oracle
	# console (README.md, Server on Oracle Cloud).
	while IFS= read -r rule; do
		read -ra spec <<<"$rule"
		if [ "$HH_DRY" = 1 ]; then
			say "DRY iptables -I INPUT <before the first REJECT> $rule"
			continue
		fi
		while ipt -C INPUT "${spec[@]}" 2>/dev/null; do ipt -D INPUT "${spec[@]}" || break; done
		at=$(first_reject)
		if [ -n "$at" ]; then ipt -I INPUT "$at" "${spec[@]}"; else ipt -A INPUT "${spec[@]}"; fi || die "iptables refused: $rule"
	done < <(oracle_rules)
	if [ "$HH_DRY" = 1 ]; then
		say "DRY netfilter-persistent save"
	elif command -v netfilter-persistent >/dev/null; then
		netfilter-persistent save >/dev/null 2>&1 || die "netfilter-persistent save failed: the rules hold until a reboot"
	else
		{ mkdir -p /etc/iptables && iptables-save >/etc/iptables/rules.v4; } || die "could not save the rules to /etc/iptables/rules.v4"
		say "no netfilter-persistent: saved to /etc/iptables/rules.v4 (sudo apt install iptables-persistent loads it on boot)"
	fi
	if [ "$HH_DRY" != 1 ]; then
		oracle_rules_ok || die "the game's iptables rules are not ahead of the REJECT: sudo iptables -L INPUT -n --line-numbers"
		say "iptables: TCP $HH_PORT and UDP $HH_UDP_RANGE let in (saved for the next boot); ufw is left off"
	fi
else
	step "firewall (ufw)"
	if command -v ufw >/dev/null || [ "$HH_DRY" = 1 ]; then
		if [ "$HH_REACH" = tailscale ]; then
			# Only players on Tailscale come in; the rules of a public install before are taken away.
			run ufw allow in on tailscale0 to any port "$HH_PORT" proto tcp comment "Horde and Hearth gateway (Tailscale)"
			run ufw allow in on tailscale0 to any port "$HH_UDP_FIRST:$HH_UDP_LAST" proto udp comment "Horde and Hearth fields (Tailscale)"
			if [ "$HH_DRY" = 1 ]; then
				say "DRY ufw delete allow $HH_PORT/tcp and $HH_UDP_FIRST:$HH_UDP_LAST/udp (the public rules, if there)"
			else
				ufw delete allow "$HH_PORT/tcp" >/dev/null 2>&1 || true
				ufw delete allow "$HH_UDP_FIRST:$HH_UDP_LAST/udp" >/dev/null 2>&1 || true
			fi
		else
			run ufw allow "$HH_PORT/tcp" comment "Horde and Hearth gateway"
			run ufw allow "$HH_UDP_FIRST:$HH_UDP_LAST/udp" comment "Horde and Hearth fields"
		fi
		if [ "$HH_DRY" = 1 ]; then
			[ "$enable_ufw" = 1 ] && say "DRY ufw --force enable (and ufw allow OpenSSH when ssh runs)"
		elif ufw status 2>/dev/null | grep -q "Status: active"; then
			say "ufw is on; the game's ports are open"
		elif [ "$enable_ufw" = 1 ]; then
			# Keep a remote login working if this PC has one.
			systemctl is-active --quiet ssh 2>/dev/null && run ufw allow OpenSSH
			run ufw --force enable
		else
			say "ufw is off: the rules are added and wait. Switch it on with: sudo ufw enable (or run install.sh --enable-ufw)"
		fi
	else
		say "no ufw on this PC (sudo apt install ufw, then run install.sh again): nothing changed"
	fi
fi

# 7. Start.
step "start"
if [ "$HH_DRY" = 1 ] || [ -f "$HH_CERT" ]; then
	if [ "$was_running" = 1 ]; then
		run systemctl restart hordehearth.service
	else
		run systemctl start hordehearth.service
	fi
	say "the realm runs: $HH_ROOT/kit/status.sh"
	if [ "$HH_PORTMAP_ON" = yes ] && [ "$HH_DRY" != 1 ]; then
		# The router answers within seconds; show what it said.
		for _ in $(seq 1 20); do [ -f "$HH_PORTMAP_STATUS" ] && break; sleep 1; done
		say "router: $(grep -m1 '^state=' "$HH_PORTMAP_STATUS" 2>/dev/null | cut -d= -f2 || echo 'no answer yet') (journalctl -u hordehearth-portmap)"
	fi
else
	say "the realm starts once the certificate is there (it refuses to run without one)"
fi
say ""
if [ "$HH_CLOUD" = oracle ]; then
	say "Oracle Cloud: this VM's firewall lets the game in. The cloud's own firewall must too: the VCN's default security list"
	say "needs ingress rules for TCP $HH_PORT and UDP $HH_UDP_RANGE from 0.0.0.0/0 (README.md, Server on Oracle Cloud)."
elif [ -n "$HH_CLOUD" ]; then
	say "Cloud: no router. Let TCP $HH_PORT and UDP $HH_UDP_RANGE in at the provider's firewall too, if it has one."
elif [ "$HH_REACH" = tailscale ]; then
	say "Tailscale: $HH_DOMAIN points at this PC's Tailscale address $ts_ip; the router is left alone. Share this PC with each"
	say "friend in the Tailscale admin console (Share); every player, home PCs too, runs Tailscale (README.md, Friends over Tailscale)."
elif [ "$HH_PORTMAP" = yes ]; then
	say "Router: the server opens TCP $HH_PORT and UDP $HH_UDP_RANGE on it itself (UPnP); $HH_ROOT/kit/status.sh says if the router allowed it."
else
	say "Router: forward TCP $HH_PORT and UDP $HH_UDP_RANGE to this PC's local address ($(hostname -I 2>/dev/null | awk '{ print $1 }'))."
fi
say "INSTALL ok $HH_DOMAIN release $version"
