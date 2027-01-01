# Backups and updating

## Working with backups

`backup.sh` writes the archive to `backups/`. Restrict access to this file.

| Backup coverage | Contents |
| --- | --- |
| Databases | Logical PostgreSQL dump using `pg_dump` and a ClickHouse archive |
| Settings and key | `.env`, owner file (`.env.local` or `.env.global`), `identity.pem` |
| Excluded | Redis, EMQX, Prometheus, Loki and Alloy |
| Save separately | Deployment revision, image versions, Compose overrides and external proxy configuration |

The script uses `/app/bin/pepeunit --version` in the Backend to name the archive and falls back to the image tag in `docker-compose.yml`.

### Creating a backup

Run the command from `pepeunit_deploy` with the databases running. The user needs Docker access.

1. For a consistent copy, schedule a maintenance window, pause writes and let DataPipe flush its queues. Only committed data reaches the archive. The script dumps the databases in sequence.
2. Keep the usual `COMPOSE_FILE` and project name for this instance.
3. Check free space in both database volumes and on the host. The dumps and final archive coexist during backup.

```bash
bash backup.sh backup
```

Substitute the generated filename. List the archive members without printing their contents and compare the checksum after copying the archive to separate storage.

```bash
tar -tf backups/ARCHIVE.tar
sha256sum backups/ARCHIVE.tar
```

For a 1.7 or 1.8 backup, check for `postgres.backup`, `clickhouse.zip`, `.env`, the owner settings file and `identity.pem`.

On a paid instance, keep both databases from the same archive together. PostgreSQL holds rates, wallet bindings, deposits, charges and the Ethereum scan position. ClickHouse stores samples and usage for unsettled hours. The archive does not contain the recipient wallet’s private key.

Protect the archive like a private key. Test a restore to verify that the data can be read.

### Restoring from a backup

Use the Compose files and image versions recorded with the backup. Substitute the archive name for `ARCHIVE.tar`.

Restore only a trusted archive you have checked. On a test machine isolate outbound access to other instances, devices, Telegram and Ethereum RPC nodes. Two live copies of the same installation would share the same identity.

:::danger
`restore` replaces and validates the settings files and instance key, stops the stack, recreates volumes in the active Compose configuration, and restores the databases. Back up the current installation first. Test restores in a separate Docker environment so fixed container names cannot overlap the live installation.
:::

#### Choose the key source

| Archive state | Action |
| --- | --- |
| 1.7 or 1.8 backup | Check for `identity.pem`. If missing, the restore stops before taking services offline |
| Legacy `federation_data` volume included | The script extracts the key from the volume backup |
| The old backup omits a key that was in use | Place the original `identity.pem` next to `backup.sh` |
| 1.6 instance that never had a key | Restore 1.6 first and follow the upgrade steps below |

If a key has already been used, generating a replacement changes the fingerprint known to peers.

#### Run the restore

```bash
bash backup.sh restore backups/ARCHIVE.tar
```

1. The script checks archive members, moves the current settings to `backups/pre-restore.*` and runs `make_env.sh`. A generation failure puts the original files back.
2. It then stops the stack, recreates volumes, waits for both databases, loads the dumps and starts the services.

:::warning
Once volume replacement begins, there is no automatic data rollback.
:::

If the restore fails, inspect `docker compose ps -a` and `docker compose logs --tail=100 postgres clickhouse`. Keep the original archive and any remaining `backups/pre-restore.*` files.

After restoring, check the version and instance fingerprint, sign-in, repository access, Unit state and DataPipe history. If billing is enabled, verify the recipient address and recent deposits and charges. Wallet changes and charges after the backup are missing from the archive.

## Update

