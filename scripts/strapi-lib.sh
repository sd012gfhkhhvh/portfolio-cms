#!/usr/bin/env bash
# Shared library for Strapi data management scripts
# Source this file in other scripts: source "$(dirname "$0")/strapi-lib.sh"

set -euo pipefail

# ============================================================================
# CONSTANTS
# ============================================================================

readonly STRAPI_PORT="${STRAPI_PORT:-1337}"
readonly STRAPI_HEALTHCHECK_RETRIES="${STRAPI_HEALTHCHECK_RETRIES:-30}"
readonly STRAPI_HEALTHCHECK_DELAY="${STRAPI_HEALTHCHECK_DELAY:-2}"
readonly STRAPI_HEALTH_URL="http://localhost:${STRAPI_PORT}/_health"

# ============================================================================
# GLOBAL STATE
# ============================================================================

STRAPI_PID=""
STRAPI_STARTED=0

# ============================================================================
# UTILITY FUNCTIONS
# ============================================================================

# Print error message to stderr and exit
# Usage: die "Error message"
die() {
    echo "Error: $*" >&2
    exit 1
}

# Print info message
# Usage: info "Message"
info() {
    echo "ℹ $*"
}

# Print success message
# Usage: success "Message"
success() {
    echo "✓ $*"
}

# Print warning message
# Usage: warn "Message"
warn() {
    echo "⚠ $*" >&2
}

# Get timestamp in standard format
# Usage: timestamp=$(get_timestamp)
get_timestamp() {
    date +%Y%m%d_%H%M%S
}

# ============================================================================
# ENVIRONMENT MANAGEMENT
# ============================================================================

# Load environment variables from specified file
# Usage: load_env_file "/path/to/.env"
load_env_file() {
    local env_file="$1"
    
    if [ ! -f "$env_file" ]; then
        die "Environment file not found: $env_file"
    fi
    
    set -a
    # shellcheck source=/dev/null
    source "$env_file"
    set +a
    
    success "Environment loaded from $env_file"
}

