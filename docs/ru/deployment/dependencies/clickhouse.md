# ClickHouse

Контейнер `clickhouse` хранит логи аппаратов, исторические данные [DataPipe](/user/datapipe/datapipe) и измерения ресурсов. Том `clickhouse_data` подключён к `/var/lib/clickhouse`. Сервер использует нативный протокол на 9000 и применяет SQL-миграции при старте. HTTP-порт 8123 нужен проверке готовности в Compose. [Переменные ClickHouse](/deployment/env-variables/clickhouse).

Проверьте поддержку архитектуры и инструкций процессора для выбранного тега ClickHouse. Конфигурация Compose задаёт суточный срок хранения для перечисленных в `disable_system_logs.xml` системных журналов. Срок хранения логов Unit и телеметрии зависит от их политики и [настроек инстанса](/deployment/instance-settings). [Документация ClickHouse](https://clickhouse.com/docs/install)
