# Backups and updating

## Working with backups

The deployment repository's `backup.sh` saves the PostgreSQL dump, the ClickHouse archive, the Grafana volume, and the settings file with its keys. DataPipe records enter the backup once they have been written to a database. Redis, EMQX, and Loki data are outside the archive. Keep the archive with the Compose, server, and client revisions. Its filename identifies the running version only when the API is reachable.

### Creating a backup

Run the command from `pepeunit_deploy` with the databases running. The user needs Docker access. The archive appears under `backups/`.

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
bash backup.sh backup
```

### Restoring from a backup

Use the Compose files from your deployment and build the local images from the revisions recorded with the backup. Substitute the archive name for `ARCHIVE.tar`.

:::danger
`restore` stops the stack, replaces the settings files, recreates volumes in the active Compose configuration, and restores the databases. Back up the current installation first. Test restores in a separate Docker environment so fixed container names cannot overlap the live installation.
:::

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
bash backup.sh restore backups/ARCHIVE.tar
```

After restoration, check the version and profile, account login, repository access, Unit state, and DataPipe records.

## Update

Create a backup first. Update the server, client, and deployment sources together, then review the configuration templates. Update the local build tag and `CLIENT_VERSION` when changing the version number. The server applies SQL migrations on startup.

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
python3 make_env.py
docker compose build backend frontend
docker compose up -d --force-recreate backend frontend nginx prometheus grafana
docker compose ps
```
