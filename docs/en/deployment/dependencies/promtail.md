# Promtail

In the checked `pepeunit_deploy` Compose file, the `promtail` service forwards container logs to [Loki](/deployment/dependencies/loki) using `data/promtail/config.yml`. The `app="backend"` label is used by the daily error report and the Backend logs panel.

Promtail reached end of life on March 2, 2026. Preserve the `app="backend"` label for server logs when moving to Grafana Alloy or another supported collector. [Grafana migration guide](https://grafana.com/docs/grafana-cloud/send-data/alloy/set-up/migrate/from-promtail/)
