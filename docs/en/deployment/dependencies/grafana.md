# Grafana

The `grafana` service shows [instance monitoring](/deployment/monitoring) from Prometheus and Loki at `/grafana/`. Its settings are stored in the `grafana_data` volume. [User DataPipe dashboards](/user/dashboards) open in Pepeunit.

## Signing in to Grafana

The administrator signs in with the [container credentials](/deployment/env-variables/grafana) and manages monitoring dashboards in `Main Org`. The `pu_ff_grafana_integration_enable` flag configures permissions for monitoring dashboards at server startup. Backend calls Grafana at the public address set by `PU_DOMAIN`. Monitoring provisioning is under `data/grafana/provisioning`.
