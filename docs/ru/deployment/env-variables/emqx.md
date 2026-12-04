# Переменные EMQX

| Переменная контейнера | Источник и назначение |
| --- | --- |
| `EMQX_DASHBOARD__DEFAULT_USERNAME` | `PU_MQTT_USERNAME` из файла настроек, логин администратора |
| `EMQX_DASHBOARD__DEFAULT_PASSWORD` | `PU_MQTT_PASSWORD`, пароль администратора |
| `EMQX_PROMETHEUS__ENABLE_BASIC_AUTH` | `false` в Compose, чтобы внутренний Prometheus читал метрики |

При смене пароля обновите его в EMQX и в файле настроек Pepeunit. Параметры подключения сервера и внутреннего MQTT перечислены в [окружении Backend](/deployment/env-variables/backend#emqx). [Документация EMQX](https://docs.emqx.com/en/emqx/latest/)
