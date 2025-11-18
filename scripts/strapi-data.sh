#!/usr/bin/env bash
# Strapi Data Management Tool
# Usage: strapi-data.sh <command> [options]
# Commands: export, import, sync

set -euo pipefail

# ============================================================================
# SETUP
# ============================================================================

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Source shared library
# shellcheck source=strapi-lib.sh
source "${SCRIPT_DIR}/strapi-lib.sh"

# ============================================================================
# CONFIGURATION
# ============================================================================

readonly DEFAULT_ENV_FILE="${PROJECT_ROOT}/.env"
readonly EXPORTS_DIR="${PROJECT_ROOT}/exports"
readonly BACKUPS_DIR="${PROJECT_ROOT}/backups"
readonly DATABASE_PATH="${DATABASE_PATH:-.tmp/data.db}"

# ============================================================================
# HELP TEXT
# ============================================================================

show_help() {
    cat << EOF
Strapi Data Management Tool

USAGE:
    $(basename "$0") <command> [options]

COMMANDS:
    export          Export data from current environment to encrypted file
    import          Import data from encrypted file to current environment
    sync            Sync data from one environment to another
    help            Show this help message

EXPORT OPTIONS:
    -e, --env FILE      Environment file to use (default: .env)
    -h, --help          Show help for export command

IMPORT OPTIONS:
    -e, --env FILE      Environment file to use (default: .env)
    -f, --file FILE     Import file path (default: latest export)
    -y, --yes           Skip confirmation prompt
    -h, --help          Show help for import command

SYNC OPTIONS:
    --from FILE         Source environment file (default: .env)
    --to FILE           Target environment file (required for sync)
    -y, --yes           Skip confirmation prompt
    -h, --help          Show help for sync command

EXAMPLES:
    # Export from local dev environment
    $(basename "$0") export

    # Export from production environment
    $(basename "$0") export --env .env.prod

    # Import to local dev environment (uses latest export)
    $(basename "$0") import

    # Import specific file to production
    $(basename "$0") import --env .env.prod --file exports/export_20241118.tar.gz.enc

    # Sync from local dev to production
    $(basename "$0") sync --from .env --to .env.prod

ENVIRONMENT VARIABLES:
    DATA_ENCRYPTION_KEY     Required for export/import encryption
    DATABASE_CLIENT         Database type (sqlite, postgres, etc.)
    STRAPI_PORT            Strapi server port (default: 1337)

EOF
}

show_export_help() {
    cat << EOF
Export Strapi data to encrypted file

USAGE:
    $(basename "$0") export [options]

OPTIONS:
    -e, --env FILE      Environment file to use (default: .env)
    -h, --help          Show this help message

DESCRIPTION:
    Exports all Strapi content types, media, and configuration to an
    encrypted archive file. The export file will be saved in the exports/
    directory with a timestamp.

    The script will:
    1. Load environment from specified file
    2. Backup current database (if SQLite)
    3. Export data to encrypted file using NODE_ENV and ENV_PATH

EXAMPLE:
    # Export from default environment
    $(basename "$0") export

    # Export from production environment
    $(basename "$0") export --env .env.prod

EOF
}

show_import_help() {
    cat << EOF
Import Strapi data from encrypted file

USAGE:
    $(basename "$0") import [options]

OPTIONS:
    -e, --env FILE      Environment file to use (default: .env)
    -f, --file FILE     Import file path (default: latest export)
    -y, --yes           Skip confirmation prompt
    -h, --help          Show this help message

DESCRIPTION:
    Imports Strapi data from an encrypted export file. This will replace
    all existing data in the target database.

    The script will:
    1. Load environment from specified file
    2. Backup current database (if SQLite)
    3. Import data using NODE_ENV and ENV_PATH

WARNING:
    This operation will replace all existing data in the target database.
    A backup will be created automatically, but make sure you have external
    backups for production databases.

EXAMPLE:
    # Import latest export to local dev
    $(basename "$0") import

    # Import specific file to production (with confirmation)
    $(basename "$0") import --env .env.prod --file exports/export_20241118.tar.gz.enc

    # Import without confirmation prompt
    $(basename "$0") import --file exports/export_20241118.tar.gz.enc --yes

EOF
}

