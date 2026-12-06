# Переменные Grafana

| Переменная контейнера | Источник и назначение |
| --- | --- |
| `GF_SECURITY_ADMIN_USER`, `GF_SECURITY_ADMIN_PASSWORD` | Администратор из `PU_GRAFANA_ADMIN_USER` и `PU_GRAFANA_ADMIN_PASSWORD` |
| `GF_USERS_ALLOW_SIGN_UP` | `false`, регистрация пользователей через вход Pepeunit |
| `GF_SERVER_DOMAIN`, `GF_SERVER_SERVE_FROM_SUB_PATH` | `PU_DOMAIN` и `true`, Grafana доступна по `/grafana/` |
| `GF_LOG_LEVEL` | `error` |
| `GF_PLUGINS_PREINSTALL_SYNC` | `yesoreyeram-infinity-datasource,marcusolsson-hourly-heatmap-panel` из Compose |

`make_env.py` генерирует `grafana.ini` с адресами OAuth из `PU_DOMAIN` и `PU_SECURE`. В стеке Compose корневой URL задан через `GF_SERVER_ROOT_URL`. [Документация Grafana](https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/)
