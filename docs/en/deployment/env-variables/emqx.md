# EMQX environment

| Container variable | Source and purpose |
| --- | --- |
| `EMQX_DASHBOARD__DEFAULT_USERNAME` | `PU_MQTT_USERNAME` in the settings file, the administrator login |
| `EMQX_DASHBOARD__DEFAULT_PASSWORD` | `PU_MQTT_PASSWORD`, the administrator password |
| `EMQX_PROMETHEUS__ENABLE_BASIC_AUTH` | `false` in Compose so internal Prometheus can read the metrics |

When rotating the password, update it in EMQX and in the Pepeunit settings file. Server and internal MQTT addresses are listed in the [Backend environment](/deployment/env-variables/backend#emqx). [EMQX documentation](https://docs.emqx.com/en/emqx/latest/)
