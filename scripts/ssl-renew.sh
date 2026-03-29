#!/usr/bin/env bash
# =============================================================================
# SSL Certificate Renewal Script — Let's Encrypt via Certbot
# =============================================================================
#
# Features:
#   - Automated certificate renewal check and execution
#   - Support for Nginx and Apache web servers
#   - Pre and post renewal hooks (stop/start webserver)
#   - Standalone mode fallback (no webserver needed)
#   - Certificate expiry checking
#   - Detailed logging
#   - Email notification on failure
#   - Dry-run mode for testing
#
# Usage:
#   # Check and renew if needed (default)
#   ./ssl-renew.sh
#
#   # Dry run (test without actually renewing)
#   ./ssl-renew.sh --dry-run
#
#   # Force renewal regardless of expiry
#   ./ssl-renew.sh --force
#
#   # Check certificate status only
#   ./ssl-renew.sh --check
#
#   # First-time certificate issuance
#   ./ssl-renew.sh --issue -d yourdomain.com -d www.yourdomain.com
#
#   # Cron job (twice daily, as recommended by Let's Encrypt)
#   0 */12 * * * /path/to/ssl-renew.sh >> /var/log/ssl-renew.log 2>&1
# =============================================================================

set -euo pipefail

# =============================================================================
# Configuration — Override with environment variables
# =============================================================================

# Web server: nginx | apache | standalone
WEB_SERVER="${WEB_SERVER:-nginx}"

# Certbot settings
CERTBOT_BIN="${CERTBOT_BIN:-certbot}"
CERT_EMAIL="${CERT_EMAIL:-admin@yourdomain.com}"       # CHANGEME
CERT_DOMAINS="${CERT_DOMAINS:-}"                        # Space-separated: "example.com www.example.com"
CERT_WEBROOT="${CERT_WEBROOT:-/var/www/certbot}"        # Webroot for HTTP challenge

# Renewal threshold (days before expiry to trigger renewal)
RENEW_THRESHOLD_DAYS="${RENEW_THRESHOLD_DAYS:-30}"

# Logging
LOG_FILE="${LOG_FILE:-/var/log/ssl-renew.log}"

# Email notification on failure
ENABLE_EMAIL="${ENABLE_EMAIL:-false}"
EMAIL_TO="${EMAIL_TO:-admin@example.com}"

# Deploy hook (run after successful renewal)
DEPLOY_HOOK="${DEPLOY_HOOK:-}"                          # e.g., "docker restart nginx"

# =============================================================================
# Functions
# =============================================================================

readonly TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

log_info()  { echo "[${TIMESTAMP}] [INFO]  $*" | tee -a "$LOG_FILE" 2>/dev/null || echo "[${TIMESTAMP}] [INFO]  $*"; }
log_ok()    { echo "[${TIMESTAMP}] [OK]    $*" | tee -a "$LOG_FILE" 2>/dev/null || echo "[${TIMESTAMP}] [OK]    $*"; }
log_warn()  { echo "[${TIMESTAMP}] [WARN]  $*" | tee -a "$LOG_FILE" 2>/dev/null || echo "[${TIMESTAMP}] [WARN]  $*"; }
log_error() { echo "[${TIMESTAMP}] [ERROR] $*" | tee -a "$LOG_FILE" 2>/dev/null || echo "[${TIMESTAMP}] [ERROR] $*" >&2; }

check_prerequisites() {
    if ! command -v "$CERTBOT_BIN" &>/dev/null; then
        log_error "Certbot not found. Install with:"
        log_error "  sudo apt install certbot python3-certbot-nginx"
        log_error "  # or"
        log_error "  sudo snap install --classic certbot"
        exit 1
    fi

    if [[ "$(id -u)" -ne 0 ]]; then
        log_error "This script must be run as root (for certificate file access)."
        log_error "Run with: sudo ./ssl-renew.sh"
        exit 1
    fi
}

