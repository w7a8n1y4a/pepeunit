# Backend

## Backend stack

An instance uses the Rust server, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis), and the [EMQX](/deployment/dependencies/emqx) broker. [DataPipe](/deployment/dependencies/datapipe) runs in the server process. Clients, devices, peers, and external services use REST and MQTT.

## Backend service

The server from `pepeunit_server` implements REST, MQTT, Git operations, telemetry processing, and the Telegram bot. Swagger is at `/docs`. Check the server version by sending `GET /api/v1/instance` with a user token in `x-auth-token` and reading the `version` field. [REST API](/development-pepeunit/mechanics/api)

### Starting from the console

In `pepeunit_server`, fill in `.env` using `.env_example` as a template. Set the PostgreSQL, ClickHouse, Redis, and EMQX addresses reachable from the host running the Backend.

By default, the server reads `./identity.pem` from the process's working directory. With `make -C pepeunit_server start`, this resolves to `pepeunit_server/identity.pem` next to `.env`. To use another path, set `PU_FEDERATION_KEY_FILE` in the environment or `.env`.

When upgrading, check the key before running `make federation-key` or starting the server. If `tmp/federation/identity.pem` exists and `./identity.pem` is missing, run `mv -n tmp/federation/identity.pem ./identity.pem` in `pepeunit_server`. The `-n` flag prevents overwrites. The server never searches for or moves old keys. If the key is lost, restore the original file from backup.

Before the first start, run `make federation-key`. It builds the server and creates a key for a new instance or checks the existing key.

```bash
make federation-key
./bin/pepeunit serve
```

`serve` only reads the key. Use `make start` for subsequent starts. The server waits for PostgreSQL, applies PostgreSQL and ClickHouse SQL migrations, configures the broker, and starts HTTP, DataPipe, and background jobs.

### Configuration

[Environment variables](/deployment/env-variables/backend) specify addresses, keys, and connections before startup. [Instance settings](/deployment/instance-settings) are stored in PostgreSQL and edited by the owner. Restarting the server from the client recreates its runtime tasks in the Backend process.

### Ports

The Backend listens on `0.0.0.0:5000` by default. Use `--port` to select another port. If Nginx serves requests, pass its IP in `--trusted-proxy` and configure it to send `X-Real-IP`. [Nginx](/deployment/nginx)
