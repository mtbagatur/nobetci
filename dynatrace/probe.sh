#!/bin/sh
# Checks whether the download token works. Never prints the token or the full environment URL.
set -u
apk add --no-cache curl >/dev/null 2>&1
host=$(printf '%s' "$DT_ENV_URL" | sed -E 's#^https?://##; s#/.*$##')
classic=$(printf '%s' "$host" | sed 's/\.apps\.dynatrace\.com$/.live.dynatrace.com/')
echo "environment domain suffix: ${host#*.}"
echo "token prefix: $(printf '%s' "$DT_PAAS_TOKEN" | cut -c1-5)…"
path="/api/v1/deployment/installer/agent/unix/paas/latest/metainfo?flavor=default"
for h in "$classic" "$host"; do
  for auth in "Api-Token" "Bearer"; do
    code=$(curl -s -o /tmp/out -w '%{http_code}' -H "Authorization: $auth $DT_PAAS_TOKEN" "https://$h$path")
    echo "${h#*.} $auth -> $code $(head -c 160 /tmp/out | tr '\n' ' ')"
  done
done
