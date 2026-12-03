# Runbook: burst of failed logins

Alert: `login-failure-burst` (more than 10 `LOGIN_ERROR` events from one address within a minute).

1. Open the triage report and read the Findings: one address or many, one account or many, any lockout.
2. In Graylog search `event_type:LOGIN_ERROR AND event_ipAddress:<address>` for the last hour to see when it started.
3. One address, many accounts: credential stuffing. Block the address at the edge and tell the security contact.
4. One address, one account: a user or a broken client retrying. Check `event_clientId`; contact the application owner.
5. Accounts locked by brute-force protection (`event_error:user_temporarily_disabled`) unlock on their own after the wait time. Unlock by hand in the admin console only on a verified user request.
6. Escalate to L3 when logins fail for valid users too (search `event_type:LOGIN` to confirm successful logins continue).
