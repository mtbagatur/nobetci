# Jenkins: a release gate in front of the login service

`make jenkins` builds Jenkins LTS 2.528.2 with configuration as code (`jenkins/casc.yaml`) and one pipeline, `release-gate` (`jenkins/jobs.groovy`). The deploy stage runs only if two checks pass:

1. No Prometheus alert with `severity="page"` is firing.
2. All 10 smoke logins (`scripts/smoke.sh`) return 200 within 5 s.

`scripts/jenkins-gate.sh` runs the pipeline four times around a PostgreSQL pause.

## Recorded run (2026-12-09, `gate-1`)

| Run | When | Alerts firing at trigger | Result | Stopped by |
|---|---|---|---|---|
| 1 | healthy | none | SUCCESS, 1.6 s, deploy ran | - |
| 2 | 5 s after the pause | none | FAILURE, 7.2 s, deploy skipped | smoke: 0/10 logins within 5 s |
| 3 | 66 s after the pause, alert firing | `KeycloakDbConnectionsHeldFast` | FAILURE, 1.3 s, deploy skipped | alert check |
| 4 | 21 s after unpause, alerts cleared | none | SUCCESS, 2.4 s, deploy ran | - |

Evidence: [run.txt](gate-1/run.txt) and the console logs `build-1.log` to `build-4.log`.

## What it shows

The two checks cover different moments. In the first minute of a freeze no alert has fired yet (the 30 s rule needs about 55 s, see [dynatrace-runs](../dynatrace-runs/)), and only the smoke logins stop the deploy. Once the alert fires, the gate closes without sending any traffic, in 1.3 s. An alert-only gate would have let run 2 through; run 3 never reached the smoke stage, so this run does not show what smoke alone would have done there.

An earlier attempt, started about two minutes after Keycloak came up, failed run 1 with 0/10 smoke logins while nothing was frozen: the first logins after a start were slower than the 5 s limit. The script now waits for one successful smoke round before run 1. A gate with a tight smoke timeout can therefore block a deploy right after a restart; that attempt was not kept as a recorded run.

## Limits

One run. The deploy stage is a placeholder (`echo`). Jenkins runs with one executor and a 512 MB heap, enough for this pipeline only. The admin password is a random local file in `jenkins/secrets/` (git-ignored).
