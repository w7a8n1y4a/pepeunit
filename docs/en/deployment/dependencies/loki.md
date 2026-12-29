# Loki

The `loki` container receives logs from the [collector](/deployment/dependencies/alloy) and serves them to the server.

- The standard `data/loki/local-config.yaml` retains logs for 168 hours. One query can span at most 168 hours.
- The `loki_data` volume is outside the [backup archive](/deployment/docker/backup-update).

The server uses `PU_NOTIFICATION_LOKI_URL` for the daily error report. Keep Backend logs in JSON format and send the `app="backend"` label so the report can find server events. [Monitoring](/deployment/monitoring).

Keep port `3100` inside Compose. The default configuration sets `auth_enabled: false`.

## Readiness check

Request Loki’s status from the Backend container.

```bash
docker compose exec -T backend wget -qO- http://loki:3100/ready
```

On failure check `docker compose logs --tail=100 loki alloy` and free space in `loki_data`.
