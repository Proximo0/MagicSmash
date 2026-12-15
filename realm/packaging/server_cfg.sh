#!/usr/bin/env bash
# Writes the server.cfg that ships beside the game (realm/client/ui/server_cfg.gd reads it):
#   server_cfg.sh HOST [PORT] [CONNECT] > server.cfg
# CONNECT (HOST:PORT, optional): the address the game dials instead, a tunnel to the server such as playit.gg's TCP
# tunnel (the server behind CGNAT, docs/realm/ops.md). The certificate is still checked against HOST.
set -eu
host="${1:?server_cfg.sh HOST [PORT] [CONNECT]}"
port="${2:-7700}"
dial="${3:-}"
[[ "$host" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "server_cfg.sh: not a host name: $host" >&2; exit 1; }
[[ "$port" =~ ^[0-9]+$ ]] || { echo "server_cfg.sh: not a port: $port" >&2; exit 1; }
[ -z "$dial" ] || [[ "$dial" =~ ^[A-Za-z0-9.-]+:[0-9]+$ ]] || { echo "server_cfg.sh: not HOST:PORT: $dial" >&2; exit 1; }
printf '# Horde and Hearth: the server this copy of the game plays on. Change it with any text editor\n'
printf '# (Notepad); the game reads it when it starts. host = a name or address, port = the TCP port.\n'
printf 'host = %s\nport = %s\n' "$host" "$port"
if [ -n "$dial" ]; then
	printf '# The game connects through this tunnel to the server above (its certificate is still checked against host).\n'
	printf '# A PC on the server'"'"'s own network can delete this line and play directly.\n'
	printf 'connect = %s\n' "$dial"
fi
