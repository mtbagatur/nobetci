#!/usr/bin/env python3
"""Export the provisioned dashboard's historical data through Grafana, without credentials."""
import datetime as dt
import json
import pathlib
import urllib.request

OUT = pathlib.Path("docs/examples/grafana/warm120-1")
START = "2026-12-08T20:49:00Z"
END = "2026-12-08T20:59:00Z"


def millis(value):
    return int(dt.datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp() * 1000)


dashboard = json.loads(pathlib.Path("grafana/dashboards/login-health.json").read_text())
queries, titles = [], {}
for panel in dashboard["panels"]:
    for target in panel["targets"]:
        ref = f"P{panel['id']}{target['refId']}"
        titles[ref] = panel["title"]
        queries.append({**target, "refId": ref,
                        "expr": target["expr"].replace("$__rate_interval", "20s"),
                        "intervalMs": 5000, "maxDataPoints": 1000,
                        "range": True, "instant": False, "format": "time_series"})
payload = {"from": str(millis(START)), "to": str(millis(END)), "queries": queries}
request = urllib.request.Request("http://localhost:3000/api/ds/query",
                                 data=json.dumps(payload).encode(),
                                 headers={"Content-Type": "application/json"})
with urllib.request.urlopen(request, timeout=60) as response:
    result = json.load(response)
OUT.mkdir(parents=True, exist_ok=True)
(OUT / "panels.json").write_text(json.dumps(result, indent=2) + "\n")
lines = [f"Grafana /api/ds/query: {START} .. {END}",
         "Step: 5s; datasource scrape interval: 5s; $__rate_interval expanded to 20s.",
         "Completed-login increase is a rolling, extrapolated count, not a client request total.",
         "Full response: panels.json; values below are timestamped samples."]
for query in queries:
    ref = query["refId"]
    entry = result["results"][ref]
    if entry.get("error"):
        raise RuntimeError(entry["error"])
    lines += ["", f"{ref}: {titles[ref]}", f"query: {query['expr']}"]
    frames = entry.get("frames", [])
    if not frames:
        raise RuntimeError(f"No frames for {ref}")
    for frame in frames:
        times, values = frame["data"]["values"]
        labels = frame["schema"]["fields"][1].get("labels", {})
        numeric = [v for v in values if v is not None]
        if not numeric:
            raise RuntimeError(f"No numeric samples for {ref}")
        lines.append(f"series: {json.dumps(labels, sort_keys=True)}; min={min(numeric)}, max={max(numeric)}")
        for timestamp, value in zip(times, values):
            stamp = dt.datetime.fromtimestamp(timestamp / 1000, dt.timezone.utc).strftime("%H:%M:%SZ")
            lines.append(f"{stamp} {value}")
(OUT / "panels.txt").write_text("\n".join(lines) + "\n")
print(OUT / "panels.txt")
