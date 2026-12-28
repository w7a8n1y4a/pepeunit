# Backups and updating

## Working with backups

`backup.sh` saves a logical PostgreSQL dump made with `pg_dump`, a ClickHouse archive, `.env`, the settings files (`.env.local` or `.env.global`), and the instance's private key `identity.pem`. Restrict access to the archive.

DataPipe records enter the backup once they have been written to a database. Redis, EMQX, Loki, and Alloy data are outside the default archive. Keep the archive with the Compose, server, and client revisions. The filename uses the running version from the API when reachable and the server image tag from Compose otherwise.

### Creating a backup

Run the command from `pepeunit_deploy` with the databases running. The user needs Docker access. The archive appears under `backups/`.

```bash
bash backup.sh backup
```

### Restoring from a backup

Use the Compose files and image versions recorded with the backup. Substitute the archive name for `ARCHIVE.tar`.

:::danger
`restore` replaces and validates the settings files and instance key, stops the stack, recreates volumes in the active Compose configuration, and restores the databases. Back up the current installation first. Test restores in a separate Docker environment so fixed container names cannot overlap the live installation.
:::

The script extracts `identity.pem` from legacy `federation_data` volume archives. For backups made before keys were included, place the original `identity.pem` next to `backup.sh` before restoring. If the key is missing from a newer archive, the restore stops before taking services offline.

```bash
bash backup.sh restore backups/ARCHIVE.tar
```

After restoration, check the version and profile, account login, repository access, Unit state, and DataPipe records.

## Update

Create a backup first. Update the deployment files, then review the image tags and configuration templates. The server applies SQL migrations on startup.

When migrating from the `federation_data` volume, keep the old `.env` and the volume. The first run of `bash make_env.sh` copies the key from that volume to `./identity.pem` if the file is missing.

If the previous `api_proxy` configuration has no dynamic address range (`ip_range`), pull the images and recreate only the proxy network before running `docker compose up`. This keeps the existing Prometheus volume attached. [Proxy network configuration](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy/-/blob/master/docker-compose.yml#L236)

```bash
bash make_env.sh
docker compose pull
docker compose up -d --remove-orphans
docker compose restart nginx prometheus alloy
docker compose ps
```

Compose applies the image changes across the stack. The restart makes Nginx, Prometheus, and Alloy read the regenerated configuration files.
