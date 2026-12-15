#!/usr/bin/env bash
# Writes the server.cfg that ships beside the game (realm/client/ui/server_cfg.gd reads it):
#   server_cfg.sh HOST [PORT] > server.cfg
set -eu
host="${1:?server_cfg.sh HOST [PORT]}"
port="${2:-7700}"
[[ "$host" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "server_cfg.sh: not a host name: $host" >&2; exit 1; }
[[ "$port" =~ ^[0-9]+$ ]] || { echo "server_cfg.sh: not a port: $port" >&2; exit 1; }
printf '# Horde and Hearth: the server this copy of the game plays on. Change it with any text editor\n'
printf '# (Notepad); the game reads it when it starts. host = a name or address, port = the TCP port.\n'
printf 'host = %s\nport = %s\n' "$host" "$port"
