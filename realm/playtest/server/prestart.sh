#!/usr/bin/env bash
# Run by hordehearth.service before the supervisor starts: a `running` file left by a power cut or a kill names a
# process that is gone, and the supervisor refuses to start while it exists (docs/realm/ops.md). systemd runs only one
# copy of the service, so a `running` whose process is not a live realm-ops is stale and is removed.
set -u
root="${1:?prestart.sh ROOT}"
f="$root/running"
[ -f "$f" ] || exit 0
pid=$(tr -dc '0-9' <"$f")
if [ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = realm-ops ]; then
	echo "prestart: realm-ops $pid is running already"
	exit 1
fi
rm -f "$f" "$root/stop" "$root/restart"
echo "prestart: removed a stale running file (pid ${pid:-none})"
