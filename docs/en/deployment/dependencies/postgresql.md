# PostgreSQL

The `postgres` container stores its data in the `postgres_data` volume. [PostgreSQL environment](/deployment/env-variables/postgresql).

It stores accounts, repositories, Units, IOs, links, permissions, DataPipe configurations, `LastValue` samples, dashboards, notifications, and instance settings. Repository and device secrets are [encrypted at rest](/development-pepeunit/mechanics/cipher).

The image creates the database from its container settings, and Backend 1.6 applies SQL migrations on startup. The checked Compose configuration uses PostgreSQL 18 with the volume mounted at `/var/lib/postgresql`. Major PostgreSQL upgrades require a compatible migration tool. [Backups and updating](/deployment/docker/backup-update).
