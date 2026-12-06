# Useful commands

Run these commands from `pepeunit_deploy` to manage the [Compose stack](/deployment/docker/deploy).

```bash
docker compose ps
docker compose logs --tail=100 -f backend
docker compose images backend frontend
```

Use `docker compose down` to stop the stack and `docker compose up -d` to start it. After changing the settings file, rerun `python3 make_env.py` and recreate the affected services [as during an update](/deployment/docker/backup-update#update).

Use `docker compose exec backend sh` for an interactive Backend shell. Run database queries inside their containers.

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose exec clickhouse sh -c 'clickhouse-client --user "$CLICKHOUSE_USER" --password "$CLICKHOUSE_PASSWORD" --database "$CLICKHOUSE_DB" --query "SHOW TABLES"'
```

To assign the instance owner, use [`set-owner`](/deployment/docker/deploy#registration-and-owner).
