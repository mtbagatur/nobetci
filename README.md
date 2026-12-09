# nobetci

Operating a real application the way an L2 application operations team does: logs to alerts, alerts to incident reports where every statement points at its evidence.

The application is **Keycloak** (identity server) on PostgreSQL. Nothing in it is mocked: the log lines, metrics, lockouts and failures are Keycloak's own.

## The problem

An alert that says "errors are high" starts an investigation; it does not finish one. The on-call engineer still has to find the log lines, read the metrics and decide what happened. This project does that first pass automatically and shows its work: a report is only allowed to state what a log line or a metric reading supports.

## How it works

```
Keycloak (JSON log file, /metrics)
   │  Fluent Bit: tail → GELF, audit events split into fields
   ▼
Kafka (topic keycloak-logs)
   ▼
Graylog (Kafka GELF input, OpenSearch)        Prometheus (Keycloak, shipper)
   │  alert definitions (aggregations)               ▲
   ▼  HTTP notification with log backlog             │ readings at alert time
Triage service ──────────────────────────────────────┘
   ▼
reports/<time>-<alert>.md   findings → evidence E1..En
```

- **Log fields.** Keycloak audit events (`type="LOGIN_ERROR", ipAddress=...`) become searchable fields (`event_type`, `event_ipAddress`, `event_username`, `event_error`).
- **Alerts.** Three Graylog definitions, created by `graylog/bootstrap.py`: failed-login burst per address, database connection failures, error spike.
- **Triage.** `triage/app.py` (Python standard library only) turns the alert, its log backlog and Prometheus readings into numbered evidence, applies rules and writes the report. A failed metric query is written into the report as failed, not hidden.
- **Optional model summary.** Point `LLM_BASE_URL` and `LLM_MODEL` at any OpenAI-compatible endpoint (a local model works). Sentences that cite no evidence, or evidence that does not exist, are dropped. Log text is passed as data. Without a model the report is complete.

## Try it

Requirements: Docker with Compose, about 6 GB of free memory.

```bash
cp .env.example .env      # set local passwords (the file explains the Graylog hash)
make up                   # first start takes a few minutes
make setup                # Graylog input, notification, alerts
make burst                # scenario 1
make reports
```

Graylog: http://localhost:9001 · Keycloak: http://localhost:8080 · Prometheus: http://localhost:9090

## Scenarios

