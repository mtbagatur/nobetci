# Postmortem: logins failed while the database was frozen

Source: scenario 2 run on 2026-12-03, report `docs/examples/database-unavailable.md`.

## What users saw
Logins to the portal realm returned HTTP 500 or timed out for about 75 seconds.

## Timeline (UTC)
- 14:25 PostgreSQL stops answering (process frozen, port still open).
- 14:25 to 14:26 Keycloak logs `The connection attempt failed` and `Acquisition timeout while waiting for new connection`; login requests return 500.
- 14:26:31 Graylog raises `database-unavailable`; the triage report is written with the log lines and pool readings.
- 14:26 PostgreSQL resumes; Keycloak reconnects without a restart and logins succeed again.

## Cause
The database stopped answering. Keycloak holds no session state that survives without it, so every login failed.

## What worked
- The alert fired from logs alone, before anyone reported a problem.
- Keycloak recovered on its own once the database answered.

## What to improve
- The alert depends on error lines appearing in the log; add a metric alert on `agroal_awaiting_count` above zero to catch pool pressure earlier.
- Users received a raw 500; the client application should show a retry message.
