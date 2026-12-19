# Prometheus

`prometheus` собирает данные для [мониторинга](/deployment/monitoring) и отдаёт их Dashboard инстанса. `make_env.sh` создаёт `data/prometheus/prometheus.yml` из шаблона.

| Цель | Путь | Интервал |
| --- | --- | --- |
| `backend:5000` | `/api/v1/metrics` | 5 с |
| `emqx:18083` | `/api/v5/prometheus/stats` | 10 с |
| `logporter:9333` | `/metrics` | 15 с |
| `prometheus:9090` | `/metrics` | 15 с |

Backend публикует метрики по адресу `/api/v1/metrics` в течение всего времени работы. Метрика `pepeunit_federation_instances_by_version` показывает текущее распределение версий.
