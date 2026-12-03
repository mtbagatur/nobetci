# Runbook: spike of application errors

Alert: `error-spike` (more than 20 ERROR lines within a minute).

1. Read the report: which loggers produce the errors, the 5xx rate and heap use at alert time.
2. A single logger: search it in Graylog (`logger:<name> AND log_level:ERROR`) and read the first stack trace (`has_stacktrace:true`).
3. Errors started right after a deployment: roll back first, investigate second.
4. Heap close to the limit: capture a heap histogram before restarting, then restart Keycloak.
5. Escalate to L3 with the report attached when the cause is inside Keycloak or an extension.
