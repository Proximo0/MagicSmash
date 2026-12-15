#!/usr/bin/env bash
# Horde & Hearth friends server: installs or updates the realm on this Linux PC (Ubuntu or Debian, systemd), run as root:
#   sudo ./install.sh --domain=NAME.duckdns.org [--email=YOU@EXAMPLE.COM] [--reach=public|tailscale|playit] [--enable-ufw] [--dry-run]
# What it does (README.md has the whole story):
#   1. settings: /etc/hordehearth/kit.conf (made from kit.conf.example the first time; --domain/--email/--reach fill
#      it and are kept for the next runs). --reach=tailscale: friends come in over Tailscale, not through the router;
#      --reach=playit: through two playit.gg tunnels (TCP and UDP), friends need nothing (README.md, Friends behind
#      CGNAT: playit.gg); the playit agent is installed from playit's own apt repository as playit.service
#   2. the account HH_USER and HH_ROOT; the realm's programs from host/ beside this script (a first install copies the
#      whole host folder, an update installs and switches to the new release: the store and backups are kept)
#   3. ops.conf: public name, certificate, ports, the public flood limits, invite codes (the first one is made and
#      printed when the file has none; kit/invite.sh makes more)
#   4. systemd: hordehearth.service (starts on boot, restarts on a crash, stops gracefully), hordehearth-portmap.service
#      (opens the ports on the router by UPnP or NAT-PMP while the realm runs) and four timers: DuckDNS every 5 min,
#      certificate renewal daily, apply a renewed certificate when nobody plays, nightly drill and copy
#   5. acme.sh (pinned), then, if the DuckDNS token file exists: the DuckDNS update and the first certificate
#   6. the firewall (ufw): allow TCP HH_PORT and UDP HH_FIELD_PORT (on tailscale0 only with --reach=tailscale, from
#      the home network only with --reach=playit), nothing else; --enable-ufw also switches ufw on
#   7. starts (or restarts) the realm once a certificate is there
# --dry-run prints every change instead of making it (it still reads this folder and the settings).
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
domain="" email="" reach="" enable_ufw=0 pkg="$here/host"
for arg in "$@"; do
	case "$arg" in
	--domain=*) domain="${arg#*=}" ;;
	--email=*) email="${arg#*=}" ;;
	--enable-ufw) enable_ufw=1 ;;
	--dry-run) HH_DRY=1 ;;
	--package=*) pkg="${arg#*=}" ;;
	--reach=*) reach="${arg#*=}" ;;
	-h | --help) sed -n '2,21p' "$0"; exit 0 ;;
	*) die "unknown argument $arg (try --help)" ;;
	esac
done
export HH_DRY
case "$reach" in "" | public | tailscale | playit) ;; *) die "--reach must be public, tailscale or playit, got '$reach'" ;; esac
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
		printf '\n# How friends reach this PC: public (the router), tailscale or playit (kit.conf.example says more).\nHH_REACH=%s\n' "$reach" >>"$HH_CONF"
	fi
fi
load_conf
[ "$HH_DRY" = 1 ] && [ -n "$domain" ] && HH_DOMAIN="$domain"
if [ "$HH_DRY" = 1 ] && [ -n "$reach" ]; then
	HH_REACH="$reach"
	HH_PORTMAP_ON="$HH_PORTMAP"
	[ "$reach" = public ] || HH_PORTMAP_ON=no
fi
say "name $HH_DOMAIN, folder $HH_ROOT, account $HH_USER, TCP $HH_PORT, UDP $HH_FIELD_PORT, reach $HH_REACH"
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
lan=""
if [ "$HH_REACH" = playit ]; then
	lan=$(lan_ip)
	say "playit.gg: friends come in through its tunnels; $HH_DOMAIN will point at this PC's home address ${lan:-(none found)}"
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
run cp -a "$here/lib.sh" "$here/duckdns.sh" "$here/cert.sh" "$here/cert-apply.sh" "$here/nightly.sh" "$here/prestart.sh" "$here/status.sh" "$here/invite.sh" "$here/set-public.sh" "$here/README.md" "$HH_ROOT/kit/"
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

