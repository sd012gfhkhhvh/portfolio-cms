# Strapi Data Management Scripts

Professional CLI tool for managing Strapi data exports, imports, and environment syncing.

## Overview

Unified CLI interface for Strapi data management:
- **Export** data from any environment to encrypted archives
- **Import** data from encrypted archives to any environment  
- **Sync** data between environments (dev → staging → production)

## Architecture

- **`strapi-data.sh`** - Main CLI tool with subcommands
- **`strapi-lib.sh`** - Shared library with reusable functions
- Uses `ENV_PATH` and `NODE_ENV` for environment-specific operations

## Quick Start

### Using NPM Scripts (Recommended)

```bash
# Show help
npm run data

# Export from local development
npm run data:export

# Export from production
npm run data:export:prod

# Import to local development
npm run data:import

# Import to production
npm run data:import:prod

# Sync dev to production
npm run data:sync

# Sync staging to production
npm run data:sync:staging
```

### Using Script Directly

```bash
# Show help
./scripts/strapi-data.sh help

# Export from local development
./scripts/strapi-data.sh export

# Import to local development (uses latest export)
./scripts/strapi-data.sh import

# Sync from dev to production
./scripts/strapi-data.sh sync --from .env --to .env.prod
```

## NPM Scripts Reference

| Script | Command | Description |
|--------|---------|-------------|
| `npm run data` | Show help | Display all available commands |
| `npm run data:export` | Export from `.env` | Export data from local dev |
| `npm run data:export:prod` | Export from `.env.prod` | Export data from production |
| `npm run data:import` | Import to `.env` | Import latest export to local dev |
| `npm run data:import:prod` | Import to `.env.prod` | Import latest export to production |
| `npm run data:sync` | Sync `.env` → `.env.prod` | Sync local dev to production |
| `npm run data:sync:staging` | Sync `.env.staging` → `.env.prod` | Sync staging to production |

### Custom Commands

For more control, use the script directly:

```bash
# Export from custom environment
./scripts/strapi-data.sh export --env .env.staging

# Import specific file
./scripts/strapi-data.sh import --file exports/export_20241118.tar.gz.enc

# Sync with auto-confirm (no prompts)
./scripts/strapi-data.sh sync --from .env --to .env.prod --yes
```

## Commands

### Export
Export Strapi data to an encrypted archive file.

```bash
./scripts/strapi-data.sh export [options]

Options:
  -e, --env FILE    Environment file to use (default: .env)
  -h, --help        Show help message

Examples:
  # Export from default environment
  ./scripts/strapi-data.sh export
  
  # Export from production
  ./scripts/strapi-data.sh export --env .env.prod
```

**What it does:**
1. Loads environment variables from specified file
2. Backs up current database (SQLite only)
3. Exports data using `NODE_ENV` and `ENV_PATH`
4. Saves encrypted archive to `exports/` directory

### Import
Import Strapi data from an encrypted archive file.

```bash
./scripts/strapi-data.sh import [options]

Options:
  -e, --env FILE    Environment file to use (default: .env)
  -f, --file FILE   Import file path (default: latest export)
  -y, --yes         Skip confirmation prompt
  -h, --help        Show help message

Examples:
  # Import latest export to local dev
  ./scripts/strapi-data.sh import
  
  # Import specific file to production
  ./scripts/strapi-data.sh import \
    --env .env.prod \
    --file exports/strapi-export_20241118_143022.tar.gz.enc
  
  # Import without confirmation
  ./scripts/strapi-data.sh import --yes
```

**What it does:**
1. Loads environment from specified file
2. Backs up current database before import
3. Imports data using `NODE_ENV` and `ENV_PATH`
4. Replaces all existing data

⚠️ **Warning:** This replaces ALL existing data in the target database!

### Sync
Sync data from one environment to another.

```bash
./scripts/strapi-data.sh sync [options]

Options:
  --from FILE    Source environment file (default: .env)
  --to FILE      Target environment file (required)
  -y, --yes      Skip confirmation prompts
  -h, --help     Show help message

Examples:
  # Sync from local dev to production
  ./scripts/strapi-data.sh sync --from .env --to .env.prod
  
  # Sync from staging to production without prompts
  ./scripts/strapi-data.sh sync \
    --from .env.staging \
    --to .env.prod \
    --yes
```

**What it does:**
1. Checks for recent export or creates new one from source
2. Exports from source environment (if needed)
3. Imports to target environment

⚠️ **Warning:** This replaces ALL data in the target environment!

## Prerequisites

### Required Environment Variables

```bash
DATA_ENCRYPTION_KEY="your-secret-key-here"
```

Required for encrypting/decrypting export files. Must be the same for export and import.

### Optional Environment Variables

