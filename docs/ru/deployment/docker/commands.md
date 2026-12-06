# Полезные команды

Команды выполняются из `pepeunit_deploy` для [стека Compose](/deployment/docker/deploy).

```bash
docker compose ps
docker compose logs --tail=100 -f backend
docker compose images backend frontend
```

Чтобы остановить стек, выполните `docker compose down`. Для запуска используйте `docker compose up -d`. После изменения файла настроек снова запустите `python3 make_env.py` и пересоздайте затронутые сервисы [как при обновлении](/deployment/docker/backup-update#обновление).

Для интерактивного доступа к Backend используйте `docker compose exec backend sh`. Запросы к базам можно запускать из их контейнеров.

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose exec clickhouse sh -c 'clickhouse-client --user "$CLICKHOUSE_USER" --password "$CLICKHOUSE_PASSWORD" --database "$CLICKHOUSE_DB" --query "SHOW TABLES"'
```

Для назначения владельца используйте [`set-owner`](/deployment/docker/deploy#регистрация-и-owner).
