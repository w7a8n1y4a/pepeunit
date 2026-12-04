# Grafana environment

| Container variable | Source and purpose |
| --- | --- |
| `GF_SECURITY_ADMIN_USER`, `GF_SECURITY_ADMIN_PASSWORD` | Administrator from `PU_GRAFANA_ADMIN_USER` and `PU_GRAFANA_ADMIN_PASSWORD` |
| `GF_USERS_ALLOW_SIGN_UP` | `false`, users register through Pepeunit sign-in |
| `GF_SERVER_DOMAIN`, `GF_SERVER_SERVE_FROM_SUB_PATH` | `PU_DOMAIN` and `true`, Grafana is served at `/grafana/` |
| `GF_LOG_LEVEL` | `error` |
| `GF_PLUGINS_PREINSTALL_SYNC` | `yesoreyeram-infinity-datasource,marcusolsson-hourly-heatmap-panel` from Compose |

In the [Compose file for 1.6](/deployment/docker/deploy#compose-file-for-16), `grafana.ini` supplies the root URL. `make_env.py` generates it from `PU_DOMAIN` and `PU_SECURE`. The same file provides the OAuth URLs. [Grafana configuration](https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/)
