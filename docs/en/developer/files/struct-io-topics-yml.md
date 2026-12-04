# io_topics.yml

The instance serves the MQTT address map at `GET /pepeunit/api/v1/units/io_topics/{uuid}`, where `uuid` is the Unit UUID. The creator and the Unit itself can request it with a token in `x-auth-token`. In the client, open `Control unit` → `Program files` → `MQTT topics` to download it.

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

This excerpt shows two declarations. The full map includes custom and standard topics. `input` and `output` are mappings keyed by declaration name in [`unit.yml`](/developer/files/struct-unit-yml). Each `topic` contains an address of the form `<domain>/<UnitIO UUID>`. Use QoS 0 when `qos` is absent. The manifest defines value types and codecs.

## Use on the device

1. Fetch the map at startup. Subscribe to the `input` addresses and keep the `output` addresses for publishing.
2. On [`IOTopicsUpdate`](/developer/mqtt/default-mqtt-command#iotopicsupdate), fetch the map again and replace the subscriptions. Use the current map on reconnect.
3. The server handles links between Units. The device receives on its own Input and publishes to its own Output.

Fetch the map separately from the [program archive](/developer/files/struct-archive-update). [Client libraries](/developer/libraries/framework).
