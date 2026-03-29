#!/usr/bin/env bash
# =============================================================================
# PostgreSQL Backup Script — Automated with Rotation & Optional S3 Upload
# =============================================================================
#
# Features:
#   - Full database dump with pg_dump (custom format for fast restore)
#   - Automatic rotation (configurable retention period)
#   - Gzip compression
#   - Optional upload to S3/MinIO/R2
#   - Email notification on failure
#   - Lock file to prevent concurrent runs
#   - Detailed logging
#
# Usage:
#   # Manual run
#   ./backup-postgres.sh
#
#   # Cron job (daily at 2 AM)
#   0 2 * * * /path/to/backup-postgres.sh >> /var/log/pg-backup.log 2>&1
#
#   # With env overrides
#   PGHOST=db.example.com PGDATABASE=myapp ./backup-postgres.sh
#
# Restore:
#   # From custom format dump
#   pg_restore -d mydb -C --clean backup_file.dump
#
#   # From SQL dump (if using plain format)
#   psql -d mydb < backup_file.sql
# =============================================================================

set -euo pipefail

# =============================================================================
# Configuration — Override with environment variables
# =============================================================================

# PostgreSQL connection
PGHOST="${PGHOST:-localhost}"
PGPORT="${PGPORT:-5432}"
PGUSER="${PGUSER:-postgres}"
PGDATABASE="${PGDATABASE:-myapp}"
# PGPASSWORD should be set via .pgpass file or environment variable

# Backup settings
BACKUP_DIR="${BACKUP_DIR:-/var/backups/postgresql}"
BACKUP_FORMAT="${BACKUP_FORMAT:-custom}"          # custom | plain | tar
BACKUP_RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-30}"
BACKUP_COMPRESS="${BACKUP_COMPRESS:-true}"        # Compress plain format dumps

# S3 upload (optional — set ENABLE_S3=true to activate)
ENABLE_S3="${ENABLE_S3:-false}"
S3_BUCKET="${S3_BUCKET:-my-backups}"
S3_PREFIX="${S3_PREFIX:-postgresql}"
S3_ENDPOINT="${S3_ENDPOINT:-}"                    # Leave empty for AWS, set for MinIO/R2
AWS_PROFILE="${AWS_PROFILE:-default}"

# Email notification on failure (optional)
ENABLE_EMAIL="${ENABLE_EMAIL:-false}"
EMAIL_TO="${EMAIL_TO:-admin@example.com}"
EMAIL_FROM="${EMAIL_FROM:-backup@example.com}"

# Lock file to prevent concurrent runs
LOCK_FILE="/tmp/pg-backup-${PGDATABASE}.lock"

# =============================================================================
# Functions
# =============================================================================

readonly TIMESTAMP=$(date +%Y-%m-%d_%H-%M-%S)
readonly LOG_PREFIX="[$(date '+%Y-%m-%d %H:%M:%S')]"

log_info()  { echo "${LOG_PREFIX} [INFO]  $*"; }
log_error() { echo "${LOG_PREFIX} [ERROR] $*" >&2; }
log_ok()    { echo "${LOG_PREFIX} [OK]    $*"; }

cleanup() {
    local exit_code=$?
    rm -f "$LOCK_FILE"
    if [[ $exit_code -ne 0 ]]; then
        log_error "Backup FAILED with exit code $exit_code"
        send_failure_notification "$exit_code"
    fi
    exit $exit_code
}

send_failure_notification() {
    local exit_code=$1
    if [[ "$ENABLE_EMAIL" == "true" ]] && command -v mail &>/dev/null; then
        echo "PostgreSQL backup failed for database '${PGDATABASE}' on $(hostname) at ${TIMESTAMP}. Exit code: ${exit_code}" | \
            mail -s "[ALERT] PostgreSQL Backup Failed — ${PGDATABASE}" \
            -r "$EMAIL_FROM" "$EMAIL_TO"
        log_info "Failure notification sent to $EMAIL_TO"
    fi
}

