# Database freeze: when does it fail loudly, when does it hang?

Each file is one run of `scripts/freeze-run.sh`: PostgreSQL paused for 75 s while a client sends a login every 2 s (8 s client timeout). Recorded 2026-12-03, no APM agent loaded.

| Pool max | Pool state before freeze | Runs | Client result | `acquisition timeout` lines | Graylog alert |
|---|---|---|---|---|---|
| 20 | cold (restart) | noagent-cold-1, -2 | all 8 requests hang (000) | 0 | none |
| 20 | warm (6 smoke rounds, 14-15 open) | noagent-warm-1, -2 | all 8 requests hang (000) | 0 | none |
| 2 | cold (restart) | pool2-cold-1, -2 | all 8 requests hang (000) | 0 | none |
| 2 | warm (2 open, used) | pool2-warm-1, -2 | 1-2 hang, then 8-10 x HTTP 500 | 24-30 | fired (2/2) |

Also: the same freeze with the Dynatrace OneAgent loaded and pool 20 (`../db-freeze-two-views/`) hung the same way, no alert.

What it shows:
- With idle connections in the pool, a login takes one and waits on the frozen database until the client gives up. Nothing errors, nothing is logged, the log alert stays silent. Prometheus keeps `up = 1`.
- Only when the pool is small and already in use do new logins wait for a connection, time out after a few seconds and log `Acquisition timeout` with HTTP 500. That is the path the `database-unavailable` log alert watches.
- Right after a restart even a pool of 2 hung. Why is not proven here (candidate: first requests block while caches load).
- The earlier afternoon run (`../database-unavailable.md`, 14:26Z) took the error path. Its pool limit at that moment was not recorded; the readings show 2 connections, both in use.

Conclusion: the log alert detects "logins fail with an error", not "the database stopped answering". A hang needs a time-based signal (login latency, active connections held).
