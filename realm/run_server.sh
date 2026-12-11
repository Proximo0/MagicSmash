#!/bin/sh
# Starts the realm server for test hosting on this PC: UDP port 7777, 200 bots, 8 000 monsters, a report
# line every 10 seconds. Extra flags pass through, for example: ./run_server.sh --bots=500 --threads=4
# Players on this network connect to this PC's local address (hostname -I shows it, e.g. 192.168.1.20:7777);
# friends elsewhere need UDP 7777 forwarded to this PC on the router. See realm/README.md.
# The same as run_server.bat. Ctrl+C stops the server.
cd "$(dirname "$0")" || exit 1
exe=./realm-server
[ -f "$exe" ] || exe=target/release/realm-server
if [ ! -f "$exe" ]; then
	echo "realm-server was not found next to this file or in target/release."
	echo "Build it with: cargo build --release   or take it from the CI artifact realm-server-linux."
	exit 1
fi
exec "$exe" --port=7777 --bots=200 --monsters=8000 --threads=2 --report=10 "$@"
