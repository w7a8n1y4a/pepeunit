# Переменные ClickHouse

`make_env.sh` извлекает `CLICKHOUSE_USER`, `CLICKHOUSE_PASSWORD` и `CLICKHOUSE_DB` из `PU_CLICKHOUSE_DATABASE_URL`. Укажите пользователя, пароль и базу в [файле настроек](/deployment/docker/deploy#файл-настроек).

Формат для штатной сети — `clickhouse://admin:password@clickhouse:9000/default`. Замените реквизиты.

Сохраните имя базы после последнего `/`. Его используют Backend и `backup.sh` при создании и восстановлении копии.

- В Compose сервер подключается по нативному протоколу к `clickhouse:9000`.
- У HTTP-порта 8123 отдельное назначение, проверка готовности.

При смене реквизитов действующей базы обновите их в ClickHouse и в DSN. [Официальный образ ClickHouse](https://hub.docker.com/_/clickhouse)

## Проверка подключения

```bash
docker compose exec -T clickhouse sh -c 'clickhouse-client --database "$CLICKHOUSE_DB" --query "SELECT currentDatabase(), currentUser()"'
```

Сравните имя базы и пользователя с DSN. Успешная проверка HTTP на `8123` ещё не подтверждает доступ с этими реквизитами по нативному протоколу.
