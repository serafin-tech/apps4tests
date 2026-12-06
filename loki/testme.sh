#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "Checking Loki readiness on http://localhost:3100/ready ..."
curl -sSf http://localhost:3100/ready > /dev/null
echo "OK: Loki is ready."
