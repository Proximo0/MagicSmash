#!/usr/bin/env bash
# Horde & Hearth playtest launcher for Linux (and Git Bash): the same as play.ps1. Reads the LAN host's info (lan/host.txt on
# branch station-results), waits for a live server with 10+ minutes left, saves its certificate and starts the game (a debug
# build, so it honours --dev-cert). The game is the first of these that exists:
#   1. HordeAndHearth.x86_64 beside this script: the CI artifact realm-playtest-linux (./play.sh [--dry-run]).
#   2. The client project, client/ beside this script (the station job playkit's copy) or realm/client of this checkout,
#      run with a Godot editor binary: GODOT=/path/to/godot bash realm/playtest/play.sh [--dry-run]
#      The native module must be built into its bin/ (the station job playkit does it).
set -u
url=https://raw.githubusercontent.com/Proximo0/MagicSmash/station-results/lan/host.txt
here=$(cd "$(dirname "$0")" && pwd)
game="$here/HordeAndHearth.x86_64"
if [ -f "$game" ]; then
  [ -x "$game" ] || chmod +x "$game" || { echo "HordeAndHearth.x86_64 cannot be run: chmod +x it (a zip drops that permission)."; exit 1; }
  run=("$game")
else
  project="$here/client"; [ -f "$project/project.godot" ] || project="$here/../client"
  [ -f "$project/project.godot" ] || { echo "Neither HordeAndHearth.x86_64 nor the client project is beside this script: unpack the whole folder first."; exit 1; }
  run=("${GODOT:-godot}" --path "$(cd "$project" && pwd)")
fi
pem="${TMPDIR:-/tmp}/horde_and_hearth_lan.pem"
field() { sed -n "s/^$1=//p" <<<"$text" | head -1 | tr -d '\r'; }
ok=""
for i in $(seq 1 40); do
  text=$(curl -fsSL "$url?nocache=$RANDOM" 2>/dev/null || true)
  now=$(date +%s); end=$(field end_epoch); upd=$(field updated_epoch)
  if [ "$(field state)" = live ] && [ -n "$end" ] && [ -n "$upd" ] && [ "$end" -gt $((now + 600)) ] && [ "$upd" -gt $((now - 900)) ]; then ok=1; break; fi
  echo "Waiting for the game server on the Linux PC to come up (check $i of 40, every 30 s)..."; sleep 30
done
[ -n "$ok" ] || { echo "No live server found in 20 minutes. Is the Linux PC on and running its station?"; exit 1; }
sed -n '/-----BEGIN CERTIFICATE-----/,/-----END CERTIFICATE-----/p' <<<"$text" | tr -d '\r' >"$pem"
[ -s "$pem" ] || { echo "The server info has no certificate."; exit 1; }
gw="$(field ip):$(field tcp_port)"
echo "Server found on $(field machine) at $gw, $(( ($(field end_epoch) - $(date +%s)) / 60 )) minutes left in this session. Starting the game."
cmd=("${run[@]}" -- "--gateway=$gw" "--dev-cert=$pem")
[ "${1:-}" = --dry-run ] && { echo "DRYRUN ${cmd[*]}"; exit 0; }
exec "${cmd[@]}"
