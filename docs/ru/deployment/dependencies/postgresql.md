# PostgreSQL

Контейнер `postgres` хранит данные в томе `postgres_data`. [Переменные PostgreSQL](/deployment/env-variables/postgresql).

Здесь лежат аккаунты, репозитории, аппараты, их IO, связи, карточки соседей, настройки профиля, конфигурации DataPipe, последние значения `LastValue`, панели, уведомления и настройки инстанса. Секреты репозиториев и устройств хранятся в [шифрованном виде](/development-pepeunit/mechanics/cipher).

## Инициализация и обновление

Контейнер создаёт базу из параметров образа, а Backend 1.7 применяет SQL-миграции при старте. В Compose закреплена версия PostgreSQL 18.7, том подключён к `/var/lib/postgresql`.

Для смены основной версии PostgreSQL нужен перенос совместимым инструментом. [Бэкапы и обновление](/deployment/docker/backup-update).

## Проверка подключения

Проверьте готовность сервера и вход в нужную базу из контейнера.

```bash
docker compose exec -T postgres sh -c 'pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose exec -T postgres sh -c 'psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT current_database(), current_user;"'
```

:::warning
Если база готова, а Backend сообщает об ошибке миграции, проверьте первую ошибку SQL в журнале сервера и права пользователя на изменение схемы. Сохраните том и резервную копию.
:::
