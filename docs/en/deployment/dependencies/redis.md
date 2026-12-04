# Redis

The `redis` container serves temporary Backend data and EMQX access rules. [Backups](/deployment/docker/backup-update) include durable data in PostgreSQL and ClickHouse.

Redis stores one-time login and Telegram linking codes, Grafana tickets, live notification streams, and MQTT rules. The Backend creates and updates rules and the broker checks them for publish and subscribe actions. Point `PU_REDIS_URL` and `PU_MQTT_REDIS_AUTH_URL` at the same Redis database using addresses reachable by their respective containers. [Backend environment](/deployment/env-variables/backend#databases).
