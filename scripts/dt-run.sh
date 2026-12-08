#!/usr/bin/env bash
# One end-to-end run for the APM comparison: steady traffic -> database freeze -> recovery.
# Records the exact UTC windows plus what the local tools saw, so the Dynatrace side can be pulled later for the same window.
# Usage: scripts/dt-run.sh <label> <baseline_s> <freeze_s> <recovery_s>
# Writes docs/examples/dynatrace-runs/<label>/{run.txt,load.txt}
set -uo pipefail
label=$1; base=${2:-600}; freeze=${3:-360}; rec=${4:-300}
dir=${OUTDIR:-docs/examples/dynatrace-runs}/$label; mkdir -p "$dir"
load=$dir/load.txt; : >"$load"
prom() { curl -s 'http://localhost:9090/api/v1/query' --data-urlencode "query=$1" | python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; print(r[0]["value"][1] if r else "none")'; }
alerts_fired() { curl -s 'http://localhost:9090/api/v1/query' --data-urlencode "query=max_over_time(ALERTS{alertstate=\"firing\"}[$1])" | python3 -c 'import json,sys; print(" ".join(sorted(r["metric"]["alertname"] for r in json.load(sys.stdin)["data"]["result"])) or "none")'; }
agent=$(docker exec nobetci-keycloak-1 sh -c 'grep -c liboneagentproc /proc/1/maps' 2>/dev/null || echo 0)
pool=$(docker exec nobetci-keycloak-1 printenv KC_DB_POOL_MAX_SIZE 2>/dev/null || echo 20)
scripts/steady-load.sh $((base + freeze + rec)) "$load" &
t0=$(date -u +%FT%TZ); sleep "$base"
if [ -n "${PREWARM:-}" ]; then for _ in 1 2 3 4 5 6; do scripts/smoke.sh >/dev/null 2>&1; sleep 2; done; sleep 15; fi
avail=$(prom 'sum(agroal_available_count)'); maxused=$(prom 'sum(agroal_max_used_count)')
t1=$(date -u +%FT%TZ); docker compose pause postgres >/dev/null
sleep $((freeze - 20)); held=$(prom 'sum(agroal_active_count)'); waiting=$(prom 'sum(agroal_awaiting_count)'); sleep 20
alerts_freeze=$(alerts_fired "${freeze}s")
t2=$(date -u +%FT%TZ); docker compose unpause postgres >/dev/null
wait; t3=$(date -u +%FT%TZ)
acq=$(docker logs --since "$t1" --until "$t2" nobetci-keycloak-1 2>&1 | grep -c -i 'acquisition timeout')
stats() { python3 scripts/load-stats.py "$load" "$1" "$2"; }
{
  echo "label: $label"
  echo "load interval: ${LOAD_INTERVAL:-1}s"
  echo "oneagent_loaded: $([ "$agent" -gt 0 ] && echo yes || echo no); KC_DB_POOL_MAX_SIZE: $pool"
  echo "baseline: $t0 -> $t1"
  echo "freeze:   $t1 -> $t2 (postgres paused ${freeze}s)"
  echo "recovery: $t2 -> $t3"
  echo "client baseline: $(stats "$t0" "$t1")"
  echo "client freeze:   $(stats "$t1" "$t2")"
  echo "client recovery: $(stats "$t2" "$t3")"
  echo "pool at freeze start: idle $avail, max used so far $maxused; prewarm: ${PREWARM:-no}"
  echo "prometheus 20s before resume: active connections $held, waiting $waiting"
  echo "prometheus alerts firing at any point in freeze window: $alerts_freeze"
  echo "keycloak 'acquisition timeout' log lines during freeze: $acq"
  echo "dynatrace: pull with dynatrace/export.sh for $t0 .. $t3 (needs DT_READ_TOKEN)"
} | tee "$dir/run.txt"
{ echo "alert timing (ALERTS series, scripts/alert-timing.py):"; python3 scripts/alert-timing.py "$t1" "$t3" | sed 's/^/  /'; } | tee -a "$dir/run.txt"