| Command | What happens | Recorded result |
|---|---|---|
| `make burst` | 30 failed logins against two accounts | Report 23 s after the first failed login: one source address, two accounts, brute-force lockout detected. [Report](docs/examples/login-failure-burst.md) |
| `make db-outage` | PostgreSQL frozen for 75 s | Logins return 500; alert from `Acquisition timeout` and `connection attempt failed` lines; Keycloak recovers without a restart. [Report](docs/examples/database-unavailable.md), [postmortem](docs/postmortem-database-outage.md) |
| `make bad-release` | Deploys a database pool size of 1 | Keycloak never becomes ready; `scripts/deploy.sh` rolls back and the post-deployment check passes 10/10 logins. [Output](docs/examples/bad-release.txt) |
| `make graylog-outage` | Graylog stopped for 5 min while 30 marked failed logins are sent (logs pass through Kafka) | 2026-12-08, 2 runs: Kafka lag held at 30, back to 0 within 15 s of restart; 30/30 lines indexed, ~297 s late; the burst alert still fired, ~5 min after the event. [Output](docs/examples/kafka-buffer/) |
| `make elk` | Logstash reads the same Kafka topic as a second consumer group, into Elasticsearch | 2026-12-08: Kafka 1719 = Graylog 1719 = Elasticsearch 1719; same counts for the marker (30) and `LOGIN_ERROR` (254). Without a document id, a red index during the first bulk left 500 records stored twice; a fingerprint id fixed it. [Comparison](docs/examples/graylog-vs-elk/) |
| `make weblogic-db-freeze` | WebLogic 14.1.2 with a JDBC pool on PostgreSQL; database frozen 120 s, 8 requests | 2026-12-08, 2 runs: 7 of 8 requests got 500 within 5-12 s, 1 hung 121 s and then succeeded; server health stayed `ok`, only the thread pool went `warn` with 1 stuck thread at +69 s (StuckThreadMaxTime 60 s); no restart needed. [Output](docs/examples/weblogic-db-freeze/) |
| `make grafana` | Provisioned login-health dashboard; PostgreSQL paused 120 s with a warm pool | 2026-12-08: `up=1` throughout the freeze; in flight peaked at 3, active DB connections reached 9, waiting stayed 0. Clients: 9 timeouts and 3 HTTP 500; recovery 15/15 HTTP 200. [Dashboard and samples](docs/examples/grafana/) |
| `make mq-consumer-stop` | IBM MQ 10.0.1.0 developer queue manager; consumer stopped 10 min, producer 10 msg/s, `MAXDEPTH` 5000 | 2026-12-09: queue full 500 s after the stop; 1001 of 9000 puts refused (HTTP 503, reason 2053); all 7999 accepted messages delivered once; queue-nearly-full alert 80 s before the first refusal. [Output](docs/examples/mq-consumer-stop/) |
| `scripts/jenkins-gate.sh` | Jenkins LTS release-gate pipeline (no page alert firing + 10 smoke logins) run 4 times around a PostgreSQL pause | 2026-12-09: healthy run deployed; 5 s into the freeze the smoke stage blocked the deploy (0/10 logins) before any alert fired; with the 30 s alert firing the alert check blocked it in 1.3 s; after recovery it deployed again. [Output](docs/examples/jenkins-gate/) |
| `scripts/n8n-dedup.sh` | n8n 2.16.2 alert-intake webhook: one notification per alert and service per 10 min, n8n restarted mid-storm | 2026-12-09: 37 alerts posted, 4 forwarded; after a 31 s restart the same 9 alerts forwarded 0 (seen-times kept). [Output](docs/examples/n8n-dedup/) |
| `make k8s-probes` | Keycloak on a local kind cluster (Kubernetes 1.32), PostgreSQL frozen 120 s; liveness on `/health/live` (A) vs `/health/ready` (B) | 2026-12-09, 1 run each: `/health/ready` (database check included) stayed `UP` through the freeze, so the pod never went NotReady and B restarted nothing (0 restarts in both). Clients: 7-8 timeouts and 15-16 HTTP 500 out of 24; smoke 10/10 in the first round after the unfreeze. [Runs and limits](docs/examples/k8s-probes/) |
| `make alert-noise` | Failed-login burst, then a database pause; count events and reports separately | 2026-12-08: longer evaluation/grace reduced events from 6 to 4, reports stayed at 3. Excluding known DB phrases from error-spike gave 6 events and 2 reports for 2 incidents. [Runs and limits](docs/examples/alert-noise/), [error-spike reports](docs/examples/error-spike/) |

Runbooks for each alert are in [`runbooks/`](runbooks).

The two database freezes written as ITIL records (two incidents, one problem, one change with its test runs) are in [`docs/itil/`](docs/itil/README.md).

One finding from building this: a post-deployment check that logs in with one account in parallel locks that account, because Keycloak's brute-force protection treats fast parallel logins as an attack. The check uses ten separate accounts for that reason.

## Tests

```bash
make test
```

Six unit tests cover the evidence rules: every finding cites existing evidence, unknown alerts are reported as unclassified, failed metric readings are stated, uncited or invented model sentences are dropped, and log text cannot break the report table.

An additional regression test checks that an existing error-spike definition is updated once, preserving its timing and notification settings.

## Limits

- Single node of everything; no TLS, no authentication on Kafka. Local use only.
- Alert thresholds are fixed numbers, tuned for the scenarios above.
- The triage rules cover three alerts. Anything else is reported with its evidence and marked unclassified.
- Kubernetes only on a one-node kind cluster ([k8s-probes](docs/examples/k8s-probes/)); not tested on OpenShift.

## License

MIT, see [LICENSE](LICENSE).
