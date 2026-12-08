#!/usr/bin/env bash
# N7: how many alert events and how many triage reports does one incident produce?
# Two known incidents: a burst of 30 failed logins, then PostgreSQL frozen for 75 s (8 minutes apart).
# Counts Graylog events (gl-events_*) and reports/ files created since the start, per alert definition.
# Usage: scripts/alert-noise.sh <label>   (settings are whatever graylog/tune_noise.py left in place)
set -euo pipefail
label=${1:-}
[[ "$label" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || { echo "usage: $0 <new-label>" >&2; exit 1; }
out=docs/examples/alert-noise/$label.txt
[ ! -e "$out" ] || { echo "refusing to overwrite $out" >&2; exit 1; }
mkdir -p "$(dirname "$out")"
shopt -s nullglob
os() { docker exec nobetci-opensearch-1 curl -fsS -H 'Content-Type: application/json' "localhost:9200/$1" -d "$2"; }
{
echo "label: $label"
t0=$(date +%s); start=$(date -u '+%Y-%m-%d %H:%M:%S.000')
echo "start: $(date -u +%FT%TZ)"
echo "incident 1: $(date -u +%T) login burst (30 failed logins)"; scripts/login-burst.sh 30 >/dev/null 2>&1
sleep 480
echo "incident 2: $(date -u +%T) database frozen 75 s"; scripts/db-outage.sh 75 >/dev/null 2>&1
echo "incident 2 over: $(date -u +%T)"
sleep 300
echo "end: $(date -u +%T)"
echo "graylog events since start (time created | definition | window):"
os 'gl-events_*/_search' '{"size":200,"track_total_hits":true,"sort":[{"timestamp":"asc"}],"query":{"range":{"timestamp":{"gte":"'"$start"'"}}},"_source":["timestamp","message","timerange_start","timerange_end"]}' | python3 -c '
import json,sys,collections
result=json.load(sys.stdin)
assert not result.get("timed_out") and not result.get("_shards",{}).get("failed"), "incomplete search"
hits=result["hits"]
assert len(hits["hits"]) == hits["total"]["value"], "event search truncated"
h=[x["_source"] for x in hits["hits"]]
for s in h: print("  ", s["timestamp"][11:19], "|", s["message"].split(":")[0], "|", s["timerange_start"][11:19], "->", s["timerange_end"][11:19])
c=collections.Counter(s["message"].split(":")[0] for s in h)
print("events per definition:", dict(c))'
echo "triage reports since start:"
n=0; for f in reports/*.md; do ts=$(basename "$f" | cut -c1-15); e=$(date -u -d "${ts:0:8} ${ts:9:2}:${ts:11:2}:${ts:13:2}" +%s); [ "$e" -ge "$t0" ] && { echo "   $(basename "$f")"; n=$((n+1)); }; done
echo "reports: $n"
} | tee "$out"
