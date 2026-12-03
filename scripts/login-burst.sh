#!/usr/bin/env bash
# Scenario 1: a burst of failed logins against the portal realm (credential guessing).
set -euo pipefail
KC=${KC_URL:-http://localhost:8080}
N=${1:-30}
for i in $(seq 1 "$N"); do
  user=$([ $((i % 2)) -eq 0 ] && echo ayse || echo mehmet)
  curl -s -o /dev/null -d "client_id=portal-web&grant_type=password&username=${user}&password=wrong-${i}" \
    "$KC/realms/portal/protocol/openid-connect/token"
done
echo "sent $N failed logins"
