#!/usr/bin/env bash
# The friends server kit's test, on any Linux box without root (CI or a builder's PC):
#   realm/playtest/server/test.sh [--bins=DIR] [--client=HordeAndHearth-linux.tar.gz] [--acme]
# 1. shellcheck on every kit and packaging script; systemd-analyze verify on the rendered units when it is there
# 2. install.sh --dry-run on a real host package (realm-ops package from DIR, default realm/target/release): the public
#    name, ports, flood limits, ufw rules, the portmap unit and the invite file in the plan; --reach=tailscale and
#    --reach=playit (the agent from playit's apt repository, its claim, the two tunnels, home-only firewall rules);
#    set-public.sh's checks; install_server.sh (the
#    one-go script) on the server download made from it; install_pc.sh on a stand-in game (update, --server, the
#    playtest folder left alone)
# 3. duckdns.sh against a stand-in DuckDNS (OK and KO answers); cert.sh --dry-run never shows the token
# 4. a real realm from that package, configured by the kit (configure_ops) with a test CA's certificate for localhost:
#    the TLS port verifies against the CA, status.sh reads it (and the router's answer: realm-ops portmap with no router,
#    then a mapped status file), the gateway on one UDP port, invite.sh, nightly.sh drills and copies with rotation,
#    set-public.sh puts the tunnels into kit.conf and ops.conf and the restarted gateway takes them, prestart.sh
#    clears a stale `running`, realm-ops stop banks and exits cleanly
# 5. with --client: the Linux download unpacked as a player gets it; its launcher starts the release game, which reads
#    server.cfg and connects with the CA trusted (override.cfg), and is refused without it (a real certificate check)
# 6. with --acme (needs the internet): the pinned acme.sh installs the way install.sh does it, and knows every flag the kit
#    passes it and the DuckDNS DNS plugin
# Quiet: failures, then one line: KIT_TEST ok checks=N, or KIT_TEST failed.
# cleanup runs from the trap; pids is only added to in this shell:
# shellcheck disable=SC2317,SC2031
set -u
here=$(cd "$(dirname "$0")" && pwd)
realm=$(cd "$here/../.." && pwd)
bins="$realm/target/release"
client=""
acme=0
for a in "$@"; do
	case "$a" in
	--bins=*) bins="${a#*=}" ;;
	--client=*) client="${a#*=}" ;;
	--acme) acme=1 ;;
	*) echo "test.sh [--bins=DIR] [--client=TARBALL] [--acme]"; exit 2 ;;
	esac
done
work=$(mktemp -d)
pids=()
cleanup() {
	for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
	[ -d "$work/root" ] && [ -f "$work/root/running" ] && "$work/root/releases/kit/realm-ops" stop --root="$work/root" >/dev/null 2>&1
	rm -rf "$work"
}
trap cleanup EXIT
checks=0
failed=()
check() {
	checks=$((checks + 1))
	if ! eval "$1" >/dev/null 2>&1; then
		failed+=("$2")
		echo "FAIL $2"
	fi
}
done_() {
	if [ "${#failed[@]}" = 0 ]; then echo "KIT_TEST ok checks=$checks"; exit 0; fi
	echo "KIT_TEST failed checks=$checks failed=${#failed[@]}"
	exit 1
}

