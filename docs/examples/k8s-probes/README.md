# Kubernetes probes during a PostgreSQL freeze (kind)

The question: when PostgreSQL freezes for 120 s, what do Kubernetes probes do to the Keycloak pod, and what do clients see? Two probe setups, one run each:

- **A**: readiness on `/health/ready`, liveness on `/health/live` ([k8s/keycloak.yaml](../../../k8s/keycloak.yaml)).
- **B**: the same, but liveness also on `/health/ready` ([k8s/liveness-on-ready.patch.json](../../../k8s/liveness-on-ready.patch.json)), a common mistake: if the ready check fails because of the database, the kubelet restarts a Keycloak that has nothing wrong with it.

Probe settings in both: readiness every 5 s, liveness every 10 s, timeout 2 s, 3 failures; startup probe on `/health/started`. Keycloak 26.0 with `KC_HEALTH_ENABLED` and `KC_METRICS_ENABLED` (the database check in `/health/ready` needs metrics), heap 512 MB, one replica; PostgreSQL 16, one replica, no probes. Realm and users come from `keycloak/portal-realm.json` through a ConfigMap; the database password is random per run.

`scripts/k8s-probes.sh <A|B>` creates a one-node kind cluster `nobetci` (Kubernetes v1.32.2), deploys, waits for 10/10 smoke logins, then:

- every 1 s: container ready flag, restart count, ready endpoints of the `keycloak` Service ([states.txt](A-1/states.txt));
- every 2 s from the node: `/health/ready` and `/health/live` on port 9000 ([health.txt](A-1/health.txt));
- every 5 s: one login through the Service (NodePort), `curl -m 30` ([load.txt](A-1/load.txt));
- freeze: `cgroup.freeze=1` on the postgres container's cgroup inside the kind node, which is what `docker pause` does; 120 s later back to 0;
- after the unfreeze: `scripts/smoke.sh` every 2 s until 10/10 logins pass;
- `kubectl get events` at the end ([events.txt](A-1/events.txt)).

`make k8s-probes` runs A, then B, then deletes the cluster.

## Recorded runs (2026-12-09)

| | A-1 (liveness `/health/live`) | B-1 (liveness `/health/ready`) |
|---|---|---|
| Freeze | 09:49:04Z to 09:51:05Z | 09:53:34Z to 09:55:34Z |
| Pod NotReady | never | never |
| Service endpoints empty | never (1 ready endpoint in every sample) | never |
| `/health/ready` samples during the freeze | 42 × 200 (`UP`, database check `UP`), 1 × no answer in 3 s at +6 s | 50 × 200 (`UP`), 1 × no answer in 3 s at +5 s |
| Probe failures in events | none recorded | 1 readiness + 1 liveness timeout at +4 s (threshold is 3) |
| Restarts | 0 | 0 |
| Client logins during the freeze (24 each) | 8 × `000` (30 s timeout), 15 × 500 (~5 s), 1 × 401 | 7 × `000`, 16 × 500, 1 × 200 (sent at the freeze second) |
| Smoke 10/10 after the unfreeze | 0 s (first round) | 1 s (first round) |
| `user_temporarily_disabled` in the Keycloak log | 14 | 6 (ayse 3, mehmet 3) |

Evidence: [A-1/run.txt](A-1/run.txt), [B-1/run.txt](B-1/run.txt). Per-sample times (the +s offsets, the ~5 s of the 500s) are in the `health.txt`, `load.txt` and `events.txt` files next to them.

## What it shows

The expected story was: the database check makes `/health/ready` fail, readiness takes the pod out of the Service, and in setup B liveness restarts Keycloak. That did not happen. Keycloak's database check is asynchronous and reported `UP` for the whole freeze; `/health/ready` answered 200 in a few milliseconds while logins were failing. Each run had one probe-side timeout in the first seconds of the freeze, one failure against a threshold of three. So the pod stayed Ready, the Service kept sending traffic to it, and B behaved like A: no restart.

For clients the probes made no difference. Logins sent in the first 35-40 s hung until the 30 s client timeout (`000`); after that Keycloak failed fast with HTTP 500 after its 5 s connection-acquisition timeout. All 10 smoke logins passed in the first round after the unfreeze, without a restart.

A side effect seen in both runs: at the unfreeze, requests that had been waiting were released together, and Keycloak's brute-force protection answered several of them with `user_temporarily_disabled` (a client saw one 401). The same mechanism is why `scripts/smoke.sh` uses ten accounts.

What this means for on-call: here, a red `/health/ready` is not a signal of a frozen database. Use the login error rate and the database alerts from the other scenarios. Setup B is still wrong: if the check had failed, the kubelet would have restarted a healthy Keycloak; this run does not measure what that would cost.

## Discarded attempts

- A first A run without `KC_METRICS_ENABLED`: `/health/ready` returned `"checks":[]`, no database check at all. The pod also stayed Ready. Not kept, because it did not test the database check.
- A first B run where the patch step dropped the Service (the JSON patch was applied to a file that also held the Service). Every login got `000` in under 1 ms. Stopped and not kept; the Service now has its own file.

## Limits

- kind is vanilla Kubernetes, not OpenShift. Not exercised: Routes and the OpenShift router (traffic went through a NodePort), SecurityContextConstraints (the images ran with their default users), DeploymentConfig (a plain Deployment), the `oc` client, and the OpenShift monitoring stack.
- One run per setup, one node, one replica each. With more replicas, or a probe that does fail, the result can differ.
- The freeze is a cgroup freeze of the database container; a network partition or a crashed database may make the database check fail where a freeze did not.
- The kubectl client was 1.30 against a 1.32 server (kubectl warns about the skew); only basic `get`, `apply`, `patch --local` and `logs` were used.
- The 14 `user_temporarily_disabled` lines in A include smoke accounts; their times were not kept (the log is gone with the cluster). In B all 6 were the two load accounts, ayse and mehmet.

## Sources

- Kubernetes, [Liveness, Readiness, and Startup Probes](https://kubernetes.io/docs/concepts/configuration/liveness-readiness-startup-probes/): liveness decides restarts, readiness removes the pod from Service endpoints.
- Kubernetes, [Configure Liveness, Readiness and Startup Probes](https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/): probe fields (`periodSeconds`, `timeoutSeconds`, `failureThreshold`).
- Keycloak, [Tracking instance status with health checks](https://www.keycloak.org/observability/health): `/health/live` and `/health/ready` on management port 9000; the database check requires metrics.
