# ClickHouse

The `clickhouse` container stores DataPipe history, including batches from Unit `log` outputs, and resource measurements. The `clickhouse_data` volume is mounted at `/var/lib/clickhouse`.

- The server uses the native protocol on 9000 and applies SQL migrations on startup.
- The Compose health check uses HTTP port 8123. [ClickHouse environment](/deployment/env-variables/clickhouse).

Check CPU architecture and instruction support for the selected ClickHouse tag.

## Retention

- The Compose configuration sets one-day retention for the system logs listed in `disable_system_logs.xml`.
- Retention of DataPipe samples depends on the policy of each IO. [DataPipe policies](/user/datapipe/datapipe#processing_policy), [ClickHouse documentation](https://clickhouse.com/docs/install).
- For [billing](/development-pepeunit/mechanics/billing), the server stores local and cross-instance message counts in `unit_io_resources_aggregation` and hourly storage snapshots in `unit_io_storage_hours`. Both tables have a 90-day TTL.

## Query limits

The `default` profile in `data/clickhouse/query_limits.xml` limits each query to 120 seconds, 1 GiB of memory, 2 GiB read and a 64 MiB result.

- If you hit a limit, shorten the export period or select fewer topics.
- Check `docker compose logs --tail=100 clickhouse backend` and free volume space before taking a [backup](/deployment/docker/backup-update).
