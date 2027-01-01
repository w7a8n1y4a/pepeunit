# Deploy Pepeunit with Docker

Use these steps for your first `pepeunit_deploy` installation. Compose takes the images from `docker-compose.yml` and creates new PostgreSQL and ClickHouse volumes.

- For a new instance, [install Docker and Compose](/deployment/docker/install-docker).
- If the host already holds data, start with the [update procedure](/deployment/docker/backup-update#update).
- To run the Backend from source, [start it from the console](/deployment/dependencies/backend#starting-from-the-console).

Choose an address reachable by devices and decide where to terminate HTTPS before registering any devices.

```bash
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy.git
cd pepeunit_deploy
```

## Settings file

Choose one command for your installation. If a settings file already exists, edit it in place to preserve the keys.

| Installation | First-time command |
| --- | --- |
| Local | `cp .env.local.example .env.local` |
| Public | `cp .env.global.example .env.global` |

If both files exist, the generator uses `.env.local`.

### Local instance

Open the copied file in an editor. For a local machine at `192.168.0.22`, check these lines. Keep the remaining entries from the example and change both database passwords.

```dotenv
PU_DOMAIN=192.168.0.22
PU_SECURE=False
PU_MQTT_HOST=192.168.0.22
PU_MQTT_PORT=1883
PU_FEDERATION_MODE=Auto
```

### Public instance

1. For a public address, set `PU_DOMAIN=unit.example.com` and `PU_SECURE=True`.
2. Set `PU_MQTT_HOST` to a broker name your devices can resolve.
3. If the instance sits behind NAT with no incoming gRPC, use `PU_FEDERATION_MODE=Local` even with HTTPS.

### Required settings

| Variable | Value |
| --- | --- |
| `PU_DOMAIN`, `PU_SECURE` | The domain or IP without a scheme, reachable from the client and the containers. Use `False` for LAN HTTP and `True` for HTTPS |
| `PU_MQTT_HOST`, `PU_MQTT_PORT` | Broker address and port for devices. Use the host's LAN IP and port 1883 for a local deployment |
| `PU_POSTGRES_DATABASE_URL` | Set `postgresql://user:password@postgres:5432/pepeunit` with your own credentials |
| `PU_CLICKHOUSE_DATABASE_URL` | Native DSN, for example `clickhouse://admin:password@clickhouse:9000/default`. Set your own password |
| `PU_MQTT_USERNAME`, `PU_MQTT_PASSWORD` | EMQX administrator credentials. For a new broker, leave `<32-bit-key>` in the password field to generate it |
| `PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | Leave `<32-bit-key>` when installing for the first time. The generator creates the keys and saves them in this file |

The REST base path is `/api/v1`. Open Swagger at `/docs`. See the [environment reference](/deployment/env-variables/backend) for federation modes and internal service connections.

## Generating configs

Run `bash make_env.sh` on the host before the first start and after editing settings. The script generates `.env` for Compose and the Nginx and Prometheus configuration from templates.

Use `bash make_env.sh --dry-run` to check settings without writing files.

| File | How to use it |
| --- | --- |
| `.env.local` or `.env.global` | Edit this file. The generator saves new keys here |
| `.env` | Compose environment. The next generator run overwrites this file |
| `data/nginx/nginx.conf`, `data/prometheus/prometheus.yml` | Generated from the corresponding `.template` files. Make lasting changes in those templates |
| `identity.pem` | Instance private key. Back it up with the settings and restrict access |

The `--dry-run` step checks values and templates. Key creation, file permissions and image availability are checked in later steps.

### Instance private key

The script creates the instance's private key at `./identity.pem` alongside `.env` or checks the existing key. It uses OpenSSL on the host if it supports ML-DSA-87. Otherwise it runs `pepeunit federation-key` once from the Backend image.

For the federation key, the script writes only the path `PU_FEDERATION_KEY_FILE=/app/identity.pem` to `.env`. Compose mounts the file read-only for the Backend alone.

:::warning
`serve` never creates a key. If the file is lost, restore the original key from [backup](/deployment/docker/backup-update).
:::

## Ports

| Host binding | Purpose |
| --- | --- |
| `80` | HTTP for the web client, REST and gRPC through Nginx |
| `1883` | Unencrypted device MQTT connections |
| `127.0.0.1:18083` | Local access to the EMQX management API |

The Backend, databases, and monitoring services are available on the Compose network. For a public deployment, configure a [TLS proxy](/deployment/nginx#nginx-reverse-proxy).

The default Backend uses the internal EMQX management API at `http://emqx:18083`. Keep the host management port bound to loopback.

## Container resources

- [Instance settings](/deployment/instance-settings#rest) control the mode and rate of REST requests.
- Compose sets process limits, log rotation, PostgreSQL and Redis connection limits, Redis memory, and Prometheus retention.
- The ClickHouse configuration caps query duration, memory, bytes read, and bytes returned.

For hard disk caps, provision separate volumes or set filesystem quotas on the host. Reserve space for the PostgreSQL WAL, ClickHouse merges, and temporary exports.

## Starting

Run these commands from `pepeunit_deploy` on the host. Stop if any step fails.

### 1. Check configuration

```bash
bash make_env.sh --dry-run
bash make_env.sh
docker compose config --quiet
```

### 2. Pull images and start the stack

```bash
docker compose pull
docker compose up -d
docker compose ps -a
docker compose logs --tail=100 backend
```

### 3. Check the server and proxy

Wait until PostgreSQL and ClickHouse report `healthy`. At startup the Backend applies migrations and configures EMQX. Check the version, proxy and API using your own address for `ORIGIN`.

```bash
docker compose exec -T backend /app/bin/pepeunit --version
docker compose exec -T nginx nginx -t
ORIGIN=http://192.168.0.22
curl -fsS "$ORIGIN/api/v1/openapi.json" -o /dev/null
curl -sS -o /dev/null -w '%{http_code}\n' "$ORIGIN/api/v1/instance"
```

- Expect `pepeunit 1.8.1` for the supplied image, a successful Nginx check and an accessible schema.
- The last request uses no token and should return `403`.
- Open `/` and `/docs` in your browser. The route `GET /api/v1` returns `404`.

### Startup troubleshooting

| Symptom | What to check |
| --- | --- |
| `Missing identity.pem` or `Permission denied` | Check the host file, the `acl` package and read access for UID `10001`. Run `bash make_env.sh` again after restoring the key |
| Backend keeps restarting | Check `docker compose logs --tail=100 backend postgres clickhouse emqx`. Verify service addresses and credentials against your settings |
| Nginx returns `502` | Allow time for the Backend to start. Check `docker compose ps -a` and the [proxy routes](/deployment/nginx) |
| Web client opens but sign-in fails | Compare the address in `/instance-config.json` with `ORIGIN`. Check HTTPS and API access from the device |

## Registration and Owner

### Create an account

1. Open the web client at `PU_DOMAIN`, [generate a key and sign in to your instance](/user/start).
2. Save your private key. The instance registers an account with the `User` role on first sign-in.
3. Set and save a login in your [profile](/user/account#profile).

### Find the user UUID

Run the following commands as an operator with Docker access on the instance host. From the `pepeunit_deploy` directory, look up the account's UUID by login. The account must have `Active` status.

Logins can coincide. Copy the key fingerprint from the profile and match it against `hash_public_key` before assigning the owner role.

```bash
docker compose exec -T postgres sh -c 'psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT uuid, login, role, status, hash_public_key FROM users ORDER BY create_datetime DESC;"'
```

### Assign the owner

Replace `USER_UUID` with the account UUID. Compose runs the server binary's `set-owner` subcommand inside the running `backend` container.

```bash
docker compose exec -T backend /app/bin/pepeunit set-owner USER_UUID
```

On success, the command prints `Owner set:` with the login and UUID. If the instance already had an owner, that account returns to the `User` role.

Reload the web page or reopen the app to pick up the new role, then open [instance settings](/deployment/instance-settings).

Docker access controls who can assign `Owner` on a Compose deployment. When [running from source](/deployment/dependencies/backend#starting-from-the-console), run `./bin/pepeunit set-owner USER_UUID` in the `pepeunit_server` directory using that instance's environment.

After sign-in, open the instance card and owner settings. Create your first [backup](/deployment/docker/backup-update) and copy it to separate storage.

New instances have open registration and billing off. The owner can close registration under [Flags](/deployment/instance-settings#flags). To charge for usage, configure [limits and rates](/deployment/instance-settings#limits-and-billing) and choose a maintenance window for calibration.
