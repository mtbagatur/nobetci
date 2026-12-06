# Dynatrace (optional)

OneAgent runs inside the Keycloak container only (PaaS / app-only mode). Nothing is installed on the host.

| File | What it does |
|---|---|
| `fetch-agent.sh` | Downloads OneAgent into a volume (needs `DT_ENV_URL`, `DT_PAAS_TOKEN` with `oneagents:download`) |
| `dql/*.dql` | Queries for one run window: login latency, Davis problems and events, service metrics, slowest requests |
| `export.py`, `export.sh` | Runs every query for a window and writes one JSON file per query (needs `DT_READ_TOKEN`, a platform token) |
| `samples/` | Problem-notification webhook template |

## Rebuild from nothing
1. Put `DT_ENV_URL` and `DT_PAAS_TOKEN` in the compose env file.
2. `docker compose -f compose.yaml -f compose.dynatrace.yaml up -d postgres keycloak prometheus`
3. `scripts/dt-run.sh <label> 900 420 300`: 15 min steady logins, 7 min database freeze, 5 min recovery.
   Writes `docs/examples/dynatrace-runs/<label>/run.txt` with the UTC windows and what the client and Prometheus saw.
4. With `DT_READ_TOKEN` set: `dynatrace/export.sh <from> <to> docs/examples/dynatrace-runs/<label>/dynatrace`
5. `docker compose stop` when done.

Tokens are passed to containers by compose and are never printed. The queries have not yet been run against a live environment.
