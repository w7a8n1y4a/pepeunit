# Logporter

Контейнер `logporter` собирает метрики контейнеров через Docker API. Prometheus опрашивает `http://logporter:9333/metrics` для графиков Docker в Dashboard инстанса.

:::warning
В Compose подключён сокет `/var/run/docker.sock`. Доступ к нему даёт широкие возможности управления хостом. Используйте доверенный образ и оставьте порт `9333` внутри сети Compose.
:::

## Если пустует только вкладка Docker

```bash
docker compose ps -a logporter
docker compose logs --tail=100 logporter
```

В [Prometheus](/deployment/dependencies/prometheus) проверьте цель `logporter:9333`. Для текстовых журналов используется [Alloy](/deployment/dependencies/alloy).
