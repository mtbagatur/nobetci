#!/usr/bin/env bash
# Steady login traffic so an APM tool has a normal baseline to compare against.
# One login every LOAD_INTERVAL seconds (default 1), rotating over the smoke accounts (parallel logins on one account trigger brute-force lockout).
# Usage: scripts/steady-load.sh <seconds> <outfile>   Each line: UTC time, HTTP code, seconds taken.
set -uo pipefail
KC=${KC_URL:-http://localhost:8080}
dur=${1:-600}; out=${2:-/dev/stdout}
end=$((SECONDS + dur)); i=0
while [ $SECONDS -lt $end ]; do
  i=$(( i % 10 + 1 ))
  ( r=$(curl -s -o /dev/null -m 30 -w '%{http_code} %{time_total}' \
      -d "client_id=portal-web&grant_type=password&username=smoke-$(printf %02d $i)&password=Smoke-Parola-9" \
      "$KC/realms/portal/protocol/openid-connect/token")
    echo "$(date -u +%FT%TZ) $r" >>"$out" ) &
  sleep "${LOAD_INTERVAL:-1}"
done
wait
