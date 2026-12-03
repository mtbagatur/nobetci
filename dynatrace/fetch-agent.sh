#!/bin/sh
# Downloads the app-only (PaaS) OneAgent with the Java module into a shared volume.
# Never prints the token.
set -eu
apk add --no-cache curl unzip >/dev/null 2>&1
host=$(printf '%s' "$DT_ENV_URL" | sed -E 's#^https?://##; s#/.*$##; s/\.apps\.dynatrace\.com$/.live.dynatrace.com/')
if [ -f /opt/dynatrace/oneagent/agent/lib64/liboneagentproc.so ]; then echo "agent already present"; exit 0; fi
code=$(curl -s -o /tmp/agent.zip -w '%{http_code}' -H "Authorization: Api-Token $DT_PAAS_TOKEN" \
  "https://$host/api/v1/deployment/installer/agent/unix/paas/latest?flavor=default&include=java&arch=x86")
echo "download http $code, $(du -h /tmp/agent.zip | cut -f1)"
[ "$code" = 200 ] || exit 1
unzip -q -o /tmp/agent.zip -d /opt/dynatrace/oneagent
ls /opt/dynatrace/oneagent/agent/lib64/liboneagentproc.so
cat /opt/dynatrace/oneagent/manifest.json 2>/dev/null | head -c 300; echo
