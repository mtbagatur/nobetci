#!/usr/bin/env bash
# Scenario 2: the database stops answering for a while (frozen, not crashed), then recovers.
set -euo pipefail
KC=${KC_URL:-http://localhost:8080}
SECONDS_DOWN=${1:-75}
docker compose pause postgres
echo "postgres paused for ${SECONDS_DOWN}s; sending login traffic"
end=$((SECONDS + SECONDS_DOWN))
while [ $SECONDS -lt $end ]; do
  curl -s -o /dev/null -m 8 -w '%{http_code} ' -d "client_id=portal-web&grant_type=password&username=ayse&password=Dogru-Parola-1" \
    "$KC/realms/portal/protocol/openid-connect/token" || true
  sleep 2
done
echo
docker compose unpause postgres
echo "postgres resumed"
