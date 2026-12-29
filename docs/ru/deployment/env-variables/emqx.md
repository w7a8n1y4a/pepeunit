# Переменные EMQX

| Переменная контейнера | Источник и назначение |
| --- | --- |
| `EMQX_DASHBOARD__DEFAULT_USERNAME` | `PU_MQTT_USERNAME` из файла настроек, логин администратора |
| `EMQX_DASHBOARD__DEFAULT_PASSWORD` | `PU_MQTT_PASSWORD`, пароль администратора |
| `EMQX_PROMETHEUS__ENABLE_BASIC_AUTH` | `false` в Compose, чтобы внутренний Prometheus читал метрики |
| `EMQX_NODE__COOKIE` | Значение `EMQX_NODE_COOKIE`, которое генератор получает из `PU_SECRET_KEY` |
| `EMQX_SECURITY_PROFILE` | `hardened` в Compose |
| `EMQX_LOG__CONSOLE__LEVEL`, `EMQX_LOG__FILE__ENABLE` | В консоль идут ошибки, запись журнала в файл отключена |

## Пароль администратора

- Для нового брокера оставьте `PU_MQTT_PASSWORD=<32-bit-key>` или задайте собственный пароль. Значение `public` генератор отклоняет.
- Существующий брокер хранит учётную запись в `emqx_data`. При смене пароля обновите его в EMQX и в файле настроек Pepeunit.
- Если Backend не проходит авторизацию в API управления, проверьте пароль этой записи и адрес `--mqtt-management-origin`.

Параметры подключения сервера и внутреннего MQTT перечислены в [окружении Backend](/deployment/env-variables/backend#emqx). [Документация EMQX](https://docs.emqx.com/en/emqx/latest/)
