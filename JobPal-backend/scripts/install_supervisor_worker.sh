#!/usr/bin/env bash
set -euo pipefail

APP_DIR="${APP_DIR:-/var/www/jobpal-backend}"
VENV_DIR="${VENV_DIR:-$APP_DIR/venv}"
LOG_DIR="${LOG_DIR:-/var/log/jobpal}"
SUPERVISOR_CONF_DIR="${SUPERVISOR_CONF_DIR:-/etc/supervisor/conf.d}"
RUN_USER="${RUN_USER:-root}"
RUN_GROUP="${RUN_GROUP:-root}"
PYTHON_BIN="${PYTHON_BIN:-$VENV_DIR/bin/python}"

find_existing_jobpal_conf_dir() {
  local match
  match="$(grep -Rsl '^\[program:jobpal\]' /etc/supervisor /etc/supervisord.d /etc 2>/dev/null | head -n 1 || true)"
  if [ -n "$match" ]; then
    dirname "$match"
    return 0
  fi
  return 1
}

ACTIVE_SUPERVISOR_CONF_DIR="$(find_existing_jobpal_conf_dir || true)"
if [ -n "$ACTIVE_SUPERVISOR_CONF_DIR" ]; then
  SUPERVISOR_CONF_DIR="$ACTIVE_SUPERVISOR_CONF_DIR"
fi
WORKER_CONF_PATH="${WORKER_CONF_PATH:-$SUPERVISOR_CONF_DIR/jobpal-worker.conf}"

mkdir -p "$LOG_DIR"
mkdir -p "$SUPERVISOR_CONF_DIR"

echo "Using supervisor config dir: $SUPERVISOR_CONF_DIR"

echo "Existing jobpal config candidates:"
grep -Rsl '^\[program:jobpal\]' /etc/supervisor /etc/supervisord.d /etc 2>/dev/null || true

cat > "$WORKER_CONF_PATH" <<EOF
[program:jobpal-worker]
directory=$APP_DIR
command=$PYTHON_BIN run_scraper_worker.py
autostart=true
autorestart=true
startsecs=5
startretries=3
stopasgroup=true
killasgroup=true
stdout_logfile=$LOG_DIR/jobpal-worker-supervisor.log
stdout_logfile_maxbytes=20MB
stdout_logfile_backups=10
stderr_logfile=$LOG_DIR/jobpal-worker-supervisor.err.log
stderr_logfile_maxbytes=20MB
stderr_logfile_backups=10
user=$RUN_USER
EOF

if command -v supervisorctl >/dev/null 2>&1; then
  supervisorctl reread || true
  supervisorctl update || true

  WORKER_STATUS="$(supervisorctl status jobpal-worker 2>&1 || true)"
  echo "$WORKER_STATUS"
  if echo "$WORKER_STATUS" | grep -q "no such process"; then
    echo "jobpal-worker is not yet registered in supervisor; a daemon reload may still be required" >&2
  fi
else
  echo "supervisorctl not found" >&2
  exit 1
fi

echo "Installed/updated supervisor config: $WORKER_CONF_PATH"
