# Alloy

Контейнер `alloy` передаёт журналы Docker из проекта Compose в [Loki](/deployment/dependencies/loki). Конфигурация находится в `data/alloy/config.alloy`.

| Метка | Что показывает |
| --- | --- |
| `job` | Имя контейнера |
| `app="backend"` | Записи сервера для группировки при поиске и ежедневной сводки ошибок |
| `pepeunit_stack="true"` | Журналы Docker только для сервисов Pepeunit |

В томе `alloy_data` хранятся позиции чтения.

Alloy обнаруживает контейнеры через `/var/run/docker.sock` каждые 10 секунд и оставляет контейнеры с меткой проекта из `PEPEUNIT_LOG_COMPOSE_PROJECT`. Compose задаёт её из `COMPOSE_PROJECT_NAME`. Адрес отправки в штатной сети — `http://loki:3100/loki/api/v1/push`.

## Если в панели нет новых записей

```bash
docker compose logs backend
docker compose logs --tail=100 alloy loki
```

Если в первом журнале есть новые записи, проверьте ошибки доставки во втором, имя проекта и доступ Alloy к Docker API.

После изменения `config.alloy` выполните `docker compose restart alloy`.