# 5b. The playit.gg agent (free; the official package from playit's own apt repository, as playit.gg/support/run-on-linux
# shows it): it keeps an outgoing connection to playit.gg and hands what comes in on the tunnels to this PC's ports.
if [ "$HH_REACH" = playit ]; then
	step "playit.gg agent"
	if [ "$(playit_state)" = missing ]; then
		if [ "$HH_DRY" = 1 ]; then
			say "DRY curl -SsL https://playit-cloud.github.io/ppa/key.gpg | gpg --dearmor > /etc/apt/trusted.gpg.d/playit.gpg"
			say "DRY write /etc/apt/sources.list.d/playit-cloud.list (deb [signed-by=/etc/apt/trusted.gpg.d/playit.gpg] https://playit-cloud.github.io/ppa/data ./)"
			say "DRY apt-get update && apt-get install -y playit"
		else
			command -v apt-get >/dev/null || die "the playit agent comes from an apt repository and this PC has no apt-get (playit.gg/download for others)"
			command -v gpg >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -qq gpg >/dev/null || die "gpg is missing (sudo apt install gpg)"
			curl -fsSL https://playit-cloud.github.io/ppa/key.gpg | gpg --dearmor >/etc/apt/trusted.gpg.d/playit.gpg || die "could not fetch playit's package key"
			echo "deb [signed-by=/etc/apt/trusted.gpg.d/playit.gpg] https://playit-cloud.github.io/ppa/data ./" >/etc/apt/sources.list.d/playit-cloud.list
			if ! DEBIAN_FRONTEND=noninteractive apt-get update -qq || ! DEBIAN_FRONTEND=noninteractive apt-get install -y -qq playit >/dev/null; then
				die "apt-get install playit failed"
			fi
		fi
	else
		say "the playit agent is installed ($(playit_state))"
	fi
	run systemctl enable --now playit.service
	claim=$(playit_claim_link)
	say ""
	say "PLAYIT, once: tie this PC's agent to your free playit.gg account."
	if [ -n "$claim" ]; then
		say "  Open this link in a browser, sign up or log in, and press Claim:  $claim"
	else
		say "  Run: sudo playit setup   (it prints a link: open it in a browser, sign up or log in, press Claim; then Ctrl+C)"
	fi
	say "Then make two tunnels on playit.gg (Tunnels, Add tunnel), both to this PC (local address 127.0.0.1):"
	say "  1. UDP, local port $HH_FIELD_PORT   (every field: the game's moves)"
	say "  2. TCP, local port $HH_PORT   (the login, towns, chat; TLS end to end, playit cannot read it)"
	say "  (On the free plan plain TCP may be marked Premium: pick a TCP game type such as Minecraft Java instead; it only"
	say "  carries bytes. Or playit Premium.) Each tunnel shows an address like name.gl.at.ply.gg:41234. Then:"
	say "  sudo $HH_ROOT/kit/set-public.sh --tcp=TCP_TUNNEL_ADDRESS --udp=UDP_TUNNEL_ADDRESS"
	if [ -n "$HH_TUNNEL_TCP$HH_TUNNEL_UDP" ]; then
		say "tunnels set: TCP ${HH_TUNNEL_TCP:-none} UDP ${HH_TUNNEL_UDP:-none} (set-public.sh changes them)"
	fi
fi

# 6. Firewall.
step "firewall (ufw)"
if command -v ufw >/dev/null || [ "$HH_DRY" = 1 ]; then
	if [ "$HH_REACH" = tailscale ]; then
		# Only players on Tailscale come in; the rules of a public install before are taken away.
		run ufw allow in on tailscale0 to any port "$HH_PORT" proto tcp comment "Horde and Hearth gateway (Tailscale)"
		run ufw allow in on tailscale0 to any port "$HH_FIELD_PORT" proto udp comment "Horde and Hearth fields (Tailscale)"
	elif [ "$HH_REACH" = playit ]; then
		# The tunnels arrive from the agent on this PC (loopback, always allowed); only PCs at home come in directly.
		for net in 192.168.0.0/16 10.0.0.0/8 172.16.0.0/12; do
			run ufw allow from "$net" to any port "$HH_PORT" proto tcp comment "Horde and Hearth gateway (home)"
			run ufw allow from "$net" to any port "$HH_FIELD_PORT" proto udp comment "Horde and Hearth fields (home)"
		done
	else
		run ufw allow "$HH_PORT/tcp" comment "Horde and Hearth gateway"
		run ufw allow "$HH_FIELD_PORT/udp" comment "Horde and Hearth fields"
	fi
	if [ "$HH_REACH" != public ]; then
		# The rules of a public install before are taken away (the range is the older kit's one port per field).
		if [ "$HH_DRY" = 1 ]; then
			say "DRY ufw delete allow $HH_PORT/tcp and $HH_FIELD_PORT/udp (the public rules, if there)"
		else
			ufw delete allow "$HH_PORT/tcp" >/dev/null 2>&1 || true
			ufw delete allow "$HH_FIELD_PORT/udp" >/dev/null 2>&1 || true
			ufw delete allow "$HH_FIELD_PORT:$((HH_FIELD_PORT + 15))/udp" >/dev/null 2>&1 || true
		fi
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
if [ "$HH_REACH" = playit ]; then
	say "playit.gg: friends come in through the two tunnels above; their games need nothing but the release's server.cfg"
	say "(set-public.sh prints its connect line). PCs at home play directly on $HH_DOMAIN (${lan:-its home address})."
elif [ "$HH_REACH" = tailscale ]; then
	say "Tailscale: $HH_DOMAIN points at this PC's Tailscale address $ts_ip; the router is left alone. Share this PC with each"
	say "friend in the Tailscale admin console (Share); every player, home PCs too, runs Tailscale (README.md, Friends over Tailscale)."
elif [ "$HH_PORTMAP" = yes ]; then
	say "Router: the server opens TCP $HH_PORT and UDP $HH_UDP_RANGE on it itself (UPnP); $HH_ROOT/kit/status.sh says if the router allowed it."
else
	say "Router: forward TCP $HH_PORT and UDP $HH_UDP_RANGE to this PC's local address ($(hostname -I 2>/dev/null | awk '{ print $1 }'))."
fi
say "INSTALL ok $HH_DOMAIN release $version"
