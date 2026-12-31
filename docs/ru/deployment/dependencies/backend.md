# Backend

## Backend в широком смысле

Инстанс использует Rust-сервер, [PostgreSQL](/deployment/dependencies/postgresql), [ClickHouse](/deployment/dependencies/clickhouse), [Redis](/deployment/dependencies/redis) и MQTT-брокер [EMQX](/deployment/dependencies/emqx). [DataPipe](/deployment/dependencies/datapipe) входит в серверный процесс.

- Веб-клиент и нативные приложения используют REST, аппараты используют REST и MQTT.
- Обмен инстансов идёт по [gRPC](/development-pepeunit/mechanics/federation#grpc).

## Backend-сервис

Сервер из `pepeunit_server` реализует REST, MQTT, операции с Git, обработку телеметрии и Telegram Bot.

Сервер также [учитывает сообщения и хранение](/development-pepeunit/mechanics/billing). При включённом биллинге фоновые задачи рассчитывают ставки, закрывают расчётные часы и проверяют [пополнения в Ethereum](/deployment/instance-settings#приём-eth). Отдельный контейнер для оплаты не нужен.

| Задача | Как выполнить |
| --- | --- |
| Открыть документацию | Swagger на `/docs`, схема на `/api/v1/openapi.json`. [REST API](/development-pepeunit/mechanics/api) |
| Узнать версию через API | Чтобы узнать версию сервера, выполните `GET /api/v1/instance` с токеном пользователя в `x-auth-token` и прочитайте поле `version`. |
| Проверить версию без сессии | `./bin/pepeunit --version` на хосте или `docker compose exec -T backend /app/bin/pepeunit --version` в Compose |

### Запуск из консоли

#### 1. Подготовьте окружение и инструменты

В `pepeunit_server` заполните `.env` на основе `.env_example`. Укажите адреса PostgreSQL, ClickHouse, Redis и EMQX, доступные с машины, на которой запускаете Backend.

Для сборки нужны Make, Rust по `rust-toolchain.toml`, компоновщик, `strip` и компилятор Protocol Buffers (`protoc`). При сборке Cargo генерирует код gRPC из `src/interface_adapters/federation/federation.proto`. Проверьте инструменты и загрузите зависимости.

```bash
cargo --version
protoc --version
make install
```

#### 2. Задайте ключи

Задайте собственные секреты. При ручном запуске `serve` читает переменные из окружения и `.env`. Шаблон `<32-bit-key>` умеет заменять генератор развёртывания.

Для локального ключа шифрования можно получить 32 случайных байта командой `openssl rand -base64 32`. Создайте отдельное значение для каждой переменной.

По умолчанию сервер читает `./identity.pem` из рабочей папки процесса. При запуске через `make -C pepeunit_server start` это `pepeunit_server/identity.pem` рядом с `.env`. Другой путь задайте через `PU_FEDERATION_KEY_FILE` в окружении или `.env`.

:::warning
При обновлении проверьте ключ до запуска `make federation-key` или сервера.

Если есть `tmp/federation/identity.pem`, а `./identity.pem` отсутствует, выполните в `pepeunit_server` команду `mv -n tmp/federation/identity.pem ./identity.pem`. Флаг `-n` защищает от перезаписи.

Сервер не ищет и не переносит старые ключи. При утрате ключа восстановите исходный файл из бэкапа.
:::

#### 3. Проверьте ключ и запустите сервер

Перед первым запуском выполните `make federation-key`. Команда собирает сервер и создаёт ключ нового инстанса или проверяет существующий.

```bash
make federation-key
./bin/pepeunit serve
```

`serve` только читает ключ. Для последующих запусков используйте `make start`. Сервер ждёт PostgreSQL, применяет SQL-миграции PostgreSQL и ClickHouse, настраивает брокер и запускает HTTP, DataPipe и фоновые задачи.

- Для готового бинарника можно указать путь явно, например `./bin/pepeunit federation-key ./identity.pem`. Команда сообщит `Created` или `Kept`.
- При ошибке чтения проверьте рабочую папку процесса, права и `PU_FEDERATION_KEY_FILE`. Если ключ повреждён, восстановите его до запуска миграций.

### Что где настраивается

- [Переменные окружения](/deployment/env-variables/backend) задают адреса, ключи и параметры подключений до старта.
- [Настройки инстанса](/deployment/instance-settings) хранятся в PostgreSQL и редактируются владельцем.
- Серверный перезапуск из клиента пересоздаёт рабочие задачи в процессе Backend.

### Порты

Backend по умолчанию слушает на `0.0.0.0:5000`. Другой порт можно задать флагом `--port`.

- Если запросы принимает Nginx, укажите его IP во флаге `--trusted-proxy` и настройте передачу `X-Real-IP`. [Настройка Nginx](/deployment/nginx)
- gRPC и HTTP принимаются на одном порту. Сохраните путь `/pepeunit.federation.v1.Federation/` и передавайте поток по HTTP/2.
- Для запуска вне Compose укажите адрес API EMQX через `--mqtt-management-origin` и доступный из EMQX адрес Backend через `--mqtt-auth-origin`, если они отличаются от публичных адресов.
