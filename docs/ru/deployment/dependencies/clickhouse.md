# ClickHouse

Контейнер `clickhouse` хранит историю DataPipe, включая пакеты с выходов `log`, и измерения ресурсов. Том `clickhouse_data` подключён к `/var/lib/clickhouse`.

- Сервер использует нативный протокол на 9000 и применяет SQL-миграции при старте.
- HTTP-порт 8123 нужен проверке готовности в Compose. [Переменные ClickHouse](/deployment/env-variables/clickhouse).

Проверьте поддержку архитектуры и инструкций процессора для выбранного тега ClickHouse.

## Хранение данных

- Конфигурация Compose задаёт суточный срок хранения для перечисленных в `disable_system_logs.xml` системных журналов.
- Срок хранения данных DataPipe определяется политикой каждого IO. [Политики DataPipe](/user/datapipe/datapipe#processing_policy), [документация ClickHouse](https://clickhouse.com/docs/install).
- Для [расчёта расходов](/development-pepeunit/mechanics/billing) сервер хранит счётчики локальных и внешних сообщений в `unit_io_resources_aggregation` и почасовые снимки объёма данных в `unit_io_storage_hours`. Для обеих таблиц задан TTL 90 дней.

## Лимиты запросов

Профиль `default` в `data/clickhouse/query_limits.xml` ограничивает запрос 120 секундами, 1 ГиБ памяти, 2 ГиБ чтения и 64 МиБ результата.

- При превышении лимита сузьте период выгрузки или выберите меньше топиков.
- Проверьте `docker compose logs --tail=100 clickhouse backend` и свободное место в томе перед созданием [копии](/deployment/docker/backup-update).
