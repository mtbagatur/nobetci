#!/usr/bin/env bash
# Deploys a Keycloak configuration change, runs the post-deployment check and rolls back on failure.
# Usage: scripts/deploy.sh <db-pool-max-size>
set -uo pipefail
cd "$(dirname "$0")/.."
NEW=${1:?usage: deploy.sh <db-pool-max-size>}
STATE=.release
PREV=$(cat "$STATE" 2>/dev/null || echo 20)

apply() {
  KC_DB_POOL_MAX_SIZE=$1 docker compose up -d keycloak >/dev/null 2>&1
  for _ in $(seq 1 60); do
    [ "$(docker inspect -f '{{.State.Health.Status}}' nobetci-keycloak-1 2>/dev/null)" = healthy ] && return 0
    sleep 3
  done
  return 1
}

echo "deploying db pool max: $PREV -> $NEW"
if apply "$NEW" && scripts/smoke.sh; then
  echo "$NEW" >"$STATE"
  echo "deployment kept: db pool max = $NEW"
  exit 0
fi
echo "post-deployment check failed; rolling back to $PREV"
if apply "$PREV" && scripts/smoke.sh; then
  echo "$PREV" >"$STATE"
  echo "rolled back: db pool max = $PREV"
  exit 2
fi
echo "rollback did not pass the check; escalate"
exit 3
