# Backups and updating

## Working with backups

The deployment repository's `backup.sh` saves a PostgreSQL dump, a ClickHouse archive, Git cache and Grafana volumes, and the settings file with its keys. Redis, EMQX, and Loki data are outside the archive. Keep the archive with the Compose, server, and client revisions. Its filename identifies the running version only when the API is reachable.

### Creating a backup

Run the command from `pepeunit_deploy` with the databases running. The user needs Docker access. The archive appears under `backups/`.

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
bash backup.sh backup
```

### Restoring from a backup

Build the local images for the same version as the backup and prepare its Compose files. Substitute the archive name for `ARCHIVE.tar`. For an installation without an extra Compose file, use its own `COMPOSE_FILE` setting.

:::danger
`restore` stops the stack, replaces the settings files, removes the selected Compose project's volumes, and restores the databases. Back up the current installation first. Test restores in a separate Docker environment so fixed container names cannot overlap the live installation.
:::

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
bash backup.sh restore backups/ARCHIVE.tar
```

After restoration, check the version and profile, account login, repository access, Unit state, and DataPipe records.

## Update

For updates within 1.6, create a backup first. Select compatible source revisions and review Compose and configuration changes. Update the local build tag and `CLIENT_VERSION` when changing the version number. The server applies SQL migrations on startup.

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
python3 make_env.py
docker compose build backend frontend
docker compose up -d --force-recreate backend-cache-init backend frontend nginx prometheus grafana
docker compose ps
```

## Moving from 1.5 to 1.6

Start a [separate 1.6 instance](/deployment/docker/deploy) and keep the 1.5 backup for recovery of the previous version. The 1.6 server SQL migrations include schema initialization and changes for the Rust server branch. Rehearse any database transfer from 1.5 on a copy before switching the instance. Full `restore` expects a compatible schema.

Prepare Unit repositories using the [migration guide](/developer/migration-1-6), then check device startup, links, history, and charts on the new instance. Use [CSV](/user/datapipe/import) to transfer individual IO histories with a compatible policy.
