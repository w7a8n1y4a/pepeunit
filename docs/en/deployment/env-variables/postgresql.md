# PostgreSQL environment

`make_env.sh` extracts the settings from the `PU_POSTGRES_DATABASE_URL` DSN in the [settings file](/deployment/docker/deploy#settings-file).

For the standard stack use `postgresql://user:password@postgres:5432/pepeunit` with your own credentials.

Use a simple lowercase database name valid in unquoted SQL, such as `pepeunit`. The restore script uses this name in `DROP DATABASE` and `CREATE DATABASE`.

| Container variable | Purpose |
| --- | --- |
| `POSTGRES_USER` | User created at PostgreSQL initialization |
| `POSTGRES_PASSWORD` | User password from the DSN |
| `POSTGRES_DB` | Database name from the DSN |
| `POSTGRES_HOST_AUTH_METHOD` | Host authentication method at initialization. The checked Compose file sets `md5` |

## Changing credentials

When changing credentials for an existing database, update them in PostgreSQL and in the DSN. The image settings initialize a fresh volume. [Official image environment](https://hub.docker.com/_/postgres)

## If Compose asks you to run the generator

For `run bash make_env.sh` errors, check the connection URL in the owner file. Generate the environment and validate substitutions without printing secrets.

```bash
bash make_env.sh
docker compose config --quiet
```
