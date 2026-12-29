# Redis

The `redis` container serves temporary Backend data and EMQX access rules. [Backups](/deployment/docker/backup-update) include durable data in PostgreSQL and ClickHouse.

Redis stores one-time login and Telegram linking codes, live notification streams, and MQTT rules. The Backend creates and updates rules and the broker checks them for publish and subscribe actions.

Point `PU_REDIS_URL` and `PU_MQTT_REDIS_AUTH_URL` at the same Redis database using addresses reachable by their respective containers. [Backend environment](/deployment/env-variables/backend#databases).

## Checking memory and connectivity

Compose sets `maxmemory 256mb`, `noeviction` and `maxclients 1024`.

```bash
docker compose exec -T redis redis-cli PING
docker compose exec -T redis redis-cli INFO memory
```

A `PONG` response confirms connectivity. For write errors check the `INFO memory` output. Under `noeviction` Redis rejects new writes when it runs out of memory.

:::warning
Flushing Redis interrupts MQTT rules and one-time codes.
:::
