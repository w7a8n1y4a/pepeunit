# Переменные ClickHouse

`make_env.py` извлекает `CLICKHOUSE_USER`, `CLICKHOUSE_PASSWORD` и `CLICKHOUSE_DB` из `PU_CLICKHOUSE_DATABASE_URL`. Укажите пользователя, пароль и базу в [файле настроек](/deployment/docker/deploy#файл-настроек).

В Compose сервер подключается по нативному протоколу к `clickhouse:9000`. У HTTP-порта 8123 отдельное назначение, проверка готовности. При смене реквизитов действующей базы обновите их в ClickHouse и в DSN. [Официальный образ ClickHouse](https://hub.docker.com/_/clickhouse)
