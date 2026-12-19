# unit.yml

Place `unit.yml` at the root of the Git repository. It defines the Unit environment and MQTT topic contract. Pepeunit 1.6.0 supports version V1 of the contract and validates the selected tag's manifest when a Unit is created or its version changes. The maximum file size is 1 MiB.

## Minimal example

```yaml
contract_version: v1
search:
  type: sensor
  name: temperature-probe
  platforms: [linux-amd64]
  description: Publishes room temperature in degrees Celsius.
docs:
  installation: |
    Save the device .env beside the program and start it.
env:
  SAMPLE_INTERVAL:
    type: int
    min: 1
    max: 3600
    unit: s
    default: 10
    description: Seconds between samples.
input:
  set_sampling:
    type: bool
    qos: 1
output:
  temperature:
    type: float
    unit: Cel
    min: -40
    max: 125
```

## Sections

Section | What it defines
-- | --
`contract_version` | The manifest format and dictionary version. Use `v1` for Pepeunit 1.6.0
`search` | Required fields `type`, `name`, `platforms`, and `description`. Used for repository search and README generation
`docs` | Optional `installation`, `algorithm`, `video`, `schema`, `images`, and `models`. See [README generation](/developer/files/struct-readme)
`env` | Custom environment variable declarations
`input`, `output` | MQTT input and output names and declarations

Use `sensor`, `actor`, `controller`, `observer`, or `gateway` for `search.type`. The `name` field must be nonempty. Write the description, installation, and algorithm in English for search and README generation.

Keep IO names unique across both directions. Use ASCII letters, digits, `_`, `-`, and `.`. Environment names start with an ASCII letter or underscore and can also contain digits after that. The dictionary adds runtime variables and [standard topics](/developer/mqtt/default-mqtt-command) to the manifest. Omit standard declarations or reference them with an empty object in their original section, such as `state: {}` in `output`.

## Platforms

Put a flat list of build target identifiers in `search.platforms`. For a microcontroller, use the series, such as `esp32s3` or `stm32f4`. For a native build, use the OS and architecture, such as `linux-amd64` or `windows-arm64`. Broad values such as `linux`, `windows`, and `macos` are also valid.

Identifiers use lowercase ASCII letters and digits, with single hyphens between groups of characters. You can specify your own platform using the same rule, such as `my-platform-v2`. The dictionary groups examples by family under `platform_examples`. [v1 dictionary](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml)

## Field types

Type | Parameters
-- | --
`bool` | Boolean. In the environment it needs an `enum` of boolean values
`int` | Signed 64-bit integer. The environment requires `min` and `max` or an `enum`
`float` | Finite double-precision number. The environment requires `min` and `max` or an `enum`
`string` | Text. The environment requires `max_length` in Unicode code points. IO can use `max_bytes`, `enum`, and `format: uuid`
`object` | `fields` declares fields. `variants` selects fields by a string `action`. The environment requires explicit `extra: false`
`array` | `items` declares the element schema. `min_items` and `max_items` bound the length. The environment requires `max_items`
`any` | Any JSON value for IO
`bytes` | Binary IO. Use `codec: raw` and `max_bytes`

`optional: true` allows an absent field. `nullable: true` allows `null`. Environment bounds apply recursively inside elements, fields, and variants. `example` illustrates a valid value. `default` provides an initial value. Use `secret: true` for secret fields and keep actual keys and passwords in the Unit environment.

The editor template includes every `env` key, including fields without `default`. If a setting can stay `null` on some platforms, declare it as `nullable: true` and explain when it needs a value. [Environment generation](/development-pepeunit/mechanics/alg-env)

## Named examples

Use the optional `examples` mapping for complete values with short English labels. The server validates each value against its declaration. For an input, the client can load a named value into the message editor or use it for a dashboard control. Write JSON values as YAML values, UTF-8 messages as strings, and raw bytes as standard Base64 strings. `example` remains available for a single illustrative value.

## Transport and routing

A top-level IO declaration can set `codec` and `qos`. The dictionary defaults to `json`, with `utf8` for plain strings and `raw` for bytes. Supported QoS values are `0` and `1`. With QoS 1, handlers must account for repeated delivery.

Numeric fields can declare a `unit` in UCUM 2.2 syntax. The server checks ranges and conversion availability when linking. `routing: broadcast` forwards a value to linked inputs. For `routing: selected-link`, declare the output as a JSON object with `input_uuid` (a UUID string) and typed `data`. The server forwards the message to that linked input. [Type compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).

### Manifest example with variants and addressed delivery

```yaml
contract_version: v1
search:
  type: controller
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
    examples:
      "Turn on": {action: set, enabled: true}
      "Pulse for 500 ms": {action: pulse, duration: 500}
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

The `relay` input accepts `{"action":"set","enabled":true}` and `{"action":"pulse","duration":500}`. The `action` field determines which fields are required.

To send a command, get the `send_command` output UUID from `io_topics.yml`, query linked inputs with `GET /api/v1/unit-io?output_uuid=...`, and put the `relay` input UUID in `input_uuid`.

```json
{"input_uuid":"2d98b4ba-c935-4379-8e1a-520e76018c17","data":{"action":"pulse","duration":500}}
```

## Validation and release

Open `Tools` and choose or drop the file in `Manifest validation`. You can also send YAML as the multipart `file` field to `POST /api/v1/manifests/validate`. An empty array indicates successful validation. Each issue includes `path`, `message`, and `error_code`.

Publish a tag containing the validated manifest and synchronize the repository on the instance. The device receives values in [`.env`](/developer/files/struct-env-json) and MQTT addresses in [`io_topics.yml`](/developer/files/struct-io-topics-yml). [Development instance Swagger](https://devunit.pepeunit.com/docs).
