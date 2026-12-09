#!/usr/bin/env bash
# Scenario 8: an alert storm through the n8n alert-intake webhook, with an n8n restart in the middle.
# Phase A: 3 alerts re-sent every 5 s for 60 s (as Prometheus re-notifies), plus one on another service.
# Phase B: n8n restarts, then the same alerts arrive again within the 10 min window.
# Writes docs/examples/n8n-dedup/<label>/{posts.tsv,run.txt}
set -uo pipefail
label=${1:-storm-1}; dir=docs/examples/n8n-dedup/$label; mkdir -p "$dir"
U=http://127.0.0.1:5689/webhook/alert
out=$dir/posts.tsv; printf 'utc\tphase\talertname\tservice\thttp\tresponse\n' >"$out"
post() { r=$(curl -s -m 10 -w '\t%{http_code}' -X POST "$U" -H 'Content-Type: application/json' -d "{\"alertname\":\"$2\",\"service\":\"$3\"}")
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "$1" "$2" "$3" "${r##*$'\t'}" "${r%$'\t'*}" >>"$out"; }
wait_up() { until curl -s -m 3 -o /dev/null -w '%{http_code}' -X POST "$U" -H 'Content-Type: application/json' -d '{"alertname":"probe","service":"probe"}' | grep -q 200; do sleep 2; done; }
wait_up
for i in $(seq 1 12); do
  post A KeycloakDbConnectionsHeldFast login; post A KeycloakDbConnectionsHeld login; post A KeycloakLoginsStalled login
  [ "$i" = 6 ] && post A KeycloakDbConnectionsHeldFast admin
  sleep 5
done
t=$(date -u +%FT%TZ); docker restart nobetci-n8n-lab-1 >/dev/null; wait_up; echo "n8n restarted $t, webhook answering again $(date -u +%FT%TZ)" >"$dir/run.txt"
for i in 1 2 3; do post B KeycloakDbConnectionsHeldFast login; post B KeycloakDbConnectionsHeld login; post B KeycloakLoginsStalled login; sleep 5; done
python3 - "$out" >>"$dir/run.txt" <<'P'
import csv, json, sys
rows = list(csv.DictReader(open(sys.argv[1]), delimiter="\t"))
for ph in ("A", "B"):
    r = [x for x in rows if x["phase"] == ph]
    ok = [x for x in r if x["http"] == "200"]
    fw = [x for x in ok if json.loads(x["response"])["forward"]]
    print(f"phase {ph}: {len(r)} alerts posted, {len(ok)} answered 200, {len(fw)} forwarded: " + ", ".join(f"{x['alertname']}/{x['service']}" for x in fw))
P
cat "$dir/run.txt"
