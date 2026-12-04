# Backend

## Backend в широком смысле

Инстанс использует Rust-сервер, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis) и MQTT-брокер [EMQX](/deployment/dependencies/emqx). [DataPipe](/deployment/dependencies/datapipe) входит в серверный процесс. Клиент, устройства, другие инстансы и внешние интеграции используют REST и MQTT.

## Backend-сервис

Контейнер `backend` запускает `/app/bin/pepeunit serve` из исходников `pepeunit_server`. Сервер реализует [REST API](/development-pepeunit/mechanics/api), MQTT, операции с Git, обработку телеметрии и Telegram Bot. Swagger доступен по `/pepeunit/docs`, версия по `/pepeunit`, портрет инстанса по `/pepeunit/api/v1/instances/current`.

### Запуск контейнера

Сервер ждёт PostgreSQL, применяет SQL-миграции PostgreSQL и ClickHouse, настраивает брокер и запускает HTTP, DataPipe и фоновые задачи. В [развёртывании 1.6](/deployment/docker/deploy) контейнер запускается с UID 10001, а `backend-cache-init` готовит том Git-кэша.

### Что где настраивается

[Переменные окружения](/deployment/env-variables/backend) задают адреса, ключи и параметры подключений до старта. [Настройки инстанса](/deployment/instance-settings) хранятся в PostgreSQL и редактируются владельцем. Серверный перезапуск из клиента пересоздаёт рабочие задачи внутри контейнера.

### Тома и порты

`backend` слушает порт 5000. Пример Compose публикует его на `127.0.0.1:5291` для локальной диагностики, вход для клиентов даёт [Nginx](/deployment/nginx). Том `backend_repo_cache` хранит Git-копии репозиториев.
