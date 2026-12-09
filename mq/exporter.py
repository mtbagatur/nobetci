#!/usr/bin/env python3
"""Expose IBM MQ queue depth for Prometheus.

The developer image's built-in metrics (MQ_ENABLE_METRICS, port 9157) report queue-manager totals only in this
lab, no per-queue depth. This polls DISPLAY QSTATUS / QLOCAL through the MQ REST admin API and serves:
  ibmmq_lab_queue_depth, ibmmq_lab_queue_max_depth, ibmmq_lab_queue_oldest_message_age_seconds,
  ibmmq_lab_queue_input_handles, ibmmq_lab_queue_output_handles, ibmmq_lab_scrape_ok
Env: MQ_REST (https://mq:9443), QMGR (QM1), QUEUES (DEV.QUEUE.1), MQ_ADMIN_PASSWORD_FILE.
"""
import base64, http.server, json, os, ssl, urllib.request

REST = os.environ.get("MQ_REST", "https://mq:9443")
QMGR = os.environ.get("QMGR", "QM1")
QUEUES = os.environ.get("QUEUES", "DEV.QUEUE.1").split(",")
PW = open(os.environ.get("MQ_ADMIN_PASSWORD_FILE", "/run/secrets/mqAdminPassword")).read().strip()
AUTH = "Basic " + base64.b64encode(f"admin:{PW}".encode()).decode()
CTX = ssl._create_unverified_context()  # self-signed lab certificate


def mqsc(qualifier, name, params):
    body = json.dumps({"type": "runCommandJSON", "command": "display", "qualifier": qualifier,
                       "name": name, "responseParameters": params}).encode()
    req = urllib.request.Request(f"{REST}/ibmmq/rest/v3/admin/action/qmgr/{QMGR}/mqsc", body, method="POST",
                                 headers={"Authorization": AUTH, "ibm-mq-rest-csrf-token": "x",
                                          "Content-Type": "application/json"})
    r = json.load(urllib.request.urlopen(req, timeout=4, context=CTX))
    return r["commandResponse"][0]["parameters"]


def render():
    out = []
    for q in QUEUES:
        lab = f'{{qmgr="{QMGR}",queue="{q}"}}'
        try:
            s = mqsc("qstatus", q, ["curdepth", "msgage", "ipprocs", "opprocs"])
            d = mqsc("qlocal", q, ["maxdepth"])
            age = s.get("msgage")
            out += [f"ibmmq_lab_queue_depth{lab} {s['curdepth']}",
                    f"ibmmq_lab_queue_max_depth{lab} {d['maxdepth']}",
                    f"ibmmq_lab_queue_input_handles{lab} {s['ipprocs']}",
                    f"ibmmq_lab_queue_output_handles{lab} {s['opprocs']}",
                    f"ibmmq_lab_scrape_ok{lab} 1"]
            if isinstance(age, int):  # empty string when the queue is empty or MONQ is off
                out.append(f"ibmmq_lab_queue_oldest_message_age_seconds{lab} {age}")
        except Exception:
            out.append(f"ibmmq_lab_scrape_ok{lab} 0")
    return "\n".join(out) + "\n"


class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        b = render().encode()
        self.send_response(200); self.send_header("Content-Type", "text/plain; version=0.0.4")
        self.end_headers(); self.wfile.write(b)

    def log_message(self, *a):
        pass


http.server.ThreadingHTTPServer(("", 9158), H).serve_forever()
