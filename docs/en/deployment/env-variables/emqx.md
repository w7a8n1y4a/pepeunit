# EMQX environment

| Container variable | Source and purpose |
| --- | --- |
| `EMQX_DASHBOARD__DEFAULT_USERNAME` | `PU_MQTT_USERNAME` in the settings file, the administrator login |
| `EMQX_DASHBOARD__DEFAULT_PASSWORD` | `PU_MQTT_PASSWORD`, the administrator password |
| `EMQX_PROMETHEUS__ENABLE_BASIC_AUTH` | `false` in Compose so internal Prometheus can read the metrics |
| `EMQX_NODE__COOKIE` | `EMQX_NODE_COOKIE` derived from `PU_SECRET_KEY` by the generator |
| `EMQX_SECURITY_PROFILE` | `hardened` in Compose |
| `EMQX_LOG__CONSOLE__LEVEL`, `EMQX_LOG__FILE__ENABLE` | Console logs contain errors and file logging is disabled |

## Administrator password

- For a new broker, leave `PU_MQTT_PASSWORD=<32-bit-key>` or set a custom password. The generator rejects `public`.
- An existing broker keeps its account in `emqx_data`. When rotating the password, update it in EMQX and in the Pepeunit settings file.
- If Backend login to the management API fails, check that account’s password and the `--mqtt-management-origin` address.

Server and internal MQTT addresses are listed in the [Backend environment](/deployment/env-variables/backend#emqx). [EMQX documentation](https://docs.emqx.com/en/emqx/latest/)
