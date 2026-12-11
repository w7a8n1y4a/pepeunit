# Prometheus

`prometheus` collects [monitoring](/deployment/monitoring) data and serves it to the instance dashboard. `make_env.py` generates `data/prometheus/prometheus.yml` from a template.

| Target | Path | Interval |
| --- | --- | --- |
| `backend:5000` | `/api/v1/metrics` | 5 s |
| `emqx:18083` | `/api/v5/prometheus/stats` | 10 s |
| `logporter:9333` | `/metrics` | 15 s |
| `prometheus:9090` | `/metrics` | 15 s |

The `pu_ff_prometheus_enable` flag controls Backend metrics access. [Instance settings](/deployment/instance-settings#flags).
