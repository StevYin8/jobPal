#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_APP_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
APP_DIR="${APP_DIR:-$DEFAULT_APP_DIR}"
DASHBOARD_PORT="${SCRAPER_DASHBOARD_PORT:-8765}"

mkdir -p "$APP_DIR/logs" "$APP_DIR/.local" "$HOME/Library/LaunchAgents"

escaped_app_dir="$(printf '%s' "$APP_DIR" | sed 's/[\/&]/\\&/g')"
sed "s#__JOBPAL_APP_DIR__#$escaped_app_dir#g" \
  "$APP_DIR/deploy/launchd/com.jobpal.scraper-worker.plist.example" > \
  "$HOME/Library/LaunchAgents/com.jobpal.scraper-worker.plist"

launchctl bootout "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.jobpal.scraper-worker.plist" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.jobpal.scraper-worker.plist"
launchctl enable "gui/$(id -u)/com.jobpal.scraper-worker"
launchctl kickstart -k "gui/$(id -u)/com.jobpal.scraper-worker"

echo "Local scraper worker started via launchd."
echo "Starting dashboard on http://127.0.0.1:${DASHBOARD_PORT}/api/admin/scraper/dashboard"
exec "$APP_DIR/scripts/local/run_scraper_dashboard.sh"
