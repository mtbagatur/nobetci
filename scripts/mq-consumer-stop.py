#!/usr/bin/env python3
"""Scenario: the consumer of an IBM MQ queue stops while the producer keeps sending.

Producer: one numbered message every 1/RATE s through the MQ REST messaging API (user `app`).
Consumer: gets messages with a 1 s wait; it is stopped from STOP_AT to STOP_AT+STOP_FOR seconds.
Writes docs/examples/mq-consumer-stop/<label>/{puts.tsv,gets.tsv,run.txt}.
usage: mq-consumer-stop.py <label> <total_s> <stop_at_s> <stop_for_s> [rate_per_s]
"""
import datetime as dt, json, os, ssl, sys, threading, time, urllib.error, urllib.parse, urllib.request, base64

label, total, stop_at, stop_for = sys.argv[1], *map(int, sys.argv[2:5])
rate = float(sys.argv[5]) if len(sys.argv) > 5 else 10
out = f"docs/examples/mq-consumer-stop/{label}"; os.makedirs(out, exist_ok=True)
base = "https://localhost:9443/ibmmq/rest/v3/messaging/qmgr/QM1/queue/DEV.QUEUE.1/message"
auth = "Basic " + base64.b64encode(b"app:" + open("mq/secrets/app").read().strip().encode()).decode()
hdr = {"Authorization": auth, "ibm-mq-rest-csrf-token": "x"}
ctx = ssl._create_unverified_context()
now = lambda: dt.datetime.now(dt.timezone.utc)
iso = lambda t: t.strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"


def call(method, url, body=None, timeout=10):
    h = dict(hdr, **({"Content-Type": "text/plain"} if body else {}))
    req = urllib.request.Request(url, body, method=method, headers=h)
    try:
        r = urllib.request.urlopen(req, timeout=timeout, context=ctx)
        return r.status, r.read().decode(), ""
    except urllib.error.HTTPError as e:
        txt = e.read().decode()
        try:
            err = json.loads(txt)["error"][0]
            reason = f"{err.get('reasonCode', '')} {err.get('msgId', '')}".strip()
        except Exception:
            reason = txt[:80].replace("\n", " ")
        return e.code, "", reason
    except Exception as e:
        return 0, "", type(e).__name__


t0 = now(); start = time.monotonic(); stop = threading.Event()
puts, gets = [], []


def producer():
    seq = 0
    while time.monotonic() - start < total:
        seq += 1
        t = now(); code, _, reason = call("POST", base, f"seq={seq} sent={iso(t)}".encode())
        puts.append((iso(t), seq, code, reason))
        time.sleep(max(0, seq / rate - (time.monotonic() - start)))


def consumer():
    while not stop.is_set():
        el = time.monotonic() - start
        if stop_at <= el < stop_at + stop_for:
            time.sleep(0.2); continue
        code, body, _ = call("DELETE", base + "?wait=1000")
        if code == 200:
            f = dict(kv.split("=", 1) for kv in body.split())
            gets.append((iso(now()), int(f["seq"]), f["sent"]))


p = threading.Thread(target=producer); c = threading.Thread(target=consumer)
p.start(); c.start(); p.join()
# Drain: let the consumer empty the queue, up to 10 min after the producer stops.
ok = {s for _, s, code, _ in puts if code == 201}
deadline = time.monotonic() + 600
while time.monotonic() < deadline and not ok <= {g[1] for g in gets}:
    time.sleep(1)
time.sleep(3); stop.set(); c.join(); t3 = now()

with open(f"{out}/puts.tsv", "w") as f:
    f.write("utc\tseq\thttp\treason\n"); f.writelines(f"{a}\t{b}\t{c}\t{d}\n" for a, b, c, d in puts)
with open(f"{out}/gets.tsv", "w") as f:
    f.write("utc\tseq\tsent_utc\n"); f.writelines(f"{a}\t{b}\t{c}\n" for a, b, c in gets)

got = [g[1] for g in gets]
failed = [(s, code, r) for _, s, code, r in puts if code != 201]
codes = {}
for _, _, code, r in puts:
    k = f"{code} {r}".strip(); codes[k] = codes.get(k, 0) + 1
first_fail = next((a for a, _, code, _ in puts if code != 201), None)
waits = [(dt.datetime.fromisoformat(a.replace("Z", "+00:00")) - dt.datetime.fromisoformat(s.replace("Z", "+00:00"))).total_seconds() for a, _, s in gets]
ts = lambda sec: iso(t0 + dt.timedelta(seconds=sec))
lines = [
    f"label: {label}",
    f"producer: {rate:g} msg/s for {total} s; consumer stopped {stop_at}-{stop_at + stop_for} s",
    f"window: {iso(t0)} -> {iso(t3)}",
    f"consumer stop: {ts(stop_at)} -> {ts(stop_at + stop_for)}",
    f"puts: {len(puts)} sent, {len(ok)} accepted (201), {len(failed)} refused; by result: {codes}",
    f"first refused put: {first_fail or 'none'}",
    f"gets: {len(got)} received, {len(set(got))} distinct, duplicates {len(got) - len(set(got))}",
    f"accepted but never received: {len(ok - set(got))}; received but not accepted: {len(set(got) - ok)}",
    f"wait in queue: max {max(waits):.1f} s, median {sorted(waits)[len(waits) // 2]:.2f} s" if waits else "wait: none",
]
open(f"{out}/run.txt", "w").write("\n".join(lines) + "\n"); print("\n".join(lines))
