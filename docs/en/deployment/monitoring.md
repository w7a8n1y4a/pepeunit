# Instance monitoring

The instance home page shows aggregate counts, workload charts, and the versions and last observations of known instances. The server caches this public overview, which contains aggregate data for devices.

[Prometheus](/deployment/dependencies/prometheus) scrapes server, broker, and [Logporter](/deployment/dependencies/logporter) container metrics. [Alloy](/deployment/dependencies/alloy) sends logs to [Loki](/deployment/dependencies/loki) for the owner dashboard and daily error report.

Administrators and the owner can open **Dashboard** from the instance card. The **Backend** tab shows full-width HTTP and MQTT charts. A table beside each chart shows the median, last, maximum, and minimum for each series. Select a column heading to sort the series. Duration values in these tables are in milliseconds. The **Docker** tab shows current values in tiles and per-container heatmaps for CPU, RAM, network traffic, and disk I/O. The **EMQX** tab shows the current broker counters and plots received messages per second.

Use the controls beside the tabs to select a range from 5 minutes to 7 days and an automatic refresh interval. By default, the dashboard shows the last hour and refreshes the active metrics or logs tab every 5 seconds. [DataPipe dashboards](/user/dashboards) open from the Dashboards section.

The owner can open **Logs**, select a container by name, and filter entries by level or text. All levels are included by default. Full log shows the most recent matching entries in chronological order. Grouped view counts matching messages with the same text over the selected period. A traceback opens in a separate viewer with a copy action.

The server samples [instance resources](/deployment/instance-settings#resources) once a minute and stores the history in ClickHouse. CPU, memory, and network counters come directly from the Linux host. PostgreSQL and ClickHouse report their own database sizes.

When the server runs directly on Linux, it reads `/proc`. The supplied Compose file mounts `/proc/stat`, `/proc/meminfo`, and `/proc/1/net/{dev,route,ipv6_route}` from the Linux machine running Docker. These mounts are read-only and appear under `/host/proc` in the container. If the host kernel has no `/proc/1/net/ipv6_route`, omit that mount from your Compose file. Select external interfaces in [instance settings](/deployment/instance-settings#resources).

The `pu_ff_prometheus_enable` flag controls publication of server metrics. The dashboard reads Prometheus through `PU_DASHBOARD_PROMETHEUS_URL` and uses `PU_NOTIFICATION_LOKI_URL` to read logs.
