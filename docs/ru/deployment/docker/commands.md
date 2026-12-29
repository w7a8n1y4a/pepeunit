# Полезные команды

Команды выполняются из `pepeunit_deploy` для [стека Compose](/deployment/docker/deploy).

Используйте тот же проект и набор файлов Compose, с которыми запускали инстанс. Если для HTTPS добавили `compose.public.yml`, задайте `export COMPOSE_FILE=docker-compose.yml:compose.public.yml` в текущей оболочке.

## Состояние и журналы

Чтобы закончить просмотр журнала в режиме `-f` и перейти к следующей команде, нажмите Ctrl+C.

```bash
docker compose ps
docker compose logs --tail=100 -f backend
docker compose images backend frontend
```

## Проверка конфигурации

Для быстрой проверки посмотрите теги образов, остановленные контейнеры, версию работающего сервера и синтаксис Nginx. `config --quiet` при успехе ничего не выводит. Полный вывод `config` может содержать пароли.

```bash
docker compose config --quiet
docker compose config --images
docker compose ps -a
docker compose exec -T backend /app/bin/pepeunit --version
docker compose exec -T nginx nginx -t
```

## Остановка и применение настроек

| Задача | Команда |
| --- | --- |
| Временно остановить контейнеры | `docker compose stop`, затем `docker compose start` |
| Перезапустить с прежним окружением | `docker compose restart` |
| Остановить и удалить контейнеры стека | `docker compose down`. Для запуска выполните `docker compose up -d` |
| Изменить окружение | Отредактируйте файл владельца. Создайте новый `.env` командой `bash make_env.sh` и примените его через `docker compose up -d` [как при обновлении](/deployment/docker/backup-update#обновление) |

:::danger
Команда `docker compose down -v` удаляет тома с данными. Для обычной остановки опустите `-v`.
:::

## Доступ к контейнерам

Для интерактивного доступа к Backend используйте `docker compose exec backend sh`. Запросы к базам можно запускать из их контейнеров.

Первая команда открывает `psql`. Выйдите через `\q` перед запуском второй.

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose exec -T clickhouse clickhouse-client --query 'SHOW TABLES'
```

Для назначения владельца используйте [`set-owner`](/deployment/docker/deploy#регистрация-и-owner).
