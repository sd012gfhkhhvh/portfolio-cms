# NPM Scripts Quick Reference

Convenient npm commands for Strapi data management.

---

## Available Commands

| Command | Description |
|---------|-------------|
| `npm run data` | Show help and available commands |
| `npm run data:export` | Export from local development |
| `npm run data:export:prod` | Export from production |
| `npm run data:import` | Import latest export to local dev |
| `npm run data:import:prod` | Import latest export to production |
| `npm run data:sync` | Sync local dev → production |
| `npm run data:sync:staging` | Sync staging → production |

## Common Workflows

### Backup Local Data
```bash
npm run data:export
```

### Sync to Production
```bash
npm run data:sync
```
Exports from local dev and imports to production (with confirmation).

### Get Production Data Locally
```bash
npm run data:export:prod
npm run data:import
```

## Advanced Usage

For custom environments, specific files, or skip confirmations:

```bash
# Custom environment
./scripts/strapi-data.sh export --env .env.staging

# Specific file
./scripts/strapi-data.sh import --file exports/export_20241118.tar.gz.enc

# Skip prompts (automation)
./scripts/strapi-data.sh sync --from .env --to .env.prod --yes
```

## Prerequisites

Set `DATA_ENCRYPTION_KEY` in your environment files:

```bash
# Generate a secure key
openssl rand -base64 32

# Add to your .env files
DATA_ENCRYPTION_KEY="your-generated-key"
```

## Documentation

See [scripts/README.md](README.md) for complete documentation.

---
