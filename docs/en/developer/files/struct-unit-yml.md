# unit.yml

Place `unit.yml` at the root of the Git repository. It defines the Unit environment and MQTT topic contract. Pepeunit 1.7.0 validates the selected tag's manifest when a Unit is created or its version changes.

- The maximum file size is **1 MiB**.
- Use one YAML document with the keys in this reference.
- Quote strings that resemble numbers, dates or booleans.

:::info Compatibility with 1.6
Server 1.7 keeps the V1 format. The contract, server and program versions are independent. Even firmware tagged `v2.0.0` declares `contract_version: v1`.

When reading older tags, the server ignores `search.execution_type` set to `compiled` or `interpreted`. Remove this field before uploading a manifest for validation.
:::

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

In the program, use `SAMPLE_INTERVAL` to set the sampling period. After installation, test the `set_sampling` input.

1. Send `true`. The `temperature` output should periodically publish a number such as `21.5`.
2. Send `false`. Publication should stop.

## Sections

Section | What it defines
-- | --
`contract_version` | The manifest format and dictionary version. Use `v1` for Pepeunit 1.7.0
`search` | Required fields `type`, `name`, `platforms`, and `description`. Used for repository search and README generation
`docs` | Optional `installation`, `algorithm`, `video`, `schema`, `images`, and `models`. See [README generation](/developer/files/struct-readme)
`env` | Custom environment variable declarations
`input`, `output` | MQTT input and output names and declarations

**Search fields**

- Choose `sensor`, `actor`, `controller`, `observer` or `gateway` for `search.type`.
- Give `search.name` a nonempty value.
- Write the description, installation and algorithm in English for search and README generation.

**Names and standard declarations**

- Keep IO names unique across both directions. Use ASCII letters, digits, `_`, `-` and `.`.
- Start an environment name with an ASCII letter or underscore. Subsequent characters may also include digits.
- The dictionary supplies standard environment variables. Omit them from `env`.
- Omit [standard topics](/developer/mqtt/default-mqtt-command) or reference them with an empty object in their original section, such as `state: {}` in `output`. Their direction, type and QoS are fixed.

## Platforms

List build targets as a flat list of strings in `search.platforms`.

| Target | Examples |
| --- | --- |
| Microcontroller series | `esp32s3`, `stm32f4` |
| OS and architecture of a native build | `linux-amd64`, `windows-arm64` |
| OS without an architecture | `linux`, `windows`, `macos` |
| Custom platform | `my-platform-v2` |

Use lowercase ASCII letters and digits, with single hyphens between groups. The dictionary groups examples by family under `platform_examples`. See the [v1 dictionary](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml).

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

**Common parameters**

- `optional: true` allows an absent field.
- `nullable: true` allows the value `null`.
- `example` illustrates a valid value. `default` provides an initial value.
- `secret: true` marks a secret field. Keep actual keys and passwords in the Unit environment.

The editor template includes every `env` key, including fields without `default`. If a setting can stay `null` on some platforms, declare it as `nullable: true` and explain when it needs a value. [Environment generation](/development-pepeunit/mechanics/alg-env)

**Limits on nested fields**

Environment bounds apply recursively inside elements, fields and variants. This example adds two fields to `env`.

- For `ENABLED` list boolean choices without quotes.
- In `PROFILE` close the object with `extra: false`.
- For `limits` bound the array length and each element's numeric range.

```yaml
env:
  ENABLED:
    type: bool
    enum: [true, false]
    default: true
  PROFILE:
    type: object
    extra: false
    fields:
      label: {type: string, max_length: 16}
      limits:
        type: array
        max_items: 3
        items: {type: int, min: 0, max: 100}
    default: {label: station, limits: [0, 100]}
```

- Values in `enum` must be unique and match the field type.
- In `env`, string length counts Unicode code points. For IO, set a byte limit. For example, `max_bytes: 4` accepts `cafe` and rejects `café`, which takes 5 UTF-8 bytes.
- The `any` and `bytes` types are for IO only. Raw bytes are allowed only at the top level.

## Named examples

In the optional `examples` mapping, pair each short English label with a complete value. The server validates each value against its declaration.

- **Labels** must contain 1 to 120 characters without control characters. A whitespace-only label is invalid.
- **Values** depend on the codec. Write JSON as YAML values, UTF-8 text as strings and raw bytes as standard Base64 strings.
- **Usage** depends on direction. For an input, the client can load a value into the message editor or create a dashboard control.

For one illustrative value use `example`.

## Transport and routing

Set `codec` and `qos` on the whole topic. They are invalid inside `fields`, `variants` or `items`.

| Parameter | How to choose |
| --- | --- |
| `codec` | The default is `json`, with `utf8` for plain strings and `raw` for bytes |
| `nullable` | For a string with `nullable: true`, use JSON to distinguish `"null"` from `null`. Both `raw` and `utf8` require `nullable: false` |
| `qos` | Supported values are `0` and `1`. With QoS 1, account for repeated delivery |
| `unit` | Numeric field unit in UCUM 2.2 syntax. The server checks ranges and conversion availability when linking |

**Routing** applies only to outputs.

- `routing: broadcast` forwards a value to linked inputs.
- `routing: selected-link` forwards data to one linked input. Declare the output as a JSON object with `input_uuid` (a UUID string) and typed `data`.

[Type compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).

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

The `action` field determines the required fields for `relay`. The server derives it from the variant name. Omit `action` inside the variant and keep `extra` disabled.

| Variant | Message |
| --- | --- |
| Turn the relay on | `{"action":"set","enabled":true}` |
| Pulse for 500 ms | `{"action":"pulse","duration":500}` |

1. Read the `send_command` output UUID from `io_topics.yml`.
2. Query linked local inputs with `GET /api/v1/unit-io?output_uuid=...`.
3. Put the `relay` input UUID in `input_uuid` and send the command.

```json
{"input_uuid":"2d98b4ba-c935-4379-8e1a-520e76018c17","data":{"action":"pulse","duration":500}}
```

## Validation and release

Sign in to the instance and choose a validation method.

- **In the client**, open **Tools → Manifest validation**. Choose or drop the file.
- **Via the API**, send YAML as the multipart `file` field to `POST /api/v1/manifests/validate`. Send the user JWT in `x-auth-token`. [Development instance Swagger](https://devunit.pepeunit.com/docs).

An empty array indicates success. Each issue includes `path`, `message` and `error_code`.

1. Publish a tag containing the validated manifest.
2. Sync the repository on the instance.
3. Retrieve device values in [`.env`](/developer/files/struct-env-json) and MQTT addresses in [`io_topics.yml`](/developer/files/struct-io-topics-yml).

**Changing a running Unit's contract**

1. Before a manual version change, send the proposed changes, including `is_auto_update_unit: false` and `repository_tag_uuid`, to `POST /api/v1/units/{uuid}/firmware/preview`. Previewing leaves the program untouched.
2. Compare `selected_tag_name` and `target_tag_name`. Check `warnings` for field paths and kinds of change such as `type_changed` or `removed`.
3. Provide a default or a configuration step for a new required parameter. When renaming a topic, check existing links and handlers.
4. Try the update on one device first. Verify [message formats](/developer/mqtt/struct-topic-messages) and [installation from a release](/developer/release-assets).
