"""Summarise a steady-load file (UTC time, HTTP code, seconds) for one window: load-stats.py <file> <from> <to>"""
import sys
f, a, b = sys.argv[1:4]
rows = [l.split() for l in open(f) if len(l.split()) == 3]
rows = [(t, c, float(s)) for t, c, s in rows if a <= t < b]
if not rows:
    print("no requests"); sys.exit()
d = sorted(s for _, _, s in rows); n = len(d)
pick = lambda q: d[min(n - 1, int(n * q))]
codes = {}
for _, c, _ in rows: codes[c] = codes.get(c, 0) + 1
print(f"requests {n}, codes {dict(sorted(codes.items()))}, p50 {pick(.5):.3f}s, p95 {pick(.95):.3f}s, max {d[-1]:.3f}s")
