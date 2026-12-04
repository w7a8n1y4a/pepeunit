# Развёртывание Pepeunit 1.6.0

В этой инструкции Compose и шаблоны конфигурации берутся из `pepeunit_deploy`, а сервер и веб-клиент 1.6.0 собираются из исходников. Базовый `docker-compose.yml` в проверенной ревизии `7d37cd9` ссылается на образы 1.5.0. Дополнительный файл Compose задаёт сборки 1.6.0. Установите [Docker и Compose](/deployment/docker/install-docker).

Разместите три репозитория рядом. Используйте ревизию сервера с версией 1.6.0 в `Cargo.toml`, например `4d24abb3`, и клиент из этого выпуска документации. Если репозитории уже склонированы, проверьте пути `build.context`.

```bash
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy.git
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit_server.git
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit.git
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
| `PU_MQTT_SECURE`, `PU_MQTT_API_PORT` | Для локальной установки `False` и 18083. Для HTTPS API EMQX используйте `True` и [внешний прокси](/deployment/nginx#emqx-api-за-https) |
| `PU_SQLALCHEMY_DATABASE_URL` | Оставьте это имя для генератора Compose. Укажите `postgresql://user:password@postgres:5432/pepeunit` со своими реквизитами |
| `PU_CLICKHOUSE_DATABASE_URL` | Нативный DSN, например `clickhouse://admin:password@clickhouse:9000/default`. Задайте свой пароль |
| `PU_MQTT_USERNAME`, `PU_MQTT_PASSWORD`, `PU_GRAFANA_ADMIN_USER`, `PU_GRAFANA_ADMIN_PASSWORD` | Замените примеры на реквизиты вашего инстанса |
| `PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | При первой установке оставьте `<32-bit-key>`. Генератор создаст ключи и сохранит их в этом файле |

Оставьте `PU_APP_PREFIX=/pepeunit` и `PU_API_V1_PREFIX=/api/v1` для штатного клиента. Используйте [справочник переменных](/deployment/env-variables/backend) для дополнительных настроек.

## Файл Compose для 1.6

Сохраните рядом с `docker-compose.yml` файл `compose.1.6.yml`. Он передаёт серверу актуальное имя DSN PostgreSQL, использует внутренний адрес MQTT для DataPipe и готовит том Git-кэша средствами Alpine. Значение адреса Grafana берётся из сгенерированного `grafana.ini`.

```yaml
services:
  backend-cache-init:
    image: pepeunit-server:1.6.0-local
    pull_policy: never
    entrypoint: ["/bin/sh", "-ec"]
    command:
      - |
        cache="$${PU_SAVE_REPO_PATH:-repo_cache}"
        test ! -L "$$cache"
        mkdir -p "$$cache"
        find "$$cache" -exec chown -h 10001:10001 {} +
  backend:
    image: pepeunit-server:1.6.0-local
    pull_policy: never
    build:
      context: ../pepeunit_server
    environment:
      PU_POSTGRES_DATABASE_URL: ${PU_SQLALCHEMY_DATABASE_URL:?run make_env.py}
      PU_MQTT_INTERNAL_HOST: ${PU_MQTT_INTERNAL_HOST:-emqx}
      PU_MQTT_INTERNAL_PORT: ${PU_MQTT_INTERNAL_PORT:-1883}
      PU_LOGPORTER_URL: ${PU_LOGPORTER_URL:-http://logporter:9333}
    ports: !override
      - "127.0.0.1:5291:5000"
  frontend:
    image: pepeunit-client:1.6.0-local
    pull_policy: never
    build:
      context: ../pepeunit
      args:
        CLIENT_VERSION: "1.6.0"
    ports: !reset []
  grafana:
    environment:
      GF_SERVER_ROOT_URL: !reset null
    ports: !reset []
  postgres:
    ports: !reset []
  clickhouse:
    ports: !reset []
  redis:
    ports: !reset []
  prometheus:
    ports: !reset []
  logporter:
    ports: !reset []
  loki:
    ports: !reset []
```

[Правила объединения файлов Compose](https://docs.docker.com/reference/compose-file/merge/)

## Генерация конфигов

`make_env.py` создаёт `.env` для Compose и конфигурации Nginx, Prometheus и Grafana из шаблонов. После изменения параметров повторно запускайте генератор. Сохраните исходный файл настроек вместе с [бэкапом](/deployment/docker/backup-update).

## Порты

Базовая конфигурация публикует HTTP на 80, MQTT на 1883 и API брокера на 18083. С дополнительным файлом порт 5291 привязан к loopback, остальные внутренние HTTP-сервисы и базы работают в сети Compose. Для локального запуска оставьте доступ к брокеру и его API в сети инстанса. Для публичного запуска настройте [TLS-прокси](/deployment/nginx#nginx-reverse-proxy) и ограничьте доступ к порту управления брокером.

## Запуск

Выполните из каталога `pepeunit_deploy`. Сборка сервера и веб-клиента использует Dockerfile из их репозиториев и при первом запуске скачивает зависимости.

```bash
python3 make_env.py
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
docker compose config --quiet
docker compose build backend frontend
docker compose up -d
docker compose logs -f backend
```

Проверьте версию и портрет инстанса. В ответе должна быть версия `1.6.0`. Если запрос не проходит, проверьте логи Backend, доступность PostgreSQL, ClickHouse и EMQX, затем внешний маршрут к API.

```bash
curl -fsS http://127.0.0.1:5291/pepeunit
curl -fsS http://127.0.0.1:5291/pepeunit/api/v1/instances/current
```

## Регистрация и Owner

Откройте веб-клиент по адресу `PU_DOMAIN`, зарегистрируйте [аккаунт](/user/account) и сохраните приватный ключ. Узнайте UUID аккаунта.

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT uuid, login, role, create_datetime FROM users ORDER BY create_datetime DESC;"'
```

Подставьте UUID вместо `USER_UUID` и назначьте владельца.

```bash
docker compose exec backend /app/bin/pepeunit set-owner USER_UUID
```

Роль `Owner` одна на инстанс. При смене владельца прежний получает роль `User`. Откройте [настройки инстанса](/deployment/instance-settings) под назначенным аккаунтом.
