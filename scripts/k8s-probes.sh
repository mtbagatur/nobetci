#!/usr/bin/env bash
# Kubernetes probes during a PostgreSQL freeze, on a local kind cluster named "nobetci".
# A: readiness /health/ready, liveness /health/live.  B: liveness also on /health/ready.
# The freeze uses the cgroup v2 freezer of the postgres container (what `docker pause` does).
# Usage: scripts/k8s-probes.sh <A|B>   Writes docs/examples/k8s-probes/<A|B>-1/{run.txt,states.txt,load.txt,events.txt}
# The cluster is left running; delete it with: kind delete cluster --name nobetci
set -uo pipefail
mode=${1:?usage: k8s-probes.sh <A|B>}; label=${LABEL:-$mode-1}
base=${BASE:-30}; freeze=${FREEZE:-120}; maxrec=${MAXREC:-600}
dir=docs/examples/k8s-probes/$label; mkdir -p "$dir"
export KUBECONFIG=${KIND_KUBECONFIG:-${TMPDIR:-/tmp}/nobetci-kind.kubeconfig}  # keeps ~/.kube/config untouched
node=nobetci-control-plane; URL=http://127.0.0.1:18080
k() { kubectl -n nobetci "$@"; }
now() { date -u +%FT%TZ; }

avail=$(free -m | awk '/^Mem:/{print $7}')
[ "$avail" -ge 3000 ] || { echo "only ${avail} MB available, need 3000; not running"; exit 1; }

kind get clusters 2>/dev/null | grep -qx nobetci || \
  kind create cluster --name nobetci --image kindest/node:v1.32.2 --config k8s/kind.yaml --kubeconfig "$KUBECONFIG" || exit 1
for img in postgres:16 quay.io/keycloak/keycloak:26.0; do
  # `kind load docker-image` fails with Docker's containerd image store (multi-platform index, missing digests);
  # saving one platform and importing it with ctr works.
  docker exec $node crictl inspecti "$img" >/dev/null 2>&1 || \
    docker save --platform linux/amd64 "$img" | docker exec -i $node ctr -n k8s.io images import - >/dev/null || exit 1
done

# Fresh namespace per run; the database password is random and never written to disk.
kubectl delete ns nobetci --ignore-not-found --wait >/dev/null
kubectl create ns nobetci >/dev/null
k create secret generic keycloak-db --from-literal=password="$(python3 -c 'import secrets;print(secrets.token_urlsafe(18))')" >/dev/null
k create configmap portal-realm --from-file=portal-realm.json=keycloak/portal-realm.json >/dev/null
k apply -f k8s/postgres.yaml -f k8s/keycloak-service.yaml >/dev/null && k rollout status deploy/postgres --timeout=180s >/dev/null || exit 1
if [ "$mode" = B ]; then
  kubectl patch --local -f k8s/keycloak.yaml --type json --patch-file k8s/liveness-on-ready.patch.json -o yaml | k apply -f - >/dev/null
else
  k apply -f k8s/keycloak.yaml >/dev/null
fi
k rollout status deploy/keycloak --timeout=400s >/dev/null || { echo "keycloak did not become ready"; exit 1; }
warm=no; for _ in $(seq 1 60); do KC_URL=$URL scripts/smoke.sh >/dev/null 2>&1 && { warm=yes; break; }; sleep 3; done  # warm up first logins
[ $warm = yes ] || { echo "smoke never passed before the freeze; not running"; exit 1; }

: >"$dir/states.txt"; : >"$dir/load.txt"; : >"$dir/health.txt"; rm -f "$dir/.stop"
# Every second: container ready, restart count, waiting reason, ready endpoints behind the Service.
(while [ ! -e "$dir/.stop" ]; do
  p=$(k get pod -l app=keycloak -o jsonpath='{range .items[*]}{.status.containerStatuses[0].ready} {.status.containerStatuses[0].restartCount} {.status.containerStatuses[0].state.waiting.reason}{end}' 2>/dev/null)
  set -- $p
  e=$(k get endpointslices -l kubernetes.io/service-name=keycloak -o jsonpath='{range .items[*].endpoints[*]}{.conditions.ready}{" "}{end}' 2>/dev/null | grep -o true | wc -l)
  echo "$(now) ready=${1:-?} restarts=${2:-?} waiting=${3:--} ready_endpoints=$e" >>"$dir/states.txt"
  sleep 1
done) &
# Every 2 s from the node: what the probes see on the management port. Line: time, endpoint, body|HTTP code|seconds.
kcip=$(k get pod -l app=keycloak -o jsonpath='{.items[0].status.podIP}')
(while [ ! -e "$dir/.stop" ]; do
  for ep in ready live; do
    r=$(docker exec $node curl -s -m 3 -w '|%{http_code}|%{time_total}' "http://$kcip:9000/health/$ep" | tr -d ' \n')
    echo "$(now) $ep $r" >>"$dir/health.txt"
  done
  sleep 2
done) &
# One login every 5 s through the Service (NodePort), alternating two accounts. Line: start time, HTTP code, seconds (000 = no response).
(i=0; while [ ! -e "$dir/.stop" ]; do
  i=$((i + 1)); u=$([ $((i % 2)) -eq 0 ] && echo ayse || echo mehmet); pw=$([ $u = ayse ] && echo Dogru-Parola-1 || echo Dogru-Parola-2)
  ( t=$(now); r=$(curl -s -o /dev/null -m 30 -w '%{http_code} %{time_total}' \
      -d "client_id=portal-web&grant_type=password&username=$u&password=$pw" "$URL/realms/portal/protocol/openid-connect/token")
    echo "$t $r" >>"$dir/load.txt" ) &
  sleep 5
done; wait) &

