# Переменные Backend

Переменные считываются при запуске сервера. Для Compose редактируйте [файл настроек](/deployment/docker/deploy#файл-настроек) и запускайте `bash make_env.sh`. При запуске из исходников используйте серверный `.env_example` как шаблон. Флаги и лимиты меняются через [настройки инстанса](/deployment/instance-settings).

## Адрес и запуск

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `PU_DOMAIN` | Обязательна | Домен или IP без схемы. Используется в ссылках, токенах и MQTT-адресах |
| `PU_SECURE` | `True` | При `True` публичные ссылки используют HTTPS. TLS завершается на прокси |

Сервер подключается к Git-хостингам и соседям напрямую по публичным адресам. Для опроса собственного адреса инстанса федерация допускает и частный адрес.

## Секретные ключи

| Переменная | Назначение |
| --- | --- |
| `PU_SECRET_KEY` | Обязательный ключ подписи токенов. Смена ключа аннулирует старые токены |
| `PU_ENCRYPT_KEY` | Ключ AES-GCM в Base64 для [хранения секретов](/development-pepeunit/mechanics/cipher). Оставьте существующий ключ при обновлении, чтобы сервер мог читать сохранённые значения |
| `PU_FEDERATION_KEY_FILE` | Путь к приватному ключу инстанса ML-DSA-87. По умолчанию `./identity.pem` относительно рабочей папки процесса. В Compose генератор задаёт `/app/identity.pem`. В `.env` указывайте только путь |

При новой установке `make_env.sh` заменяет `<32-bit-key>` ключом из 32 случайных байт в Base64 и сохраняет его в файл настроек.

## Базы данных

| Переменная | Назначение |
| --- | --- |
| `PU_POSTGRES_DATABASE_URL` | Обязательный DSN PostgreSQL, например `postgresql://user:password@postgres:5432/pepeunit` |
| `PU_CLICKHOUSE_DATABASE_URL` | Обязательный нативный DSN ClickHouse, например `clickhouse://admin:password@clickhouse:9000/default` |
| `PU_REDIS_URL` | Redis для сессий, уведомлений и MQTT. По умолчанию `redis://redis:6379/0` |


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

## Мониторинг

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `PU_DASHBOARD_PROMETHEUS_URL` | `http://prometheus:9090` | Источник метрик для Dashboard инстанса |
| `PU_NOTIFICATION_LOKI_URL` | `http://loki:3100` | Логи для Dashboard владельца и ежедневной сводки |
| `PU_HOST_PROC_ROOT` | `/proc` | Путь к счётчикам Linux-хоста. Штатный файл Compose использует `/host/proc` |

## Тестирование

Параметры `PU_TEST_API_E2E_*` и `PU_TEST_LOAD_*` описаны в [интеграционных](/development-pepeunit/tests/integration-test) и [нагрузочных](/development-pepeunit/tests/load-test) тестах.