To upgrade from 1.7 to 1.8.1, save the deployment revision, image tags, settings and `identity.pem`, then [take a backup](#creating-a-backup). Allow space for a second copy of `unit_io_resources_aggregation` during the ClickHouse migration. Continue with [upgrade preparation](#prepare-the-upgrade).

### Prepare on 1.6

1. With the old stack running, take a backup using the script **from the installed version**. The 1.7 `backup.sh` already requires `identity.pem`.
2. Save the generated `.env` omitted by the old script and the owner settings separately. Keep the original `PU_SECRET_KEY` and `PU_ENCRYPT_KEY`.
3. Record the revision and image tags.
4. Check peer addresses. The migration strips the `/api/v1/instance` suffix and requires nonempty addresses to be unique.

The last query should return zero rows.

```bash
git rev-parse HEAD
docker compose config --images
docker compose ps -a
docker compose exec -T postgres sh -c 'psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB"' <<'SQL'
WITH addresses AS (
  SELECT regexp_replace(url, '/api/v1/instance/?$', '') AS address
  FROM peers
)
SELECT address, count(*) FROM addresses
WHERE address <> ''
GROUP BY address HAVING count(*) > 1;
SQL
```

If rows appear, inspect the peer list and resolve duplicate addresses before starting the new server.

:::warning
To return to 1.6, use the old images, settings and a verified backup. The reverse migration cannot restore prior trust and removes external links.
:::

### Prepare the upgrade

1. Update `pepeunit_deploy` to a verified revision for 1.8.1 and preserve local changes.
2. Compare your settings with the corresponding `.example`, add [federation parameters](/deployment/env-variables/backend#federation) and configure the [external proxy](/deployment/nginx#nginx-reverse-proxy) for gRPC over HTTP/2.
3. Check the `pepeunit-server:1.8.1` and `pepeunit-client:1.8.1` image tags in the resulting Compose configuration, including local overrides.

Keep the old `.env`, project name and any `federation_data` volume.

- If `identity.pem` is missing, the generator looks for a key in that project's volume.
- If `.env` already specifies `PU_FEDERATION_KEY_FILE` and the file is missing, the script requires you to restore it.
- On a first upgrade without a previous key, the script creates one.

Check [key access](/deployment/docker/install-docker#host-checks).

```bash
bash make_env.sh --dry-run
bash make_env.sh
docker compose config --quiet
docker compose config --images
docker compose pull
```

If an image fails to download, check the tag, platform and registry access. Keep the old containers running until all images are available.

If the previous `api_proxy` configuration has no dynamic address range (`ip_range`), pull the images and recreate only the proxy network before running `docker compose up`. The standard 1.6 configuration already sets this range. [Proxy network configuration](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy/-/blob/master/docker-compose.yml#L245)

### Start and verify

```bash
docker compose up -d --remove-orphans
docker compose restart nginx prometheus alloy
docker compose ps -a
docker compose logs --tail=100 backend
docker compose exec -T backend /app/bin/pepeunit --version
```

The Backend applies PostgreSQL and ClickHouse migrations automatically. In 1.8.0, the `2026_12_30_19_04_billing` migrations add metering and billing across both databases. The PostgreSQL migration `2026_12_31_09_17_billing_wallet_history` records the periods when previous wallet addresses were linked. Restarting Nginx, Prometheus and Alloy makes them reload configuration.

In 1.8.1, the PostgreSQL migration `2027_01_01_13_32_bonus_adjustments` records bonus credits and debits made by the owner. The `2027_01_01_13_34_ethereum_rpc_nodes` migration replaces the old default Ethereum RPC list and preserves custom lists.

When upgrading from 1.6, the 1.7 federation migration returns previously trusted peers to `New` and clears poll results. Blocks remain in place. An instance already on 1.7 skips this migration.

1. Check [API access and sign-in](/deployment/docker/deploy#starting), existing internal links and new device messages.
2. After key exchange, verify fingerprints with peer owners and confirm trust.
3. Check [federation](/development-pepeunit/mechanics/federation#grpc) and create a fresh backup including `identity.pem`.
4. When the billing migrations first run, billing defaults to off and registration to open. Check [flags](/deployment/instance-settings#flags) and [billing prerequisites](/deployment/instance-settings#limits-and-billing) before starting calibration.
