# Burst of failed logins

- Alert: login-failure-burst
- Severity: P3
- Alert time: 2026-12-03T14:13:25.814Z
- Window: 2026-12-03T14:12:25.814Z to 2026-12-03T14:13:25.814Z
- Runbook: runbooks/login-failure-burst.md

## Findings
- Failed logins come from one address: 172.21.0.1. [E1, E2, E3, E4, E5, E6, E7, E8, E9, E10, E11, E12, E13, E14, E15]
- The attempts target 2 accounts (credential stuffing pattern): ayse, mehmet. [E1, E2, E3, E4, E5, E6, E7, E8, E9, E10, E11, E12, E13, E14, E15]
- Brute-force protection has already locked at least one account. [E5, E6, E7, E8, E9, E10, E11, E12, E13, E14, E15]

## Evidence
| ID | Kind | Time | Source | Content |
|---|---|---|---|---|
| E1 | log | 2026-12-03T14:13:03.047Z | graylog message a79faf30-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="764d0825-b63d-40fb-b153-b064d2e69f4a", ipAddress="172.21.0.1", error="invalid_user_credentials", auth_method="openid-connect", grant_type="password", client_auth_method="client-secr |
| E2 | log | 2026-12-03T14:13:03.116Z | graylog message a79ffd52-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="a7f70999-be80-401b-8ecb-96970c4905ce", ipAddress="172.21.0.1", error="invalid_user_credentials", auth_method="openid-connect", grant_type="password", client_auth_method="client-secr |
| E3 | log | 2026-12-03T14:13:03.161Z | graylog message a79ffd51-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="764d0825-b63d-40fb-b153-b064d2e69f4a", ipAddress="172.21.0.1", error="invalid_user_credentials", auth_method="openid-connect", grant_type="password", client_auth_method="client-secr |
| E4 | log | 2026-12-03T14:13:03.205Z | graylog message a79ffd50-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="a7f70999-be80-401b-8ecb-96970c4905ce", ipAddress="172.21.0.1", error="invalid_user_credentials", auth_method="openid-connect", grant_type="password", client_auth_method="client-secr |
| E5 | log | 2026-12-03T14:13:03.248Z | graylog message a79ffd53-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="764d0825-b63d-40fb-b153-b064d2e69f4a", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E6 | log | 2026-12-03T14:13:03.292Z | graylog message a79ffd54-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="a7f70999-be80-401b-8ecb-96970c4905ce", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E7 | log | 2026-12-03T14:13:03.338Z | graylog message a79ffd55-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="764d0825-b63d-40fb-b153-b064d2e69f4a", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E8 | log | 2026-12-03T14:13:03.386Z | graylog message a7a02464-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="a7f70999-be80-401b-8ecb-96970c4905ce", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E9 | log | 2026-12-03T14:13:03.430Z | graylog message a7a02461-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="764d0825-b63d-40fb-b153-b064d2e69f4a", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E10 | log | 2026-12-03T14:13:03.475Z | graylog message a7a02462-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="a7f70999-be80-401b-8ecb-96970c4905ce", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E11 | log | 2026-12-03T14:13:03.519Z | graylog message a7a02465-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="764d0825-b63d-40fb-b153-b064d2e69f4a", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E12 | log | 2026-12-03T14:13:03.565Z | graylog message a7a02463-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="a7f70999-be80-401b-8ecb-96970c4905ce", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E13 | log | 2026-12-03T14:13:03.606Z | graylog message a7a02460-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="764d0825-b63d-40fb-b153-b064d2e69f4a", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E14 | log | 2026-12-03T14:13:03.655Z | graylog message a7a04b74-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="a7f70999-be80-401b-8ecb-96970c4905ce", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E15 | log | 2026-12-03T14:13:03.699Z | graylog message a7a04b71-ef23-11f1-99c8-12469e7517ce (index graylog_0) | type="LOGIN_ERROR", realmId="0c4c7049-e8ab-4dce-8c7c-7774682abca5", realmName="portal", clientId="portal-web", userId="764d0825-b63d-40fb-b153-b064d2e69f4a", ipAddress="172.21.0.1", error="user_temporarily_disabled", auth_method="openid-connect", grant_type="password", client_auth_method="client-sec |
| E16 | metric | 2026-12-03T14:13:26+00:00 | prometheus: up{job="keycloak"} | Keycloak instance up = 1 |
| E17 | metric | 2026-12-03T14:13:26+00:00 | prometheus: sum(rate(keycloak_user_events_total{event="login",error!=""}[5m])) | Failed login rate, 5m (per second) = no data |

## Not checked
- Network path between client and Keycloak.
- Changes deployed in the last 24 hours (see deploy history).
