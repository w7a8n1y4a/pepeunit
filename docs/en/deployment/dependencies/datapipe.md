# DataPipe

The MQTT processor and DataPipe run in the Rust `backend` process. The processor subscribes to `PU_DOMAIN/+` over the internal [EMQX](/deployment/dependencies/emqx) connection. Use the [DataPipe editor](/user/datapipe/datapipe) to configure data collection on individual IOs.

## How it works

1. The server uses the topic UUID to find the IO declaration from `unit.yml`, counts the request and its bytes, then decodes and validates the message. [The `unit.yml` manifest](/developer/files/struct-unit-yml).
2. The standard `state` output updates the Unit's state. With `broadcast`, the server selects every linked input. With `selected-link`, it extracts the selected input and `data`. For each destination, the server converts types and units, validates the value against the input schema, and publishes at the input's QoS. [Link compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).
3. An active DataPipe pipeline applies its filters, transformations, and storage policy. This also applies to batches published on the standard `log` output. When the alert conditions are met, the pipeline creates an alert. [Unit logs](/user/datapipe/datapipe#unit-logs).
4. PostgreSQL stores `LastValue`. The server batches historical samples into ClickHouse, which also holds IO traffic statistics. [IO resources](/user/unit/io#resources).

For an external link the server sends the message over [federation](/development-pepeunit/mechanics/federation#grpc). The receiving instance requires an active link. It rejects expired messages and messages for a deleted link.

When [billing is enabled](/development-pepeunit/mechanics/billing), the server checks the source IO creator’s access before processing a message and checks each local input creator’s access before forwarding. If delivery stops, check the [balance and daily limit](/user/account#balance) on both sides. During [calibration](/deployment/instance-settings#calibration), only test UnitIO traffic is processed.

## Configuration

### Writes and shutdown

DataPipe buffers pending samples and notifications in memory and writes them in batches. It retries failed database writes while the process runs and flushes ready batches on an orderly shutdown when the databases are reachable. A process crash discards the in-memory buffer.

### Configuration sources

The server reads Unit version settings, IO records, and links from PostgreSQL. It loads manifests for the selected tags from PostgreSQL and reuses them while the tag points to the same manifest.

Changes to Units, links, or pipelines trigger a reload. `pu_datapipe_config_sync_interval` sets the periodic refresh interval.

- The processor uses `PU_MQTT_INTERNAL_HOST` and `PU_MQTT_INTERNAL_PORT` from the [Backend environment](/deployment/env-variables/backend).
- The `Owner` changes the [intervals and limits](/deployment/instance-settings#datapipe) in the client.
- `pu_ff_datapipe_enable` controls sample collection and configuration.
- Use `alerts.is_enabled` to enable alerts for each pipeline.

## Logs

Pipeline messages share the server log. Use `docker compose logs -f backend` to read it.

### Tracing one sample

1. Find `Subscribed to UnitIO messages` in the Backend log and compare the filter domain with `PU_DOMAIN`.
2. Publish a valid output value from the device. Inspect the last value and processing error on the topic card.
3. If the value arrived but history is empty, check the DataPipe flag, collection on that IO, filters and storage policy. `LastValue` keeps only the latest value. For a history policy, allow `pu_datapipe_buffer_flush_interval` to pass and check the ClickHouse log.
