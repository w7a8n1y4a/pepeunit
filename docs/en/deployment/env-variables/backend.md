# Backend environment

The server reads environment variables at startup. For Compose, edit the [settings file](/deployment/docker/deploy#settings-file) and run `make_env.py`. For a source checkout, use the server's `.env_example` as a template. See [instance settings](/deployment/instance-settings) for flags and limits.

## Address and startup

| Variable | Default | Purpose |
| --- | --- | --- |
| `PU_DOMAIN` | Required | Domain or IP without a scheme. Used in links, tokens, and MQTT addresses |
| `PU_SECURE` | `True` | When `True`, public links use HTTPS. The proxy terminates TLS |
| `PU_APP_PREFIX` | `/pepeunit` | Backend and Swagger prefix |
| `PU_API_V1_PREFIX` | `/api/v1` | Version prefix following `PU_APP_PREFIX` |
| `PU_LISTEN_ADDR` | `0.0.0.0:5000` | HTTP bind address and port inside the container |
| `PU_SAVE_REPO_PATH` | `repo_cache` | Git cache directory. In Compose, a path relative to `/app` |

## Secret keys

| Variable | Purpose |
| --- | --- |
| `PU_SECRET_KEY` | Required token signing key. Changing it invalidates issued tokens |
| `PU_ENCRYPT_KEY` | Base64 AES-GCM key for [stored secrets](/development-pepeunit/mechanics/cipher). Keep the existing key when updating so the server can read saved values |

On a fresh installation, `make_env.py` replaces `<32-bit-key>` with 32 random bytes encoded in Base64 and saves it in the settings file.

## Databases

| Variable | Purpose |
| --- | --- |
| `PU_POSTGRES_DATABASE_URL` | Required PostgreSQL DSN, for example `postgresql://user:password@postgres:5432/pepeunit` |
| `PU_CLICKHOUSE_DATABASE_URL` | Required native ClickHouse DSN, for example `clickhouse://admin:password@clickhouse:9000/default` |
| `PU_REDIS_URL` | Redis for sessions, notifications, and MQTT. Defaults to `redis://redis:6379/0` |

In the checked `pepeunit_deploy` revision, the generator reads the PostgreSQL DSN from the earlier `PU_SQLALCHEMY_DATABASE_URL` variable. The [Compose file for 1.6](/deployment/docker/deploy#compose-file-for-16) passes the value to the Rust server as `PU_POSTGRES_DATABASE_URL`. `PU_WORKER_COUNT` and `PU_PROMETHEUS_MULTIPROC_DIR` belong to the previous implementation.

## EMQX

| Variable | Default | Purpose |
| --- | --- | --- |
| `PU_MQTT_HOST` | Required | Broker address for devices and management API hostname |
| `PU_MQTT_PORT` | `1883` | MQTT port for devices |
| `PU_MQTT_SECURE` | `True` | HTTPS for the management API on port 443 when `True`. Uses HTTP when `False` |
| `PU_MQTT_API_PORT` | `18083` | Management API port in HTTP mode |
| `PU_MQTT_INTERNAL_HOST` | `emqx` | MQTT host for the server connection |
| `PU_MQTT_INTERNAL_PORT` | Value of `PU_MQTT_PORT` | Internal MQTT port. The Compose example sets it to `1883` |
| `PU_MQTT_USERNAME`, `PU_MQTT_PASSWORD` | Required | Broker administrator credentials used to configure EMQX |
| `PU_MQTT_REDIS_AUTH_URL` | Value of `PU_REDIS_URL` | Address of the same Redis database from EMQX |

## Grafana and monitoring

| Variable | Default | Purpose |
| --- | --- | --- |
| `PU_GRAFANA_ADMIN_USER`, `PU_GRAFANA_ADMIN_PASSWORD` | Empty | Grafana administrator required for built-in integration |
| `PU_LOGPORTER_URL` | `http://logporter:9333` | Container metrics source for resource history |
| `PU_NOTIFICATION_LOKI_URL` | `http://loki:3100` | Server log source for the daily report |

## Testing

See [integration](/development-pepeunit/tests/integration-test) and [load testing](/development-pepeunit/tests/load-test) for `PU_TEST_API_E2E_*` and `PU_TEST_LOAD_*`.
