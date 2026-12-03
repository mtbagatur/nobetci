#!/usr/bin/env bash
# One database-freeze run under a stated pool condition, with the outcome recorded.
#   cold: Keycloak restarted just before the freeze (pool holds only its first connections)
#   warm: 6 smoke rounds just before the freeze (pool already holds many idle connections)
# Usage: scripts/freeze-run.sh cold|warm <label> [compose files...]
# Writes docs/examples/db-freeze-matrix/<label>.txt
set -uo pipefail
cond=$1; label=$2; shift 2
DC=(docker compose); for f in "$@"; do DC+=(-f "$f"); done
out=docs/examples/db-freeze-matrix/$label.txt
mkdir -p "$(dirname "$out")"
prom() { curl -s 'http://localhost:9090/api/v1/query' --data-urlencode "query=$1" | python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; print(r[0]["value"][1] if r else "no data")'; }
wait_healthy() { for _ in $(seq 1 90); do [ "$(docker inspect -f '{{.State.Health.Status}}' nobetci-keycloak-1)" = healthy ] && return 0; sleep 2; done; return 1; }

if [ "$cond" = cold ]; then
  "${DC[@]}" restart keycloak >/dev/null 2>&1; wait_healthy; sleep 20
else
  for _ in 1 2 3 4 5 6; do scripts/smoke.sh >/dev/null 2>&1; sleep 2; done; sleep 15
fi
agent=$(docker exec nobetci-keycloak-1 sh -c 'grep -c liboneagentproc /proc/1/maps' 2>/dev/null || echo 0)
before_reports=$(ls reports | wc -l)
pool_before="open=$(prom 'sum(agroal_available_count)+sum(agroal_active_count)') max_used=$(prom 'sum(agroal_max_used_count)')"
start=$(date -u +%FT%TZ)
client=$(scripts/db-outage.sh 75 2>/dev/null | grep -E '^[0-9 ]+$')
resumed=$(date -u +%FT%TZ)
sleep 90
acq=$(docker logs --since "$start" --until "$resumed" nobetci-keycloak-1 2>&1 | grep -c -i 'acquisition timeout')
new_reports=$(ls -t reports | head -n $(( $(ls reports | wc -l) - before_reports )) | grep database-unavailable | tr '\n' ' ')
n5xx=$(echo "$client" | tr ' ' '\n' | grep -c '^5')
n000=$(echo "$client" | tr ' ' '\n' | grep -c '^000')
{
  echo "label: $label"
  echo "condition: $cond pool; oneagent_loaded: $([ "$agent" -gt 0 ] && echo yes || echo no)"
  echo "freeze: $start -> $resumed (postgres paused 75s)"
  echo "pool before freeze: $pool_before"
  echo "client codes during freeze: $client"
  echo "client 5xx: $n5xx; client timeouts (000): $n000"
  echo "keycloak 'acquisition timeout' log lines during freeze: $acq"
  echo "graylog database-unavailable report created: ${new_reports:-none}"
} | tee "$out"
