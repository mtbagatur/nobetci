#!/usr/bin/env bash
# Post-deployment check: one concurrent real login per smoke account; all must return 200 within the time limit.
# Separate accounts are required: Keycloak brute-force protection locks an account that logs in too fast in parallel.
set -uo pipefail
KC=${KC_URL:-http://localhost:8080}
N=${SMOKE_USERS:-10}
LIMIT=${SMOKE_TIMEOUT:-5}
tmp=$(mktemp)
for i in $(seq 1 "$N"); do
  curl -s -o /dev/null -m "$LIMIT" -w '%{http_code}\n' -d "client_id=portal-web&grant_type=password&username=smoke-$(printf %02d "$i")&password=Smoke-Parola-9" \
    "$KC/realms/portal/protocol/openid-connect/token" >>"$tmp" &
done
wait
ok=$(grep -c '^200$' "$tmp" || true)
rm -f "$tmp"
echo "smoke: $ok/$N logins succeeded within ${LIMIT}s"
[ "$ok" -eq "$N" ]
