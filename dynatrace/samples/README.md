# Dynatrace problem → webhook sample

`problem-webhook-template.json` is a payload template for a Dynatrace **Custom integration (webhook)** problem notification.
The `{...}` placeholders are filled in by Dynatrace when a problem opens and again when it closes (`{State}` = OPEN / RESOLVED).
Field names on the left are our own choice, so any receiver (the triage service here, or another alert inbox) gets one flat shape.

Not yet sent from a real environment: the notification has to be created in Settings → Integrations → Problem notifications
and pointed at a receiver reachable from the internet. Placeholder names should be checked in that screen before use.
