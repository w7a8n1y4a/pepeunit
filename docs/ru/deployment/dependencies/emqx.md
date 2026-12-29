# EMQX

Контейнер `emqx` принимает MQTT-соединения устройств и доставляет сообщения серверу.

Адрес брокера устройство получает из [`.env`](/developer/files/struct-env-json), отдельные адреса и QoS из [`io_topics.yml`](/developer/files/struct-io-topics-yml). Устройство публикует в свои выходы и подписывается на входы. [Переменные EMQX](/deployment/env-variables/emqx).

## Как Backend настраивает EMQX

При старте Backend входит в API управления, настраивает правила MQTT в Redis и HTTP-проверку через `POST /api/v1/mqtt/auth?action=publish` или `action=subscribe`, применяет [лимиты MQTT](/deployment/instance-settings#mqtt) и выключает хранение retained-сообщений. Для изменения лимитов брокера примените [перезапуск сервера](/deployment/instance-settings#применение-изменений).

## Адреса подключений

| Направление | Адрес в Compose |
| --- | --- |
| Backend → API EMQX | `http://emqx:18083` |
| EMQX → Backend | `http://backend:5000`. Извне Nginx закрывает `/api/v1/mqtt/auth`. |

Без параметра `--mqtt-management-origin` и с `PU_MQTT_SECURE=False` API брокера доступен по HTTP на `PU_MQTT_HOST:PU_MQTT_API_PORT`. При `True` используется HTTPS на 443.

Внутреннее подключение MQTT настраивают отдельно через `PU_MQTT_INTERNAL_*`. [EMQX API за HTTPS](/deployment/nginx#emqx-api-за-https).

[Prometheus](/deployment/dependencies/prometheus) читает метрики через API брокера внутри сети Compose. [Документация EMQX](https://docs.emqx.com/en/emqx/latest/)

## Проверка брокера

```bash
docker compose exec -T emqx /opt/emqx/bin/emqx ctl status
docker compose logs --tail=100 emqx backend
```

- Если Backend подключён, а аппарат нет, проверьте доступность брокера по имени и порту из сети аппарата.
- При отказах в публикации и подписке сверьте токен устройства, адреса топиков и базу [Redis](/deployment/dependencies/redis).
