# Instance monitoring

## Services

[Prometheus](/deployment/dependencies/prometheus) scrapes REST, broker, and Docker metrics. [Logporter](/deployment/dependencies/logporter) exposes container metrics. [Loki](/deployment/dependencies/loki) stores logs from the [collector](/deployment/dependencies/promtail).

Once a minute, the server reads Logporter metrics and measures PostgreSQL and ClickHouse storage usage. The owner can view [resource history](/deployment/instance-settings#resources) in Pepeunit. The daily error report reads Backend logs from Loki.

## Grafana Dashboards

The standard monitoring dashboards are provisioned from `data/grafana/provisioning/dashboards` into Grafana's `Main Org`. They are available to the Grafana administrator. [User dashboards](/user/dashboards) live in user organizations.

| Dashboard | Shows |
| --- | --- |
| Docker Logs | Container logs |
| Backend Aggregated Logs | Grouped Backend events with level filtering |
| Backend Load Metrics | Requests to the server and their duration |
| EMQX Load Metrics | MQTT load |
| Docker Resource Metrics | CPU, memory, disk, and network metrics for containers |

## Disabling monitoring

Prometheus metrics, Loki data, and resource history can be configured independently. To turn off server metrics, change `pu_ff_prometheus_enable`. If removing Prometheus or Loki from your Compose stack, update service dependencies and Grafana provisioning. Turning off Logporter removes the source for server CPU, RAM, and network samples. Grafana can continue to serve user dashboards through REST.