# 1. Scripts and units.
# From the kit's folder: shellcheck 0.9 looks for `. "$here/lib.sh"` (source=lib.sh) beside the working directory.
(cd "$here" && shellcheck -x ./*.sh && shellcheck "$realm"/packaging/*.sh "$realm"/packaging/linux/*.sh) >"$work/shellcheck.txt" 2>&1
check "[ ! -s $work/shellcheck.txt ]" "shellcheck $(shellcheck --version | grep -m1 '^version'): $(grep -m3 -E '^In |SC[0-9]+' "$work/shellcheck.txt" | tr '\n' ' ')"
mkdir -p "$work/units"
for u in "$here"/systemd/*; do
	# shellcheck source=lib.sh
	(. "$here/lib.sh" && HH_CONF=/nonexistent && load_conf && HH_ROOT="$work/root" && HH_USER=$(id -un) && render_unit "$u") >"$work/units/$(basename "$u")"
done
check "! grep -l '@[A-Z]*@' $work/units/*" "units fully rendered"
check "grep -q 'portmap run --tcp=7700 --udp=7800 --status=$work/root/portmap.status' $work/units/hordehearth-portmap.service" "portmap unit: the two ports and status file"
check "grep -q 'portmap remove --tcp=7700 --udp=7800' $work/units/hordehearth-portmap.service" "portmap unit: ports closed on stop"
if command -v systemd-analyze >/dev/null; then
	mkdir -p "$work/root/kit" && cp "$here"/*.sh "$work/root/kit/"
	# Only real mistakes count: the programs under releases/ do not exist in this scratch folder.
	systemd-analyze verify "$work"/units/* >"$work/verify.txt" 2>&1
	grep -v -E 'releases/|is not executable|No such file|Unit .*\.service not found' "$work/verify.txt" >"$work/verify.bad"
	check "[ ! -s $work/verify.bad ]" "systemd units verify ($(head -c 300 "$work/verify.bad"))"
fi

# 2. A host package and the install plan.
[ -x "$bins/realm-ops" ] || { echo "no realm-ops in $bins: cargo build --release in realm first"; exit 1; }
"$bins/realm-ops" package --bins="$bins" --out="$work/pkg" --version=kit --host="$realm/ops/host" >/dev/null || { echo "realm-ops package failed"; exit 1; }
HH_CONF="$work/none/kit.conf" "$here/install.sh" --dry-run --domain=kit-test.duckdns.org --package="$work/pkg" >"$work/plan.txt" 2>&1
plan() { check "grep -qF -- '$1' $work/plan.txt" "install plan: $1"; }
plan "INSTALL ok kit-test.duckdns.org release kit"
plan "DRY ops.conf public_host = kit-test.duckdns.org"
plan "DRY ops.conf public_udp_port = 0"
plan "DRY ops.conf field_port = 7800"
plan "DRY ops.conf fields = 0,1,2,3,4,5"
plan "DRY ops.conf flood_udp_rate = 400"
plan "DRY ops.conf tls_cert = /opt/realm/tls/fullchain.pem"
plan "DRY ops.conf dev_login = no"
if "$bins/realm-gateway" --help | grep -q -- '--invite-file'; then
	plan "DRY ops.conf invite_file = data/invites.txt"
	plan "DRY write /opt/realm/data/invites.txt with a first invite code"
else
	plan "has no --invite-file yet"
fi
plan "DRY ufw allow 7700/tcp"
plan "DRY ufw allow 7800/udp"
plan "DRY systemctl enable hordehearth.service"
plan "DRY systemctl enable hordehearth-portmap.service"
plan "the server opens TCP 7700 and UDP 7800 on it itself (UPnP)"
check "! grep -q '^ERROR' $work/plan.txt" "install plan has no error"
# Friends over Tailscale: DuckDNS names the 100.x address, no port opener, the game's ports on tailscale0 only.
HH_TAILSCALE_IP=100.64.0.7 HH_CONF="$work/none/kit.conf" "$here/install.sh" --dry-run --domain=kit-test.duckdns.org --reach=tailscale --package="$work/pkg" >"$work/plan-ts.txt" 2>&1
tsplan() { check "grep -qF -- '$1' $work/plan-ts.txt" "tailscale plan: $1"; }
tsplan "INSTALL ok kit-test.duckdns.org release kit"
tsplan "DRY kit.conf HH_REACH=tailscale"
tsplan "reach tailscale"
tsplan "Tailscale: this PC is 100.64.0.7"
tsplan "DRY systemctl disable --now hordehearth-portmap.service"
tsplan "DRY ufw allow in on tailscale0 to any port 7700 proto tcp"
tsplan "DRY ufw allow in on tailscale0 to any port 7800 proto udp"
tsplan "DRY ops.conf public_host = kit-test.duckdns.org"
check "! grep -qE 'DRY ufw allow 7700/tcp|enable hordehearth-portmap|^ERROR' $work/plan-ts.txt" "tailscale plan: no public rule, no port opener, no error"
check "! $here/install.sh --dry-run --reach=lan --package=$work/pkg" "install.sh refuses an unknown --reach"
# Friends behind CGNAT through playit.gg: the agent from playit's apt repository, its claim link, the two tunnels to
# make, DuckDNS at the home address, the game's ports open to the home network only, no port opener.
echo "Visit https://playit.gg/claim/ab12cd34ef to claim this agent" >"$work/playit.log"
HH_LAN_IP=192.168.12.22 HH_PLAYIT_STATE=missing HH_PLAYIT_LOG="$work/playit.log" HH_CONF="$work/none/kit.conf" "$here/install.sh" --dry-run --domain=kit-test.duckdns.org --reach=playit --package="$work/pkg" >"$work/plan-pi.txt" 2>&1
piplan() { check "grep -qF -- '$1' $work/plan-pi.txt" "playit plan: $1"; }
piplan "INSTALL ok kit-test.duckdns.org release kit"
piplan "DRY kit.conf HH_REACH=playit"
piplan "reach playit"
piplan "home address 192.168.12.22"
piplan "https://playit-cloud.github.io/ppa/key.gpg"
piplan "DRY apt-get update && apt-get install -y playit"
piplan "DRY systemctl enable --now playit.service"
piplan "press Claim:  https://playit.gg/claim/ab12cd34ef"
piplan "1. UDP, local port 7800"
piplan "2. TCP, local port 7700"
piplan "set-public.sh --tcp=TCP_TUNNEL_ADDRESS --udp=UDP_TUNNEL_ADDRESS"
piplan "DRY systemctl disable --now hordehearth-portmap.service"
piplan "DRY ufw allow from 192.168.0.0/16 to any port 7700 proto tcp"
piplan "DRY ufw allow from 192.168.0.0/16 to any port 7800 proto udp"
piplan "DRY ops.conf public_host = kit-test.duckdns.org"
check "! grep -qE 'DRY ufw allow 7700/tcp|enable hordehearth-portmap|^ERROR' $work/plan-pi.txt" "playit plan: no public rule, no port opener, no error"
HH_LAN_IP=192.168.12.22 HH_PLAYIT_STATE=up HH_PLAYIT_LOG=/dev/null HH_CONF="$work/none/kit.conf" "$here/install.sh" --dry-run --domain=kit-test.duckdns.org --reach=playit --package="$work/pkg" >"$work/plan-pi2.txt" 2>&1
check "grep -q 'the playit agent is installed (up)' $work/plan-pi2.txt && grep -q 'Run: sudo playit setup' $work/plan-pi2.txt && ! grep -q 'apt-get install -y playit' $work/plan-pi2.txt" "playit plan: an installed agent is kept, claimed by playit setup"
check "! $here/set-public.sh --dry-run --tcp=abc.at.ply.gg --udp=def.at.ply.gg:51234" "set-public.sh refuses an address with no port"
check "! $here/set-public.sh --dry-run --tcp=abc.at.ply.gg:41234" "set-public.sh needs both tunnels"
# The one-go script (install_server.sh) with the server download made from this package, as the release has it.
"$realm/packaging/server_pack.sh" "$work/pkg" "$work/dl" >/dev/null || echo "FAIL server_pack.sh"
HH_CONF="$work/none/kit.conf" "$realm/packaging/install_server.sh" --dry-run --domain=kit-test.duckdns.org --from="$work/dl/HordeAndHearth-server-linux.tar.gz" >"$work/boot.txt" 2>&1
check "grep -q 'INSTALL ok kit-test.duckdns.org release kit' $work/boot.txt" "install_server.sh runs the download's install.sh ($(grep -m1 ERROR "$work/boot.txt"))"
check "grep -q 'DRY ask for the DuckDNS token' $work/boot.txt && ! grep -q '^ERROR' $work/boot.txt" "install_server.sh plan"
check "tar -tzf $work/dl/HordeAndHearth-server-linux.tar.gz | grep -q 'hordehearth-server/invite.sh' && tar -tzf $work/dl/HordeAndHearth-server-linux.tar.gz | grep -q 'hordehearth-server/systemd/hordehearth-portmap.service'" "server download holds invite.sh and the portmap unit"
check "! $realm/packaging/install_server.sh --release='a b' --dry-run" "install_server.sh refuses a bad release tag"
# --kit: the kit's scripts from the repository (here this checkout through file://) over the download's.
HH_KIT_BASE="file://$(cd "$realm/.." && pwd)" HH_TAILSCALE_IP=100.64.0.7 HH_CONF="$work/none/kit.conf" "$realm/packaging/install_server.sh" --dry-run --domain=kit-test.duckdns.org --reach=tailscale --kit=main --from="$work/dl/HordeAndHearth-server-linux.tar.gz" >"$work/boot-kit.txt" 2>&1
check "grep -q 'kit scripts from file://' $work/boot-kit.txt && grep -q 'INSTALL ok kit-test.duckdns.org' $work/boot-kit.txt && grep -q 'ufw allow in on tailscale0' $work/boot-kit.txt" "install_server.sh --kit --reach=tailscale ($(grep -m1 ERROR "$work/boot-kit.txt"))"
check "[ \"\$(sed -n '/for f in lib.sh/,/; do\$/p' $realm/packaging/install_server.sh | grep -oE '[A-Za-z.-]+\.(sh|md|example|service|timer)' | sort)\" = \"\$(cd $here && { ls ./*.sh README.md kit.conf.example | sed 's|^./||' | grep -v '^test.sh\$'; ls systemd; } | sort)\" ]" "install_server.sh --kit fetches every kit file"
# The player PC script, with a stand-in download (the real game is in part 5).
mkdir -p "$work/fakegame/horde-and-hearth" "$work/pc/HordeAndHearthPlaytest" "$work/pc/Desktop"
cp "$realm/packaging/linux/horde-and-hearth.desktop" "$realm/packaging/linux/horde-and-hearth.sh" "$work/fakegame/horde-and-hearth/"
printf '#!/bin/sh\necho fake\n' >"$work/fakegame/horde-and-hearth/HordeAndHearth.x86_64" && chmod +x "$work/fakegame/horde-and-hearth/HordeAndHearth.x86_64"
"$realm/packaging/server_cfg.sh" friends.example.org 7700 abc-def.gl.at.ply.gg:41234 >"$work/fakegame/horde-and-hearth/server.cfg"
tar -C "$work/fakegame" -czf "$work/fakegame.tar.gz" horde-and-hearth
echo keep >"$work/pc/HordeAndHearthPlaytest/mine.txt"
pc() { env -u XDG_DATA_HOME HOME="$work/pc" "$realm/packaging/install_pc.sh" "$@"; }
check "pc --from=$work/fakegame.tar.gz | grep -q 'PC_INSTALL ok $work/pc/HordeAndHearth server=friends.example.org connect=abc-def.gl.at.ply.gg:41234'" "install_pc.sh installs (the release's tunnel kept)"
pc --from="$work/fakegame.tar.gz" --direct >"$work/pc-direct.txt" 2>&1
check "grep -q 'PC_INSTALL ok $work/pc/HordeAndHearth server=friends.example.org\$' $work/pc-direct.txt && ! grep -q '^connect' $work/pc/HordeAndHearth/server.cfg && grep -q \"192.168.12.22 friends.example.org' | sudo tee -a /etc/hosts\" $work/pc-direct.txt" "install_pc.sh --direct: no tunnel, and the /etc/hosts line when the name is not a home address"
check "! $realm/packaging/server_cfg.sh friends.example.org 7700 no-port" "server_cfg.sh refuses a tunnel with no port"
check "grep -q 'Exec=\"$work/pc/HordeAndHearth/horde-and-hearth.sh\"' $work/pc/.local/share/applications/horde-and-hearth.desktop && [ -x $work/pc/Desktop/horde-and-hearth.desktop ]" "install_pc.sh: menu entry and desktop shortcut"
check "pc --from=$work/fakegame.tar.gz --server=10.0.0.5:7710 | grep -q 'server=10.0.0.5' && grep -q '^port = 7710' $work/pc/HordeAndHearth/server.cfg" "install_pc.sh updates in place, --server writes server.cfg"
check "[ \"\$(cat $work/pc/HordeAndHearthPlaytest/mine.txt)\" = keep ] && [ ! -e $work/pc/HordeAndHearth.old ]" "install_pc.sh leaves the playtest kit alone"
check "! pc --from=$work/fakegame.tar.gz --dest=$work/pc/HordeAndHearthPlaytest" "install_pc.sh refuses the playtest folder"
# A gateway that knows --invite-file gets it (a stand-in that only answers --help).
mkdir -p "$work/fake"
printf '#!/bin/sh\necho "realm-gateway [--invite-file=FILE]"\n' >"$work/fake/realm-gateway" && chmod +x "$work/fake/realm-gateway"
cp "$work/pkg/ops.conf" "$work/ops-invite.conf"
grep -q '^invite_file = ' "$work/ops-invite.conf" || echo 'invite_file = ' >>"$work/ops-invite.conf"
check "( . $here/lib.sh; HH_CONF=/nonexistent; load_conf; configure_ops $work/ops-invite.conf $work/fake/realm-gateway; [ \$HH_INVITES = 1 ] ) && grep -q '^invite_file = data/invites.txt' $work/ops-invite.conf" "invite file set when the gateway knows the flag"
check "diff <(grep -o '^[a-z_]* =' $work/pkg/ops.conf | grep -v '^invite_file') <(grep -o '^[a-z_]* =' $work/ops-invite.conf | grep -v '^invite_file')" "configured ops.conf keeps every key once"

# 3. DuckDNS and the certificate's commands.
token=0123abcd-4567-89ab-cdef-0123456789ab
printf '%s\n' "$token" >"$work/token"
cat >"$work/kit.conf" <<CONF
HH_DOMAIN=kit-test.duckdns.org
HH_TOKEN_FILE=$work/token
HH_ROOT=$work/root
HH_USER=$(id -un)
CONF
cat >"$work/duck.py" <<'PY'
import http.server, sys, urllib.parse
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
        ok = q.get("domains") == ["kit-test"] and q.get("token") == [sys.argv[2]]
        open(sys.argv[3], "w").write(q.get("ip", [""])[0])
        self.send_response(200); self.end_headers(); self.wfile.write(b"OK" if ok else b"KO")
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY
duck=$((20000 + RANDOM % 20000))
python3 -I "$work/duck.py" "$duck" "$token" "$work/duck.ip" &
pids+=($!)
sleep 1
export HH_CONF="$work/kit.conf"
check "HH_DUCKDNS_URL=http://127.0.0.1:$duck/update $here/duckdns.sh | grep -q 'duckdns ok kit-test.duckdns.org'" "duckdns update OK"
printf 'ffffffff-4567-89ab-cdef-0123456789ab\n' >"$work/token.bad"
check "! HH_TOKEN_FILE=$work/token.bad HH_CONF=<(sed 's|/token$|/token.bad|' $work/kit.conf) HH_DUCKDNS_URL=http://127.0.0.1:$duck/update $here/duckdns.sh" "duckdns KO is an error"
check "$here/duckdns.sh --dry-run | grep -q 'token=<from' && ! $here/duckdns.sh --dry-run | grep -q $token" "duckdns dry run hides the token"
check "HH_DUCKDNS_URL=http://127.0.0.1:$duck/update $here/duckdns.sh >/dev/null && [ ! -s $work/duck.ip ]" "duckdns public: DuckDNS takes the caller's address"
{ cat "$work/kit.conf"; echo HH_REACH=tailscale; } >"$work/kit-duck-ts.conf"
check "HH_TAILSCALE_IP=100.64.0.7 HH_CONF=$work/kit-duck-ts.conf HH_DUCKDNS_URL=http://127.0.0.1:$duck/update $here/duckdns.sh | grep -q 'duckdns ok kit-test.duckdns.org -> 100.64.0.7' && [ \"\$(cat $work/duck.ip)\" = 100.64.0.7 ]" "duckdns tailscale: publishes the Tailscale address"
{ cat "$work/kit.conf"; echo HH_REACH=playit; } >"$work/kit-duck-pi.conf"
check "HH_LAN_IP=192.168.12.22 HH_CONF=$work/kit-duck-pi.conf HH_DUCKDNS_URL=http://127.0.0.1:$duck/update $here/duckdns.sh | grep -q 'duckdns ok kit-test.duckdns.org -> 192.168.12.22 (playit)' && [ \"\$(cat $work/duck.ip)\" = 192.168.12.22 ]" "duckdns playit: publishes the home address"
check "! HH_TAILSCALE_IP=not-an-ip HH_CONF=$work/kit-duck-ts.conf HH_DUCKDNS_URL=http://127.0.0.1:$duck/update $here/duckdns.sh" "duckdns tailscale: no address is an error"
check "$here/cert.sh issue --dry-run | grep -q -- '--issue --dns dns_duckdns -d kit-test.duckdns.org' && ! $here/cert.sh issue --dry-run | grep -q $token" "cert issue plan, no token shown"
check "$here/cert.sh issue --dry-run | grep -q -- '--install-cert -d kit-test.duckdns.org --ecc --key-file $work/root/tls/privkey.pem'" "cert install plan"

# 4. A real realm set up by the kit, with a test CA's certificate for localhost.
port=$((21000 + RANDOM % 20000))
cat >>"$work/kit.conf" <<CONF
HH_PORT=$port
HH_FIELD_PORT=$((port + 100))
HH_FIELDS=0
HH_SPARE=2
HH_MONSTERS=300
HH_BACKUP_COPY_DIR=$work/copies
HH_BACKUP_COPY_KEEP=3
CONF
mkdir -p "$work/root"
cp -a "$work/pkg/." "$work/root/"
mkdir -p "$work/root/data" "$work/root/backups" "$work/root/logs" "$work/root/tls"
# shellcheck source=lib.sh
(. "$here/lib.sh" && load_conf && configure_ops "$work/root/ops.conf" "$work/root/releases/kit/realm-gateway" >/dev/null &&
	set_conf "$work/root/ops.conf" metrics_port $((port + 50)) && set_conf "$work/root/ops.conf" admin_port $((port + 51)) &&
	set_conf "$work/root/ops.conf" public_host localhost)
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 30 -subj "/CN=Kit Test CA" \
	-keyout "$work/ca.key" -out "$work/ca.pem" -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=localhost" -keyout "$work/root/tls/privkey.pem" -out "$work/leaf.csr" 2>/dev/null
printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n' >"$work/leaf.ext"
openssl x509 -req -in "$work/leaf.csr" -CA "$work/ca.pem" -CAkey "$work/ca.key" -CAcreateserial -days 30 -extfile "$work/leaf.ext" -out "$work/leaf.pem" 2>/dev/null
cat "$work/leaf.pem" "$work/ca.pem" >"$work/root/tls/fullchain.pem"
check "grep -q '^field_port = $((port + 100))\$' $work/root/ops.conf && grep -q '^spare_ports = \$' $work/root/ops.conf" "one UDP port, no spare range"
"$work/root/releases/kit/realm-ops" run --root="$work/root" >"$work/supervisor.out" 2>&1 &
pids+=($!)
up=0
for _ in $(seq 1 60); do
	curl -fsS "http://127.0.0.1:$((port + 50))/health" >/dev/null 2>&1 && { up=1; break; }
	sleep 1
done
check "[ $up = 1 ]" "the realm came up under the supervisor"
check "grep '^LISTEN ' $work/root/logs/console.log | tail -1 | grep -q ' udp=$((port + 100)) tls=on'" "the gateway's fields share one UDP port ($(grep '^LISTEN ' "$work/root/logs/console.log" | tail -1))"
check "echo | openssl s_client -connect 127.0.0.1:$port -servername localhost -CAfile $work/ca.pem -verify_return_error 2>&1 | grep -q 'Verify return code: 0'" "the TLS port verifies against the CA"
check "HH_CONF=$work/kit.conf $here/status.sh | grep -q 'gateway answering'" "status.sh: gateway answering"
check "HH_CONF=$work/kit.conf $here/status.sh | grep -qE 'certificate: kit-test.duckdns.org, (29|30) days left'" "status.sh: certificate days"
# No router here: portmap says so and status.sh gives the hand steps; then a router that took the ports.
"$work/root/releases/kit/realm-ops" portmap once --tcp=$port --udp=$((port + 100))-$((port + 102)) --ssdp=127.0.0.1:9 --natpmp=127.0.0.1:9 --wait-ms=300 --status="$work/root/portmap.status" >"$work/pm.txt" 2>&1
check "grep -q 'PORTMAP none' $work/pm.txt && grep -q '^state=none' $work/root/portmap.status" "portmap with no router: state none ($(head -c 200 "$work/pm.txt"))"
check "HH_CONF=$work/kit.conf $here/status.sh | grep -q 'NOT all open' && HH_CONF=$work/kit.conf $here/status.sh | grep -q 'forward TCP $port and UDP $((port + 100)) to '" "status.sh: hand steps when the router did not open the ports"
printf 'state=mapped\nmethod=upnp\nlocal_ip=192.168.1.50\nexternal_ip=192.168.0.2\nexternal_private=yes\nlease=3600\ntcp=%s\nudp=%s\ntime=%s\n' "$port" "$((port + 100))-$((port + 102))" "$(date +%s)" >"$work/root/portmap.status"
check "HH_CONF=$work/kit.conf $here/status.sh | grep -q 'open on the router by upnp (TCP $port, UDP $((port + 100))-$((port + 102)))'" "status.sh: ports open"
check "HH_CONF=$work/kit.conf $here/status.sh | grep -q 'another router sits in front'" "status.sh: a private outside address is flagged"
cp "$work/kit.conf" "$work/kit-ts.conf" && echo HH_REACH=tailscale >>"$work/kit-ts.conf"
HH_TAILSCALE_IP=100.64.0.7 HH_CONF="$work/kit-ts.conf" "$here/status.sh" >"$work/status-ts.txt" 2>&1
check "grep -q 'reach:       tailscale (100.64.0.7), tailscale up' $work/status-ts.txt && ! grep -q '^ports:' $work/status-ts.txt && ! grep -q 'another router' $work/status-ts.txt" "status.sh tailscale: reach line instead of the router"
pub_n=$(HH_CONF="$work/kit.conf" "$here/status.sh" | grep -o 'problems=[0-9]*' | cut -d= -f2)
ts_n=$(grep -o 'problems=[0-9]*' "$work/status-ts.txt" | cut -d= -f2)
check "[ ${ts_n:-0} -lt ${pub_n:-0} ]" "status.sh tailscale: the router's problems are not counted (${ts_n:-0} < ${pub_n:-0})"
# Invite codes.
check "HH_CONF=$work/kit.conf $here/invite.sh new | grep -qE '^INVITE [A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}\$'" "invite.sh new"
code=$(HH_CONF="$work/kit.conf" "$here/invite.sh" | head -1)
check "HH_CONF=$work/kit.conf $here/status.sh | grep -q 'invites:     1 code'" "status.sh: invite codes"
check "HH_CONF=$work/kit.conf $here/invite.sh remove $code && HH_CONF=$work/kit.conf $here/invite.sh | grep -q 'no invite codes'" "invite.sh remove"
"$work/root/releases/kit/realm-ops" backup --root="$work/root" >"$work/backup.txt" 2>&1
check "grep -q 'backup ok' $work/backup.txt" "a backup"
mkdir -p "$work/copies/2001-01-01" "$work/copies/2001-01-02" "$work/copies/2001-01-03" "$work/copies/2001-01-04"
check "$here/nightly.sh | grep -q 'nightly copy ok'" "nightly drill and copy"
check "[ \$(find $work/copies -mindepth 1 -maxdepth 1 -type d | wc -l) = 3 ] && [ -d $work/copies/\$(date +%Y-%m-%d) ] && ls $work/copies/\$(date +%Y-%m-%d) | grep -q 'db.secret'" "nightly copy keeps 3 nights, with the side files"

# 5. The Linux download against it.
if [ -n "$client" ]; then
	# Installed the way install_pc.sh does it on Curtis's PCs. 127.0.0.1, not localhost: the gateway listens on IPv4
	# and localhost may resolve to ::1 first (CI's runners).
	mkdir -p "$work/player"
	env -u XDG_DATA_HOME HOME="$work/player" "$realm/packaging/install_pc.sh" --from="$client" --server="127.0.0.1:$port" >"$work/pc-real.txt" 2>&1
	game="$work/player/HordeAndHearth"
	check "grep -q 'PC_INSTALL ok' $work/pc-real.txt" "install_pc.sh installs the Linux download ($(tail -1 "$work/pc-real.txt"))"
	check "[ -x $game/horde-and-hearth.sh ] && [ -x $game/HordeAndHearth.x86_64 ] && [ -f $game/server.cfg ] && [ -f $game/icon.png ]" "download holds the game, launcher, server.cfg and icon"
	run_game() { timeout 60 "$game/horde-and-hearth.sh" --headless -- --check-server 2>&1 | grep -m1 '^CHECK_SERVER'; }
	refused=$(run_game)
	check "echo '$refused' | grep -q 'CHECK_SERVER failed addr=127.0.0.1:$port release=true error=secure connection'" "release game refuses a certificate it cannot verify ($refused)"
	printf '[network]\n\ntls/certificate_bundle_override="%s"\n' "$work/ca.pem" >"$game/override.cfg"
	line=$(run_game)
	check "echo '$line' | grep -q 'CHECK_SERVER ok addr=127.0.0.1:$port release=true'" "release game reads server.cfg and connects over verified TLS ($line)"
	rm -f "$game/override.cfg"
fi

# 6. acme.sh, as install.sh installs it (version from kit.conf.example).
if [ "$acme" = 1 ]; then
	v=$(grep -m1 '^HH_ACME_VERSION=' "$here/kit.conf.example" | cut -d= -f2)
	mkdir -p "$work/acme-src" "$work/acme-home"
	if curl -fsSL -o "$work/acme.tar.gz" "https://github.com/acmesh-official/acme.sh/archive/refs/tags/$v.tar.gz" && tar -xzf "$work/acme.tar.gz" -C "$work/acme-src"; then
		(cd "$work/acme-src/acme.sh-$v" && HOME="$work/acme-home" ./acme.sh --install --home "$work/acme-home/acme" --config-home "$work/acme-home/acme/data" --nocron --noprofile) >"$work/acme-install.txt" 2>&1
		a="$work/acme-home/acme/acme.sh"
		check "[ -x $a ] && [ -f $work/acme-home/acme/dnsapi/dns_duckdns.sh ]" "acme.sh $v installs with the DuckDNS plugin ($(tail -1 "$work/acme-install.txt"))"
		HOME="$work/acme-home" "$a" --help >"$work/acme-help.txt" 2>&1
		for f in --issue --dns --install-cert --ecc --keylength --key-file --fullchain-file --reloadcmd --cron --server --home --config-home; do
			check "grep -q -- '$f' $work/acme-help.txt" "acme.sh knows $f"
		done
		check "grep -q 'DuckDNS_Token' $work/acme-home/acme/dnsapi/dns_duckdns.sh" "the DuckDNS plugin reads DuckDNS_Token"
	else
		check false "download acme.sh $v"
	fi
fi

# playit.gg: set-public.sh writes the tunnels into kit.conf and ops.conf; the restarted gateway tells games the UDP
# tunnel; status.sh shows the agent and the tunnels. (localhost: tunnel names that resolve here.)
cp "$work/kit.conf" "$work/kit-pi.conf"
HH_LAN_IP=192.168.12.22 HH_CONF="$work/kit-pi.conf" "$here/set-public.sh" --tcp=localhost:41234 --udp=localhost:51234 --no-restart >"$work/setpub.txt" 2>&1
check "grep -q 'SET_PUBLIC ok tcp=localhost:41234 udp=localhost:51234' $work/setpub.txt && grep -q 'connect = localhost:41234' $work/setpub.txt" "set-public.sh ($(grep -m1 ERROR "$work/setpub.txt"))"
check "grep -q '^HH_REACH=playit' $work/kit-pi.conf && grep -q '^HH_TUNNEL_TCP=localhost:41234' $work/kit-pi.conf && grep -q '^HH_TUNNEL_UDP=localhost:51234' $work/kit-pi.conf" "set-public.sh: kit.conf has the tunnels"
check "grep -q '^public_host = localhost\$' $work/root/ops.conf && grep -q '^public_udp_port = 51234' $work/root/ops.conf && grep -q '^public_tcp_port = 41234' $work/root/ops.conf" "set-public.sh: ops.conf tells the tunnels"
# As systemctl restart hordehearth does it: the supervisor stops (banking the fields) and starts again, reading ops.conf.
"$work/root/releases/kit/realm-ops" stop --root="$work/root" >/dev/null 2>&1
"$work/root/releases/kit/realm-ops" run --root="$work/root" >>"$work/supervisor.out" 2>&1 &
pids+=($!)
moved=0
for _ in $(seq 1 60); do
	grep '^LISTEN ' "$work/root/logs/console.log" | tail -1 | grep -q 'public_udp=51234' && curl -fsS "http://127.0.0.1:$((port + 50))/health" >/dev/null 2>&1 && { moved=1; break; }
	sleep 1
done
check "[ $moved = 1 ] && grep '^LISTEN ' $work/root/logs/console.log | tail -1 | grep -q ' udp=$((port + 100)) tls=on public=localhost public_tcp=41234 public_udp=51234'" "the restarted gateway took the tunnels ($(grep '^LISTEN ' "$work/root/logs/console.log" | tail -1))"
HH_PLAYIT_STATE=up HH_PLAYIT_LOG=/dev/null HH_CONF="$work/kit-pi.conf" "$here/status.sh" >"$work/status-pi.txt" 2>&1
check "grep -q 'reach:       playit.gg, agent up' $work/status-pi.txt && grep -q 'tunnels:     TCP localhost:41234 -> 127.0.0.1:$port, UDP localhost:51234 -> 127.0.0.1:$((port + 100))' $work/status-pi.txt && ! grep -q 'the realm tells games' $work/status-pi.txt && ! grep -q '^ports:' $work/status-pi.txt" "status.sh playit: agent and tunnels ($(grep -m2 -E 'reach|tunnels' "$work/status-pi.txt" | tr '\n' ' '))"
sed '/^HH_TUNNEL_/d' "$work/kit-pi.conf" >"$work/kit-pi0.conf"
HH_PLAYIT_STATE=down HH_PLAYIT_LOG="$work/playit.log" HH_CONF="$work/kit-pi0.conf" "$here/status.sh" >"$work/status-pi0.txt" 2>&1
check "grep -q 'agent down' $work/status-pi0.txt && grep -q 'open https://playit.gg/claim/ab12cd34ef' $work/status-pi0.txt && grep -q 'tunnels:     not set' $work/status-pi0.txt" "status.sh playit: a stopped, unclaimed agent and no tunnels are flagged"

# Stops cleanly; a stale `running` is cleared by prestart.sh.
check "$work/root/releases/kit/realm-ops stop --root=$work/root | grep -q 'stopped in'" "realm-ops stop: clean"
echo 999999 >"$work/root/running"
check "$here/prestart.sh $work/root | grep -q 'removed a stale running file' && [ ! -f $work/root/running ]" "prestart clears a stale running file"
done_
