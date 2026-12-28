# Deploy Pepeunit with Docker

Install Docker and Compose. The `pepeunit_deploy` stack runs the images specified in `docker-compose.yml` and initializes PostgreSQL and ClickHouse in new volumes. [Docker installation](/deployment/docker/install-docker)

To run the Backend from source, [start it from the console](/deployment/dependencies/backend#starting-from-the-console).

```bash
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy.git
cd pepeunit_deploy
```

## Settings file

Copy `.env.local.example` to `.env.local` for a local instance. For a public instance use `.env.global.example` and `.env.global`. The generator selects `.env.local` when both files exist.

```bash
cp .env.local.example .env.local
```

| Variable | Value |
| --- | --- |
| `PU_DOMAIN`, `PU_SECURE` | The domain or IP without a scheme, reachable from the client and the containers. Use `False` for LAN HTTP and `True` for HTTPS |
| `PU_MQTT_HOST`, `PU_MQTT_PORT` | Broker address and port for devices. Use the host's LAN IP and port 1883 for a local deployment |
| `PU_POSTGRES_DATABASE_URL` | Set `postgresql://user:password@postgres:5432/pepeunit` with your own credentials |
| `PU_CLICKHOUSE_DATABASE_URL` | Native DSN, for example `clickhouse://admin:password@clickhouse:9000/default`. Set your own password |
| `PU_MQTT_USERNAME`, `PU_MQTT_PASSWORD` | Replace the example credentials with your instance's credentials |
| `PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | Leave `<32-bit-key>` when installing for the first time. The generator creates the keys and saves them in this file |

The deployment serves the API at `/api/v1` and Swagger at `/docs`. See the [environment reference](/deployment/env-variables/backend) for further settings.

## Generating configs

Run `bash make_env.sh` on the host before the first start and after editing settings. The script generates `.env` for Compose and the Nginx and Prometheus configuration from templates. Use `bash make_env.sh --dry-run` to check settings without writing files.

The script creates the instance's private key at `./identity.pem` alongside `.env` or checks the existing key. It uses OpenSSL on the host if it supports ML-DSA-87. Otherwise it runs `pepeunit federation-key` once from the Backend image.

For the federation key, the script writes only the path `PU_FEDERATION_KEY_FILE=/app/identity.pem` to `.env`. Compose mounts the file read-only for the Backend alone. `serve` never creates a key. If the file is lost, restore the original key from [backup](/deployment/docker/backup-update).

## Ports

The configuration publishes HTTP on 80, MQTT on 1883, and the broker management API on `127.0.0.1:18083`. The Backend, databases, and monitoring services are available on the Compose network. For a public deployment, configure a [TLS proxy](/deployment/nginx#nginx-reverse-proxy).

## Container resources

[Instance settings](/deployment/instance-settings#rest) control the mode and rate of REST requests. Compose sets process limits, log rotation, PostgreSQL and Redis connection limits, Redis memory, and Prometheus retention. The ClickHouse configuration caps query duration, memory, bytes read, and bytes returned.

For hard disk caps, provision separate volumes or set filesystem quotas on the host. Reserve space for the PostgreSQL WAL, ClickHouse merges, and temporary exports.

## Starting

Run these commands from `pepeunit_deploy`.

```bash
bash make_env.sh
docker compose config --quiet
docker compose up -d
docker compose logs -f backend
```

Check the service status with `docker compose ps` and open the web client at the instance address. If the client fails to connect, check the Backend logs, PostgreSQL, ClickHouse, and EMQX connectivity, then the API route through Nginx.

## Registration and Owner

Open the web client at `PU_DOMAIN`, [generate a key and sign in to your instance](/user/start). Save your private key. The instance registers an account with the `User` role on first sign-in. Set and save a login in your [profile](/user/account#profile).

Run the following commands as an operator with Docker access on the instance host. From the `pepeunit_deploy` directory, look up the account's UUID by login. The account must have `Active` status.

```bash
docker compose exec -T postgres sh -c 'psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT uuid, login, role, status FROM users ORDER BY create_datetime DESC;"'
```

Replace `USER_UUID` with the account UUID. Compose runs the server binary's `set-owner` subcommand inside the running `backend` container.

```bash
docker compose exec -T backend /app/bin/pepeunit set-owner USER_UUID
```

On success, the command prints `Owner set:` with the login and UUID. If the instance already had an owner, that account returns to the `User` role. Reload the web page or reopen the app to pick up the new role, then open [instance settings](/deployment/instance-settings).

Docker access controls who can assign `Owner` on a Compose deployment. When [running from source](/deployment/dependencies/backend#starting-from-the-console), run `./bin/pepeunit set-owner USER_UUID` in the `pepeunit_server` directory using that instance's environment.
