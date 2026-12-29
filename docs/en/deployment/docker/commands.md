# Useful commands

Run these commands from `pepeunit_deploy` to manage the [Compose stack](/deployment/docker/deploy).

Use the same Compose project and files you used to start the instance. If you added `compose.public.yml` for HTTPS, set `export COMPOSE_FILE=docker-compose.yml:compose.public.yml` in the current shell.

## Status and logs

Press Ctrl+C to stop following the log with `-f` and continue to the next command.

```bash
docker compose ps
docker compose logs --tail=100 -f backend
docker compose images backend frontend
```

## Configuration checks

For a quick check, inspect image tags, stopped containers, the running server version and the Nginx configuration. A successful `config --quiet` prints nothing. Full `config` output may contain passwords.

```bash
docker compose config --quiet
docker compose config --images
docker compose ps -a
docker compose exec -T backend /app/bin/pepeunit --version
docker compose exec -T nginx nginx -t
```

## Stopping services and applying settings

| Task | Command |
| --- | --- |
| Pause containers | `docker compose stop` followed by `docker compose start` |
| Restart with the existing environment | `docker compose restart` |
| Stop and remove stack containers | `docker compose down`. Start again with `docker compose up -d` |
| Change the environment | Edit the owner file. Regenerate `.env` with `bash make_env.sh` and apply it with `docker compose up -d` [as during an update](/deployment/docker/backup-update#update) |

:::danger
The `docker compose down -v` command removes data volumes. Omit `-v` for a normal shutdown.
:::

## Container access

Use `docker compose exec backend sh` for an interactive Backend shell. Run database queries inside their containers.

The first command opens `psql`. Exit with `\q` before running the second command.

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose exec -T clickhouse clickhouse-client --query 'SHOW TABLES'
```

To assign the instance owner, use [`set-owner`](/deployment/docker/deploy#registration-and-owner).
