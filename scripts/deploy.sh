#!/bin/bash
set -euo pipefail

# Helper for timestamping early messages before global log redirection starts
log() {
    printf '[%(%Y-%m-%d %H:%M:%S)T] %s\n' -1 "$*"
}

# ==========================================
# 1. LOAD & VALIDATE CONFIG
# ==========================================
CONFIG_FILE="${1:-}"
if [[ -z "$CONFIG_FILE" || ! -f "$CONFIG_FILE" ]]; then
    log "Usage: $0 /path/to/app.conf" >&2
    exit 1
fi

CONFIG_FILE="$(realpath "$CONFIG_FILE")"

set -a
# shellcheck source=/dev/null
source "$CONFIG_FILE"
set +a

for var in PROJECT_DIR SCRIPT_DIR LOG_DIR MONGO_DATA_DIR BACKUP_DATA_DIR; do
    if [[ -z "${!var:-}" ]]; then
        log "Missing required config variable: $var" >&2
        exit 1
    fi
done

BRANCH="${BRANCH:-master}"
COMPOSE_FILE="${COMPOSE_FILE:-docker-compose.prod.yml}"
DOCKER_CACHE_KEEP="${DOCKER_CACHE_KEEP:-2GB}"
APP_NAME="$(basename "$PROJECT_DIR")"
LOG_FILE="$LOG_DIR/deploy.log"
LOCK_FILE="/tmp/deploy-${APP_NAME}.lock"

mkdir -p "$LOG_DIR" "$SCRIPT_DIR" "$MONGO_DATA_DIR" "$BACKUP_DATA_DIR"

# ==========================================
# 2. CRON ENVIRONMENT & OVERLAP LOCK
# ==========================================
export PATH="$PATH:/usr/local/bin:/usr/bin:/bin:/snap/bin"
export NVM_DIR="$HOME/.nvm"
if [[ -s "$NVM_DIR/nvm.sh" ]]; then
    set +u
    # shellcheck source=/dev/null
    \. "$NVM_DIR/nvm.sh"
    set -u
fi

exec 9>"$LOCK_FILE"
flock -n 9 || exit 0

if ! cd "$PROJECT_DIR"; then
    log "ERROR: Project directory not found: $PROJECT_DIR" >> "$LOG_FILE"
    exit 1
fi

# ==========================================
# 3. CHECK FOR UPDATES
# ==========================================
if ! FETCH_OUT="$(git fetch origin "$BRANCH" 2>&1)"; then
    log "ERROR: git fetch failed for $APP_NAME." >> "$LOG_FILE"
    if [[ -n "$FETCH_OUT" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            log "$line" >> "$LOG_FILE"
        done <<< "$FETCH_OUT"
    fi
    exit 1
fi

LOCAL_COMMIT="$(git rev-parse HEAD)"
REMOTE_COMMIT="$(git rev-parse "origin/$BRANCH")"

if [[ "$LOCAL_COMMIT" == "$REMOTE_COMMIT" ]]; then
    exit 0
fi

# From here on, automatically timestamp every line of stdout and stderr
exec > >(
    while IFS= read -r line || [[ -n "$line" ]]; do
        printf '[%(%Y-%m-%d %H:%M:%S)T] %s\n' -1 "$line"
    done >> "$LOG_FILE"
) 2>&1

echo "========================================"
echo "New update detected! Pulling $REMOTE_COMMIT..."

if ! git pull --ff-only origin "$BRANCH"; then
    echo "ERROR: git pull --ff-only failed. Manual intervention needed."
    exit 1
fi

# ==========================================
# 4. PRE-DEPLOYMENT SAFETY TESTS & DEPLOY
# ==========================================
echo "Starting pre-deployment checks..."

if echo "Running npm ci..." && npm ci \
    && echo "Building @time-tracker/shared..." && npm run build --workspace=@time-tracker/shared \
    && echo "Running frontend tests..." && npm run test --workspace=frontend; then
    echo "Tests PASSED."

    if echo "Building updated Docker images..." \
        && docker compose --env-file "$CONFIG_FILE" -f "$COMPOSE_FILE" build \
        && echo "Starting updated containers..." \
        && docker compose --env-file "$CONFIG_FILE" -f "$COMPOSE_FILE" up -d --remove-orphans; then
        echo "Pruning old Docker images and build cache..."
        docker image prune -f
        docker builder prune -f --keep-storage="$DOCKER_CACHE_KEEP"

        # Update the runner script only after a clean deploy
        if [[ -f "$PROJECT_DIR/scripts/deploy.sh" ]]; then
            echo "Updating runner script at $SCRIPT_DIR/deploy.sh..."
            install -m 755 "$PROJECT_DIR/scripts/deploy.sh" "$SCRIPT_DIR/deploy.sh"
        fi

        echo "Deployment successful."
    else
        echo "ERROR: Docker build or container startup failed."
        exit 1
    fi
else
    echo "Tests or build FAILED. Deployment aborted; running containers were NOT modified."
    exit 1
fi

echo "========================================"
