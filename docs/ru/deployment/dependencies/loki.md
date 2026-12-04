# Loki

Контейнер `loki` принимает журналы от [сборщика](/deployment/dependencies/promtail) и отдаёт их Grafana и Backend. В штатном `data/loki/local-config.yaml` логи хранятся 168 часов. Том `loki_data` не входит в [архив бэкапа](/deployment/docker/backup-update).

Сервер использует `PU_NOTIFICATION_LOKI_URL` для ежедневной сводки ошибок. Чтобы сводка находила серверные события, сохраняйте логи Backend в формате JSON и передавайте метку `app="backend"`. [Мониторинг](/deployment/monitoring).
