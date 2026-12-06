#!/usr/bin/env python3
"""Print when each Prometheus alert went pending/firing in a window, read from the ALERTS series.

usage: alert-timing.py <freeze_start_iso> <end_iso> [prometheus_url]
"""
import datetime as dt, json, sys, urllib.parse, urllib.request

start, end = sys.argv[1], sys.argv[2]
url = sys.argv[3] if len(sys.argv) > 3 else "http://localhost:9090"
t0 = dt.datetime.fromisoformat(start.replace("Z", "+00:00")).timestamp()
for state in ("pending", "firing"):
    q = urllib.parse.urlencode({"query": f'ALERTS{{alertstate="{state}"}}', "start": start, "end": end, "step": "5"})
    res = json.load(urllib.request.urlopen(f"{url}/api/v1/query_range?{q}"))["data"]["result"]
    if not res:
        print(f"{state}: none")
    for s in res:
        a, b = float(s["values"][0][0]), float(s["values"][-1][0])
        hm = lambda t: dt.datetime.fromtimestamp(t, dt.timezone.utc).strftime("%H:%M:%SZ")
        print(f"{state}: {s['metric']['alertname']} {hm(a)} -> {hm(b)} (first seen {a - t0:.0f} s after freeze start, 5 s steps)")
