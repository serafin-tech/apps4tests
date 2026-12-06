#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "Checking Loki readiness on http://localhost:3100/ready ..."
curl -sSf http://localhost:3100/ready > /dev/null
echo "OK: Loki is ready."

echo "Checking Grafana health on http://localhost:3000/api/health ..."
curl -sSf http://localhost:3000/api/health | grep -Eq '"database"[[:space:]]*:[[:space:]]*"ok"'
echo "OK: Grafana is healthy."

echo "Checking Grafana datasource 'Loki' ..."
curl -sSf -u "admin:admin" http://localhost:3000/api/datasources/name/Loki > /dev/null
echo "OK: Grafana datasource 'Loki' is configured."
