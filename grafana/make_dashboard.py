"""Writes grafana/dashboards/login-health.json. Edit here, not in the Grafana UI (provisioned dashboards are read-only)."""
import json, pathlib

DS = {"type": "prometheus", "uid": "prom"}
TOKEN = 'uri="/realms/{realm}/protocol/{protocol}/token"'
panels, y = [], 0

def panel(title, kind, targets, w=12, h=8, x=0, unit=None, desc="", extra=None):
    p = {"type": kind, "title": title, "description": desc, "datasource": DS,
         "gridPos": {"x": x, "y": y, "w": w, "h": h},
         "targets": [{"refId": chr(65 + i), "datasource": DS, "expr": e, "legendFormat": l} for i, (e, l) in enumerate(targets)],
         "fieldConfig": {"defaults": {"unit": unit} if unit else {}, "overrides": []}, "options": {}}
    if extra: p.update(extra)
    panels.append(p)

panel("Keycloak up (what the classic health check sees)", "timeseries", [('up{job="keycloak"}', "up")], w=6, h=8,
      desc="1 = Prometheus can scrape Keycloak. Stays 1 while the database is frozen.")
panel("Logins finished, by HTTP status (increase over $__rate_interval)", "timeseries",
      [(f'sum by (status) (increase(http_server_requests_seconds_count{{{TOKEN}}}[$__rate_interval]))', "{{status}}")], w=18, x=6,
      desc="A login is counted when it finishes. Hung logins do not appear here until they end.")
y += 8
panel("Requests in flight", "timeseries", [("sum(http_server_active_requests)", "in flight")], w=8,
      desc="Started but not finished. Rises when requests hang.")
panel("Database connections", "timeseries",
      [("sum(agroal_active_count)", "in use"), ("sum(agroal_available_count)", "idle"), ("sum(agroal_awaiting_count)", "waiting for a connection")],
      w=8, x=8, desc="In the warm120-1 run, 'in use' rose to 9 and 'waiting' stayed 0.")
panel("Longest completed login (exported maximum)", "timeseries",
      [(f"max(http_server_requests_seconds_max{{{TOKEN}}})", "max")], w=8, x=16, unit="s")
y += 8
panel("Prometheus alerts firing", "timeseries",
      [('count by (alertname) (ALERTS{alertstate="firing"})', "{{alertname}}")], w=24, h=6,
      desc="Rules in prometheus/rules.yml.")

dash = {"uid": "login-health", "title": "Login service health", "tags": ["nobetci"], "timezone": "utc",
        "schemaVersion": 39, "refresh": "10s", "time": {"from": "now-30m", "to": "now"}, "panels": panels,
        "annotations": {"list": [{"name": "Alerts", "enable": True, "datasource": DS, "iconColor": "red",
                                  "expr": 'ALERTS{alertstate="firing"}', "titleFormat": "{{alertname}}", "step": "5s"}]}}
for i, p in enumerate(panels):
    p["id"] = i + 1
out = pathlib.Path(__file__).parent / "dashboards" / "login-health.json"
out.write_text(json.dumps(dash, indent=2, ensure_ascii=False) + "\n")
print(out)