# Validate required environment variables
# Usage: validate_required_vars "VAR1" "VAR2" "VAR3"
validate_required_vars() {
    local missing_vars=()
    
    for var in "$@"; do
        if [ -z "${!var:-}" ]; then
            missing_vars+=("$var")
        fi
    done
    
    if [ ${#missing_vars[@]} -gt 0 ]; then
        die "Missing required environment variables: ${missing_vars[*]}"
    fi
    
    success "Environment variables validated"
}

# ============================================================================
# STRAPI SERVER MANAGEMENT
# ============================================================================

# Stop all Strapi processes on the configured port
# Usage: stop_strapi_on_port
stop_strapi_on_port() {
    info "Checking for processes on port $STRAPI_PORT..."
    
    local pids
    pids=$(lsof -ti:$STRAPI_PORT 2>/dev/null || true)
    
    if [ -z "$pids" ]; then
        success "No processes found on port $STRAPI_PORT"
        return 0
    fi
    
    info "Found processes on port $STRAPI_PORT: $pids"
    info "Stopping processes..."
    
    # Graceful shutdown
    for pid in $pids; do
        kill "$pid" 2>/dev/null || true
    done
    
    sleep 2
    
    # Force kill if still running
    pids=$(lsof -ti:$STRAPI_PORT 2>/dev/null || true)
    if [ -n "$pids" ]; then
        warn "Force stopping remaining processes..."
        for pid in $pids; do
            kill -9 "$pid" 2>/dev/null || true
        done
    fi
    
    success "Processes stopped"
}

# Check if Strapi server is responding
# Usage: if is_strapi_responding; then ... fi
is_strapi_responding() {
    curl -fsS "$STRAPI_HEALTH_URL" >/dev/null 2>&1
}

# Wait for Strapi server to become ready
# Usage: wait_for_strapi
wait_for_strapi() {
    info "Waiting for Strapi server at $STRAPI_HEALTH_URL..."
    
    for ((i=1; i<=STRAPI_HEALTHCHECK_RETRIES; i++)); do
        if is_strapi_responding; then
            success "Strapi server is ready"
            return 0
        fi
        echo "  Attempt $i/$STRAPI_HEALTHCHECK_RETRIES..."
        sleep "$STRAPI_HEALTHCHECK_DELAY"
    done
    
    die "Strapi server failed to become ready"
}

# Start Strapi server in background
# Usage: start_strapi "/path/to/.env.production" "production"
# Starts with: NODE_ENV=production ENV_PATH=.env.production npm run dev
start_strapi() {
    local env_path="${1:-}"
    local node_env="${2:-development}"
    
    info "Starting Strapi server..."
    info "NODE_ENV: $node_env"
    info "ENV_PATH: ${env_path:-not set}"
    
    # Build the command with environment variables
    # Format: NODE_ENV=production ENV_PATH=.env.production npm run dev
    local cmd="NODE_ENV=$node_env"
    
    # Add ENV_PATH if env file is provided
    if [ -n "$env_path" ]; then
        cmd="$cmd ENV_PATH=$env_path"
    fi
    
    # Append the npm command
    cmd="$cmd npm run dev"
    
    # Start Strapi in background
    bash -c "$cmd" >/dev/null 2>&1 &
    STRAPI_PID=$!
    STRAPI_STARTED=1
    
    success "Strapi server started (PID: $STRAPI_PID)"
    info "Command: $cmd"
}

# Stop managed Strapi server
# Usage: stop_strapi
stop_strapi() {
    if [ $STRAPI_STARTED -eq 1 ] && [ -n "$STRAPI_PID" ]; then
        info "Stopping Strapi server (PID: $STRAPI_PID)..."
        kill "$STRAPI_PID" 2>/dev/null || true
        wait "$STRAPI_PID" 2>/dev/null || true
        STRAPI_STARTED=0
        STRAPI_PID=""
        success "Strapi server stopped"
    fi
}

# Check if Strapi is already running, start if not
# Usage: ensure_strapi_running "/path/to/.env" "development"
ensure_strapi_running() {
    local env_path="${1:-}"
    local node_env="${2:-development}"
    
    if is_strapi_responding; then
        info "Strapi server already running"
    else
        start_strapi "$env_path" "$node_env"
    fi
    wait_for_strapi
}

# Setup cleanup trap to stop Strapi on exit
# Usage: setup_cleanup_trap
setup_cleanup_trap() {
    trap 'stop_strapi; exit' EXIT INT TERM
}

# ============================================================================
# DATABASE OPERATIONS
# ============================================================================

# Backup database file (for SQLite)
# Usage: backup_database_file "/path/to/db.db" "/path/to/backup/dir" "prefix"
backup_database_file() {
    local db_file="$1"
    local backup_dir="$2"
    local prefix="${3:-backup}"
    local timestamp
    timestamp=$(get_timestamp)
    
    if [ ! -f "$db_file" ]; then
        warn "Database file not found: $db_file (skipping backup)"
        return 0
    fi
    
    mkdir -p "$backup_dir"
    local backup_file="${backup_dir}/${prefix}_${timestamp}.db"
    cp "$db_file" "$backup_file"
    
    success "Database backed up to $backup_file"
}

# ============================================================================
# EXPORT/IMPORT OPERATIONS
# ============================================================================

# Export Strapi data to encrypted file
# Usage: export_strapi_data "/path/to/exports" "encryption_key" "/path/to/.env" "production"
export_strapi_data() {
    local export_dir="$1"
    local encryption_key="$2"
    local env_path="${3:-}"
    local node_env="${4:-development}"
    local timestamp
    timestamp=$(get_timestamp)
    local export_file="${export_dir}/strapi-export_${timestamp}"
    
    mkdir -p "$export_dir"
    
    info "Exporting Strapi data..."
    
    # Build command with environment variables
    local cmd="NODE_ENV=$node_env"
    if [ -n "$env_path" ]; then
        cmd="$cmd ENV_PATH=$env_path"
    fi
    cmd="$cmd npx strapi export --file '$export_file' --key '$encryption_key'"
    
    if ! bash -c "$cmd"; then
        die "Data export failed"
    fi
    
    # Find the actual exported file (Strapi adds extension)
    local exported_file
    exported_file=$(find "$export_dir" -name "strapi-export_${timestamp}*" -type f | head -n1)
    
    if [ -n "$exported_file" ]; then
        success "Data exported to $exported_file"
        echo "$exported_file"
    else
        die "Export completed but file not found at expected location"
    fi
}

# Import Strapi data from encrypted file
# Usage: import_strapi_data "/path/to/export.tar.gz.enc" "encryption_key" "/path/to/.env" "production"
import_strapi_data() {
    local import_file="$1"
    local encryption_key="$2"
    local env_path="${3:-}"
    local node_env="${4:-development}"
    
    if [ ! -f "$import_file" ]; then
        die "Import file not found: $import_file"
    fi
    
    info "Importing data from $import_file..."
    
    # Build command with environment variables
    local cmd="NODE_ENV=$node_env"
    if [ -n "$env_path" ]; then
        cmd="$cmd ENV_PATH=$env_path"
    fi
    cmd="$cmd npm run strapi import -- -f '$import_file' --key '$encryption_key'"
    
    if ! bash -c "$cmd"; then
        die "Data import failed"
    fi
    
    success "Data imported successfully"
}

# Find the latest export file in directory
# Usage: latest_file=$(find_latest_export "/path/to/exports")
find_latest_export() {
    local export_dir="$1"
    
    if [ ! -d "$export_dir" ]; then
        die "Export directory not found: $export_dir"
    fi
    
    local latest_file
    latest_file=$(find "$export_dir" -name "strapi-export_*.tar.gz.enc" -type f -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -n1 | cut -d' ' -f2-)
    
    if [ -z "$latest_file" ]; then
        die "No export files found in $export_dir"
    fi
    
    echo "$latest_file"
}

# ============================================================================
# USER INTERACTION
# ============================================================================

# Prompt user for confirmation
# Usage: if confirm "Are you sure?"; then ... fi
confirm() {
    local prompt="$1"
    local reply
    
    read -p "$prompt (yes/no): " -r reply
    echo
    
    [[ $reply =~ ^[Yy][Ee][Ss]$ ]]
}

# ============================================================================
# LIBRARY INITIALIZATION
# ============================================================================

# Only run if not being sourced
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    die "This is a library file and should be sourced, not executed directly"
fi
