# Backend environment

The server reads environment variables at startup.

- For Compose, edit the [settings file](/deployment/docker/deploy#settings-file) and run `bash make_env.sh`.
- For a source checkout, use the server's `.env_example` as a template.
- See [instance settings](/deployment/instance-settings) for flags and limits.

For [billing](/deployment/instance-settings#limits-and-billing), the owner sets the price, bonus, recipient address and RPC URLs in the app or through REST. PostgreSQL stores these values. When billing is enabled, allow outbound connections from the Backend to the selected Ethereum Mainnet nodes.

## Owner file format

In Compose, the generator reads `.env.local` first and falls back to `.env.global`. The matching `.example` file defines supported keys.

- Write one `KEY=value` per line and put comments on separate lines.
- The generator strips surrounding single quotes. Embedded apostrophes and line breaks are unsupported.
- After generating the files, run `docker compose up -d` to apply the changes.

## Address and startup

| Variable | Default | Purpose |
| --- | --- | --- |
| `PU_DOMAIN` | Required | Domain or IP without a scheme. Used in links, tokens, and MQTT addresses |
| `PU_SECURE` | `True` | When `True`, public links use HTTPS. The proxy terminates TLS |

Allow outbound access to the Git hosts you use. `PU_DOMAIN` contributes to MQTT topics and links. If it changes, review the proxy, client and device configuration.

## Federation

| Variable | Default | Purpose |
| --- | --- | --- |
| `PU_FEDERATION_MODE` | `Auto` | Selects `Global` for HTTPS and `Local` for HTTP. Explicit values are case-sensitive |
| `PU_FEDERATION_NTP` | `pool.ntp.org:123` | Federation time source as a UDP `host:port`. An empty value disables built-in polling |

### Choosing a mode

- Choose `Global` for an externally reachable HTTPS instance with [gRPC forwarding](/deployment/nginx#nginx-reverse-proxy). The server rejects this mode with `PU_SECURE=False`.
- Use `Local` behind NAT or without a public address. This instance opens an outbound connection to a gateway.

The mode controls how to connect. The owner enables federation in [settings](/deployment/instance-settings#flags).

### Time synchronization

With federation enabled, the server checks time when the task starts and once an hour. The adjustment applies to [server communication](/development-pepeunit/mechanics/federation#grpc). Configure the host clock separately.

:::tip
For `NTP sample unavailable`, check DNS, outbound UDP and access to the time server. A private network can use an internal NTP server.
:::

## Secret keys

| Variable | Purpose |
| --- | --- |
| `PU_SECRET_KEY` | Required token signing key. Changing it invalidates issued tokens |
| `PU_ENCRYPT_KEY` | Base64 AES-GCM key for [stored secrets](/development-pepeunit/mechanics/cipher). Keep the existing key when updating so the server can read saved values |
| `PU_FEDERATION_KEY_FILE` | Path to the instance's ML-DSA-87 private key. Defaults to `./identity.pem` relative to the process's working directory. For Compose, the generator sets `/app/identity.pem`. Store only the path in `.env` |

- On a fresh installation, `make_env.sh` replaces `<32-bit-key>` with 32 random bytes encoded in Base64 and saves it in the settings file.
- For a placeholder on later runs, the generator first looks up the key in the existing `.env`. An explicit value in the owner file takes precedence.

:::warning
Keep live keys intact when moving servers. The instance private key is required at every start, including `Local` mode and when federation is disabled.
:::

## Databases

| Variable | Purpose |
| --- | --- |
| `PU_POSTGRES_DATABASE_URL` | Required PostgreSQL DSN, for example `postgresql://user:password@postgres:5432/pepeunit` |
| `PU_CLICKHOUSE_DATABASE_URL` | Required native ClickHouse DSN, for example `clickhouse://admin:password@clickhouse:9000/default` |
| `PU_REDIS_URL` | Redis for sessions, notifications, and MQTT. Defaults to `redis://redis:6379/0` |

Compose resolves `postgres`, `clickhouse` and `redis` within its service network. When running on the host, use addresses reachable from there.

Percent-encode reserved characters in credentials inside URLs. For example, encode an embedded `@` as `%40`.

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

The standard Compose `serve` command sets both origins directly.

- `--mqtt-management-origin http://emqx:18083` sets the broker API address for the Backend.
- `--mqtt-auth-origin http://backend:5000` sets the Backend address for checks from EMQX.

Without an explicit management origin, `PU_MQTT_SECURE` and `PU_MQTT_API_PORT` determine that address. Configure device TLS on the MQTT listener itself.

## Monitoring

| Variable | Default | Purpose |
| --- | --- | --- |
| `PU_DASHBOARD_PROMETHEUS_URL` | `http://prometheus:9090` | Metrics source for the instance dashboard |
| `PU_NOTIFICATION_LOKI_URL` | `http://loki:3100` | Logs for the owner dashboard and daily report |
| `PU_HOST_PROC_ROOT` | `/proc` | Path to Linux host counters. The supplied Compose file uses `/host/proc` |

## Testing

See [integration](/development-pepeunit/tests/integration-test) and [load testing](/development-pepeunit/tests/load-test) for `PU_TEST_API_E2E_*` and `PU_TEST_LOAD_*`.
