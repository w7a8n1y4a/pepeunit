# Deploy Pepeunit 1.6.0

This procedure uses the Compose stack and configuration templates from `pepeunit_deploy` and builds the 1.6.0 server and web client from source. The base `docker-compose.yml` in the checked revision `7d37cd9` references the 1.5.0 images. The additional Compose file selects the 1.6.0 builds. Install [Docker and Compose](/deployment/docker/install-docker).

Place the three checkouts next to one another. Use a server revision with version 1.6.0 in `Cargo.toml`, such as `4d24abb3`, and the client that ships this documentation. If you have existing checkouts, check the `build.context` paths.

```bash
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy.git
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit_server.git
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit.git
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
| `PU_MQTT_SECURE`, `PU_MQTT_API_PORT` | Use `False` and 18083 locally. For the HTTPS EMQX management API, use `True` and an [external proxy](/deployment/nginx#emqx-api-over-https) |
| `PU_SQLALCHEMY_DATABASE_URL` | Keep this name for the Compose generator. Set `postgresql://user:password@postgres:5432/pepeunit` with your own credentials |
| `PU_CLICKHOUSE_DATABASE_URL` | Native DSN, for example `clickhouse://admin:password@clickhouse:9000/default`. Set your own password |
| `PU_MQTT_USERNAME`, `PU_MQTT_PASSWORD`, `PU_GRAFANA_ADMIN_USER`, `PU_GRAFANA_ADMIN_PASSWORD` | Replace the example credentials with your instance's credentials |
| `PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | Leave `<32-bit-key>` when installing for the first time. The generator creates the keys and saves them in this file |

Keep `PU_APP_PREFIX=/pepeunit` and `PU_API_V1_PREFIX=/api/v1` for the standard client. See the [environment reference](/deployment/env-variables/backend) for further settings.

## Compose file for 1.6

Save `compose.1.6.yml` next to `docker-compose.yml`. It passes the current PostgreSQL DSN variable to the server, configures the internal MQTT address for DataPipe, and initializes the Git cache volume using Alpine tools. Grafana gets its address from the generated `grafana.ini`.

```yaml
services:
  backend-cache-init:
    image: pepeunit-server:1.6.0-local
    pull_policy: never
    entrypoint: ["/bin/sh", "-ec"]
    command:
      - |
        cache="$${PU_SAVE_REPO_PATH:-repo_cache}"
        test ! -L "$$cache"
        mkdir -p "$$cache"
        find "$$cache" -exec chown -h 10001:10001 {} +
  backend:
    image: pepeunit-server:1.6.0-local
    pull_policy: never
    build:
      context: ../pepeunit_server
    environment:
      PU_POSTGRES_DATABASE_URL: ${PU_SQLALCHEMY_DATABASE_URL:?run make_env.py}
      PU_MQTT_INTERNAL_HOST: ${PU_MQTT_INTERNAL_HOST:-emqx}
      PU_MQTT_INTERNAL_PORT: ${PU_MQTT_INTERNAL_PORT:-1883}
      PU_LOGPORTER_URL: ${PU_LOGPORTER_URL:-http://logporter:9333}
    ports: !override
      - "127.0.0.1:5291:5000"
  frontend:
    image: pepeunit-client:1.6.0-local
    pull_policy: never
    build:
      context: ../pepeunit
      args:
        CLIENT_VERSION: "1.6.0"
    ports: !reset []
  grafana:
    environment:
      GF_SERVER_ROOT_URL: !reset null
    ports: !reset []
  postgres:
    ports: !reset []
  clickhouse:
    ports: !reset []
  redis:
    ports: !reset []
  prometheus:
    ports: !reset []
  logporter:
    ports: !reset []
  loki:
    ports: !reset []
```

[Compose file merge rules](https://docs.docker.com/reference/compose-file/merge/)

## Generating configs

`make_env.py` generates `.env` for Compose and the Nginx, Prometheus, and Grafana configuration from templates. Rerun it after editing settings. Keep the owner settings file with the [backup](/deployment/docker/backup-update).

## Ports

The base configuration publishes HTTP on 80, MQTT on 1883, and the broker management API on 18083. With the additional file, port 5291 binds to loopback, and the remaining internal HTTP services and databases are reachable on the Compose network. For a local deployment, keep broker access and its management API on the instance network. For a public deployment, configure a [TLS proxy](/deployment/nginx#nginx-reverse-proxy) and restrict access to the broker management port.

## Starting

Run these commands from `pepeunit_deploy`. The Dockerfiles in the server and client repositories build their images and download dependencies on the first build.

```bash
python3 make_env.py
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
docker compose config --quiet
docker compose build backend frontend
docker compose up -d
docker compose logs -f backend
```

Check the version and the instance profile. The response should show version `1.6.0`. If a request fails, check the Backend logs, PostgreSQL, ClickHouse, and EMQX connectivity, then the external API route.

```bash
curl -fsS http://127.0.0.1:5291/pepeunit
curl -fsS http://127.0.0.1:5291/pepeunit/api/v1/instances/current
```

## Registration and Owner

Open the web client at `PU_DOMAIN`, register an [account](/user/account), and save the private key. Look up the account's UUID.

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT uuid, login, role, create_datetime FROM users ORDER BY create_datetime DESC;"'
```

Substitute the UUID for `USER_UUID` and assign the instance owner.

```bash
docker compose exec backend /app/bin/pepeunit set-owner USER_UUID
```

Each instance has one `Owner`. When the owner changes, the previous owner receives the `User` role. Open the [instance settings](/deployment/instance-settings) with the assigned account.
