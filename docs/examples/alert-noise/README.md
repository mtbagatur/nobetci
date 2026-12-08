# Alert events and notification noise

Each run causes two known incidents: 30 failed logins, followed about eight minutes later by a 75-second PostgreSQL pause. The script waits another five minutes before counting Graylog events and new triage report files. These are local Keycloak lab results.

## Three runs on 2026-12-08

| Run | Evaluation / notification grace | login-failure-burst events | database-unavailable events | error-spike events | Total events | Reports |
|---|---|---|---|---|---|---|
| [Baseline](baseline-30s-grace120.txt) | 30 s / 120 s | 1 | 4 | 1 | 6 | 3 |
| [Timing only](tuned-60s-grace600.txt) | 60 s / 600 s | 1 | 2 | 1 | 4 | 3 |
| [DB exclusion](fix-exclude-db.txt) | 30 s / 120 s | 2 | 4 | 0 | 6 | 2 |

Changing evaluation and grace reduced events from 6 to 4, while the report count stayed at 3. The database pause matched both `database-unavailable` and the broad `log_level:ERROR` rule. Both produced a report. Extending grace on each definition did not combine those reports.

The chosen change leaves the DB rule in charge of its known connection-failure messages and excludes those same phrases from `error-spike`. `graylog/bootstrap.py` shares `DB_ERRORS` between the two queries and updates existing definitions as well as creating new ones. Timing and notification settings are preserved when an existing query changes.

This returned the settings to 30-second evaluations and 120-second grace. In the third run, two injected incidents produced two reports, even though Graylog stored six events. Event count is not notification count.

## Check the filter

[exclusion-check.txt](exclusion-check.txt) re-queries the baseline error-spike window, 15:26:25Z inclusive to 15:27:25Z exclusive:

| Query | Count |
|---|---|
| All ERROR lines | 23 |
| ERROR lines matching the known DB phrases | 7 |
| ERROR lines after excluding those phrases | 16 |

The original count exceeds the rule's threshold of 20; the filtered count does not. The other 16 ERROR lines remain eligible for the generic rule. The filter does not classify every database-related line, so a larger burst of residual errors could still match both rules. A fresh non-database error burst was not injected; its end-to-end notification path remains untested after this change.

## Repeat the experiment

```bash
free -m  # require at least 3 GB available before starting; stop other lab stacks if needed
make up
make setup
# Default evaluation/grace: 30 s / 120 s.
# To reproduce the timing-only comparison:
# docker compose run --rm -e EXECUTE_EVERY_MS=60000 -e GRACE_MS=600000 graylog-setup python /setup/tune_noise.py
# Restore defaults with the same command and values 30000 / 120000 before testing the DB exclusion.
scripts/alert-noise.sh new-label
python3 scripts/check-noise-filter.py
make down
```

Wait for Keycloak, Kafka, Graylog and triage to be ready before the scenario. Applying current setup rules to an old installation replaces the broad error query, so reproducing the historical baseline requires the old query as well as the old timing. Do not overwrite the archived records. The script rejects an existing label, fails on query errors and refuses a truncated event search.

The fixed repeat ran from 21:35:57Z to 21:50:15Z on 2026-12-08 ([record](fix-exclude-db-repeat.txt)): 2 login-failure-burst events, 4 database-unavailable events, zero error-spike events and 2 reports, one per injected incident. This independently repeats the reduction from 3 reports to 2. [result-check.txt](result-check.txt) verifies the event rows and report filenames for all four runs. [repeat-context.txt](repeat-context.txt) records pool readings before, during and after the pause. [repeat-settings.json](repeat-settings.json) captures the installed queries, thresholds and timing before its database pause. It contains no credentials. The optional model summary was disabled throughout this repeat.

No claim here covers production traffic, unknown DB error phrases, simultaneous unrelated incidents, or a newly injected non-database error spike.