upload_to_s3() {
    local file=$1
    local filename
    filename=$(basename "$file")

    if [[ "$ENABLE_S3" != "true" ]]; then
        return 0
    fi

    if ! command -v aws &>/dev/null; then
        log_error "AWS CLI not found. Install with: pip install awscli"
        return 1
    fi

    local s3_args=("s3" "cp" "$file" "s3://${S3_BUCKET}/${S3_PREFIX}/${filename}")

    if [[ -n "$S3_ENDPOINT" ]]; then
        s3_args+=("--endpoint-url" "$S3_ENDPOINT")
    fi

    if [[ -n "$AWS_PROFILE" ]]; then
        s3_args+=("--profile" "$AWS_PROFILE")
    fi

    log_info "Uploading to S3: s3://${S3_BUCKET}/${S3_PREFIX}/${filename}"
    aws "${s3_args[@]}"
    log_ok "S3 upload complete."
}

get_extension() {
    case "$BACKUP_FORMAT" in
        custom) echo "dump" ;;
        plain)  echo "sql" ;;
        tar)    echo "tar" ;;
        *)      echo "dump" ;;
    esac
}

# =============================================================================
# Main
# =============================================================================

trap cleanup EXIT

# Prevent concurrent runs
if [[ -f "$LOCK_FILE" ]]; then
    log_error "Backup already running (lock file exists: $LOCK_FILE)"
    log_error "If this is stale, remove it: rm $LOCK_FILE"
    exit 1
fi
echo $$ > "$LOCK_FILE"

# Create backup directory
mkdir -p "$BACKUP_DIR"

# Determine file extension and name
EXT=$(get_extension)
BACKUP_FILE="${BACKUP_DIR}/${PGDATABASE}_${TIMESTAMP}.${EXT}"

log_info "================================================================"
log_info "PostgreSQL Backup Starting"
log_info "================================================================"
log_info "Host:      ${PGHOST}:${PGPORT}"
log_info "Database:  ${PGDATABASE}"
log_info "User:      ${PGUSER}"
log_info "Format:    ${BACKUP_FORMAT}"
log_info "Output:    ${BACKUP_FILE}"
log_info "Retention: ${BACKUP_RETENTION_DAYS} days"
log_info "S3 Upload: ${ENABLE_S3}"
log_info "================================================================"

# Check connectivity
log_info "Testing database connectivity..."
if ! pg_isready -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -q; then
    log_error "Cannot connect to PostgreSQL at ${PGHOST}:${PGPORT}"
    exit 1
fi
log_ok "Database connection successful."

# Perform backup
log_info "Running pg_dump..."
START_TIME=$(date +%s)

pg_dump \
    -h "$PGHOST" \
    -p "$PGPORT" \
    -U "$PGUSER" \
    -d "$PGDATABASE" \
    -F "$BACKUP_FORMAT" \
    --verbose \
    --no-owner \
    --no-privileges \
    -f "$BACKUP_FILE" \
    2>&1 | while IFS= read -r line; do log_info "  pg_dump: $line"; done

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))

# Compress if plain format
if [[ "$BACKUP_FORMAT" == "plain" && "$BACKUP_COMPRESS" == "true" ]]; then
    log_info "Compressing backup..."
    gzip "$BACKUP_FILE"
    BACKUP_FILE="${BACKUP_FILE}.gz"
fi

# Get file size
BACKUP_SIZE=$(du -h "$BACKUP_FILE" | cut -f1)
log_ok "Backup completed in ${DURATION}s — Size: ${BACKUP_SIZE}"

# Upload to S3
if [[ "$ENABLE_S3" == "true" ]]; then
    upload_to_s3 "$BACKUP_FILE"
fi

# Rotate old backups (local)
log_info "Cleaning up backups older than ${BACKUP_RETENTION_DAYS} days..."
DELETED_COUNT=0
while IFS= read -r -d '' old_backup; do
    log_info "  Deleting: $(basename "$old_backup")"
    rm -f "$old_backup"
    ((DELETED_COUNT++))
done < <(find "$BACKUP_DIR" -name "${PGDATABASE}_*" -type f -mtime "+${BACKUP_RETENTION_DAYS}" -print0 2>/dev/null)
log_info "Deleted ${DELETED_COUNT} old backup(s)."

# Summary
echo ""
log_info "================================================================"
log_ok "Backup completed successfully!"
log_info "  File:     ${BACKUP_FILE}"
log_info "  Size:     ${BACKUP_SIZE}"
log_info "  Duration: ${DURATION}s"
log_info "================================================================"
