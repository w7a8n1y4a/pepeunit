# ClickHouse environment

`make_env.sh` extracts `CLICKHOUSE_USER`, `CLICKHOUSE_PASSWORD`, and `CLICKHOUSE_DB` from `PU_CLICKHOUSE_DATABASE_URL`. Set the user, password, and database in the [settings file](/deployment/docker/deploy#settings-file).

For the standard network use `clickhouse://admin:password@clickhouse:9000/default` with your own credentials.

Keep a database name after the last `/`. Both the Backend and `backup.sh` use this name when accessing the database.

- In Compose, the server uses the native protocol at `clickhouse:9000`.
- The HTTP port at 8123 serves the health check.

When changing credentials for an existing database, update them in ClickHouse and in the DSN. [Official ClickHouse image](https://hub.docker.com/_/clickhouse)

## Checking connectivity

```bash
docker compose exec -T clickhouse sh -c 'clickhouse-client --database "$CLICKHOUSE_DB" --query "SELECT currentDatabase(), currentUser()"'
```

Compare the database and user to the DSN. A successful HTTP check on `8123` alone does not confirm native access with those credentials.
