# Полезные команды

Команды выполняются из `pepeunit_deploy` с [файлами Compose для 1.6](/deployment/docker/deploy#файл-compose-для-16).

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
docker compose ps
docker compose logs --tail=100 -f backend
docker compose exec backend /app/bin/pepeunit --version
curl -fsS http://127.0.0.1:5291/pepeunit/api/v1/instances/current
```

Чтобы остановить стек, выполните `docker compose down`. Для запуска используйте `docker compose up -d`. После изменения файла настроек снова запустите `python3 make_env.py` и пересоздайте затронутые сервисы [как при обновлении](/deployment/docker/backup-update#обновление).

Для интерактивного доступа к Backend используйте `docker compose exec backend sh`. Запросы к базам можно запускать из их контейнеров.

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose exec clickhouse sh -c 'clickhouse-client --user "$CLICKHOUSE_USER" --password "$CLICKHOUSE_PASSWORD" --database "$CLICKHOUSE_DB" --query "SHOW TABLES"'
```

Для назначения владельца используйте [`set-owner`](/deployment/docker/deploy#регистрация-и-owner).
