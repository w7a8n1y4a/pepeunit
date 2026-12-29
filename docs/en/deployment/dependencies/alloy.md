# Alloy

The `alloy` container ships Docker logs from the Compose project to [Loki](/deployment/dependencies/loki). Its configuration is in `data/alloy/config.alloy`.

| Label | Purpose |
| --- | --- |
| `job` | Container name |
| `app="backend"` | Server events used in grouped search and the daily error report |
| `pepeunit_stack="true"` | Restricts Docker log searches to Pepeunit services |

The `alloy_data` volume stores read positions.

Alloy discovers containers through `/var/run/docker.sock` every 10 seconds and keeps those with the project label selected by `PEPEUNIT_LOG_COMPOSE_PROJECT`. Compose sets it from `COMPOSE_PROJECT_NAME`. Alloy pushes to `http://loki:3100/loki/api/v1/push` on the internal network.

## If no new entries appear

```bash
docker compose logs backend
docker compose logs --tail=100 alloy loki
```

If the first log contains new entries, check the second for delivery errors. Verify the project name and Alloy’s access to the Docker API.

Run `docker compose restart alloy` after editing `config.alloy`.
