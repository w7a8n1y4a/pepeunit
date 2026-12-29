# io_topics.yml

The instance serves the MQTT address map at `GET /api/v1/units/{uuid}/topics`, where `uuid` is the Unit UUID. The creator and the Unit itself can request it with a token in `x-auth-token`.

## Format

```yaml
version: 1
input:
  "set_sampling":
    topic: "unit.example.com/00000000-0000-4000-8000-000000000010"
    qos: 1
output:
  "temperature":
    topic: "unit.example.com/00000000-0000-4000-8000-000000000011"
```

This excerpt shows two declarations. The full map includes custom and standard topics.

- `input` and `output` are mappings keyed by declaration name in [`unit.yml`](/developer/files/struct-unit-yml).
- Each `topic` contains an address of the form `<domain>/<UnitIO UUID>`.
- Use QoS 0 when `qos` is absent.
- The manifest defines value types and codecs.

## Use on the device

1. Fetch the map at startup. Subscribe to the `input` addresses and keep the `output` addresses for publishing.
2. On [`IOTopicsUpdate`](/developer/mqtt/default-mqtt-command#iotopicsupdate), fetch the map again and replace the subscriptions. Use the current map on reconnect.
3. The server handles links between Units. The device receives on its own Input and publishes to its own Output.

Download the map from [**Installation**](/developer/files/struct-archive-update). [Client libraries](/developer/libraries/framework).

## MQTT session

Connect to `PU_MQTT_HOST:PU_MQTT_PORT`. Use `PU_AUTH_TOKEN` as the username and an empty password.

- The domain in `topic` can differ from the broker host. Use the complete address as supplied.
- Each input and output has its own UUID, distinct from the Unit UUID. Two Units using the same tag have different addresses.

In V1 the map also contains five [standard inputs](/developer/mqtt/default-mqtt-command) and two [state and log outputs](/developer/mqtt/state-mqtt-send). The standard inputs use QoS 1 and these outputs use QoS 0.

Reject an unknown map version. An empty section is written as `{}`.

### Updating subscriptions

1. Wait for subscription acknowledgements after connecting.
2. When replacing a map, account for QoS changes at an unchanged address. Unsubscribe from removed inputs.
3. If retrieval or parsing fails, retain the last working map and retry.
4. Scope the cache to the instance and Unit UUID. Fetch a fresh map after moving to another instance.
