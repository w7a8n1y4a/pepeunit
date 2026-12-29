# Loki

Контейнер `loki` принимает журналы от [сборщика](/deployment/dependencies/alloy) и отдаёт их серверу.

- В штатном `data/loki/local-config.yaml` логи хранятся 168 часов. Диапазон одного запроса ограничен 168 часами.
- Том `loki_data` не входит в [архив бэкапа](/deployment/docker/backup-update).

Сервер использует `PU_NOTIFICATION_LOKI_URL` для ежедневной сводки ошибок. Чтобы сводка находила серверные события, сохраняйте логи Backend в формате JSON и передавайте метку `app="backend"`. [Мониторинг](/deployment/monitoring).

Порт `3100` остаётся внутри Compose. В штатной конфигурации `auth_enabled: false`.

## Проверка готовности

Запросите статус Loki из контейнера Backend.

```bash
docker compose exec -T backend wget -qO- http://loki:3100/ready
```

При ошибке проверьте `docker compose logs --tail=100 loki alloy` и свободное место в `loki_data`.
