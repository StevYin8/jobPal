#!/usr/bin/env bash
set -euo pipefail

APP_DIR="${APP_DIR:-/var/www/jobpal-backend}"
VENV_DIR="${VENV_DIR:-$APP_DIR/venv}"
LOG_DIR="${LOG_DIR:-/var/log/jobpal}"
SUPERVISOR_CONF_DIR="${SUPERVISOR_CONF_DIR:-/etc/supervisor/conf.d}"
RUN_USER="${RUN_USER:-root}"
RUN_GROUP="${RUN_GROUP:-root}"
PYTHON_BIN="${PYTHON_BIN:-$VENV_DIR/bin/python}"

find_existing_jobpal_conf_path() {
  grep -Rsl '^\[program:jobpal\]' /etc/supervisor /etc/supervisord.d /etc 2>/dev/null | head -n 1 || true
}

ACTIVE_JOBPAL_CONF_PATH="$(find_existing_jobpal_conf_path)"
if [ -n "$ACTIVE_JOBPAL_CONF_PATH" ]; then
  SUPERVISOR_CONF_DIR="$(dirname "$ACTIVE_JOBPAL_CONF_PATH")"
fi

WORKER_CONF_EXT="conf"
if [ -n "${ACTIVE_JOBPAL_CONF_PATH:-}" ]; then
  case "$ACTIVE_JOBPAL_CONF_PATH" in
    *.ini) WORKER_CONF_EXT="ini" ;;
    *.conf) WORKER_CONF_EXT="conf" ;;
  esac
fi
WORKER_CONF_PATH="${WORKER_CONF_PATH:-$SUPERVISOR_CONF_DIR/jobpal-worker.$WORKER_CONF_EXT}"

mkdir -p "$LOG_DIR"
mkdir -p "$SUPERVISOR_CONF_DIR"

echo "Using supervisor config dir: $SUPERVISOR_CONF_DIR"
echo "Detected active jobpal config: ${ACTIVE_JOBPAL_CONF_PATH:-<none>}"
echo "Using worker config path: $WORKER_CONF_PATH"

echo "Existing jobpal config candidates:"
grep -Rsl '^\[program:jobpal\]' /etc/supervisor /etc/supervisord.d /etc 2>/dev/null || true

rm -f "$SUPERVISOR_CONF_DIR/jobpal-worker.conf" "$SUPERVISOR_CONF_DIR/jobpal-worker.ini"

cat > "$WORKER_CONF_PATH" <<EOF
[program:jobpal-worker]
directory=$APP_DIR
command=$PYTHON_BIN run_scraper_worker.py
environment=SCRAPER_SCHEDULER_ENABLED="true",SCRAPER_RUN_ON_START="true",SCRAPER_RUN_IN_WEB="false"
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
