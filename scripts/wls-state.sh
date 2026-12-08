#!/usr/bin/env bash
# One line of WebLogic runtime state from the REST management API (Admin Server, data source "nobetci").
exec python3 - <<'PY'
import base64, json, urllib.request
props = dict(l.strip().split("=", 1) for l in open("weblogic/local.properties") if "=" in l)
auth = base64.b64encode(f"{props['username']}:{props['password']}".encode()).decode()
B = "http://localhost:7001/management/weblogic/latest/domainRuntime/serverRuntimes/AdminServer"
def g(path):
    req = urllib.request.Request(B + path, headers={"Authorization": "Basic " + auth, "Accept": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=5) as r: return json.load(r)
    except Exception as e: return {"error": type(e).__name__}
s = g("?fields=state,healthState&links=none")
t = g("/threadPoolRuntime?fields=healthState,stuckThreadCount,hoggingThreadCount,executeThreadTotalCount,pendingUserRequestCount,queueLength&links=none")
d = g("/JDBCServiceRuntime/JDBCDataSourceRuntimeMBeans/nobetci?fields=state,activeConnectionsCurrentCount,waitingForConnectionCurrentCount,waitingForConnectionFailureTotal,currCapacity,failedReserveRequestCount&links=none")
h = lambda x: (x.get("healthState") or {}).get("state", x.get("error"))
print(f"server={s.get('state', s.get('error'))} health={h(s)}"
      f" | threads health={h(t)} stuck={t.get('stuckThreadCount')} hogging={t.get('hoggingThreadCount')} total={t.get('executeThreadTotalCount')} pending={t.get('pendingUserRequestCount')}"
      f" | ds state={d.get('state', d.get('error'))} active={d.get('activeConnectionsCurrentCount')} waiting={d.get('waitingForConnectionCurrentCount')} waitFailTotal={d.get('waitingForConnectionFailureTotal')} failedReserve={d.get('failedReserveRequestCount')} capacity={d.get('currCapacity')}")
PY
