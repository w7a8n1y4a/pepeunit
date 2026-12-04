# Переменные PostgreSQL

`make_env.py` извлекает параметры из DSN в [файле настроек](/deployment/docker/deploy#файл-настроек). В базовом Compose DSN называется `PU_SQLALCHEMY_DATABASE_URL`, а серверу 1.6 передаётся как `PU_POSTGRES_DATABASE_URL`.

| Переменная контейнера | Назначение |
| --- | --- |
| `POSTGRES_USER` | Пользователь при инициализации PostgreSQL |
| `POSTGRES_PASSWORD` | Пароль пользователя из DSN |
| `POSTGRES_DB` | Имя базы из DSN |
| `POSTGRES_HOST_AUTH_METHOD` | Метод аутентификации хостов при инициализации. В проверенном Compose задан `md5` |

При смене реквизитов существующей базы обновите их в PostgreSQL и в DSN. Параметры образа инициализируют новый том. [Переменные официального образа](https://hub.docker.com/_/postgres)
