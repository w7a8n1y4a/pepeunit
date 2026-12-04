# IO typing in version 1.6

IO typing ships in 1.6. The [`unit.yml`](/developer/files/struct-unit-yml) manifest defines device settings, message types, and units of measurement. Clients and devices get values and addresses through [`.env`](/developer/files/struct-env-json) and [`io_topics.yml`](/developer/files/struct-io-topics-yml). The [migration guide](/developer/migration-1-6) lists 1.5 files.

## Manifest example

This example shows a command with variants, a sample array, text, bytes, and addressed delivery. Upload the complete example to the [manifest validator](/developer/files/struct-unit-yml#validation-and-release).

```yaml
contract_version: v1
search:
  type: controller
  execution_type: interpreted
  name: room-controller
  platforms: [linux]
  description: Processes room readings and sends commands to linked devices.
env:
  TRIGGER_LABEL:
    type: string
    nullable: true
    max_length: 64
    default: null
input:
  relay:
    type: object
    qos: 1
    variants:
      set:
        enabled: {type: bool}
      pulse:
        duration: {type: int, min: 1, max: 60000, unit: ms}
output:
  readings:
    type: array
    max_items: 16
    items: {type: float, min: -55, max: 125, unit: Cel}
  caption:
    type: string
    max_bytes: 32
  packet:
    type: bytes
    codec: raw
    max_bytes: 220
  send_command:
    type: object
    qos: 1
    routing: selected-link
    fields:
      input_uuid: {type: string, format: uuid, max_bytes: 36}
      data: {type: any, max_bytes: 2048}
```

## Objects and addressed delivery

`variants` declares an object with a required `action` field. The `relay` input accepts `{"action":"set","enabled":true}` and `{"action":"pulse","duration":500}`. The selected variant supplies the required fields. `nullable: true` allows `null`, and `optional: true` allows omission.

To send a command through `send_command`, get its output UUID from `io_topics.yml`, query `GET /pepeunit/api/v1/unit_ios?output_uuid=...`, and substitute the linked input UUID. Here is an example for `relay`.

```json
{"input_uuid":"2d98b4ba-c935-4379-8e1a-520e76018c17","data":{"action":"pulse","duration":500}}
```

## Platform dictionary

Contract `v1` defines names, types, numeric bounds, platforms, standard inputs and outputs, defaults, and the UCUM version. The dictionary ships with the server source. [v1 dictionary](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/4d24abb3/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml)

## Type conversion and compatibility

Rows are output types and columns are input types. ✓ allows link validation subject to field constraints, ? means value-dependent validation on delivery, and — indicates an incompatible pair.

| Output → Input | bool | int | float | string | object | array | any | bytes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `bool` | ✓ | ✓ | ✓ | — | — | — | ✓ | — |
| `int` | ✓ | ✓ | ✓ | ✓ | — | — | ✓ | — |
| `float` | ✓ | ✓ | ✓ | ✓ | — | — | ✓ | — |
| `string` | — | — | — | ✓ | — | — | ✓ | — |
| `object` | — | — | — | — | ✓ | — | ✓ | — |
| `array` | — | — | — | — | — | ✓ | ✓ | — |
| `any` | ? | ? | ? | ? | ? | ? | ✓ | — |
| `bytes` | — | — | — | — | — | — | — | ✓ |

For guaranteed compatibility, output ranges, variants, fields, enum values, and lengths must fit the input. Numbers can be converted to decimal text. For numeric units, the server applies the UCUM conversion before changing the numeric type. Arrays and objects are checked recursively. [Message formats](/developer/mqtt/struct-topic-messages).

## Schema features

The server uses the contract to validate input values, [link compatibility](/developer/mqtt/struct-topic-messages#link-compatibility), [DataPipe options](/user/datapipe/datapipe), and [version changes](/development-pepeunit/mechanics/update-system#preview-a-manual-update). The [README generator](/developer/files/struct-readme) reads the same file.
