#!/bin/bash

set -euo pipefail

APP_URL="http://localhost:8082"
HEALTH_URL="${APP_URL}/api/health"

echo "==> Testing Cronmaster at ${APP_URL}"

for _ in $(seq 1 30); do
  if curl -fsS "${HEALTH_URL}" > /dev/null; then
    break
  fi
  sleep 2
done

HEALTH_BODY="$(curl -fsS "${HEALTH_URL}")"
echo "PASS: Health endpoint reachable: ${HEALTH_BODY}"
