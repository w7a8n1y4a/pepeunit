# Backend

## Backend stack

An instance uses the Rust server, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis), and the [EMQX](/deployment/dependencies/emqx) broker. [DataPipe](/deployment/dependencies/datapipe) runs in the server process. Clients, devices, peers, and external services use REST and MQTT.

## Backend service

The `backend` container runs `/app/bin/pepeunit serve` from the `pepeunit_server` sources. The server implements REST, MQTT, Git operations, telemetry processing, and the Telegram bot. Swagger is at `/pepeunit/docs`. The instance profile at `/pepeunit/api/v1/instances/current` includes the server version. [REST API](/development-pepeunit/mechanics/api)

### Container startup

The server waits for PostgreSQL, applies PostgreSQL and ClickHouse SQL migrations, configures the broker, and starts HTTP, DataPipe, and background jobs. [Deployment](/deployment/docker/deploy)

### Configuration

[Environment variables](/deployment/env-variables/backend) specify addresses, keys, and connections before startup. [Instance settings](/deployment/instance-settings) are stored in PostgreSQL and edited by the owner. Restarting the server from the client recreates its runtime tasks inside the container.

### Ports

The `backend` listens on `0.0.0.0:5000` by default. The Compose example publishes `127.0.0.1:5291` for local diagnosis. Nginx serves clients. [Nginx](/deployment/nginx)
