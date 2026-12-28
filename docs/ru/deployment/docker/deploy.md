# Развёртывание Pepeunit через Docker

Установите Docker и Compose. Стек из `pepeunit_deploy` запускает образы, указанные в `docker-compose.yml`. PostgreSQL и ClickHouse инициализируются в новых томах. [Установка Docker](/deployment/docker/install-docker)

Для Backend из исходников используйте [запуск из консоли](/deployment/dependencies/backend#запуск-из-консоли).

```bash
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy.git
cd pepeunit_deploy
```

## Файл настроек

Скопируйте `.env.local.example` в `.env.local` для локального инстанса. Для публичного инстанса используйте `.env.global.example` и `.env.global`. При наличии обоих файлов генератор выбирает `.env.local`.

```bash
cp .env.local.example .env.local
```

| Переменная | Значение |
| --- | --- |
| `PU_DOMAIN`, `PU_SECURE` | Доступный клиенту и контейнерам домен или IP без схемы. `False` для HTTP в локальной сети, `True` для HTTPS |
| `PU_MQTT_HOST`, `PU_MQTT_PORT` | Адрес и порт брокера для устройств. Для локальной установки используйте IP сервера и порт 1883 |
| `PU_POSTGRES_DATABASE_URL` | Укажите `postgresql://user:password@postgres:5432/pepeunit` со своими реквизитами |
| `PU_CLICKHOUSE_DATABASE_URL` | Нативный DSN, например `clickhouse://admin:password@clickhouse:9000/default`. Задайте свой пароль |
| `PU_MQTT_USERNAME`, `PU_MQTT_PASSWORD` | Замените примеры на реквизиты вашего инстанса |
| `PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | При первой установке оставьте `<32-bit-key>`. Генератор создаст ключи и сохранит их в этом файле |

API доступен по `/api/v1`, а Swagger — по `/docs`. Используйте [справочник переменных](/deployment/env-variables/backend) для дополнительных настроек.

## Генерация конфигов

Запустите `bash make_env.sh` на хосте перед первым стартом и после изменения настроек. Скрипт создаёт `.env` для Compose и конфигурации Nginx и Prometheus из шаблонов. Для проверки без записи файлов используйте `bash make_env.sh --dry-run`.

Скрипт создаёт приватный ключ инстанса `./identity.pem` рядом с `.env` или проверяет существующий. Если OpenSSL на хосте поддерживает ML-DSA-87, скрипт использует его. Иначе он однократно запускает `pepeunit federation-key` из образа Backend.

Для ключа федерации скрипт записывает в `.env` только путь `PU_FEDERATION_KEY_FILE=/app/identity.pem`. Compose подключает файл только к Backend в режиме чтения. `serve` не создаёт ключ. При утрате файла восстановите исходный ключ из [бэкапа](/deployment/docker/backup-update).

## Порты

Конфигурация публикует HTTP на 80, MQTT на 1883 и API брокера на `127.0.0.1:18083`. Backend, базы и сервисы мониторинга доступны по сети Compose. Для публичного запуска настройте [TLS-прокси](/deployment/nginx#nginx-reverse-proxy).

## Ресурсы контейнеров

[Настройки инстанса](/deployment/instance-settings#rest) задают режим и частоту REST-запросов. В Compose уже заданы пределы процессов и ротация журналов, лимиты соединений PostgreSQL и Redis, память Redis и хранение метрик Prometheus. В конфиге ClickHouse ограничены время запроса, память, объём чтения и результата.

Для жёсткого предела диска выделите отдельные тома или задайте квоты на хосте. Оставьте свободное место для WAL PostgreSQL, слияний ClickHouse и временных файлов экспорта.

## Запуск

Выполните из каталога `pepeunit_deploy`.

```bash
bash make_env.sh
docker compose config --quiet
docker compose up -d
docker compose logs -f backend
```

Проверьте состояние сервисов командой `docker compose ps` и откройте веб-клиент по адресу инстанса. Если клиент не подключается, проверьте логи Backend, доступность PostgreSQL, ClickHouse и EMQX, затем маршрут к API через Nginx.

## Регистрация и Owner

Откройте веб-клиент по адресу `PU_DOMAIN`, [создайте ключ и войдите на свой инстанс](/user/start). Сохраните приватный ключ. При первом входе инстанс зарегистрирует аккаунт с ролью `User`. Задайте и сохраните логин в [профиле](/user/account#профиль).

Следующие команды выполняет оператор с доступом к Docker на хосте инстанса. Из каталога `pepeunit_deploy` найдите UUID нужного аккаунта по логину. У аккаунта должен быть статус `Active`.

```bash
docker compose exec -T postgres sh -c 'psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT uuid, login, role, status FROM users ORDER BY create_datetime DESC;"'
```

Подставьте UUID вместо `USER_UUID`. Compose запустит подкоманду `set-owner` серверного бинарника внутри работающего контейнера `backend`.

```bash
docker compose exec -T backend /app/bin/pepeunit set-owner USER_UUID
```

При успехе команда выведет `Owner set:` с логином и UUID. Если у инстанса уже был владелец, он получит роль `User`. Перезагрузите веб-страницу или заново откройте приложение, чтобы клиент перечитал роль, затем откройте [настройки инстанса](/deployment/instance-settings).

При развёртывании через Compose назначение `Owner` доступно оператору с правом запуска команд в контейнере. Для [запуска из исходников](/deployment/dependencies/backend#запуск-из-консоли) используйте `./bin/pepeunit set-owner USER_UUID` из каталога `pepeunit_server` с окружением этого инстанса.
