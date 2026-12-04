# PostgreSQL environment

`make_env.py` extracts the settings from the DSN in the [settings file](/deployment/docker/deploy#settings-file). The base Compose setup calls it `PU_SQLALCHEMY_DATABASE_URL` and passes it to server 1.6 as `PU_POSTGRES_DATABASE_URL`.

| Container variable | Purpose |
| --- | --- |
| `POSTGRES_USER` | User created at PostgreSQL initialization |
| `POSTGRES_PASSWORD` | User password from the DSN |
| `POSTGRES_DB` | Database name from the DSN |
| `POSTGRES_HOST_AUTH_METHOD` | Host authentication method at initialization. The checked Compose file sets `md5` |

When changing credentials for an existing database, update them in PostgreSQL and in the DSN. The image settings initialize a fresh volume. [Official image environment](https://hub.docker.com/_/postgres)
