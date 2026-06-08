#!/usr/bin/env bash
set -euo pipefail

APP_DIR="${APP_DIR:-/Users/stev/Projects/jobPal/JobPal-backend}"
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
exec "$PYTHON_BIN" scripts/local/scraper_dashboard.py
