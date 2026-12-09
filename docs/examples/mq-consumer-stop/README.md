# IBM MQ: the consumer stops, the queue fills

`make mq` starts an IBM MQ 10.0.1.0 developer queue manager (`QM1`), a small exporter (`mq/exporter.py`) and Prometheus with the rules in `prometheus/mq/rules.yml`. `make mq-consumer-stop` runs the scenario: a producer puts one numbered message every 0.1 s on `DEV.QUEUE.1` through the MQ REST API, and the consumer stops for 10 minutes.

The queue's `MAXDEPTH` is 5000 (developer image default). Ten minutes at 10 msg/s is 6000 messages, so the queue fills before the consumer returns.

## Recorded run (2026-12-09, `stop600-1`)

Consumer stopped 05:34:20Z to 05:44:20Z.

| Observation | Evidence |
|---|---|
| 9000 puts: 7999 accepted (HTTP 201), 1001 refused with HTTP 503, reason 2053 (`MQRC_Q_FULL`) | [run.txt](stop600-1/run.txt), [puts.tsv](stop600-1/puts.tsv) |
| First refusal 05:42:40Z, 500 s after the stop; refusals continued until the consumer returned | [puts.tsv](stop600-1/puts.tsv) |
| All 7999 accepted messages received once: 0 lost, 0 duplicates | [run.txt](stop600-1/run.txt), [gets.tsv](stop600-1/gets.tsv) |
| Longest wait in the queue 600.1 s, median 255.9 s | [run.txt](stop600-1/run.txt) |
| `MqConsumerGone` fired 40 s after the stop, `MqOldestMessageOld` after 85 s, `MqQueueNearlyFull` after 420 s (80 s before the first refusal) | [alerts.txt](stop600-1/alerts.txt) |
| No alert pending or firing in the 120 s before the stop | [alerts-before-stop.txt](stop600-1/alerts-before-stop.txt) |

## What it shows

Until the queue is full, a stopped consumer loses nothing: messages wait, as with Kafka in [kafka-buffer](../kafka-buffer/). The difference is the limit. Kafka keeps records on disk for the retention period and the producer is not told the reader is gone. MQ holds at most `MAXDEPTH` messages per queue; after that the producer's put fails. Here 1001 messages were refused, and they are lost unless the producer retries or stores them.

The useful alarm is the early one. `MqQueueNearlyFull` gave 80 s of warning at this rate; at a higher rate the warning would be shorter. `MqConsumerGone` and the message-age rule fired within 85 s, long before anything was refused.

## Limits

- The consumer uses the REST API and opens the queue for each get. A long-running consumer holds an input handle; this one did only while a get was waiting. `MqConsumerGone` did not fire before the stop in this run, but with a REST consumer it depends on the queue being empty between gets.
- The developer image's built-in metrics (port 9157) gave queue-manager totals in this setup, no per-queue depth, so `mq/exporter.py` reads `DISPLAY QSTATUS` through the REST admin API every scrape. `MSGAGE` needs `MONQ`, set in `mq/10-monitoring.mqsc`.
- One run, one queue, non-persistent defaults of the developer image.
