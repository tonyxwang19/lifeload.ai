#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PYTHON="$PROJECT_DIR/.venv/bin/python"

if [[ ! -x "$PYTHON" ]]; then
    echo "Missing .venv. Run: python3 -m venv .venv && .venv/bin/pip install -r agent/requirements.txt" >&2
    exit 1
fi

cd "$PROJECT_DIR"
exec "$PYTHON" -m uvicorn agent.gateway:app --host 127.0.0.1 --port 8123
