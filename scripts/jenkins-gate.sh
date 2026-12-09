#!/usr/bin/env bash
# Scenario 7: run the Jenkins release-gate pipeline four times around a database freeze.
#   1 healthy   2 right after postgres is paused (before any alert)   3 while the held-connection alert fires   4 after recovery
# Writes docs/examples/jenkins-gate/<label>/{run.txt,build-N.log}
set -uo pipefail
label=${1:-gate-1}; dir=docs/examples/jenkins-gate/$label; mkdir -p "$dir"
J=http://localhost:8081; AUTH="admin:$(cat jenkins/secrets/admin)"
jar=$(mktemp)
crumb() { curl -s -c "$jar" -b "$jar" -u "$AUTH" "$J/crumbIssuer/api/json" | python3 -c 'import json,sys; c=json.load(sys.stdin); print(c["crumbRequestField"]+":"+c["crumb"])'; }
firing() { curl -s localhost:9090/api/v1/query --data-urlencode 'query=ALERTS{alertstate="firing"}' | python3 -c 'import json,sys; print(" ".join(sorted(r["metric"]["alertname"] for r in json.load(sys.stdin)["data"]["result"])) or "none")'; }
build() {  # $1 = run number, $2 = description
  local next; next=$(curl -s -u "$AUTH" "$J/job/release-gate/api/json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["nextBuildNumber"])')
  local t; t=$(date -u +%FT%TZ); local al; al=$(firing)
  curl -s -b "$jar" -u "$AUTH" -H "$(crumb)" -X POST "$J/job/release-gate/build" -o /dev/null
  until curl -s -u "$AUTH" "$J/job/release-gate/$next/api/json" 2>/dev/null | python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin)["result"] else 1)' 2>/dev/null; do sleep 2; done
  curl -s -u "$AUTH" "$J/job/release-gate/$next/consoleText" > "$dir/build-$1.log"
  local res; res=$(curl -s -u "$AUTH" "$J/job/release-gate/$next/api/json" | python3 -c 'import json,sys; j=json.load(sys.stdin); print(j["result"], round(j["duration"]/1000,1), "s")')
  local stages; stages=$(python3 -c 'import sys; t=open(sys.argv[1]).read(); out=[l for l in t.splitlines() if l.startswith(("smoke:","firing:"))]; print("deploy " + ("ran" if "gate open" in t else "skipped") + ("; " + "; ".join(out) if out else ""))' "$dir/build-$1.log")
  echo "run $1 ($2) at $t; alerts firing at trigger: $al; result: $res; stages: $stages" | tee -a "$dir/run.txt"
}
: > "$dir/run.txt"
# Keycloak's first logins after a start can exceed the 5 s smoke limit; warm it up so run 1 measures a healthy service.
until KC_URL=http://localhost:8080 scripts/smoke.sh >/dev/null 2>&1; do sleep 5; done; sleep 10
build 1 healthy
docker compose pause postgres >/dev/null; p=$(date -u +%FT%TZ); echo "postgres paused $p" | tee -a "$dir/run.txt"
sleep 5; build 2 "5 s into freeze"
until [ "$(firing)" != none ]; do sleep 5; done; build 3 "alert firing"
docker compose unpause postgres >/dev/null; echo "postgres unpaused $(date -u +%FT%TZ)" | tee -a "$dir/run.txt"
until [ "$(firing)" = none ]; do sleep 5; done; sleep 10; build 4 "after recovery"
rm -f "$jar"
