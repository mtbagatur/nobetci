#!/usr/bin/env python3
"""Backtest variants of the held-connection rule on stored Prometheus data.

For each run window and each lookback W: first time min_over_time(sum(agroal_active_count)[W:5s]) >= 1
holds after the freeze start (add the rule's `for` to get firing time), and how many 5 s points it held
during the baseline (false positives before the freeze).
usage: rule-backtest.py <runs.tsv: label baseline_start freeze_start freeze_end> [prometheus_url]
"""
import datetime as dt, json, sys, urllib.parse, urllib.request

url = sys.argv[2] if len(sys.argv) > 2 else "http://localhost:9090"
ts = lambda s: dt.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()

def series(expr, a, b):
    q = urllib.parse.urlencode({"query": expr, "start": a, "end": b, "step": "5"})
    r = json.load(urllib.request.urlopen(f"{url}/api/v1/query_range?{q}"))["data"]["result"]
    return [(float(t), float(v)) for t, v in r[0]["values"]] if r else []

print("run\tlookback\tbaseline_points_true\tbaseline_points\tfirst_true_after_freeze_s")
for line in open(sys.argv[1]):
    label, b0, f0, f1 = line.split()
    for w in ("15s", "20s", "30s", "45s", "1m"):
        e = f"min_over_time(sum(agroal_active_count)[{w}:5s])"
        base = series(e, b0, f0)
        fr = series(e, f0, f1)
        bt = sum(1 for t, v in base if v >= 1 and t < ts(f0))
        first = next((t - ts(f0) for t, v in fr if v >= 1), None)
        print(f"{label}\t{w}\t{bt}\t{len(base)}\t{'-' if first is None else f'{first:.0f}'}")
