# Prometheus

`prometheus` collects [monitoring](/deployment/monitoring) data and serves it to the instance dashboard. `make_env.sh` generates `data/prometheus/prometheus.yml` from a template.

## Configuration check

After changing the template, generate the file again, check it and restart the service only if validation succeeds.

```bash
bash make_env.sh
docker compose exec -T prometheus promtool check config /etc/prometheus/prometheus.yml
docker compose restart prometheus
```

## Scrape targets

Request the target list from the Backend. Inspect `health` and `lastError` for each service.

```bash
docker compose exec -T backend wget -qO- http://prometheus:9090/api/v1/targets
```

| Target | Path | Interval |
| --- | --- | --- |
| `backend:5000` | `/api/v1/metrics` | 5 s |
| `emqx:18083` | `/api/v5/prometheus/stats` | 10 s |
| `logporter:9333` | `/metrics` | 15 s |
| `prometheus:9090` | `/metrics` | 15 s |

The Backend publishes metrics at `/api/v1/metrics` whenever it is running. The `pepeunit_federation_instances_by_version` metric reports the current version distribution.

## Retention and limits

The standard Compose limits are 15 days or 2 GB of retention, 60 seconds per query and up to 10 concurrent queries.

The `backup.sh` archive excludes Prometheus history. ClickHouse stores the instance resource history separately.
