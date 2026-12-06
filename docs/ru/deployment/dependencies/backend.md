# Backend

## Backend в широком смысле

Инстанс использует Rust-сервер, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis) и MQTT-брокер [EMQX](/deployment/dependencies/emqx). [DataPipe](/deployment/dependencies/datapipe) входит в серверный процесс. Клиент, устройства, другие инстансы и внешние интеграции используют REST и MQTT.

## Backend-сервис

Контейнер `backend` запускает `/app/bin/pepeunit serve` из исходников `pepeunit_server`. Сервер реализует REST, MQTT, операции с Git, обработку телеметрии и Telegram Bot. Swagger доступен по `/pepeunit/docs`. Портрет инстанса по `/pepeunit/api/v1/instances/current` содержит версию сервера. [REST API](/development-pepeunit/mechanics/api)

### Запуск контейнера

Сервер ждёт PostgreSQL, применяет SQL-миграции PostgreSQL и ClickHouse, настраивает брокер и запускает HTTP, DataPipe и фоновые задачи. [Развёртывание](/deployment/docker/deploy)

### Что где настраивается

[Переменные окружения](/deployment/env-variables/backend) задают адреса, ключи и параметры подключений до старта. [Настройки инстанса](/deployment/instance-settings) хранятся в PostgreSQL и редактируются владельцем. Серверный перезапуск из клиента пересоздаёт рабочие задачи внутри контейнера.

### Порты

`backend` по умолчанию слушает на `0.0.0.0:5000`. Пример Compose публикует его на `127.0.0.1:5291` для локальной диагностики. Запросы клиентов принимает Nginx. [Настройка Nginx](/deployment/nginx)
