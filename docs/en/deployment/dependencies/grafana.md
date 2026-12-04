# Grafana

The `grafana` service serves `/grafana/` and stores its configuration in the `grafana_data` volume. It renders [user dashboards](/user/dashboards) from the 1.6 REST API and shows [monitoring](/deployment/monitoring) from Prometheus and Loki. To enable the integration, set `pu_ff_grafana_integration_enable` and provide [administrator credentials](/deployment/env-variables/grafana).

## Signing in to Grafana

The user opens a dashboard from the client. Pepeunit provisions a separate organization with the `Editor` role and signs in using a [one-time ticket](/development-pepeunit/mechanics/authentication#signing-in-to-grafana). The Grafana administrator signs in with the container credentials and manages monitoring dashboards in `Main Org`.

The server uses the public `PU_DOMAIN` address when calling Grafana. That address and the OAuth API URLs must be reachable from the containers. Monitoring provisioning is under `data/grafana/provisioning`.
