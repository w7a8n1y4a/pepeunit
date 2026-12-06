# Бэкапы и обновление

## Работа с бэкапами

`backup.sh` из репозитория развёртывания сохраняет дамп PostgreSQL, архив ClickHouse, том Grafana и файл настроек с ключами. Записи DataPipe попадают в бэкап после записи в базы. Данные Redis, EMQX и Loki в архив не входят. Храните архив вместе с ревизиями Compose, сервера и клиента, поскольку имя архива отражает версию только при доступном API.

### Создание бэкапа

Запустите из каталога `pepeunit_deploy` при работающих базах. Пользователю нужен доступ к Docker. Архив появится в `backups/`.

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
bash backup.sh backup
```

### Восстановление из бэкапа

Используйте файлы Compose вашей установки и соберите локальные образы из ревизий, сохранённых вместе с бэкапом. Подставьте имя архива вместо `ARCHIVE.tar`.

:::danger
`restore` останавливает стек, заменяет файлы настроек, пересоздаёт тома активной конфигурации Compose и восстанавливает базы. Сначала сохраните данные текущей установки. Для проверки используйте отдельную среду с Docker, чтобы фиксированные имена контейнеров не пересекались с рабочей установкой.
:::

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
bash backup.sh restore backups/ARCHIVE.tar
```

После восстановления проверьте версию и портрет, вход аккаунта, доступ к репозиториям, состояние Unit и данные DataPipe.

## Обновление

Сначала создайте бэкап. Обновите исходники сервера, клиента и развёртывания вместе и проверьте шаблоны конфигурации. Обновите тег локальной сборки и `CLIENT_VERSION` при смене номера версии. Сервер применит SQL-миграции при старте.

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml
python3 make_env.py
docker compose build backend frontend
docker compose up -d --force-recreate backend frontend nginx prometheus grafana
docker compose ps
```
