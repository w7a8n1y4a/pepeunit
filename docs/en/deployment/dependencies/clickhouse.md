# ClickHouse

The `clickhouse` container stores DataPipe history, including batches from Unit `log` outputs, and resource measurements. The `clickhouse_data` volume is mounted at `/var/lib/clickhouse`. The server uses the native protocol on 9000 and applies SQL migrations on startup. The Compose health check uses HTTP port 8123. [ClickHouse environment](/deployment/env-variables/clickhouse).

Check CPU architecture and instruction support for the selected ClickHouse tag. The Compose configuration sets one-day retention for the system logs listed in `disable_system_logs.xml`. Retention of DataPipe samples depends on the policy of each IO. [DataPipe policies](/user/datapipe/datapipe#processing_policy), [ClickHouse documentation](https://clickhouse.com/docs/install).
