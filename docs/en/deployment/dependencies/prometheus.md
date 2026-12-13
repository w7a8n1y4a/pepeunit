# Prometheus

`prometheus` collects [monitoring](/deployment/monitoring) data and serves it to the instance dashboard. `make_env.py` generates `data/prometheus/prometheus.yml` from a template.

| Target | Path | Interval |
| --- | --- | --- |
| `backend:5000` | `/api/v1/metrics` | 5 s |
| `emqx:18083` | `/api/v5/prometheus/stats` | 10 s |
| `logporter:9333` | `/metrics` | 15 s |
| `prometheus:9090` | `/metrics` | 15 s |

The Backend publishes metrics at `/api/v1/metrics` whenever it is running. The `pepeunit_federation_instances_by_version` metric reports the current version distribution.
