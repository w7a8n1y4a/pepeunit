# Переменные Backend

Переменные считываются при запуске сервера. Для Compose редактируйте [файл настроек](/deployment/docker/deploy#файл-настроек) и запускайте `make_env.py`. При запуске из исходников используйте серверный `.env_example` как шаблон. Флаги и лимиты меняются через [настройки инстанса](/deployment/instance-settings).

## Адрес и запуск

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `PU_DOMAIN` | Обязательна | Домен или IP без схемы. Используется в ссылках, токенах и MQTT-адресах |
| `PU_SECURE` | `True` | При `True` публичные ссылки используют HTTPS. TLS завершается на прокси |
| `PU_APP_PREFIX` | `/pepeunit` | Префикс Backend и Swagger |
| `PU_API_V1_PREFIX` | `/api/v1` | Префикс версии API после `PU_APP_PREFIX` |
| `PU_LISTEN_ADDR` | `0.0.0.0:5000` | Адрес и порт HTTP-сервера внутри контейнера |
| `PU_SAVE_REPO_PATH` | `repo_cache` | Каталог Git-кэша. В Compose путь относительно `/app` |

## Секретные ключи

| Переменная | Назначение |
| --- | --- |
| `PU_SECRET_KEY` | Обязательный ключ подписи токенов. Смена ключа аннулирует старые токены |
| `PU_ENCRYPT_KEY` | Ключ AES-GCM в Base64 для [хранения секретов](/development-pepeunit/mechanics/cipher). Оставьте существующий ключ при обновлении, чтобы сервер мог читать сохранённые значения |

При новой установке `make_env.py` заменяет `<32-bit-key>` ключом из 32 случайных байт в Base64 и сохраняет его в файл настроек.

## Базы данных

| Переменная | Назначение |
| --- | --- |
| `PU_POSTGRES_DATABASE_URL` | Обязательный DSN PostgreSQL, например `postgresql://user:password@postgres:5432/pepeunit` |
| `PU_CLICKHOUSE_DATABASE_URL` | Обязательный нативный DSN ClickHouse, например `clickhouse://admin:password@clickhouse:9000/default` |
| `PU_REDIS_URL` | Redis для сессий, уведомлений и MQTT. По умолчанию `redis://redis:6379/0` |

В проверенной версии `pepeunit_deploy` генератор читает PostgreSQL DSN из прежней переменной `PU_SQLALCHEMY_DATABASE_URL`. [Файл Compose для 1.6](/deployment/docker/deploy#файл-compose-для-16) передаёт это значение Rust-серверу под именем `PU_POSTGRES_DATABASE_URL`. `PU_WORKER_COUNT` и `PU_PROMETHEUS_MULTIPROC_DIR` относятся к прежней реализации.

## EMQX

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `PU_MQTT_HOST` | Обязательна | Адрес брокера для устройств и имя хоста API управления |
| `PU_MQTT_PORT` | `1883` | MQTT-порт для устройств |
| `PU_MQTT_SECURE` | `True` | HTTPS для API управления на порту 443 при `True`. При `False` используется HTTP |
| `PU_MQTT_API_PORT` | `18083` | Порт API управления в режиме HTTP |
| `PU_MQTT_INTERNAL_HOST` | `emqx` | Хост MQTT для подключения сервера |
| `PU_MQTT_INTERNAL_PORT` | Значение `PU_MQTT_PORT` | Внутренний порт MQTT. Пример Compose закрепляет `1883` |
| `PU_MQTT_USERNAME`, `PU_MQTT_PASSWORD` | Обязательны | Реквизиты администратора брокера для настройки EMQX |
| `PU_MQTT_REDIS_AUTH_URL` | Значение `PU_REDIS_URL` | Адрес той же базы Redis со стороны EMQX |

## Grafana и мониторинг

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `PU_GRAFANA_ADMIN_USER`, `PU_GRAFANA_ADMIN_PASSWORD` | Пусто | Администратор Grafana, нужен для встроенной интеграции |
| `PU_LOGPORTER_URL` | `http://logporter:9333` | Источник метрик контейнеров для истории ресурсов |
| `PU_NOTIFICATION_LOKI_URL` | `http://loki:3100` | Источник серверных логов для ежедневной сводки |

## Тестирование

Параметры `PU_TEST_API_E2E_*` и `PU_TEST_LOAD_*` описаны в [интеграционных](/development-pepeunit/tests/integration-test) и [нагрузочных](/development-pepeunit/tests/load-test) тестах.