# Get certificate expiry date for a domain
get_cert_expiry() {
    local domain=$1
    local cert_path="/etc/letsencrypt/live/${domain}/cert.pem"

    if [[ ! -f "$cert_path" ]]; then
        echo "not_found"
        return
    fi

    openssl x509 -enddate -noout -in "$cert_path" 2>/dev/null | cut -d= -f2
}

# Get days until certificate expires
get_days_until_expiry() {
    local domain=$1
    local expiry_date
    expiry_date=$(get_cert_expiry "$domain")

    if [[ "$expiry_date" == "not_found" ]]; then
        echo "-1"
        return
    fi

    local expiry_epoch
    expiry_epoch=$(date -d "$expiry_date" +%s 2>/dev/null || echo "0")
    local now_epoch
    now_epoch=$(date +%s)
    local diff=$(( (expiry_epoch - now_epoch) / 86400 ))
    echo "$diff"
}

# Check all certificates and display status
check_certificates() {
    log_info "Checking certificate status..."
    echo ""

    local cert_dirs=(/etc/letsencrypt/live/*)
    if [[ ! -d "${cert_dirs[0]}" ]]; then
        log_warn "No certificates found in /etc/letsencrypt/live/"
        return 1
    fi

    printf "%-35s %-25s %-10s %-8s\n" "DOMAIN" "EXPIRY DATE" "DAYS LEFT" "STATUS"
    printf "%-35s %-25s %-10s %-8s\n" "------" "-----------" "---------" "------"

    for cert_dir in /etc/letsencrypt/live/*/; do
        [[ ! -d "$cert_dir" ]] && continue
        local domain
        domain=$(basename "$cert_dir")
        [[ "$domain" == "README" ]] && continue

        local expiry
        expiry=$(get_cert_expiry "$domain")
        local days
        days=$(get_days_until_expiry "$domain")

        local status="OK"
        if [[ "$days" -lt 0 ]]; then
            status="MISSING"
        elif [[ "$days" -lt 7 ]]; then
            status="CRITICAL"
        elif [[ "$days" -lt "$RENEW_THRESHOLD_DAYS" ]]; then
            status="RENEW"
        fi

        printf "%-35s %-25s %-10s %-8s\n" "$domain" "$expiry" "${days}d" "$status"
    done
    echo ""
}

# Reload web server
reload_webserver() {
    case "$WEB_SERVER" in
        nginx)
            if nginx -t 2>/dev/null; then
                systemctl reload nginx 2>/dev/null || nginx -s reload
                log_ok "Nginx reloaded."
            else
                log_error "Nginx config test failed! Not reloading."
                return 1
            fi
            ;;
        apache)
            if apachectl configtest 2>/dev/null; then
                systemctl reload apache2 2>/dev/null || apachectl graceful
                log_ok "Apache reloaded."
            else
                log_error "Apache config test failed! Not reloading."
                return 1
            fi
            ;;
        standalone)
            log_info "Standalone mode — no web server to reload."
            ;;
        *)
            log_warn "Unknown web server: $WEB_SERVER"
            ;;
    esac
}

# Issue a new certificate
issue_certificate() {
    local domains=("$@")
    if [[ ${#domains[@]} -eq 0 ]]; then
        log_error "No domains specified. Use: --issue -d domain1 -d domain2"
        exit 1
    fi

    local domain_args=""
    for d in "${domains[@]}"; do
        domain_args+=" -d $d"
    done

    log_info "Issuing new certificate for: ${domains[*]}"

    case "$WEB_SERVER" in
        nginx)
            # shellcheck disable=SC2086
            $CERTBOT_BIN certonly \
                --nginx \
                --email "$CERT_EMAIL" \
                --agree-tos \
                --no-eff-email \
                --staple-ocsp \
                $domain_args
            ;;
        apache)
            # shellcheck disable=SC2086
            $CERTBOT_BIN certonly \
                --apache \
                --email "$CERT_EMAIL" \
                --agree-tos \
                --no-eff-email \
                $domain_args
            ;;
        standalone)
            # shellcheck disable=SC2086
            $CERTBOT_BIN certonly \
                --standalone \
                --email "$CERT_EMAIL" \
                --agree-tos \
                --no-eff-email \
                $domain_args
            ;;
    esac

    reload_webserver
    log_ok "Certificate issued successfully!"
}