show_sync_help() {
    cat << EOF
Sync data from one environment to another

USAGE:
    $(basename "$0") sync [options]

OPTIONS:
    --from FILE         Source environment file (default: .env)
    --to FILE           Target environment file (required)
    -y, --yes           Skip confirmation prompt
    -h, --help          Show this help message

DESCRIPTION:
    Exports data from source environment and imports to target environment.
    This is a convenience command that combines export and import operations.

    The script will:
    1. Export from source environment (or use recent export)
    2. Import to target environment

    Both environments must have DATA_ENCRYPTION_KEY set, and they must match.

WARNING:
    This will replace all data in the target environment. Use with caution,
    especially when syncing to production.

EXAMPLE:
    # Sync from local dev to production
    $(basename "$0") sync --from .env --to .env.prod

    # Sync from staging to production without confirmation
    $(basename "$0") sync --from .env.staging --to .env.prod --yes

EOF
}

# ============================================================================
# COMMAND: EXPORT
# ============================================================================

cmd_export() {
    local env_file="$DEFAULT_ENV_FILE"
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            -e|--env)
                env_file="$2"
                shift 2
                ;;
            -h|--help)
                show_export_help
                exit 0
                ;;
            *)
                die "Unknown option: $1\nRun '$(basename "$0") export --help' for usage."
                ;;
        esac
    done
    
    echo "=== Strapi Data Export ==="
    echo
    
    # Load and validate environment
    cd "$PROJECT_ROOT"
    load_env_file "$env_file"
    validate_required_vars "DATA_ENCRYPTION_KEY"
    
    # Determine NODE_ENV based on env file
    local node_env="development"
    if [[ "$env_file" == *"prod"* ]]; then
        node_env="production"
    elif [[ "$env_file" == *"staging"* ]]; then
        node_env="staging"
    fi
    
    info "Using environment: $env_file"
    info "NODE_ENV: $node_env"
    echo
    
    # Backup database if SQLite
    if [ "${DATABASE_CLIENT:-sqlite}" = "sqlite" ]; then
        local db_file="${PROJECT_ROOT}/${DATABASE_PATH}"
        backup_database_file "$db_file" "${BACKUPS_DIR}/local" "local-backup"
    fi
    
    # Export data
    local export_file
    export_file=$(export_strapi_data "$EXPORTS_DIR" "$DATA_ENCRYPTION_KEY" "$env_file" "$node_env")
    
    echo
    success "Export completed successfully"
    info "Export file: $export_file"
}

# ============================================================================
# COMMAND: IMPORT
# ============================================================================

cmd_import() {
    local env_file="$DEFAULT_ENV_FILE"
    local import_file=""
    local skip_confirm=0
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            -e|--env)
                env_file="$2"
                shift 2
                ;;
            -f|--file)
                import_file="$2"
                shift 2
                ;;
            -y|--yes)
                skip_confirm=1
                shift
                ;;
            -h|--help)
                show_import_help
                exit 0
                ;;
            *)
                die "Unknown option: $1\nRun '$(basename "$0") import --help' for usage."
                ;;
        esac
    done
    
    echo "=== Strapi Data Import ==="
    echo
    
    # Load and validate environment
    cd "$PROJECT_ROOT"
    load_env_file "$env_file"
    validate_required_vars "DATA_ENCRYPTION_KEY"
    
    # Determine NODE_ENV based on env file
    local node_env="development"
    if [[ "$env_file" == *"prod"* ]]; then
        node_env="production"
    elif [[ "$env_file" == *"staging"* ]]; then
        node_env="staging"
    fi
    
    # Find import file if not specified
    if [ -z "$import_file" ]; then
        import_file=$(find_latest_export "$EXPORTS_DIR")
        success "Found latest export: $import_file"
    fi
    
    # Show warning and get confirmation
    echo
    warn "WARNING: This will REPLACE all data in the target database"
    info "Using environment: $env_file"
    info "NODE_ENV: $node_env"
    info "Import file: $import_file"
    echo
    
    if [ $skip_confirm -eq 0 ]; then
        if ! confirm "Do you want to continue?"; then
            info "Import cancelled"
            exit 0
        fi
    fi
    
    # Backup current database if exists
    if [ "${DATABASE_CLIENT:-sqlite}" = "sqlite" ]; then
        local db_file="${DATABASE_FILENAME:-${PROJECT_ROOT}/${DATABASE_PATH}}"
        local backup_subdir="prod"
        if [[ "$env_file" == *".env"* ]] && [[ ! "$env_file" == *"prod"* ]]; then
            backup_subdir="local"
        fi
        backup_database_file "$db_file" "${BACKUPS_DIR}/${backup_subdir}" "${backup_subdir}-backup"
    fi
    
    # Import data
    echo
    import_strapi_data "$import_file" "$DATA_ENCRYPTION_KEY" "$env_file" "$node_env"
    
    echo
    success "Import completed successfully"
}

