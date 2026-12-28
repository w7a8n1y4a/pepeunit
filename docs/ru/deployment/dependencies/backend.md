# Backend

## Backend в широком смысле

Инстанс использует Rust-сервер, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis) и MQTT-брокер [EMQX](/deployment/dependencies/emqx). [DataPipe](/deployment/dependencies/datapipe) входит в серверный процесс. Клиент, устройства, другие инстансы и внешние интеграции используют REST и MQTT.

## Backend-сервис

Сервер из `pepeunit_server` реализует REST, MQTT, операции с Git, обработку телеметрии и Telegram Bot. Swagger доступен по `/docs`. Чтобы узнать версию сервера, выполните `GET /api/v1/instance` с токеном пользователя в `x-auth-token` и прочитайте поле `version`. [REST API](/development-pepeunit/mechanics/api)

### Запуск из консоли

В `pepeunit_server` заполните `.env` на основе `.env_example`. Укажите адреса PostgreSQL, ClickHouse, Redis и EMQX, доступные с машины, на которой запускаете Backend.

По умолчанию сервер читает `./identity.pem` из рабочей папки процесса. При запуске через `make -C pepeunit_server start` это `pepeunit_server/identity.pem` рядом с `.env`. Другой путь задайте через `PU_FEDERATION_KEY_FILE` в окружении или `.env`.

При обновлении проверьте ключ до запуска `make federation-key` или сервера. Если есть `tmp/federation/identity.pem`, а `./identity.pem` отсутствует, выполните в `pepeunit_server` команду `mv -n tmp/federation/identity.pem ./identity.pem`. Флаг `-n` защищает от перезаписи. Сервер не ищет и не переносит старые ключи. При утрате ключа восстановите исходный файл из бэкапа.

Перед первым запуском выполните `make federation-key`. Команда собирает сервер и создаёт ключ нового инстанса или проверяет существующий.

```bash
make federation-key
./bin/pepeunit serve
```

`serve` только читает ключ. Для последующих запусков используйте `make start`. Сервер ждёт PostgreSQL, применяет SQL-миграции PostgreSQL и ClickHouse, настраивает брокер и запускает HTTP, DataPipe и фоновые задачи.

### Что где настраивается

[Переменные окружения](/deployment/env-variables/backend) задают адреса, ключи и параметры подключений до старта. [Настройки инстанса](/deployment/instance-settings) хранятся в PostgreSQL и редактируются владельцем. Серверный перезапуск из клиента пересоздаёт рабочие задачи в процессе Backend.

### Порты

Backend по умолчанию слушает на `0.0.0.0:5000`. Другой порт можно задать флагом `--port`. Если запросы принимает Nginx, укажите его IP во флаге `--trusted-proxy` и настройте передачу `X-Real-IP`. [Настройка Nginx](/deployment/nginx)
