# PostgreSQL

The `postgres` container stores its data in the `postgres_data` volume. [PostgreSQL environment](/deployment/env-variables/postgresql).

It stores accounts, repositories, Units, IOs, links, peer records, profile preferences, DataPipe configurations, `LastValue` samples, dashboards, notifications, and instance settings. Repository and device secrets are [encrypted at rest](/development-pepeunit/mechanics/cipher).

For [billing](/development-pepeunit/mechanics/billing), PostgreSQL stores rate settings, calibration results, wallet bindings and their history, deposits and hourly charges. The server derives the main balance from deposits and debits and stores the bonus balance in the user record.

## Initialization and upgrades

The image creates the database from its container settings, and Backend 1.8.0 applies SQL migrations on startup. Compose pins PostgreSQL 18.7 and mounts its volume at `/var/lib/postgresql`.

Major PostgreSQL upgrades require a compatible migration tool. [Backups and updating](/deployment/docker/backup-update).

## Checking connectivity

Check server readiness and access to the intended database from its container.

```bash
docker compose exec -T postgres sh -c 'pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose exec -T postgres sh -c 'psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT current_database(), current_user;"'
```

:::warning
If the database is ready but the Backend reports a migration failure, check the first SQL error in the server log and the user's permission to change the schema. Preserve the volume and backup.
:::
