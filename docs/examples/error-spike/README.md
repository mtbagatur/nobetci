# `error-spike`: five recorded reports from a fixed line-count rule

`graylog/bootstrap.py` defines `error-spike` as more than 20 `log_level:ERROR` lines within a 1-minute window (later narrowed to exclude five known database connection-failure phrases; see [alert-noise](../alert-noise/README.md)). Each Graylog notification sends up to 15 matching log lines to `triage/app.py`, which groups them by logger and queries Prometheus for `up`, 5-minute HTTP 5xx rate, and JVM heap use.

These five reports were collected on 2026-12-03 and 2026-12-08 before the database-phrase exclusion was applied.

## Five recorded reports

| Report | Log window (UTC) | Metric query time (UTC) | Loggers in 15-line backlog | HTTP 5xx rate (5m) |
|---|---|---|---|---|
| [20261203T181226Z-error-spike.md](20261203T181226Z-error-spike.md) | 2026-12-03 18:11:25–18:12:25 | 18:12:26 | 3 (`SqlExceptionHelper`, `JtaTransactionWrapper`, `KeycloakErrorHandler`) | 0.0288 / s |
| [20261203T181556Z-error-spike.md](20261203T181556Z-error-spike.md) | 2026-12-03 18:14:55–18:15:55 | 18:15:56 | 3 (same three) | 0.0577 / s |
| [20261208T130533Z-error-spike.md](20261208T130533Z-error-spike.md) | 2026-12-08 11:17:25–11:18:25 | 13:05:33 (+107 min) | 2 (`SqlExceptionHelper`, `KeycloakErrorHandler`) | `no data` |
| [20261208T152726Z-error-spike.md](20261208T152726Z-error-spike.md) | 2026-12-08 15:26:25–15:27:25 | 15:27:26 | 3 (same three) | 0.0281 / s |
| [20261208T154127Z-error-spike.md](20261208T154127Z-error-spike.md) | 2026-12-08 15:40:21–15:41:21 | 15:41:27 | 3 (same three) | 0.0475 / s |

`up{job="keycloak"}` read `1` in all five reports.

## What the reports show

1. **One failing request writes multiple ERROR lines.** In four of the five reports, every failed login produced three ERROR lines within a few milliseconds: `Acquisition timeout` (`SqlExceptionHelper`), `Exception during transaction operation` (`JtaTransactionWrapper`), and `Uncaught server error` (`KeycloakErrorHandler`). Five failed requests filled the 15-line backlog. In the `15:26:25–15:27:25` window, OpenSearch counted 23 ERROR lines total: 7 matching the known DB phrases and 16 other ERROR lines ([exclusion-check.txt](../alert-noise/exclusion-check.txt)). Seven database timeout failures produced 23 ERROR lines, crossing the `> 20` threshold.
2. **All five triggers came from database freezes.** Under 1 req/s steady load (`11:17:25–11:18:25`, from [fast-steady-1](../dynatrace-runs/fast-steady-1/run.txt)), two loggers emitted 2 ERROR lines per failure and filled the 15-line backlog in 7 seconds (`11:18:00` to `11:18:07`).
3. **Late delivery breaks "now" metric queries.** In `20261208T130533Z-error-spike.md`, the log window ended at `11:18:25Z` (during [fast-steady-1](../dynatrace-runs/fast-steady-1/run.txt)), while `triage/app.py` received the alert and queried Prometheus at `13:05:33Z`, 107 minutes later. Because `prom_query` queries Prometheus at the current wall-clock time without passing `event.timerange_end`, the 5-minute 5xx rate returned `no data` even though 15 error lines from the outage sat right above it in the report.

## Limits

- No non-database application error burst was injected; all five reports came from PostgreSQL pauses.
- Graylog's backlog cap is 15 lines per alert, so each report shows a sample rather than the full minute's error lines (only the `15:26:25–15:27:25` window has an exact OpenSearch count of 23).
- Single machine, fixed threshold (`> 20` lines / 60 s); baseline-relative or rate-based alerting was not implemented here.