# Renew certificates
renew_certificates() {
    local dry_run=${1:-false}
    local force=${2:-false}

    log_info "================================================================"
    log_info "SSL Certificate Renewal"
    log_info "Web Server: ${WEB_SERVER}"
    log_info "Threshold:  ${RENEW_THRESHOLD_DAYS} days"
    log_info "Dry Run:    ${dry_run}"
    log_info "Force:      ${force}"
    log_info "================================================================"

    local certbot_args=("renew")

    if [[ "$dry_run" == "true" ]]; then
        certbot_args+=("--dry-run")
    fi

    if [[ "$force" == "true" ]]; then
        certbot_args+=("--force-renewal")
    fi

    # Add web server hooks
    case "$WEB_SERVER" in
        nginx)
            certbot_args+=("--pre-hook" "systemctl stop nginx || true")
            certbot_args+=("--post-hook" "systemctl start nginx || true")
            ;;
        apache)
            certbot_args+=("--pre-hook" "systemctl stop apache2 || true")
            certbot_args+=("--post-hook" "systemctl start apache2 || true")
            ;;
    esac

    # Add deploy hook if configured
    if [[ -n "$DEPLOY_HOOK" ]]; then
        certbot_args+=("--deploy-hook" "$DEPLOY_HOOK")
    fi

    # Run certbot
    log_info "Running: certbot ${certbot_args[*]}"
    if $CERTBOT_BIN "${certbot_args[@]}"; then
        log_ok "Renewal completed successfully."
    else
        local exit_code=$?
        log_error "Certbot renewal failed with exit code $exit_code"

        if [[ "$ENABLE_EMAIL" == "true" ]] && command -v mail &>/dev/null; then
            echo "SSL certificate renewal failed on $(hostname) at ${TIMESTAMP}." | \
                mail -s "[ALERT] SSL Renewal Failed — $(hostname)" "$EMAIL_TO"
        fi

        return $exit_code
    fi
}

# =============================================================================
# Main — Parse arguments
# =============================================================================

check_prerequisites

ACTION="renew"
DRY_RUN="false"
FORCE="false"
ISSUE_DOMAINS=()

while [[ $# -gt 0 ]]; do
    case $1 in
        --dry-run)
            DRY_RUN="true"
            shift
            ;;
        --force)
            FORCE="true"
            shift
            ;;
        --check)
            ACTION="check"
            shift
            ;;
        --issue)
            ACTION="issue"
            shift
            ;;
        -d)
            ISSUE_DOMAINS+=("$2")
            shift 2
            ;;
        --help|-h)
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --check        Check certificate status only"
            echo "  --dry-run      Test renewal without making changes"
            echo "  --force        Force renewal regardless of expiry"
            echo "  --issue -d DOMAIN [-d DOMAIN2]  Issue new certificate"
            echo "  -h, --help     Show this help"
            echo ""
            echo "Environment variables:"
            echo "  WEB_SERVER     nginx | apache | standalone (default: nginx)"
            echo "  CERT_EMAIL     Email for Let's Encrypt notifications"
            echo "  CERT_WEBROOT   Webroot path for HTTP challenge"
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

case "$ACTION" in
    check)
        check_certificates
        ;;
    issue)
        issue_certificate "${ISSUE_DOMAINS[@]}"
        ;;
    renew)
        check_certificates
        renew_certificates "$DRY_RUN" "$FORCE"
        ;;
esac
