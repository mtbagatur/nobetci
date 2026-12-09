# n8n: one notification per alert, not one per re-send

`make n8n` starts n8n 2.16.2 with one imported workflow, `alert-intake` ([n8n/alert-intake.json](../../../n8n/alert-intake.json)): a webhook, a Code node and a response. The Code node keeps the first-seen time per `alertname|service` in the workflow's static data and forwards an alert only if that key has not been seen in the last 10 minutes. Repeats are counted.

`scripts/n8n-dedup.sh` sends an alert storm, restarts n8n, and sends the same alerts again. The lab instance is `nobetci-n8n-lab-1` on `127.0.0.1:5689`; any other n8n on the host is left alone.

## Recorded run (2026-12-09, `storm-1`)

| Phase | Posted | Answered 200 | Forwarded |
|---|---|---|---|
| A: three alerts every 5 s for 60 s, one more on a second service | 37 | 37 | 4: one per alert and service |
| B: after the restart, the same three alerts three times | 9 | 9 | 0 |

The restart started at 09:17:31Z and the webhook answered again at 09:18:02Z, about 31 s later. Evidence: [run.txt](storm-1/run.txt), [posts.tsv](storm-1/posts.tsv).

## What it shows

37 notifications became 4, and the alert on the second service still went through because the key includes the service. The seen-times survived the restart, so the same incident did not page again afterwards.

## Limits

- No alert was sent during the 31 s restart. In that window the webhook did not answer, and a sender without retries would lose those alerts.
- Static data is saved per production execution of the workflow; with several n8n workers handling the same webhook this was not tested.
- The workflow only answers `forward: true/false`; it does not send the notification itself. A Slack or e-mail node would go after the Code node.
- One run. The 10 minute window is fixed in the Code node.
