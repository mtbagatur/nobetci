#!/usr/bin/env bash
# N11: what WebLogic shows while its database is frozen.
# Pauses PostgreSQL, sends <clients> requests to /dbcheck/ (one DB query through data source jdbc/nobetci,
# pool max 5, reserve timeout 10 s, StuckThreadMaxTime 60 s), polls the REST management API every 10 s,
# then unpauses and records how requests and the server recover.
# Usage: scripts/weblogic-db-freeze.sh <label> <freeze_seconds> [clients]
# Writes docs/examples/weblogic-db-freeze/<label>.txt
set -uo pipefail
label=$1; freeze=$2; n=${3:-8}
out=docs/examples/weblogic-db-freeze/$label.txt; mkdir -p "$(dirname "$out")"
tmp=$(mktemp -d); C="docker compose -f compose.yaml -f compose.weblogic.yaml"
LOG=/u01/oracle/user_projects/domains/base_domain/servers/AdminServer/logs/AdminServer.log
now() { date -u +%T; }
req() { curl -s -m 240 -o "$tmp/body$1" -w "%{http_code} %{time_total}" localhost:7001/dbcheck/; }
{
echo "label: $label  freeze: ${freeze}s  clients: $n  (pool max 5, reserve timeout 10s, StuckThreadMaxTime 60s)"
echo "$(now) before: $(scripts/wls-state.sh)"
echo "$(now) baseline request: $(req base) $(head -c 60 "$tmp/bodybase")"
$C pause postgres >/dev/null 2>&1; t0=$(date +%s); echo "$(now) postgres paused"
for i in $(seq 1 "$n"); do ( r=$(req "$i"); echo "$i $(( $(date +%s)-t0 )) $r" > "$tmp/res$i" ) & sleep 1; done
while [ $(( $(date +%s)-t0 )) -lt "$freeze" ]; do sleep 10; echo "$(now) +$(( $(date +%s)-t0 ))s: $(scripts/wls-state.sh)"; done
$C unpause postgres >/dev/null 2>&1; t1=$(date +%s); echo "$(now) postgres unpaused (+$(( t1-t0 ))s)"
for _ in 1 2 3 4 5 6; do sleep 10; echo "$(now) +$(( $(date +%s)-t0 ))s: $(scripts/wls-state.sh)"; done
wait
echo "requests sent during freeze (client, ended +s after pause, http code, seconds, body):"
for i in $(seq 1 "$n"); do read -r c s code tt < "$tmp/res$i"; b=$(tr '\n' ' ' < "$tmp/body$i" | grep -oE 'ok db_time|ResourceLimitException|Exception[^ ]*|Reserve[^ ]*|timeout' | head -2 | tr '\n' ' '); echo "  #$c +${s}s -> $code ${tt}s ${b:-(empty body)}"; done
echo "$(now) after request: $(req after) $(head -c 60 "$tmp/bodyafter")"
echo "$(now) after: $(scripts/wls-state.sh)"
echo "server log lines since start, by message id:"
scripts/wls-log-since.sh "$t0" | grep -oE '<BEA-[0-9]+>' | sort | uniq -c | sed 's/^/  /'
scripts/wls-log-since.sh "$t0" | grep -oE '<BEA-000337> <[^>]{0,170}' | head -2 | sed 's/^/  /'
echo "server log files: $(docker exec nobetci-weblogic-1 sh -c "ls ${LOG}*" | xargs -n1 basename | tr '\n' ' ')"
} | tee "$out"
rm -rf "$tmp"