# ============================================================================
# COMMAND: SYNC
# ============================================================================

cmd_sync() {
    local source_env="$DEFAULT_ENV_FILE"
    local target_env=""
    local skip_confirm=0
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --from)
                source_env="$2"
                shift 2
                ;;
            --to)
                target_env="$2"
                shift 2
                ;;
            -y|--yes)
                skip_confirm=1
                shift
                ;;
            -h|--help)
                show_sync_help
                exit 0
                ;;
            *)
                die "Unknown option: $1\nRun '$(basename "$0") sync --help' for usage."
                ;;
        esac
    done
    
    if [ -z "$target_env" ]; then
        die "Target environment (--to) is required for sync\nRun '$(basename "$0") sync --help' for usage."
    fi
    
    echo "=== Strapi Data Sync ==="
    echo
    
    # Verify both environment files exist
    if [ ! -f "$source_env" ]; then
        die "Source environment file not found: $source_env"
    fi
    if [ ! -f "$target_env" ]; then
        die "Target environment file not found: $target_env"
    fi
    
    info "Source: $source_env"
    info "Target: $target_env"
    echo
    
    warn "WARNING: This will sync data FROM source TO target"
    warn "All data in target environment will be REPLACED"
    echo
    
    if [ $skip_confirm -eq 0 ]; then
        if ! confirm "Do you want to continue?"; then
            info "Sync cancelled"
            exit 0
        fi
    fi
    
    # Check if we have a recent export (within last hour)
    local export_file=""
    if [ -d "$EXPORTS_DIR" ]; then
        export_file=$(find "$EXPORTS_DIR" -name "strapi-export_*.tar.gz.enc" -type f -mmin -60 2>/dev/null | sort -r | head -n1 || true)
    fi
    
    if [ -n "$export_file" ]; then
        info "Found recent export: $export_file"
        if confirm "Use this export instead of creating a new one?"; then
            success "Using existing export"
        else
            export_file=""
        fi
    fi
    
    # Export from source if needed
    if [ -z "$export_file" ]; then
        echo
        info "Step 1: Exporting from source environment..."
        echo "---"
        cmd_export --env "$source_env"
        export_file=$(find_latest_export "$EXPORTS_DIR")
        echo
    fi
    
    # Import to target
    echo
    info "Step 2: Importing to target environment..."
    echo "---"
    
    local import_args=(--env "$target_env" --file "$export_file")
    if [ $skip_confirm -eq 1 ]; then
        import_args+=(--yes)
    fi
    
    cmd_import "${import_args[@]}"
    
    echo
    success "Sync completed successfully"
    info "Data from $source_env has been synced to $target_env"
}

# ============================================================================
# MAIN
# ============================================================================

main() {
    if [ $# -eq 0 ]; then
        show_help
        exit 0
    fi
    
    local command="$1"
    shift
    
    case "$command" in
        export)
            cmd_export "$@"
            ;;
        import)
            cmd_import "$@"
            ;;
        sync)
            cmd_sync "$@"
            ;;
        help|--help|-h)
            show_help
            exit 0
            ;;
        *)
            echo "Error: Unknown command: $command" >&2
            echo >&2
            show_help
            exit 1
            ;;
    esac
}

main "$@"
