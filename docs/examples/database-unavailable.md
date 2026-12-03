# Keycloak cannot reach its database

- Alert: database-unavailable
- Severity: P1
- Alert time: 2026-12-03T14:26:25.851Z
- Window: 2026-12-03T14:25:25.851Z to 2026-12-03T14:26:25.851Z
- Runbook: runbooks/database-unavailable.md

## Findings
- Keycloak reports failures acquiring or using database connections. [E1, E2]
- Pool and availability readings at alert time are attached; compare active and waiting counts with the pool maximum. [E3, E4, E5, E6]

## Evidence
| ID | Kind | Time | Source | Content |
|---|---|---|---|---|
| E1 | log | 2026-12-03T14:26:25.614Z | graylog message 85a68ff1-ef25-11f1-99a1-f62b8ac05393 (index graylog_0) | Acquisition timeout while waiting for new connection |
| E2 | log | 2026-12-03T14:26:25.620Z | graylog message 85a68ff4-ef25-11f1-99a1-f62b8ac05393 (index graylog_0) | Datasource '<default>': The connection attempt failed. |
| E3 | metric | 2026-12-03T14:26:31+00:00 | prometheus: up{job="keycloak"} | Keycloak instance up = 1 |
| E4 | metric | 2026-12-03T14:26:31+00:00 | prometheus: agroal_active_count | DB connections in use = 2 |
| E5 | metric | 2026-12-03T14:26:31+00:00 | prometheus: agroal_awaiting_count | Requests waiting for a DB connection = 0 |
| E6 | metric | 2026-12-03T14:26:31+00:00 | prometheus: agroal_max_used_count | DB pool max = 2 |

> Note: the label of E6 was corrected after this run. `agroal_max_used_count` is the highest number of database connections used so far, not the pool size.

## Not checked
- Network path between client and Keycloak.
- Changes deployed in the last 24 hours (see deploy history).