```bash
# Database configuration
DATABASE_CLIENT="sqlite"           # or postgres, mysql, etc.
DATABASE_FILENAME=".tmp/data.db"   # SQLite only
STRAPI_PORT="1337"                 # Default port
STRAPI_HEALTHCHECK_RETRIES="30"    # Health check attempts
STRAPI_HEALTHCHECK_DELAY="2"       # Seconds between attempts
```

### System Requirements


### System Requirements

- Node.js and npm (for Strapi)
- Bash 4.0+
- `find` command (for locating files)

## Environment Files

Typical setup:

```
.env              # Local development
.env.staging      # Staging environment
.env.prod         # Production environment
```

**Example `.env.prod`:**
```bash
# App
HOST=0.0.0.0
PORT=1337
APP_KEYS=your-app-keys

# Database
DATABASE_CLIENT=postgres
DATABASE_HOST=your-db-host
DATABASE_PORT=5432
DATABASE_NAME=strapi_prod
DATABASE_USERNAME=strapi_user
DATABASE_PASSWORD=your-password
DATABASE_SSL=true

# Encryption (required)
DATA_ENCRYPTION_KEY=your-encryption-key
```

## Directory Structure

```
project-root/
├── scripts/
│   ├── strapi-data.sh      # Main CLI tool
│   └── strapi-lib.sh       # Shared library
├── exports/                 # Export files (auto-created)
│   └── strapi-export_*.tar.gz.enc
├── backups/                 # Database backups (auto-created)
│   ├── local/              # Local dev backups
│   └── prod/               # Production backups
├── .env                     # Local development
├── .env.staging            # Staging
└── .env.prod               # Production
```

## Usage Examples

### Local Development to Production

```bash
# Single command sync
npm run data:sync

# Or step by step
npm run data:export
npm run data:import:prod
```

### Production to Staging (for testing)

```bash
./scripts/strapi-data.sh export --env .env.prod
./scripts/strapi-data.sh import --env .env.staging
```

### Automated Backups

```bash
# Daily backup at 2 AM (cron)
0 2 * * * cd /path/to/project && npm run data:export:prod
```

## Safety Features

### Automatic Backups
- Database backed up before every import
- Stored in `backups/` with timestamps
- Separate subdirectories for different environments

### Confirmation Prompts
- All destructive operations require confirmation
- Use `--yes` flag to skip (for automation)
- Clear warnings displayed before data replacement

### Server Management
- Graceful shutdown attempts before force-kill
- Proper cleanup on script exit or interruption
- Health checks ensure server readiness

### Error Handling
- Strict error checking (`set -euo pipefail`)
- Validation of required environment variables
- Clear error messages

## Troubleshooting

### "DATA_ENCRYPTION_KEY not set"
Add the encryption key to your environment file:
```bash
echo 'DATA_ENCRYPTION_KEY="your-key-here"' >> .env
```

Generate a secure key:
```bash
openssl rand -base64 32
```

### Import fails with "file not found"
Verify the export file exists:
```bash
ls -la exports/
```

Specify the file explicitly:
```bash
./scripts/strapi-data.sh import --file exports/specific-file.tar.gz.enc
```

### Export/Import errors
Check that `NODE_ENV` and `ENV_PATH` are being set correctly:
```bash
# See the actual command being run
bash -x ./scripts/strapi-data.sh export
```

## Best Practices

1. **Test on staging first** - Never import directly to production
2. **Secure encryption keys** - Never commit `.env` files to version control
3. **Regular backups** - Automate daily exports from production
4. **Monitor file sizes** - Clean up old exports periodically
5. **Version control scripts** - Commit and tag script releases

## Architecture

### Modularity
- Shared library eliminates duplication
- Reusable functions
- Clean separation of concerns

### Simplicity
- Direct command execution with `ENV_PATH` and `NODE_ENV`
- No server management overhead
- Fast and reliable

### Flexibility
- Works with any database (SQLite, PostgreSQL, MySQL)
- Supports multiple environments
- Configurable through environment variables
- Automatic backups before destructive operations
- Confirmation prompts for critical actions
- Comprehensive error handling

### Professional CLI
- Git-style subcommand interface
- Comprehensive help text for each command
- Clear, actionable error messages

## Contributing

When modifying these scripts:

1. **Update library for shared functionality**
   - Add new functions to `strapi-lib.sh`
   - Follow existing naming conventions
   - Document parameters and usage

2. **Update main script for commands**
   - Add subcommands to `strapi-data.sh`
   - Update help text
   - Handle errors gracefully

3. **Test thoroughly**
   - Test export/import cycle
   - Verify backups are created
   - Test error conditions

4. **Update documentation**
   - Keep this README in sync with changes
   - Add examples for new features
   - Document breaking changes

## License

This toolset is part of the Strapi Portfolio CMS project.
