#!/usr/bin/env bash
# Tells the realm the playit.gg tunnels' addresses (HH_REACH=playit, README.md "Friends behind CGNAT: playit.gg"):
# writes them into kit.conf (HH_TUNNEL_TCP, HH_TUNNEL_UDP), puts them into ops.conf (public_host, public_udp_port,
# public_tcp_port: what the gateway tells players' games) and restarts the realm. Run as root, with the two addresses
# the playit.gg dashboard shows for the tunnels (TCP to 127.0.0.1:7700, UDP to 127.0.0.1:7800):
#   sudo /opt/realm/kit/set-public.sh --tcp=abc-def.gl.at.ply.gg:41234 --udp=ghi-jkl.gl.at.ply.gg:51234
#   sudo /opt/realm/kit/set-public.sh --show          what is set now
#   [--no-restart] [--dry-run]
# Then it prints the server.cfg line the friends' games need (connect = the TCP tunnel) and how the release gets it.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
tcp="" udp="" show=0 restart=1
for arg in "$@"; do
	case "$arg" in
	--tcp=*) tcp="${arg#*=}" ;;
	--udp=*) udp="${arg#*=}" ;;
	--show) show=1 ;;
	--no-restart) restart=0 ;;
	--dry-run) HH_DRY=1 ;;
	-h | --help) sed -n '2,10p' "$0"; exit 0 ;;
	*) die "unknown argument $arg (try --help)" ;;
	esac
done
export HH_DRY
load_conf
if [ "$show" = 1 ]; then
	say "reach $HH_REACH, TCP tunnel ${HH_TUNNEL_TCP:-not set}, UDP tunnel ${HH_TUNNEL_UDP:-not set}"
	exit 0
fi
{ [ -n "$tcp" ] && [ -n "$udp" ]; } || die "give both tunnels: --tcp=HOST:PORT --udp=HOST:PORT (the playit.gg dashboard, Tunnels)"
tunnel_ok "$tcp" || die "--tcp is not HOST:PORT: $tcp"
tunnel_ok "$udp" || die "--udp is not HOST:PORT: $udp"
[ "$HH_DRY" = 1 ] || [ "$(id -u)" = 0 ] || [ -w "$HH_CONF" ] || die "run it as root: sudo $0 $*"
[ -f "$HH_CONF" ] || die "no $HH_CONF: install the server first (install.sh --reach=playit)"

# kit.conf: the reach and both tunnels (a line replaced, or added when the file is older than it).
put() {
	local key="$1" val="$2"
	if [ "$HH_DRY" = 1 ]; then
		say "DRY kit.conf $key=$val"
	elif grep -q "^$key=" "$HH_CONF"; then
		sed -i "s|^$key=.*|$key=$val|" "$HH_CONF"
	else
		printf '%s=%s\n' "$key" "$val" >>"$HH_CONF"
	fi
}
put HH_REACH playit
put HH_TUNNEL_TCP "$tcp"
put HH_TUNNEL_UDP "$udp"
load_conf
if [ "$HH_DRY" = 1 ]; then
	HH_REACH=playit HH_TUNNEL_TCP="$tcp" HH_TUNNEL_UDP="$udp"
fi

# ops.conf: what the gateway tells the games.
conf="$HH_ROOT/ops.conf"
[ -f "$conf" ] || die "no $conf: install the server first"
configure_ops "$conf" "$(release_dir)/realm-gateway"
say "ops.conf: public_host = ${udp%:*}, public_udp_port = ${udp##*:}, public_tcp_port = ${tcp##*:}"
if [ "$restart" = 1 ]; then
	# A restart banks every hero in a field first (realm-ops stop), so it is safe with players on.
	run systemctl restart hordehearth.service
	say "the realm restarts with the tunnels"
fi
say ""
say "Friends' games dial the TCP tunnel and still check the certificate of $HH_DOMAIN. Their server.cfg needs:"
say "  host = $HH_DOMAIN"
say "  connect = $tcp"
say "The release puts that line in by itself: set the repository variable HH_SERVER_CONNECT to $tcp (GitHub, Settings,"
say "Secrets and variables, Actions, Variables) before the next friends release, or run it with server_connect=$tcp."
say "PCs at home play directly: install_pc.sh --direct (and /etc/hosts maps $HH_DOMAIN to this PC, $(lan_ip))."
say "SET_PUBLIC ok tcp=$tcp udp=$udp"
