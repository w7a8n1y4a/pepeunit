# Переменные PostgreSQL

`make_env.sh` извлекает параметры из `PU_POSTGRES_DATABASE_URL` в [файле настроек](/deployment/docker/deploy#файл-настроек).

Для штатного стека используйте формат `postgresql://user:password@postgres:5432/pepeunit`. Замените логин и пароль.

Выберите простое имя базы в нижнем регистре, пригодное для SQL без кавычек, например `pepeunit`. Скрипт восстановления использует это имя в `DROP DATABASE` и `CREATE DATABASE`.

| Переменная контейнера | Назначение |
| --- | --- |
| `POSTGRES_USER` | Пользователь при инициализации PostgreSQL |
| `POSTGRES_PASSWORD` | Пароль пользователя из DSN |
| `POSTGRES_DB` | Имя базы из DSN |
| `POSTGRES_HOST_AUTH_METHOD` | Метод аутентификации хостов при инициализации. В проверенном Compose задан `md5` |

## Смена реквизитов

При смене реквизитов существующей базы обновите их в PostgreSQL и в DSN. Параметры образа инициализируют новый том. [Переменные официального образа](https://hub.docker.com/_/postgres)

## Если Compose просит запустить генератор

При ошибке `run bash make_env.sh` проверьте строку подключения в файле владельца. Сгенерируйте окружение и проверьте подстановку без вывода секретов.

```bash
bash make_env.sh
docker compose config --quiet
```
