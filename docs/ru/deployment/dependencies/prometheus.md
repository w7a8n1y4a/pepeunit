# Prometheus

`prometheus` собирает данные для [мониторинга](/deployment/monitoring) и отдаёт их Dashboard инстанса. `make_env.sh` создаёт `data/prometheus/prometheus.yml` из шаблона.

## Проверка конфигурации

После изменения шаблона повторите генерацию, проверьте файл и перезапустите сервис только при успешной проверке.

```bash
bash make_env.sh
docker compose exec -T prometheus promtool check config /etc/prometheus/prometheus.yml
docker compose restart prometheus
```

## Цели сбора

Запросите список целей через Backend. Проверьте `health` и `lastError` для каждого сервиса.

```bash
docker compose exec -T backend wget -qO- http://prometheus:9090/api/v1/targets
```

| Цель | Путь | Интервал |
| --- | --- | --- |
| `backend:5000` | `/api/v1/metrics` | 5 с |
| `emqx:18083` | `/api/v5/prometheus/stats` | 10 с |
| `logporter:9333` | `/metrics` | 15 с |
| `prometheus:9090` | `/metrics` | 15 с |

Backend публикует метрики по адресу `/api/v1/metrics` в течение всего времени работы. Метрика `pepeunit_federation_instances_by_version` показывает текущее распределение версий.

## Хранение и лимиты

В штатном Compose предел хранения — 15 дней или 2 ГБ, таймаут запроса — 60 секунд, одновременно выполняется до 10 запросов.

История Prometheus не входит в `backup.sh`. Данные ресурсов инстанса в ClickHouse сохраняются отдельно.
