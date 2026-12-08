# Backend

## Backend в широком смысле

Инстанс использует Rust-сервер, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis) и MQTT-брокер [EMQX](/deployment/dependencies/emqx). [DataPipe](/deployment/dependencies/datapipe) входит в серверный процесс. Клиент, устройства, другие инстансы и внешние интеграции используют REST и MQTT.

## Backend-сервис

Сервер из `pepeunit_server` реализует REST, MQTT, операции с Git, обработку телеметрии и Telegram Bot. Swagger доступен по `/docs`. `GET /api/v1` возвращает версию сервера, а `GET /api/v1/instance` — портрет локального инстанса. [REST API](/development-pepeunit/mechanics/api)

### Запуск из консоли

В каталоге `pepeunit_server` заполните `.env` на основе `.env_example`. Укажите адреса PostgreSQL, ClickHouse, Redis и EMQX, доступные с машины, на которой запускаете Backend.

```bash
make build
./bin/pepeunit serve
```

Сервер ждёт PostgreSQL, применяет SQL-миграции PostgreSQL и ClickHouse, настраивает брокер и запускает HTTP, DataPipe и фоновые задачи.

### Что где настраивается

[Переменные окружения](/deployment/env-variables/backend) задают адреса, ключи и параметры подключений до старта. [Настройки инстанса](/deployment/instance-settings) хранятся в PostgreSQL и редактируются владельцем. Серверный перезапуск из клиента пересоздаёт рабочие задачи в процессе Backend.

### Порты

Backend по умолчанию слушает на `0.0.0.0:5000`. Другой порт можно задать флагом `--port`. Если запросы принимает Nginx, укажите его IP во флаге `--trusted-proxy` и настройте передачу `X-Real-IP`. [Настройка Nginx](/deployment/nginx)
