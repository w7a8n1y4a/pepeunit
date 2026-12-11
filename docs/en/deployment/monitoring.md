# Instance monitoring

The instance home page shows aggregate counts, workload charts, and the versions and last observations of known instances. The server caches this public overview, which contains aggregate data for devices.

Administrators and the owner can open Dashboard on the instance card to view server throughput and latency, MQTT traffic and activity, and Docker CPU, memory, network, and disk usage. The owner can also view grouped backend events and search container logs. [DataPipe dashboards](/user/dashboards) still open from the Dashboards section.

[Prometheus](/deployment/dependencies/prometheus) scrapes server, broker, and [Logporter](/deployment/dependencies/logporter) container metrics. [Alloy](/deployment/dependencies/alloy) sends logs to [Loki](/deployment/dependencies/loki) for the owner dashboard and daily error report. The server also samples resource usage once a minute, including PostgreSQL and ClickHouse storage, and keeps the history in ClickHouse.

The `pu_ff_prometheus_enable` flag controls publication of server metrics. The dashboard reads Prometheus through `PU_DASHBOARD_PROMETHEUS_URL` and uses `PU_NOTIFICATION_LOKI_URL` to read logs.
