# Loki

The `loki` container receives logs from the [collector](/deployment/dependencies/promtail) and serves them to Grafana and the Backend. The standard `data/loki/local-config.yaml` retains logs for 168 hours. The `loki_data` volume is outside the [backup archive](/deployment/docker/backup-update).

The server uses `PU_NOTIFICATION_LOKI_URL` for the daily error report. Keep Backend logs in JSON format and send the `app="backend"` label so the report can find server events. [Monitoring](/deployment/monitoring).
