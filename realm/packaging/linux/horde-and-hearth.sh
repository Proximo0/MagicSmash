#!/bin/sh
# Starts Horde & Hearth from the folder it was unpacked to. The game reads server.cfg beside it for the server's
# address; arguments pass through (for example: ./horde-and-hearth.sh -- --gateway=host:7700).
here=$(cd "$(dirname "$0")" && pwd)
cd "$here" || exit 1
exec "$here/HordeAndHearth.x86_64" "$@"
