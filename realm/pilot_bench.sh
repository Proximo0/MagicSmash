#!/usr/bin/env bash
# How far one pilot (client/tests/pilot.gd) gets alone, over seeded runs: a fresh dev gateway per seed, the pilot
# headless (no Xvfb, no film), then one row a seed and the means. docs/realm/ops.md "Party pilots".
#   ./pilot_bench.sh [--seeds=1,2,3,4,5] [--secs=180] [--mode=solo|descent] [--class=1] [--field=1] [--fields=0,1,2]
#       [--levels=2] [--monsters=4000] [--out=/tmp/pilot_bench] [--port=7841] [--extra="--flag ..."]
# --fields: the fields the gateway opens (the pilot starts in --field and may walk on to a harder one when strong).
# descent: the gateway sets THE DESCENT's crypt stair 300 px east of the hero (--stair) so the run is the crypt's.
# Prints one PILOT_BENCH_ROW per seed and PILOT_BENCH runs= kills= downs= falls= alive_pct= coin= banked= level=
# heart_px= field_max= floors= secs_field= (means; alive_pct is the share of her field time she was on her feet;
# a fallen lone hero rises at the gate). Kills are those credited to her (a lower bound, as the pilot counts them). Needs only a release realm-gateway and the client module.
set -u
cd "$(dirname "$0")"
seeds=1,2,3,4,5; secs=180; mode=solo; cls=1; field=1; fields=; levels=2; monsters=4000; out=/tmp/pilot_bench; port=7841; extra=
for a in "$@"; do
	case "$a" in
		--seeds=*) seeds=${a#*=} ;; --secs=*) secs=${a#*=} ;; --mode=*) mode=${a#*=} ;; --class=*) cls=${a#*=} ;;
		--field=*) field=${a#*=} ;; --fields=*) fields=${a#*=} ;; --levels=*) levels=${a#*=} ;; --monsters=*) monsters=${a#*=} ;;
		--out=*) out=${a#*=} ;; --port=*) port=${a#*=} ;; --extra=*) extra=${a#*=} ;;
		*) echo "unknown $a"; exit 2 ;;
	esac
done
[ -n "$fields" ] || fields=$field
GODOT=${GODOT:-godot}
[ -x ./target/release/realm-gateway ] || { echo "PILOT_BENCH FAIL no target/release/realm-gateway (cargo build --release -p realm-gateway)"; exit 1; }
mkdir -p "$out"; out=$(cd "$out" && pwd)
pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done; sleep 0.5; for p in "${pids[@]}"; do kill -9 "$p" 2>/dev/null; done; pids=(); }
trap cleanup EXIT
for s in ${seeds//,/ }; do
	d="$out/seed$s"; rm -rf "$d"; mkdir -p "$d"
	db="$d/gw.db"
	more=(); [ "$mode" = descent ] && more=(--stair=300)
	./target/release/realm-gateway --db="$db" --dev-cert --dev-login --dev-grant --bind=127.0.0.1 --port="$port" --field-port=$((port + 100)) \
		--fields="$fields" --monsters="$monsters" --threads=1 --seed="$s" "${more[@]}" >"$d/gateway.log" 2>&1 &
	pids+=($!)
	for _ in $(seq 1 50); do grep -q LISTEN "$d/gateway.log" 2>/dev/null && break; sleep 0.2; done
	if ! grep -q LISTEN "$d/gateway.log"; then echo "PILOT_BENCH_ROW seed=$s FAIL gateway"; cleanup; continue; fi
	# shellcheck disable=SC2086
	timeout $((secs + 240)) "$GODOT" --headless --path "${CLIENT:-client}" -s res://tests/pilot.gd -- --gateway=127.0.0.1:"$port" --dev-cert="$db.dev-cert.pem" \
		--mode="$mode" --class="$cls" --name=BENCH --secs="$secs" --field="$field" --levels="$levels" --seed="$s" --lead --out="$d/hero" $extra >"$d/pilot.log" 2>&1
	cleanup
	python3 - "$d/hero/pilot.json" "$s" <<'EOF'
import json, sys
try:
    h = json.load(open(sys.argv[1]))
except Exception as e:
    print(f"PILOT_BENCH_ROW seed={sys.argv[2]} FAIL {e}")
    sys.exit()
s = h["stats"]
fs = max(float(s.get("field_secs", 0)), 1.0)
print("PILOT_BENCH_ROW seed=%s kills=%d downs=%d falls=%d alive_pct=%d coin=%d banked=%d level=%d heart_px=%d field_max=%d floors=%d secs_field=%d dodges=%d shots=%d havens=%d rites=%d camps=%d nodes=%d" % (
    sys.argv[2], s.get("kills", 0), s.get("downs", 0), s.get("falls", 0), round(100 * (1 - float(s.get("secs_down", 0)) / fs)),
    s.get("coin_end", 0), s.get("coin_banked", 0), s.get("level_end", 0), s.get("heart_px_min", 0), s.get("field_max", -1),
    s.get("floors_cleared", 0), fs, s.get("dodges", 0), s.get("shots_dodged", 0), s.get("havens", 0), s.get("rites", 0),
    s.get("camps", 0), s.get("nodes", 0)))
EOF
done | tee "$out/rows.txt"
python3 - "$out/rows.txt" <<'EOF'
import sys
rows = [dict(kv.split("=") for kv in l.split()[1:] if "=" in kv) for l in open(sys.argv[1]) if "FAIL" not in l]
keys = ["kills", "downs", "falls", "alive_pct", "coin", "banked", "level", "heart_px", "field_max", "floors", "secs_field"]
mean = {k: (sum(float(r[k]) for r in rows) / len(rows) if rows else 0) for k in keys}
print("PILOT_BENCH runs=%d " % len(rows) + " ".join("%s=%.1f" % (k, mean[k]) for k in keys))
EOF