sleep "$base"
pg=$(k get pod -l app=postgres -o jsonpath='{.items[0].status.containerStatuses[0].containerID}'); pg=${pg#containerd://}
cg=$(docker exec $node sh -c "find /sys/fs/cgroup -type d -name '*$pg*' | head -1")
t1=$(now); docker exec $node sh -c "echo 1 > $cg/cgroup.freeze"
sleep 2; frozen=$(docker exec $node sh -c "grep frozen $cg/cgroup.events")
sleep $((freeze - 2))
t2=$(now); docker exec $node sh -c "echo 0 > $cg/cgroup.freeze"
rounds=0; t3=never; end=$((SECONDS + maxrec))
while [ $SECONDS -lt $end ]; do
  rounds=$((rounds + 1))
  if KC_URL=$URL scripts/smoke.sh >/dev/null 2>&1; then t3=$(now); break; fi
  sleep 2
done
sleep 30; touch "$dir/.stop"; wait; rm -f "$dir/.stop"; t4=$(now)

k get events --sort-by=.firstTimestamp -o custom-columns=FIRST:.firstTimestamp,LAST:.lastTimestamp,COUNT:.count,OBJECT:.involvedObject.name,REASON:.reason,MESSAGE:.message >"$dir/events.txt"
{ k logs deploy/keycloak --previous 2>/dev/null; k logs deploy/keycloak; } >"$dir/.kc.log"
secs() { python3 -c 'import sys,datetime as d; f=lambda s:d.datetime.strptime(s,"%Y-%m-%dT%H:%M:%SZ"); print(int((f(sys.argv[2])-f(sys.argv[1])).total_seconds()))' "$1" "$2"; }
{
  echo "label: $label (setup $mode)"
  echo "kubernetes: $(kubectl version -o json | python3 -c 'import json,sys;print(json.load(sys.stdin)["serverVersion"]["gitVersion"])'), kind node kindest/node:v1.32.2"
  echo "liveness:  $(k get deploy keycloak -o jsonpath='{.spec.template.spec.containers[0].livenessProbe}')"
  echo "readiness: $(k get deploy keycloak -o jsonpath='{.spec.template.spec.containers[0].readinessProbe}')"
  echo "startup:   $(k get deploy keycloak -o jsonpath='{.spec.template.spec.containers[0].startupProbe}')"
  echo "freeze method: cgroup.freeze=1 on $cg ($frozen 2 s later)"
  echo "freeze:   $t1 -> $t2 (${freeze}s)"
  if [ "$t3" = never ]; then echo "smoke 10/10: not reached within ${maxrec}s of unfreeze ($rounds rounds)"
  else echo "smoke 10/10: $t3, $(secs "$t2" "$t3") s after unfreeze ($rounds rounds)"; fi
  echo "end: $t4"
  echo "final restart count: $(k get pod -l app=keycloak -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}')"
  echo "client before freeze: $(python3 scripts/load-stats.py "$dir/load.txt" 0 "$t1")"
  echo "client during freeze: $(python3 scripts/load-stats.py "$dir/load.txt" "$t1" "$t2")"
  echo "client after unfreeze: $(python3 scripts/load-stats.py "$dir/load.txt" "$t2" "$t4")"
  echo "keycloak log (current + previous container): 'Acquisition timeout' $(grep -c 'Acquisition timeout' "$dir/.kc.log"), LOGIN_ERROR user_temporarily_disabled $(grep -c 'user_temporarily_disabled' "$dir/.kc.log") (users: $(grep -o 'user_temporarily_disabled.*username="[a-z0-9-]*"' "$dir/.kc.log" | grep -o 'username="[a-z0-9-]*"' | sort | uniq -c | tr -s ' ' | tr '\n' ';'))"
  echo "health/ready samples (health.txt) by HTTP code: $(python3 - "$dir/health.txt" "$t1" "$t2" <<'EOF2'
import sys, collections
f, a, b = sys.argv[1:4]
win = {"before": collections.Counter(), "freeze": collections.Counter(), "after": collections.Counter()}
for l in open(f):
    p = l.split(maxsplit=2)
    if len(p) < 3 or p[1] != "ready": continue
    code = p[2].strip().split("|")[-2] if p[2].count("|") >= 2 else "?"
    w = "before" if p[0] < a else "freeze" if p[0] < b else "after"
    win[w][code] += 1
print(", ".join(f"{w} {dict(c)}" for w, c in win.items()))
EOF2
)"
  echo "state changes (states.txt, sampled every ~1 s; +s from freeze start):"
  python3 - "$dir/states.txt" "$t1" <<'EOF'
import sys, datetime as d
f = lambda s: d.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ")
t1 = f(sys.argv[2]); prev = None
for line in open(sys.argv[1]):
    ts, *rest = line.split()
    if rest != prev:
        print(f"  {ts} ({int((f(ts) - t1).total_seconds()):+d} s) {' '.join(rest)}"); prev = rest
EOF
} | tee "$dir/run.txt"; rm -f "$dir/.kc.log"
