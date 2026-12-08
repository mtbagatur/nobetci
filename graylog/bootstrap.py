"""Idempotent Graylog setup: Kafka GELF input, triage notification, alert definitions."""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.request

BASE = os.environ.get("GRAYLOG_URL", "http://graylog:9000").rstrip("/") + "/api"
AUTH = base64.b64encode(f"admin:{os.environ['GRAYLOG_ADMIN_PASSWORD']}".encode()).decode()
TRIAGE = os.environ.get("TRIAGE_URL", "http://triage:8088") + "/hooks/graylog"


def call(method, path, body=None):
    req = urllib.request.Request(BASE + path, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": f"Basic {AUTH}", "Content-Type": "application/json", "X-Requested-By": "bootstrap", "Accept": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as exc:
        print(f"{method} {path} -> {exc.code}: {exc.read().decode()[:400]}", file=sys.stderr)
        raise


def wait_ready():
    for _ in range(90):
        try:
            urllib.request.urlopen(BASE + "/system/lbstatus", timeout=3)
            return
        except Exception:
            time.sleep(2)
    sys.exit("graylog not ready")


def ensure_input():
    for item in call("GET", "/system/inputs")["inputs"]:
        if item["title"] == "keycloak-kafka":
            return item["id"]
    return call("POST", "/system/inputs", {
        "title": "keycloak-kafka", "type": "org.graylog2.inputs.gelf.kafka.GELFKafkaInput", "global": True,
        "configuration": {"bootstrap_server": "kafka:9092", "topic_filter": "^keycloak-logs$", "legacy_mode": False,
                          "fetch_min_bytes": 5, "fetch_wait_max": 100, "threads": 1, "offset_reset": "smallest",
                          "group_id": "graylog", "throttling_allowed": False, "custom_properties": "", "charset_name": "UTF-8"},
    })["id"]


def ensure_allowlist():
    for path in ("/system/urlallowlist", "/system/urlwhitelist"):
        try:
            current = call("GET", path)
        except urllib.error.HTTPError:
            continue
        entries = current.get("entries", [])
        if not any(e.get("value") == TRIAGE for e in entries):
            entries.append({"id": "triage-hook", "type": "literal", "title": "triage", "value": TRIAGE})
            call("PUT", path, {"entries": entries, "disabled": current.get("disabled", False)})
        return


def ensure_notification():
    for item in call("GET", "/events/notifications?per_page=100")["notifications"]:
        if item["title"] == "triage":
            return item["id"]
    return call("POST", "/events/notifications", {
        "title": "triage", "description": "Sends the alert and its log backlog to the triage service",
        "config": {"type": "http-notification-v1", "url": TRIAGE},
    })["id"]


DB_ERRORS = ('(message:"Acquisition timeout" OR message:"Connection refused" OR message:"Unable to acquire JDBC Connection"'
             ' OR message:"connection attempt failed" OR message:"terminating connection")')

DEFINITIONS = [
    # (title, description, priority, query, group_by, threshold, window_ms)
    ("login-failure-burst", "More than 10 failed logins from one address within a minute", 2,
     "event_type:LOGIN_ERROR", ["event_ipAddress"], 10, 60_000),
    ("database-unavailable", "Keycloak logs database connection failures", 3,
     f'log_level:(ERROR OR FATAL OR WARN) AND {DB_ERRORS}', [], 0, 60_000),
    # Exclude the known DB phrases: both rules reported the same freeze in the baseline run.
    # Other DB-related ERROR lines can remain; see the residual counts in docs/examples/alert-noise/.
    ("error-spike", "More than 20 ERROR lines within a minute, database connection failures excluded", 2,
     f"log_level:ERROR AND NOT {DB_ERRORS}", [], 20, 60_000),
]


def ensure_definitions(notification_id):
    existing = {d["title"]: d for d in call("GET", "/events/definitions?per_page=100")["event_definitions"]}
    for title, description, priority, query, group_by, threshold, window in DEFINITIONS:
        if title in existing:
            d = existing[title]
            if d["config"].get("query") != query or d.get("description") != description:
                d["config"]["query"], d["description"] = query, description
                call("PUT", f"/events/definitions/{d['id']}?schedule=true", d)
                print(f"updated alert query: {title}")
            continue
        call("POST", "/events/definitions?schedule=true", {
            "title": title, "description": description, "priority": priority, "alert": True,
            "config": {
                "type": "aggregation-v1", "query": query, "query_parameters": [], "streams": [], "group_by": group_by,
                "series": [{"id": "count-", "type": "count"}],
                "conditions": {"expression": {"expr": ">", "left": {"expr": "number-ref", "ref": "count-"}, "right": {"expr": "number", "value": threshold}}},
                "search_within_ms": window, "execute_every_ms": 30_000,
            },
            "field_spec": {}, "key_spec": [],
            "notification_settings": {"grace_period_ms": 120_000, "backlog_size": 15},
            "notifications": [{"notification_id": notification_id}],
        })
        print(f"created alert: {title}")


if __name__ == "__main__":
    wait_ready()
    print("input:", ensure_input())
    ensure_allowlist()
    nid = ensure_notification()
    print("notification:", nid)
    ensure_definitions(nid)
    print("graylog setup done")
