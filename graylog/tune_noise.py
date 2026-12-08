"""N7: change how often alert definitions run and how long notifications stay quiet after one.
Env: EXECUTE_EVERY_MS (default 30000), GRACE_MS (default 120000). Prints the settings it leaves in place.
Run: docker compose run --rm -e EXECUTE_EVERY_MS=60000 -e GRACE_MS=600000 graylog-setup python /setup/tune_noise.py
"""
import os
from bootstrap import call, wait_ready

every = int(os.environ.get("EXECUTE_EVERY_MS", "30000"))
grace = int(os.environ.get("GRACE_MS", "120000"))
wait_ready()
for d in call("GET", "/events/definitions?per_page=100")["event_definitions"]:
    if d["config"].get("type") != "aggregation-v1":
        continue
    d["config"]["execute_every_ms"] = every
    d["notification_settings"]["grace_period_ms"] = grace
    call("PUT", f"/events/definitions/{d['id']}?schedule=true", d)
    print(f"{d['title']}: window {d['config']['search_within_ms'] // 1000}s, runs every {every // 1000}s, grace {grace // 1000}s")
