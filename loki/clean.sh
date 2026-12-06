#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if [ "${1:-}" != "--force" ]; then
    echo "WARNING: This removes Loki and Grafana containers and named volumes." >&2
    read -r -p "Type DELETE to continue: " confirmation
    if [ "$confirmation" != "DELETE" ]; then
        echo "Cleanup cancelled."
        exit 0
    fi
fi

echo "Removing Loki stack and persistent data..."
docker compose down -v --remove-orphans
