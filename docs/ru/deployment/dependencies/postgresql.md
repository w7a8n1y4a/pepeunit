# PostgreSQL

Контейнер `postgres` хранит данные в томе `postgres_data`. [Переменные PostgreSQL](/deployment/env-variables/postgresql).

Здесь лежат аккаунты, репозитории, аппараты, их IO, связи, права, конфигурации DataPipe, последние значения `LastValue`, панели, уведомления и настройки инстанса. Секреты репозиториев и устройств хранятся в [шифрованном виде](/development-pepeunit/mechanics/cipher).

Контейнер создаёт базу из параметров образа, а Backend 1.6 применяет SQL-миграции при старте. В проверенном Compose используется PostgreSQL 18 с томом на `/var/lib/postgresql`. Для смены основной версии PostgreSQL нужен перенос совместимым инструментом. [Бэкапы и обновление](/deployment/docker/backup-update).
