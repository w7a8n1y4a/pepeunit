# EMQX

The `emqx` container accepts device MQTT connections and delivers messages to the server's processor.

Devices get the broker address from [`.env`](/developer/files/struct-env-json), and topic addresses and QoS from [`io_topics.yml`](/developer/files/struct-io-topics-yml). A device publishes to its outputs and subscribes to its inputs. [EMQX environment](/deployment/env-variables/emqx).

## How Backend configures EMQX

On startup, the Backend logs in to the management API, configures Redis MQTT rules and an HTTP check at `POST /api/v1/mqtt/auth?action=publish` or `action=subscribe`, applies [MQTT limits](/deployment/instance-settings#mqtt), and disables retained message storage. Apply broker limit changes by [restarting the server](/deployment/instance-settings#applying-changes).

## Connection addresses

| Direction | Compose address |
| --- | --- |
| Backend → EMQX API | `http://emqx:18083` |
| EMQX → Backend | `http://backend:5000`. Nginx blocks external requests to `/api/v1/mqtt/auth`. |

The following defaults apply without `--mqtt-management-origin`. With `PU_MQTT_SECURE=False`, the management API uses HTTP at `PU_MQTT_HOST:PU_MQTT_API_PORT`. With `True`, it uses HTTPS on port 443.

Configure the internal MQTT connection separately with `PU_MQTT_INTERNAL_*`. [EMQX API over HTTPS](/deployment/nginx#emqx-api-over-https).

[Prometheus](/deployment/dependencies/prometheus) reads broker metrics on the Compose network. [EMQX documentation](https://docs.emqx.com/en/emqx/latest/)

## Checking the broker

```bash
docker compose exec -T emqx /opt/emqx/bin/emqx ctl status
docker compose logs --tail=100 emqx backend
```

- If the Backend connects but a device cannot, check the broker name and port from the device network.
- For publish or subscribe denials, verify the device token, topic addresses and [Redis](/deployment/dependencies/redis) database.
