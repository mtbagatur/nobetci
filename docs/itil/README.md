# Incident, problem, change: the database freeze as ITIL records

The lab has no service desk, no SLA and no change board. What it has is two runs of the same failure that went very differently, and the work that followed. This page writes them down the way ITIL 4 separates them, with a link to the evidence for every line.

Definitions used (ITIL 4 Foundation, AXELOS 2019; the publication is not freely available online, so the wording is quoted as it is commonly cited):
- **Incident:** an unplanned interruption to a service or reduction in the quality of a service. Goal: restore service.
- **Problem:** a cause, or potential cause, of one or more incidents. Goal: stop it happening again, or make it hurt less.
- **Known error:** a problem that has been analysed but not resolved.
- **Change:** the addition, modification or removal of anything that could have a direct or indirect effect on services.

The database freezes were caused on purpose (`docker compose pause postgres`). The cause of the outage is therefore known in advance. The problem worth managing is something else: what users get, and what monitoring sees, when the database stops answering.

## INC-1: logins fail with HTTP 500 (2026-12-03, 14:25Z)

| Field | Value | Evidence |
|---|---|---|
| Service | Login (Keycloak, realm `portal`) | |
| Impact | Logins returned 500 or timed out for about 75 s | [postmortem](../postmortem-database-outage.md) |
| Detected by | Log alert `database-unavailable`, 14:26:25Z | [report](../examples/database-unavailable.md) |
| Restored | Database resumed; Keycloak reconnected without a restart | [postmortem](../postmortem-database-outage.md) |
| Linked problem | PRB-1 | |

## INC-2: logins hang, nothing alerts (2026-12-03, 17:38Z)

| Field | Value | Evidence |
|---|---|---|
| Service | Login | |
| Impact | 8 of 8 client requests timed out (8 s); no HTTP 5xx | [prometheus-and-logs.txt](../examples/db-freeze-two-views/prometheus-and-logs.txt) |
| Detected by | Nobody. 0 `acquisition timeout` lines, no Graylog alert, Prometheus `up = 1` | same file |
| Restored | Database resumed after ~80 s | same file |
| Linked problem | PRB-1 | |

Same cause as INC-1, opposite visibility. Handled one by one, INC-1 is "fixed itself" and INC-2 never gets a record at all.

## PRB-1: a frozen database makes logins hang silently

| Field | Value | Evidence |
|---|---|---|
| Statement | When the database stops answering, logins that hold an idle pool connection wait on it with no error and no log line. Errors only start once the idle connections run out. | [db-freeze-matrix](../examples/db-freeze-matrix/README.md) |
| Analysis | 8 freeze runs: only pool 2 with connections already in use took the error path (2/2 alerts); the other 6 hung with 0 alerts. A warmed pool of 20 stayed silent for ~82 s (rule of thumb: idle connections x interval between requests). | [db-freeze-matrix](../examples/db-freeze-matrix/README.md), [warm-pool20-1](../examples/dynatrace-runs/warm-pool20-1/run.txt) |
| Wrong first idea | The first postmortem proposed alerting on `agroal_awaiting_count > 0`. In a hang it stayed 0. Corrected the same day. | [postmortem](../postmortem-database-outage.md), commit 2bf4f04 |
| Status | Known error, then resolved by CHG-1 (detection) | |

### Known error and workaround
Until CHG-1, the workaround was in the runbook: if users report slow or failing logins and no alert fired, check the database directly (`pg_isready`), restore it, do not restart Keycloak. [runbook](../../runbooks/database-unavailable.md)

## CHG-1: alert on held connections, 30 s lookback

| Field | Value | Evidence |
|---|---|---|
| What | Prometheus rules `KeycloakDbConnectionsHeld` (1 m) and `KeycloakLoginsStalled` (commit 28304ef), then `KeycloakDbConnectionsHeldFast` (30 s, commit 0c34a31) | [rules.yml](../../prometheus/rules.yml) |
| Why the second rule | The 1 m rule first fired 95-105 s into a freeze, after the ~82 s silent window had already ended | [alert-timing.txt](../examples/dynatrace-runs/alert-timing.txt) |
| Test before | Backtest on stored runs: 0 true points in 547 baseline points | [rule-backtest.tsv](../examples/dynatrace-runs/rule-backtest.tsv) |
| Verification | Silent 75 s freeze with a warm pool (0 `acquisition timeout` lines): fired 65 s in. Steady load, 1 login/s: 30 min baseline (1795 logins, all 200) with no alert, fired 55 s into a 75 s freeze. | [warm75-fast-1](../examples/dynatrace-runs/warm75-fast-1/run.txt), [fast-steady-1](../examples/dynatrace-runs/fast-steady-1/run.txt) |
| Rollback | Delete the rule from `prometheus/rules.yml` and reload Prometheus | |

## What is not covered
- No SLA, so no breach times and no priority matrix beyond the report's severity field.
- No change authority: CHG-1 was decided and tested by one person. In a real team this would be a normal change with a reviewer.
- Fixing the user side of PRB-1 (a shorter client timeout, a retry message instead of a raw 500) is not done. PRB-1 is resolved for detection only.
