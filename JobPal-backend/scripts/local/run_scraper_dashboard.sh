#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_APP_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
APP_DIR="${APP_DIR:-$DEFAULT_APP_DIR}"
VENV_DIR="${VENV_DIR:-$APP_DIR/.venv}"
LOG_DIR="${LOG_DIR:-$APP_DIR/logs}"
PYTHON_BIN="${PYTHON_BIN:-$VENV_DIR/bin/python}"

mkdir -p "$LOG_DIR" "$APP_DIR/.local"

cd "$APP_DIR"

export PYTHONPATH="$APP_DIR${PYTHONPATH:+:$PYTHONPATH}"
export LOG_DIR
export ENABLE_FILE_LOG="${ENABLE_FILE_LOG:-true}"
export SCRAPER_LOCK_FILE="${SCRAPER_LOCK_FILE:-$APP_DIR/.local/jobpal_scraper_worker.lock}"
export SCRAPER_STATE_FILE="${SCRAPER_STATE_FILE:-$APP_DIR/.local/jobpal_scraper_state.json}"
export SCRAPER_CONTROL_FILE="${SCRAPER_CONTROL_FILE:-$APP_DIR/.local/scraper_controls.env}"
export SCRAPER_RUNTIME_STATUS_FILE="${SCRAPER_RUNTIME_STATUS_FILE:-$APP_DIR/.local/scraper_runtime_status.json}"
export SCRAPER_DASHBOARD_PORT="${SCRAPER_DASHBOARD_PORT:-8765}"
export USE_SSH_TUNNEL="${USE_SSH_TUNNEL:-true}"
export JOBPAL_DB_POOL_SIZE="${JOBPAL_DB_POOL_SIZE:-5}"
export JOBPAL_DB_MAX_OVERFLOW="${JOBPAL_DB_MAX_OVERFLOW:-10}"
export JOBPAL_DB_POOL_TIMEOUT="${JOBPAL_DB_POOL_TIMEOUT:-30}"
export JOBPAL_DB_CONNECT_TIMEOUT="${JOBPAL_DB_CONNECT_TIMEOUT:-10}"
export JOBPAL_DB_READ_TIMEOUT="${JOBPAL_DB_READ_TIMEOUT:-30}"
export JOBPAL_DB_WRITE_TIMEOUT="${JOBPAL_DB_WRITE_TIMEOUT:-30}"

if command -v lsof >/dev/null 2>&1; then
  existing_pid="$(
    lsof -nP -iTCP:"$SCRAPER_DASHBOARD_PORT" -sTCP:LISTEN -t 2>/dev/null | head -n 1 || true
  )"
  if [[ -n "$existing_pid" ]]; then
    existing_command="$(ps -p "$existing_pid" -o command= 2>/dev/null || true)"
    if [[ "$existing_command" == *"scripts/local/scraper_dashboard.py"* ]]; then
      wait_seconds="${SCRAPER_DASHBOARD_EXIT_WAIT_SECONDS:-2}"
      if [[ "$wait_seconds" =~ ^[0-9]+$ ]] && (( wait_seconds > 0 )); then
        still_pid="$existing_pid"
        for ((i = 0; i < wait_seconds * 5; i++)); do
          sleep 0.2
          still_pid="$(
            lsof -nP -iTCP:"$SCRAPER_DASHBOARD_PORT" -sTCP:LISTEN -t 2>/dev/null | head -n 1 || true
          )"
          if [[ -z "$still_pid" || "$still_pid" != "$existing_pid" ]]; then
            break
          fi
        done
        existing_pid="$still_pid"
        existing_command="$(ps -p "$existing_pid" -o command= 2>/dev/null || true)"
      fi

      if [[ -n "$existing_pid" && "$existing_command" == *"scripts/local/scraper_dashboard.py"* ]]; then
        echo "Scraper dashboard is already running at http://127.0.0.1:$SCRAPER_DASHBOARD_PORT (PID $existing_pid)."
        echo "If you just stopped it, wait a moment or run: kill $existing_pid && sleep 2 && $0"
        exit 0
      fi
    fi

    if [[ -n "$existing_pid" ]]; then
      echo "Port $SCRAPER_DASHBOARD_PORT is already in use by PID $existing_pid:" >&2
      echo "$existing_command" >&2
      echo "Set SCRAPER_DASHBOARD_PORT to another port or stop that process first." >&2
      exit 1
    fi
  fi
fi

exec "$PYTHON_BIN" scripts/local/scraper_dashboard.py
