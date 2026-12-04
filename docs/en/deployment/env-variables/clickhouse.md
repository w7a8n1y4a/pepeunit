# ClickHouse environment

`make_env.py` extracts `CLICKHOUSE_USER`, `CLICKHOUSE_PASSWORD`, and `CLICKHOUSE_DB` from `PU_CLICKHOUSE_DATABASE_URL`. Set the user, password, and database in the [settings file](/deployment/docker/deploy#settings-file).

In Compose, the server uses the native protocol at `clickhouse:9000`. The HTTP port at 8123 serves the health check. When changing credentials for an existing database, update them in ClickHouse and in the DSN. [Official ClickHouse image](https://hub.docker.com/_/clickhouse)
