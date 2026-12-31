# Instance monitoring

After signing in, open Federation to see the instances known to the favorite server, their versions and latest poll results. Open the selected server’s card to inspect its own health.

- [Prometheus](/deployment/dependencies/prometheus) scrapes server, broker, and [Logporter](/deployment/dependencies/logporter) container metrics.
- [Alloy](/deployment/dependencies/alloy) sends logs to [Loki](/deployment/dependencies/loki) for the owner dashboard and daily error report.

## Monitoring dashboard

Administrators and the owner can open **Dashboard** from the instance card.

- The **Backend** tab shows full-width HTTP and MQTT charts.
- The **Docker** tab shows current values in tiles and per-container heatmaps for CPU, RAM, network traffic, and disk I/O.
- The **EMQX** tab shows the current broker counters and plots received messages per second.

A table beside each chart shows the median, last, maximum, and minimum for each series. Select a column heading to sort the series. Duration values in these tables are in milliseconds.

Use the controls beside the tabs to select a range from 5 minutes to 7 days and an automatic refresh interval. By default, the dashboard shows the last hour and refreshes the active metrics or logs tab every 5 seconds.

[DataPipe dashboards](/user/dashboards) open from the Dashboards section.

## Logs for the owner

The owner can open **Logs**, select a container by name, and filter entries by level or text. All levels are included by default.

- Full log shows the most recent matching entries in chronological order.
- Grouped view counts matching messages with the same text over the selected period.
- A traceback opens in a separate viewer with a copy action.

## Resource sampling

The server samples [instance resources](/deployment/instance-settings#resources) once a minute and stores the history in ClickHouse. CPU, memory, and network counters come directly from the Linux host. PostgreSQL and ClickHouse report their own database sizes.

- When the server runs directly on Linux, it reads `/proc`.
- The supplied Compose file mounts `/proc/stat`, `/proc/meminfo`, and `/proc/1/net/{dev,route,ipv6_route}` from the Linux machine running Docker. These mounts are read-only and appear under `/host/proc` in the container.
- If the host kernel has no `/proc/1/net/ipv6_route`, omit that mount from your Compose file.

Select external interfaces in [instance settings](/deployment/instance-settings#resources).

To [calculate the load multiplier](/development-pepeunit/mechanics/billing), the server uses minute samples from ClickHouse and excludes those marked as calibration. For missing samples, check access to Linux counters and the databases. Search Backend logs for `Cannot collect instance resources` and `Cannot close billing hour`. If recording a minute multiplier fails, the server tries to reconstruct it from samples at the end of the hour.

## Dashboard data sources

- The dashboard reads metrics through `PU_DASHBOARD_PROMETHEUS_URL` and reports when Prometheus data is unavailable.
- It reads logs through `PU_NOTIFICATION_LOKI_URL`.

## Version history

At startup and once per UTC hour, the server saves the version distribution in PostgreSQL. The latest snapshot replaces the counts for its UTC date.

`GET /api/v1/instance/dashboard/public/versions` returns the recorded dates within the last 90 UTC days, including today. The server prunes older entries.

## If the dashboard is empty

Run these checks on the host for the standard stack. Requests to internal ports run from the Backend container.

```bash
docker compose ps -a prometheus logporter alloy loki
docker compose exec -T backend wget -qO- http://prometheus:9090/-/ready
docker compose exec -T backend wget -qO- http://loki:3100/ready
docker compose logs --tail=100 prometheus logporter alloy loki
```

| Symptom | What to check |
| --- | --- |
| All charts are empty | Prometheus connectivity from the Backend, `PU_DASHBOARD_PROMETHEUS_URL` and the [scrape targets](/deployment/dependencies/prometheus) |
| Only Docker metrics are missing | Docker socket access for `logporter` and the `logporter:9333` target |
| Only logs are missing | Backend access to Loki, Alloy delivery and the selected period. The daily error report needs `json` logs |
| Network traffic stays at zero | Mounts under `/host/proc/net`, interface names and two consecutive samples |
| Peer data is stale | Check the last exchange, trust status, the [gRPC route](/deployment/nginx#nginx-reverse-proxy) and clock synchronization |
