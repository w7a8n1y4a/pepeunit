# ClickHouse

Контейнер `clickhouse` хранит историю DataPipe, включая пакеты с выходов `log`, и измерения ресурсов. Том `clickhouse_data` подключён к `/var/lib/clickhouse`. Сервер использует нативный протокол на 9000 и применяет SQL-миграции при старте. HTTP-порт 8123 нужен проверке готовности в Compose. [Переменные ClickHouse](/deployment/env-variables/clickhouse).

Проверьте поддержку архитектуры и инструкций процессора для выбранного тега ClickHouse. Конфигурация Compose задаёт суточный срок хранения для перечисленных в `disable_system_logs.xml` системных журналов. Срок хранения данных DataPipe определяется политикой каждого IO. [Политики DataPipe](/user/datapipe/datapipe#processing_policy), [документация ClickHouse](https://clickhouse.com/docs/install).
