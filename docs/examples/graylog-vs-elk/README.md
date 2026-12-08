# Same logs, two tools: Graylog and ELK reading one Kafka topic

Run on 2026-12-08. Fluent Bit writes Keycloak logs to the Kafka topic `keycloak-logs` (GELF JSON).
Graylog reads it as consumer group `graylog`. Logstash reads the same topic as a second group, `logstash`,
with `auto_offset_reset => earliest`, so it starts at the oldest record Kafka still holds. Graylog's offsets do not move.

Marker: 30 failed logins with usernames `n9both165242-1..30`, sent at 13:52:43 UTC while Graylog was up.
Then Graylog, OpenSearch and MongoDB were stopped and ELK (8.17.0) was started on the same machine.

## Counts

| Question | Kafka | Graylog (OpenSearch) | ELK (Elasticsearch) |
|---|---|---|---|
| All records | end offset 1719 | 1719 | run A: 2219 (1719 distinct); run B: 1719; run C (replay again): 1719 |
| Marker `n9both165242*` | | 30 | 30 |
| Earlier N6 markers `n6*` (3 runs x 30) | | 90 | 90 |
| `LOGIN_ERROR` events | | 254 | 254 |
| Source address of the marker | | 172.21.0.1 (30) | 172.21.0.1 (30) |

- **Run A** (no document id): the first index came up **red**. The disk was 90.7% full and
  `_cluster/allocation/explain` said `disk_threshold NO ... above the high watermark`. Logstash logged
  `Elasticsearch Unreachable` twice and then retried with 503. After the watermark was set to absolute values,
  500 records were stored twice (2219 docs, 1719 distinct by `event.original`). All 500 were the oldest records
  in the topic (2026-12-03 14:06-14:33 UTC), the ones being sent while the index was red. Record: [run-a-no-id.txt](run-a-no-id.txt).
- **Run B**: fingerprint (SHA-256 of the raw record) as `document_id`, indices deleted, group reset to earliest: 1719 docs, lag 0 within 30 s.
- **Run C**: group reset to earliest again, nothing deleted: still 1719 docs, every sampled doc at `_version: 2`. The second read overwrote the first and added no documents.

## The same question, asked two ways

| | Graylog (OpenSearch index `graylog_*`) | Logstash -> Elasticsearch (`keycloak-logs-*`) |
|---|---|---|
| Field names | GELF `_event_type` becomes `event_type` (leading underscore removed) | kept as sent: `_event_type` |
| String type | `keyword` | dynamic: `text` plus `.keyword` sub-field |
| `term event_type: LOGIN_ERROR` | 254 | on `_event_type`: **0** (text is lower-cased); on `_event_type.keyword`: 254 |
| Search-box form | `event_type:LOGIN_ERROR` | `_event_type:LOGIN_ERROR` (query_string): 254 |
| `timestamp` | `date`, `2026-12-08 13:52:43.482` | GELF epoch number, dynamic `float`: min over the marker = 1796737920, **43 s earlier** than the real 13:52:43.481. Use `@timestamp` (set by the `date` filter). |
| Event time without config | Graylog reads GELF `timestamp` itself | needs `date { match => ["timestamp","UNIX"] }`, or `@timestamp` is the read time |

## Kafka note
The topic has `retention.ms` 24 h, yet records from 2026-12-03 were still there on 12-08.
`segment.ms` is 7 days and `segment.bytes` 1 GiB. Retention removes whole closed segments, and this small topic never closed one.

## Reproduce
```bash
docker compose up -d                      # Graylog side; send a marked burst, count in graylog_*
docker compose stop graylog opensearch mongodb
docker compose -f compose.yaml -f compose.elk.yaml up -d elasticsearch logstash kibana
docker exec nobetci-elasticsearch-1 curl -s localhost:9200/keycloak-logs-*/_count
docker exec nobetci-kafka-1 /opt/kafka/bin/kafka-consumer-groups.sh --bootstrap-server localhost:9092 --describe --all-groups
```
Kibana: http://localhost:5601 (data view `keycloak-logs-*`, time field `@timestamp`).
