# Backend

## Backend stack

An instance uses the Rust server, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis), and the [EMQX](/deployment/dependencies/emqx) broker. [DataPipe](/deployment/dependencies/datapipe) runs in the server process. Clients, devices, peers, and external services use REST and MQTT.

## Backend service

The server from `pepeunit_server` implements REST, MQTT, Git operations, telemetry processing, and the Telegram bot. Swagger is at `/docs`. Use `GET /api/v1` to check the server version and `GET /api/v1/instance` to read the local instance profile. [REST API](/development-pepeunit/mechanics/api)

### Starting from the console

In `pepeunit_server`, fill in `.env` using `.env_example` as a template. Set the PostgreSQL, ClickHouse, Redis, and EMQX addresses reachable from the host running the Backend.

```bash
make build
./bin/pepeunit serve
```

The server waits for PostgreSQL, applies PostgreSQL and ClickHouse SQL migrations, configures the broker, and starts HTTP, DataPipe, and background jobs.

### Configuration

[Environment variables](/deployment/env-variables/backend) specify addresses, keys, and connections before startup. [Instance settings](/deployment/instance-settings) are stored in PostgreSQL and edited by the owner. Restarting the server from the client recreates its runtime tasks in the Backend process.

### Ports

The Backend listens on `0.0.0.0:5000` by default. Use `--port` to select another port. If Nginx serves requests, pass its IP in `--trusted-proxy` and configure it to send `X-Real-IP`. [Nginx](/deployment/nginx)
