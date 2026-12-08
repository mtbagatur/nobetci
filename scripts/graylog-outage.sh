#!/usr/bin/env bash
# N6: what happens to logs while Graylog is down, with Kafka in between?
# Sends a marked burst of failed logins (unique usernames) and measures:
#   - Kafka consumer lag of group "graylog" while Graylog is down and after it returns
#   - how many marked log lines reach the search index (sent vs. found)
#   - delay between the log's own timestamp and Graylog's receive timestamp
#   - whether the login-failure-burst alert fires for the burst
# Usage: scripts/graylog-outage.sh <label> <down_seconds> [burst_size]
#   down_seconds=0 is the control run (Graylog stays up).
# Writes docs/examples/kafka-buffer/<label>.txt
set -uo pipefail
label=$1; down=$2; n=${3:-30}
out=docs/examples/kafka-buffer/$label.txt
mkdir -p "$(dirname "$out")"
KC=${KC_URL:-http://localhost:8080}
mark="n6${label//[^a-z0-9]/}$(date +%H%M%S)"
os() { docker exec nobetci-opensearch-1 curl -s -H 'Content-Type: application/json' "localhost:9200/$1" -d "$2"; }
lag() { docker exec nobetci-kafka-1 /opt/kafka/bin/kafka-consumer-groups.sh --bootstrap-server localhost:9092 \
          --describe --group graylog 2>/dev/null | awk '$2=="keycloak-logs"{print "committed="$4" end="$5" lag="$6}'; }
now() { date -u +%FT%T.%3NZ; }

{
echo "label: $label"
echo "marker: username prefix $mark-, $n failed logins from one address"
echo "graylog down for: ${down}s"
echo "start: $(now)  kafka: $(lag)"
t0=$(date +%s)
if [ "$down" -gt 0 ]; then
  docker compose stop graylog >/dev/null 2>&1
  echo "graylog stopped: $(now)  kafka: $(lag)"
  sleep 20
fi
burst_start=$(now)
for i in $(seq 1 "$n"); do
  curl -s -o /dev/null -d "client_id=portal-web&grant_type=password&username=${mark}-${i}&password=x" \
    "$KC/realms/portal/protocol/openid-connect/token"
done
echo "burst sent: $burst_start -> $(now)"
if [ "$down" -gt 0 ]; then
  while [ $(( $(date +%s) - t0 )) -lt "$down" ]; do sleep 30; echo "  during outage $(now)  kafka: $(lag)"; done
  docker compose start graylog >/dev/null 2>&1
  t_start=$(date +%s)
  echo "graylog started: $(now)"
  for _ in $(seq 1 120); do
    l=$(lag); case "$l" in *lag=0) break;; esac; sleep 5
  done
  echo "lag back to 0: $(now) ($(( $(date +%s) - t_start ))s after start)  kafka: $(lag)"
fi
sleep 150   # alert definitions run every 30 s over a 60 s window; give them time
q='{"size":500,"_source":["timestamp","gl2_receive_timestamp","event_username"],"query":{"prefix":{"event_username":"'"$mark"'"}}}'
os 'graylog_*/_search' "$q" | python3 -c '
import json,sys
from datetime import datetime
f="%Y-%m-%d %H:%M:%S.%f"
h=json.load(sys.stdin)["hits"]["hits"]
d=sorted((datetime.strptime(x["_source"]["gl2_receive_timestamp"],f)-datetime.strptime(x["_source"]["timestamp"],f)).total_seconds() for x in h)
print("marked lines found in index:", len(h), "of", '"$n"')
if d: print("delay log->graylog (s): min %.1f  median %.1f  max %.1f" % (d[0], d[len(d)//2], d[-1]))'
eq='{"size":20,"sort":[{"timestamp":"asc"}],"query":{"range":{"timestamp_processing":{"gte":"'"$(date -u -d "@$t0" '+%Y-%m-%d %H:%M:%S.000')"'"}}}}'
os 'gl-events_*/_search' "$eq" | python3 -c '
import json,sys
h=json.load(sys.stdin)["hits"]["hits"]
print("graylog alerts created since start:", len(h))
for x in h:
    s=x["_source"]; print("  ", s.get("message"), "| window", s.get("timerange_start"), "->", s.get("timerange_end"), "| created", s.get("timestamp_processing"))'
echo "end: $(now)"
} 2>&1 | tee "$out"
