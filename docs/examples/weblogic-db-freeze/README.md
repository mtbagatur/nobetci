# WebLogic with a frozen database

Run on 2026-12-08, WebLogic Server 14.1.2 (Oracle Container Registry image `14.1.2.0-generic-jdk17-ol9`), one Admin Server.
A JSP (`weblogic/app/dbcheck/`) runs `select now()` through data source `jdbc/nobetci` on the lab PostgreSQL.
Pool: initial 1, max 5, test on reserve (`SELECT 1`), reserve timeout 10 s. `StuckThreadMaxTime` set to 60 s (default 600 s).
`scripts/weblogic-db-freeze.sh <label> 120 8` pauses PostgreSQL for 120 s, sends 8 requests one second apart,
and reads the REST management API every 10 s (`scripts/wls-state.sh`).

## What the 8 requests got (two runs)

| | freeze120-1 | freeze120-2 |
|---|---|---|
| Took the one idle pooled connection, hung on the reserve test, **succeeded after unpause** | 1 (200 after 120.96 s) | 1 (200 after 120.73 s) |
| Pool tried to open a new connection: `PSQLException: The connection attempt failed`, cause `SocketTimeoutException: Read timed out` (BEA-001129) | 5 (500 after 5.0-7.8 s) | 5 (500 after 5.0-8.2 s) |
| Waited for a connection and timed out: `ResourceLimitException` | 2 (500 after 10.0 s) | 2 (500 after 10.0 and 12.2 s) |
| First request after unpause | 200 in 6 ms | 200 in 6 ms |

## What WebLogic reported during the freeze

| Signal | freeze120-1 | freeze120-2 |
|---|---|---|
| Server `state` / `healthState` | RUNNING / ok the whole time | RUNNING / ok the whole time |
| Thread pool health | ok until +59 s, **warn** from +69 s, ok again 10 s after unpause | warn at +69 s, ok after unpause |
| `stuckThreadCount` | 1 from +69 s | 1 from +69 s |
| `hoggingThreadCount` | 1 from the first poll (+18 s) | 1 |
| Data source `state` | Running the whole time | Running the whole time |
| `failedReserveRequestCount` (cumulative) | 0 -> 7 | 7 -> 14 |
| Log: BEA-000337 `[STUCK] ... busy for "61" seconds` | 2 messages | 2 messages ("64", "74" s) |
| Log: BEA-000339 thread "has become unstuck" | 1 | 1 |
| Log: BEA-101017 servlet error | 7 | 7 |

Restart needed: none. The server log rotated during run 2 (500 KB default size, stack traces fill it fast):
the run's log summary was rebuilt from `AdminServer.log*` by timestamp (`scripts/wls-log-since.sh`).

Raw records: [freeze120-1.txt](freeze120-1.txt), [freeze120-2.txt](freeze120-2.txt).

## Reproduce
```bash
docker login container-registry.oracle.com      # Oracle account, image terms accepted
# weblogic/local.properties: username=weblogic, password=<8+ chars with a digit>
# weblogic/local-db.properties: db_password=<random>          (both git-ignored)
# weblogic/drivers/postgresql.jar: PostgreSQL JDBC 42.7.4 from Maven Central
make weblogic && scripts/weblogic-setup.sh && docker compose -f compose.yaml -f compose.weblogic.yaml restart weblogic
make weblogic-db-freeze
```
