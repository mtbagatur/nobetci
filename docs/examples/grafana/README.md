# Login health in Grafana

The dashboard reads Prometheus and is provisioned from files in `grafana/`. It displays scrape availability, completed token requests by status, requests in flight, database connections, maximum completed-login duration and firing Prometheus alerts. Grafana does not evaluate the alert rules here.

## Recorded run

On 2026-12-08 PostgreSQL was paused from 20:54:42Z to 20:56:42Z. The pool had 10 idle connections before the pause. The load generator sent a login every 10 seconds with a 30-second client timeout.

| Observation | Evidence |
|---|---|
| Baseline: 33 requests, all HTTP 200 | [run.txt](warm120-1/run.txt), [load.txt](warm120-1/load.txt) |
| Freeze: 12 requests, 9 client timeouts (`000`), 3 HTTP 500 | [run.txt](warm120-1/run.txt) |
| Recovery: 15 requests, all HTTP 200 | [run.txt](warm120-1/run.txt) |
| `up` stayed 1 throughout the freeze | P1A in [panels.txt](warm120-1/panels.txt) |
| In flight peaked at 3 during the freeze; active DB connections rose to 9, idle fell from 10 to 1, waiting stayed 0 | P3A, P4A/B/C in [panels.txt](warm120-1/panels.txt) |
| At 20:55:00Z: completed HTTP 200 increase was 0, in flight was 2, DB connections in use was 2 | P2A, P3A, P4A in [panels.txt](warm120-1/panels.txt) |
| HeldFast first fired 55 s after the pause; Held first fired after 100 s | ALERTS timing in [run.txt](warm120-1/run.txt) |

A completed-request counter cannot show a request while it is still running. In this run the counter later gained `RESET` and `500` samples. The client records `000` when curl times out; `000` is not an HTTP status or a Prometheus status label. DB work remained in use after some clients had disconnected, so the in-flight gauge and active-connection gauge describe different things.

`increase()` extrapolates over a rolling window, so its fractional values must not be summed or equated with the client totals. The prewarm traffic is also visible in the dashboard; it is separate from the steady-load totals above.

![Provisioned dashboard over the recorded run](warm120-1/dashboard.png)

The image covers 20:48Z to 21:00Z. The drop of `up` at the right edge is after the measured recovery window. Use the timestamped samples to assess the freeze itself. The up panel uses a time series so the last sample cannot hide an earlier part of the run.

## Reproduce the view

```bash
free -m  # at least 3 GB available before starting; stop other lab stacks if needed
make grafana
python3 scripts/grafana-evidence.py
# With Playwright and its Chromium already installed:
node scripts/grafana-screenshot.cjs
# Or set PLAYWRIGHT_MODULE to the path of an existing Playwright package.
make down
```

The capture script opens `http://localhost:3000/d/login-health?from=1796762880000&to=1796763600000&kiosk`. Those are UTC epoch milliseconds for the image window. In this Grafana 11.4.0 instance, ISO date strings in `from`/`to` selected 1970 instead. [capture.txt](warm120-1/capture.txt) records the successful page URL and panel labels.

The query exporter uses Grafana `/api/ds/query` for 20:49Z to 20:59Z, at 5-second steps. It expands `$__rate_interval` to 20 seconds (the minimum for this 5-second scrape interval), writes the full response to [panels.json](warm120-1/panels.json), and writes every sample with its query to [panels.txt](warm120-1/panels.txt).

Historical data is in the existing Prometheus container, not a named volume. Use `start`/`stop` to preserve it; recreating or removing Prometheus loses that history. The exported files remain readable without Docker. Do not overwrite `warm120-1` with a new run.

For a fresh experiment, with the login service ready:

```bash
OUTDIR=docs/examples/grafana PREWARM=1 LOAD_INTERVAL=10 scripts/dt-run.sh new-run 300 120 180
```

Use that run's actual timestamps for new queries and captures. The exporter and screenshot script above intentionally point at the archived run.

Anonymous Viewer access binds to `127.0.0.1:3000` for this local lab. Sources for configuration: [Grafana provisioning](https://grafana.com/docs/grafana/latest/administration/provisioning/) and [Prometheus template variables](https://grafana.com/docs/grafana/latest/datasources/prometheus/template-variables/). All outcome numbers above come from the linked run files.
