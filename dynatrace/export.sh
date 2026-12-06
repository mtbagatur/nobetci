#!/usr/bin/env bash
# Runs export.py inside a throwaway container so DT_ENV_URL / DT_READ_TOKEN come from the compose env file, never from the shell.
# Usage: dynatrace/export.sh <from ISO> <to ISO> <out dir under the repo>
set -euo pipefail
cd "$(dirname "$0")/.."
docker compose -f compose.yaml -f compose.dynatrace.yaml --profile dt-export run --rm -T dt-export "$1" "$2" "/repo/$3"
