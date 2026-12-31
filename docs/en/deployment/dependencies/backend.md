# Backend

## Backend stack

An instance uses the Rust server, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis), and the [EMQX](/deployment/dependencies/emqx) broker. [DataPipe](/deployment/dependencies/datapipe) runs in the server process.

- Web and native clients use REST. Devices use REST and MQTT.
- Instances communicate over [gRPC](/development-pepeunit/mechanics/federation#grpc).

## Backend service

The server from `pepeunit_server` implements REST, MQTT, Git operations, telemetry processing, and the Telegram bot.

The server also [meters messaging and storage](/development-pepeunit/mechanics/billing). With billing enabled, background tasks calculate rates, settle hourly charges and verify [Ethereum deposits](/deployment/instance-settings#receiving-eth). Billing runs in the existing Backend container.

| Task | How to check |
| --- | --- |
| Open documentation | Swagger at `/docs`, schema at `/api/v1/openapi.json`. [REST API](/development-pepeunit/mechanics/api) |
| Check the version over REST | Check the server version by sending `GET /api/v1/instance` with a user token in `x-auth-token` and reading the `version` field. |
| Check the version without a session | `./bin/pepeunit --version` on the host or `docker compose exec -T backend /app/bin/pepeunit --version` in Compose |

### Starting from the console

#### 1. Prepare the environment and tools

In `pepeunit_server`, fill in `.env` using `.env_example` as a template. Set the PostgreSQL, ClickHouse, Redis, and EMQX addresses reachable from the host running the Backend.

Build with Make, the Rust toolchain from `rust-toolchain.toml`, a linker, `strip` and the Protocol Buffers compiler (`protoc`). Cargo generates gRPC code from `src/interface_adapters/federation/federation.proto`. Check the tools and fetch the dependencies.

```bash
cargo --version
protoc --version
make install
```

#### 2. Configure keys

Supply your own secrets. A manually started `serve` reads the process environment and `.env`. Only the deployment generator replaces the `<32-bit-key>` placeholder.

For a local encryption key, `openssl rand -base64 32` generates 32 random bytes. Use a separate value for each key.

By default, the server reads `./identity.pem` from the process's working directory. With `make -C pepeunit_server start`, this resolves to `pepeunit_server/identity.pem` next to `.env`. To use another path, set `PU_FEDERATION_KEY_FILE` in the environment or `.env`.

:::warning
When upgrading, check the key before running `make federation-key` or starting the server.

If `tmp/federation/identity.pem` exists and `./identity.pem` is missing, run `mv -n tmp/federation/identity.pem ./identity.pem` in `pepeunit_server`. The `-n` flag prevents overwrites.

The server never searches for or moves old keys. If the key is lost, restore the original file from backup.
:::

#### 3. Validate the key and start the server

Before the first start, run `make federation-key`. It builds the server and creates a key for a new instance or checks the existing key.

```bash
make federation-key
./bin/pepeunit serve
```

`serve` only reads the key. Use `make start` for subsequent starts. The server waits for PostgreSQL, applies PostgreSQL and ClickHouse SQL migrations, configures the broker, and starts HTTP, DataPipe, and background jobs.

- With a built binary, specify a path explicitly using `./bin/pepeunit federation-key ./identity.pem`. The command reports `Created` or `Kept`.
- For a read failure, check the working directory, permissions and `PU_FEDERATION_KEY_FILE`. If the key is damaged, restore it before starting migrations.

### Configuration

- [Environment variables](/deployment/env-variables/backend) specify addresses, keys, and connections before startup.
- [Instance settings](/deployment/instance-settings) are stored in PostgreSQL and edited by the owner.
- Restarting the server from the client recreates its runtime tasks in the Backend process.

### Ports

The Backend listens on `0.0.0.0:5000` by default. Use `--port` to select another port.

- If Nginx serves requests, pass its IP in `--trusted-proxy` and configure it to send `X-Real-IP`. [Nginx](/deployment/nginx)
- gRPC and HTTP share the same port. Preserve `/pepeunit.federation.v1.Federation/` and forward the stream over HTTP/2.
- Outside Compose, set `--mqtt-management-origin` to the EMQX API origin and `--mqtt-auth-origin` to the Backend origin reachable from EMQX if these differ from the public addresses.
