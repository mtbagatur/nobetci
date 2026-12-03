# Runbook: Keycloak cannot reach its database

Alert: `database-unavailable` (connection failures or acquisition timeouts in the Keycloak log).

1. Read the report: `agroal_active_count` at pool maximum with `agroal_awaiting_count` above zero means the pool is exhausted; `connection attempt failed` means the database does not answer.
2. Check the database: `docker compose ps postgres` and `docker compose exec postgres pg_isready -U keycloak`.
3. Database down or frozen: restore it first. Keycloak reconnects on its own; no restart is needed.
4. Database healthy but pool exhausted: compare `KC_DB_POOL_MAX_SIZE` with the last deployment. If it changed, roll back with `scripts/deploy.sh <previous value>`.
5. After recovery run `scripts/smoke.sh`; all logins must pass.
6. Users see HTTP 500 during the outage. Record start and end from the report evidence for the postmortem.
