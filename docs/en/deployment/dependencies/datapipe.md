# DataPipe

DataPipe runs in the Rust `backend` process. It receives MQTT messages on the internal [EMQX](/deployment/dependencies/emqx) connection, checks IO types and permissions, delivers values through links, and collects telemetry. Use the [DataPipe editor](/user/datapipe/datapipe) to configure data collection on individual IOs.

## How it works

1. The server reads IO configuration and links from PostgreSQL and refreshes it after changes.
2. MQTT messages are checked against the `unit.yml` contract. An enabled pipeline applies filters, transformations, storage policy, and alert conditions.
3. `LastValue` is stored in PostgreSQL. Historical policies and Unit logs are batched into ClickHouse. ClickHouse also stores IO request and byte statistics.

## Configuration

The processor uses `PU_MQTT_INTERNAL_HOST` and `PU_MQTT_INTERNAL_PORT` from the [Backend environment](/deployment/env-variables/backend). The `Owner` changes the [intervals and limits](/deployment/instance-settings#datapipe) in the client. `pu_ff_datapipe_enable` controls sample collection and configuration, and `pu_ff_notification_enable` controls notifications.

## Logs

Pipeline messages share the server log. Use `docker compose logs -f backend` to read it.
