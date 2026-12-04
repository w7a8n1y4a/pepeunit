# Prometheus

`prometheus` собирает данные для [мониторинга](/deployment/monitoring) и отдаёт их Grafana. `make_env.py` создаёт `data/prometheus/prometheus.yml` из шаблона.

| Цель | Путь | Интервал |
| --- | --- | --- |
| `backend:5000` | `/pepeunit/metrics` | 5 с |
| `emqx:18083` | `/api/v5/prometheus/stats` | 10 с |
| `logporter:9333` | `/metrics` | 15 с |
| `prometheus:9090` | `/metrics` | 15 с |

Доступ к метрикам Backend управляется флагом `pu_ff_prometheus_enable`. [Настройки](/deployment/instance-settings#флаги).
