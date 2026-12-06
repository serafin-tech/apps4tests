#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

require_file() {
  local file_path="$1"
  if [ ! -f "$file_path" ]; then
    echo "ERROR: Required file not found: $file_path" >&2
    exit 1
  fi
}

require_dir() {
  local dir_path="$1"
  if [ ! -d "$dir_path" ]; then
    echo "ERROR: Required directory not found: $dir_path" >&2
    exit 1
  fi
}

require_command() {
  local command_name="$1"
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "ERROR: Required command not found: $command_name" >&2
    exit 1
  fi
}

require_command "python3"
require_file "$SCRIPT_DIR/logs_ingest.py"
require_dir "$SCRIPT_DIR/logs"

echo "Shipping MikroTik logs from $SCRIPT_DIR/logs via Alloy syslog listener..."

python3 "$SCRIPT_DIR/logs_ingest.py" \
  --logs-glob "$SCRIPT_DIR/logs/dns.*.txt" \
  "$@"
