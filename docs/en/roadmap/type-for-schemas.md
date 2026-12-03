# Schema Typing

The Unit manifest is the contract that defines the schemas of `unit.yml` and `dictionary.yml` and how the two files work together. Both files declare the same `contract_version` string. The forms `v<major>` and `v<major>.<minor>` allow values such as `v1`, `v1.2`, and `v3`. The backend currently supports `v1`.

| File | Created by | Contents |
| -- | -- | -- |
| `unit.yml` | Unit author | Unit description and type, settings, and Input/Output types |
| `dictionary.yml` | Backend | Field types, base Inputs/Outputs, and defaults for the contract |
| `.env` | Backend | Settings for a specific Unit |
| `io_topics.yml` | Backend; no longer included in the archive | Topics for a specific Unit |

What will rely on the new schemas:

1. Generation of `io_topics.yml` and `.env` from `unit.yml`
1. Repo registry search using the `search` section of the front `unit.yml`
1. Data validation within MessageProcessor
1. Unit conversions within MessageProcessor
1. QoS 0–1 handling throughout the stack, from the schema to the end Unit
1. `README.md` generation, similar to the existing endpoint
1. Partial typing for DataPipe, possibly with suggestions for some parameters (a separate endpoint)
1. IO compatibility analysis (a separate endpoint)
1. Validation when entering Input values (a separate endpoint)
1. Unit update hints (a separate endpoint)

- The endpoints must use a dedicated schema service and a separate router.

Basics:
- Only the code as binaries or raw files and `.env` are uploaded to the device; everything else is handled at runtime.
- `unit.yml` is retrieved from the target version as before.
- `is_compilable_unit` is now determined from `unit.yml`.
- When connecting `UnitIO` entries that represent the same quantity in different units, `messageProcessor` will convert values during forwarding.
- The `Backend` will calculate the maximum number of characters (Unicode code points) in `.env` for automated flashing.
- `unit.yml` and the schema dictionary must be written entirely in English. This is necessary to optimize `MCP` usage.
- `UnitIO` will record the processing error for its most recent message to explain why `MessageProcessor` rejected it.

## unit.yml

`unit.yml` describes custom IOs. Backend automatically adds every standard Input and Output from the selected contract's `dictionary.yml`, including its type, constraints, codec and QoS. Names are unique across both directions in the combined schema. A legacy empty declaration such as `state: {}` is accepted in its original direction. Properties on a reserved declaration or using its name in the other direction cause an error.

Backend matches the entire name against `name_patterns` in the selected dictionary. In `v1`, IO names use ASCII letters, digits, `_`, `-`, and `.`. An `env` variable starts with an ASCII letter or `_`, followed by ASCII letters, digits, or `_`.

The same rules apply to `unit.yml.env` and `dictionary.yml.env`. A `bool` requires an `enum` containing `true`, `false`, or both. For `int` and `float`, declare both `min` and `max`, or an `enum`. A `string` requires `max_length` in Unicode code points. An `array` requires `max_items` and constraints for `items`. An `object` requires explicit `extra: false` and constraints for every field and variant. These rules apply to optional and `nullable` fields too. The `any` and `bytes` types are IO-only and use `max_bytes` for size limits.

### Mapping to UnitIO

IO definitions come from `unit.yml` at `selected_commit` and `dictionary.yml` for its declared contract. The `units_io` table stores UUID, `unit_uuid`, direction `type`, `topic_name`, and mutable access, state and DataPipe settings. Links are stored in `links`. `topic_name` is a key in the combined schema, such as `state` from the dictionary.

`target_commit` stores a manually chosen commit and allows NULL. `resolve_auto_commit_and_tag` computes `(resolved_commit, resolved_tag)` from local Git using `target_branch` and the update flags. `get_selected_commit_and_tag` returns `(selected_commit, selected_tag)` for either mode. The commit comes from the validated manual selection or the automatic lookup. `current_commit_version` stores the SHA reported by the device (`device_commit`). Creation and updates validate `unit.yml` at `selected_commit`, then save version settings, execution type and the UnitIO set in one transaction. An IO with the same name and direction retains its UUID, links and settings. If validation or writing fails, the previous state is preserved.

Device files and commands use the target version's manifest. If the commit or manifest is unavailable, Backend returns an error. A published contract dictionary is immutable. The [MessageProcessor roadmap](/roadmap/message-processor#manifest-synchronization) describes when a version becomes active in the snapshot.

```yaml
contract_version: v1

search:
  type: actor
  execution_type: interpreted
  name: pwm-4pin-fan
  platforms: [esp32, esp32s3, esp32c3]
  description: |
    `set_speed` sets PWM duty to `speed`% for `duration` seconds.
    New commands replace the previous one and restart the timer.
    On expiry, PWM is 0%. Reports requested PWM every second.
    Does not measure RPM or verify rotation.

docs:
  video:
    preview: https://minio.pepemoss.com/public-data/video/hotkey_bublik_prev.jpg
    link: https://youtu.be/kAPHAMLkP_A
  schema:
    link: https://minio.pepemoss.com/public-data/schema/schema_fan_4pin_unit.pn
  images:
    "Schema esp32s3 zero": https://minio.pepemoss.com/public-data/schema/control_panel_sh1106_esp32s3_zero.png
    "Schema esp32c3 super mini": https://minio.pepemoss.com/public-data/schema/control_panel_sh1106_esp32c3_super_mini.png
    "Schema esp8266 wemos d1 mini": https://minio.pepemoss.com/public-data/schema/control_panel_sh1106_esp8266_wemos_d1_mini.png
  models:
    "inside capsule": https://minio.pepemoss.com/public-data/model/control_panel_sh1106/v3/stl/capsule_insert.stl
    "capsule_panel": https://minio.pepemoss.com/public-data/model/control_panel_sh1106/v3/stl/capsule_panel.stl
  algorithm: |
    ### Command handling

    The Unit controls the fan through PWM. The `speed` value specifies
    the duty cycle as a percentage, and `duration` specifies seconds.

    1. Receive a `set_speed` command.
    2. Apply the requested PWM duty cycle.
    3. Start the timer for the requested duration.
    4. Set the PWM duty cycle to 0% when the timer expires.

    A new command replaces the previous command and restarts the timer.

    ### Reporting and limitations

    - Publish the requested duty cycle through the `speed` Output once per second.
    - Report the requested value, not measured RPM.
    - **Physical fan rotation is not verified.**

  installation: |
    ### Preparation

    - Choose a supported ESP32 board and a compatible runtime for the Unit.
    - Prepare a 4-pin fan, a suitable power supply, and a PWM driver.
    - Follow the wiring diagram provided in `docs.schema`.

    ### Setup

    1. Connect the fan and PWM driver according to the wiring diagram.
    2. Set `FAN_PIN` to the GPIO connected to the PWM driver.
    3. Set `WIFI_PASSWORD` to the Wi-Fi network password.
    4. Generate `.env` in Pepeunit for this Unit.
    5. Upload the Unit code and `.env` to the device, then start the program.

    The Unit downloads `io_topics.yml` at runtime and uses it to configure
    its Input subscriptions and Output publications.

    ### Verification

    1. Send `{"speed": 50, "duration": 10}` to the `set_speed` Input.
    2. Check that the `speed` Output reports `50` during the active command.
    3. Check that the reported value returns to `0` after 10 seconds.

    Observe the fan separately to verify its physical response.


env:
  FAN_PIN:
    type: int
    min: 0
    max: 39
    example: 4
    description: GPIO used to control the fan.
  WIFI_PASSWORD:
    type: string
    max_length: 128
    secret: true
    example: "example-password"
    description: Wi-Fi network password.

input:
  set_speed:
    type: object
    qos: 1
    description: Sets the fan power level for the specified duration.
    fields:
      speed: {type: int, min: 0, max: 100, unit: '%'}
      duration: {type: int, min: 1, max: 3600, unit: s}

output:
  speed:
    type: int
    min: 0
    max: 100
    unit: '%'
    description: Requested fan power level, not measured RPM.
```

### Arbitrary JSON and an Object with Arbitrary Content

```yaml
output:
  anything:
    type: any
    max_bytes: 2048
    description: Any JSON value, including null.

  event:
    type: object
    description: An event with arbitrary content.
    fields:
      kind: {type: string, max_bytes: 16, enum: [measurement, alert]}
      data: {type: any, max_bytes: 2048}
      note: {type: string, max_bytes: 256, optional: true}
```

### Arrays, Text, and Bytes

```yaml
output:
  readings:
    type: array
    items: {type: float, min: -55, max: 125, unit: Cel}
    max_items: 16
    description: An array of temperature readings.

  button:
    type: string
    max_bytes: 16
    enum: [Left, Right, One, Double, Long]
    description: A user action expressed as text without JSON quotes.

  packet:
    type: bytes
    max_bytes: 220
    description: An opaque radio packet.
```

### Command Variants

`variants` is shorthand for an object with a required `action` field. The value of `action` selects exactly one variant and its required fields. Other fields are not allowed.

```yaml
input:
  relay:
    type: object
    qos: 1
    description: Sets the state or turns the relay on for a specified duration.
    variants:
      set:
        enabled: {type: bool}
      pulse:
        duration: {type: int, min: 1, max: 60000, unit: ms}
```

```json
{"action": "set", "enabled": true}
```

```json
{"action": "pulse", "duration": 500}
```

### Nullable Setting

```yaml
env:
  CLICK_MESSAGE:
    type: string
    max_length: 256
    nullable: true
    default: null
    example: "click"
    description: null disables sending; an empty string sends an empty payload.
```

`nullable: true` allows the value `null`. The Unit's code determines what it means. In the `CLICK_MESSAGE` example, the Unit skips publication for `null` and publishes a message with an empty payload for an empty string.

### Universal Remote Control

```yaml
output:
  send_command:
    type: object
    qos: 1
    routing: selected-link
    description: Sends JSON to the linked Input identified by input_uuid.
    fields:
      input_uuid: {type: string, max_bytes: 36, format: uuid}
      data: {type: any, max_bytes: 2048}
```

The remote reads its Output UUID from the `send_command` topic in `io_topics.yml`. Using its Unit token, it calls `GET /unit_ios?output_uuid=<output_uuid>`, selects a linked Input it can access from the `unit_ios` list, and copies its `uuid` into `input_uuid`. It publishes the command to its own `send_command` topic.

```json
{"input_uuid":"2d98b4ba-c935-4379-8e1a-520e76018c17","data":{"speed":50,"duration":10}}
```

### search and Unit Type

The registry uses one front `unit.yml` per Repo. Backend selects the repository's most recent tag by creation date, using the commit date for a lightweight tag. With no tags, it selects the default branch HEAD. Backend looks for the file only at that commit.

After Repo synchronization, `is_have_front_unit_yml` records whether the selected SHA contains the file. `front_unit_yml_search` stores the validated manifest's `search` section as JSONB. A missing file leaves the JSONB value NULL. An invalid file also leaves it NULL and reports the error in the synchronization status. The registry's existing `search_string` matches the Repo URL and `search` values. The `is_have_front_unit_yml` filter selects repositories by file presence.

`search.type` specifies the Unit type:

| Type | Purpose | Example |
| -- | -- | -- |
| `sensor` | Only reads and publishes information; does not control physical devices | Temperature sensor |
| `actor` | Performs actions in the physical world | Fan, relay, actuator |
| `controller` | Receives information from `sensor` Units, makes decisions, and sends commands to `actor` Units | A regulator that turns on a fan based on temperature |
| `observer` | Analyzes or accumulates sensor information without controlling `actor` Units | Measurement history collector |
| `gateway` | Relays data and commands between Pepeunit and devices using an external protocol | ZigBee, LoRa, or Meshtastic gateway |

`search.execution_type` specifies how the Unit program runs:

| Value | Execution mode |
| -- | -- |
| `interpreted` | The Unit runs the program through an interpreter |
| `compiled` | The Unit runs a prebuilt binary program |

## .env

Each `.env` line uses `KEY=value` and ends with LF. Keys use ASCII letters, digits, and underscores, and start with a letter or underscore. Plain strings are unquoted. Strings with spaces or special characters, or strings that would otherwise parse as a JSON number, boolean, or `null` use double quotes and JSON escaping. Objects and arrays use compact JSON enclosed in dotenv single quotes. The file uses UTF-8.

- Generated by the Backend. Secrets are placeholders, and only some standard variables are shown.
- `GET /units/env/{uuid}/max_size` returns `max_chars` for the complete `.env`, including names, `=`, and LF. Editable settings use their schema limits. Backend-managed settings use their current values.

```dotenv
FAN_PIN=4
WIFI_PASSWORD=example-password
PU_DOMAIN=domain.com
PU_MQTT_HOST=emqx.domain.com
PU_MQTT_PORT=1883
PU_AUTH_TOKEN=example-token
...
```

## io_topics.yml

The Unit and its owner can download the file from `GET /units/io_topics/{uuid}` as `application/yaml`. Names and QoS come from the resolved schema at `selected_commit`. The file lists the Unit's own topics. If a declared IO is missing from storage, the backend returns an error identifying it.

Every topic uses `domain.com/<unit_io_uuid>`, including the standard `reset` and `state` topics. The UUID comes from the corresponding UnitIO record. DataPipe can be enabled for any of these IOs.

The file includes `qos` for value `1`. The device uses QoS 0 when the field is absent.

```yaml
version: 1

input:
  reset:
    topic: domain.com/9d0c2f4d-108e-488a-85e5-6040ef3d8425
    qos: 1
  set_speed:
    topic: domain.com/2d98b4ba-c935-4379-8e1a-520e76018c17
    qos: 1
output:
  state:
    topic: domain.com/7279d28d-53b6-4866-99da-0b81bc1cc025
  speed:
    topic: domain.com/d76b4234-3997-4a4a-a113-6d1c21d6b84a
```

## Platform Dictionary

- `dictionary.yml` defines allowed format values and base service Inputs/Outputs.
- The backend reads `contract_version` from `unit.yml` and opens `app/schemas/unit_manifest/<contract_version>/dictionary.yml`. For `contract_version: v1`, this is `app/schemas/unit_manifest/v1/dictionary.yml`. The dictionary must declare the same `contract_version` as `unit.yml`.
- The backend rejects an unsupported contract version before reading a dictionary. Search validation, reserved IO resolution by name and direction, defaults, and `.env` generation use the dictionary for the requested contract.
- `defaults.codec` sets the codec for top-level IO by type. Strings without `nullable: true` use `utf8`, bytes use `raw`, and other values use `json`. An explicit IO `codec` overrides the default.
- The dictionary's `env` section defines the standard `PU_*` variables for the device's `.env`. Unit authors only need to declare their own settings in `unit.yml`. The backend generates device values using the current instance settings and the individual Unit. The `default` field records the platform default where one exists.

```yaml
contract_version: v1

unit_types: [sensor, actor, controller, observer, gateway]
execution_types: [interpreted, compiled]
types: [bool, int, float, string, object, array, any, bytes]
platforms: [esp8266, esp32, esp32s3, esp32c6, esp32c3, linux, windows, macos]
formats: [uuid]
routing: [broadcast, selected-link]

name_patterns:
  io: '[A-Za-z0-9_.-]+'
  env: '[A-Za-z_][A-Za-z0-9_]*'

type_limits:
  int:
    min: -9223372036854775808
    max: 9223372036854775807
  float:
    min: -1.7976931348623157e+308
    max: 1.7976931348623157e+308

units_of_measurement:
  standard: UCUM
  version: '2.2'

env:
  PU_DOMAIN:
    type: string
    max_length: 128
    description: Hostname or IP address of the Pepeunit instance.
  PU_HTTP_TYPE:
    type: string
    max_length: 5
    enum: [http, https]
    default: https
    description: URL scheme selected by the backend secure setting.
  PU_APP_PREFIX:
    type: string
    max_length: 128
    default: /pepeunit
    description: Application path prefix on the backend.
  PU_API_ACTUAL_PREFIX:
    type: string
    max_length: 128
    default: /api/v1
    description: Path prefix for the active backend API version.
  PU_MQTT_HOST:
    type: string
    max_length: 128
    description: Hostname or IP address of the MQTT broker.
  PU_MQTT_PORT:
    type: int
    min: 1
    max: 65535
    default: 1883
    description: MQTT broker port configured on the backend.
  PU_MQTT_PING_INTERVAL:
    type: int
    min: 1
    max: 600
    default: 20
    description: Interval between MQTT pings in seconds.
  PU_MQTT_KEEPALIVE:
    type: int
    min: 1
    max: 600
    default: 60
    description: MQTT keepalive interval in seconds from the instance settings.
  PU_AUTH_TOKEN:
    type: string
    max_length: 163
    secret: true
    description: Unit token for the backend API and MQTT broker.
  PU_SECRET_KEY:
    type: string
    max_length: 44
    secret: true
    description: Unit signing key encoded in Base64.
  PU_ENCRYPT_KEY:
    type: string
    max_length: 44
    secret: true
    description: Unit encryption key encoded in Base64.
  PU_STATE_SEND_INTERVAL:
    type: int
    min: 1
    max: 600
    default: 60
    description: Interval between Unit state reports in seconds from the instance settings.
  PU_MIN_LOG_LEVEL:
    type: string
    max_length: 8
    enum: [Debug, Info, Warning, Error, Critical]
    default: Debug
    description: Minimum severity of Unit log entries.
  PU_MAX_LOG_LENGTH:
    type: int
    min: 0
    max: 2147483647
    default: 64
    description: Maximum number of log entries stored on the Unit.
  PU_COMMIT_VERSION:
    type: string
    max_length: 40
    description: Git commit selected for this Unit.

input:
  update:
    type: object
    qos: 1
    description: Update the Unit program to the specified version.
    fields:
      command: {type: string, max_bytes: 16, enum: [Update]}
      pu_commit_version: {type: string, max_bytes: 128}
      compiled_firmware_link: {type: string, max_bytes: 2048, optional: true}
  env_update:
    type: object
    qos: 1
    description: Download and apply the current .env.
    fields:
      command: {type: string, max_bytes: 16, enum: [EnvUpdate]}
  io_topics_update:
    type: object
    qos: 1
    description: Download the current io_topics.yml and update subscriptions.
    fields:
      command: {type: string, max_bytes: 16, enum: [IOTopicsUpdate]}
  log_sync:
    type: object
    qos: 1
    description: Send stored logs through the log Output.
    fields:
      command: {type: string, max_bytes: 16, enum: [LogSync]}
  reset:
    type: object
    qos: 1
    description: Restart the device or program.
    fields:
      command: {type: string, max_bytes: 16, enum: [Reset]}

output:
  state:
    type: object
    description: Report the program version and system state.
    fields:
      pu_commit_version: {type: string, max_bytes: 128}
      millis: {type: float, min: 0, unit: ms, optional: true}
      mem_free: {type: float, min: 0, optional: true}
      mem_alloc: {type: float, min: 0, optional: true}
      freq: {type: float, min: 0, unit: Hz, optional: true}
      ifconfig:
        type: array
        items: {type: string, max_bytes: 45}
        min_items: 4
        max_items: 4
        optional: true
      statvfs:
        type: array
        items: {type: int, min: 0}
        min_items: 10
        max_items: 10
        optional: true
  log:
    type: array
    description: Send a batch of log entries.
    min_items: 1
    items:
      type: object
      fields:
        level: {type: string, max_bytes: 16, enum: [Debug, Info, Warning, Error, Critical]}
        text: {type: string, max_bytes: 4096}
        create_datetime: {type: string, max_bytes: 64, optional: true}

defaults:
  codec:
    default: json
    string: utf8
    bytes: raw
  optional: false
  nullable: false
  extra: false
  routing: broadcast
  qos: 0
```

Each standard Input and Output gets its own UnitIO record when the Unit is created or synchronized. The SDK implements all standard commands in the contract.

## Unit conversions

Numeric Output and Input either declare UCUM 2.2 units of the same dimension or both omit `unit`. Backend compares ranges after applying scale and offset, for example from `ms` to `s` or from `Cel` to `[degF]`. If a conversion is unavailable, the check returns the `unit` reason.

The dictionary's `type_limits` section defines the base ranges for numeric IOs, including nested fields. In `v1`, these ranges are signed `int64` and finite `float64`. Backend fills missing bounds from the dictionary. Explicit bounds must fit within the type's range.

## Type conversion and compatibility

`POST /unit_ios/check_link_compatibility` checks a pair by `output_uuid` and `input_uuid`. Backend reads the schemas from both Units' selected commits. With `routing: selected-link`, it compares `data` with the Input schema. Link creation applies the same rules. When compatibility depends on an `any` value, the link is allowed and the preview response includes `depends_on_value: true`.

General rules:

- Compatibility is checked in the Output → Input direction.
- After conversion, the message must conform to the Input schema, including ranges, required fields, and size limits.
- An incompatible message is rejected, and the error is recorded on UnitIO.

| Output ↓ / Input → | bool | int | float | string | object | array | any | bytes |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| **bool** | 🟩 | 🟩 | 🟩 | 🟥 | 🟥 | 🟥 | 🟩 | 🟥 |
| **int** | 🟩 | 🟩 | 🟩 | 🟩 | 🟥 | 🟥 | 🟩 | 🟥 |
| **float** | 🟩 | 🟩 | 🟩 | 🟩 | 🟥 | 🟥 | 🟩 | 🟥 |
| **string** | 🟥 | 🟥 | 🟥 | 🟩 | 🟥 | 🟥 | 🟩 | 🟥 |
| **object** | 🟥 | 🟥 | 🟥 | 🟥 | 🟨 | 🟥 | 🟩 | 🟥 |
| **array** | 🟥 | 🟥 | 🟥 | 🟥 | 🟥 | 🟨 | 🟩 | 🟥 |
| **any** | 🟨 | 🟨 | 🟨 | 🟨 | 🟨 | 🟨 | 🟩 | 🟥 |
| **bytes** | 🟥 | 🟥 | 🟥 | 🟥 | 🟥 | 🟥 | 🟥 | 🟩 |

Details:

- 🟩 permits type conversion but does not override Input constraints: range, enum, format, size, and other conditions are checked after conversion.
- Numbers ↔ bool: false → 0, true → 1; zero → false, any nonzero number → true. No rounding is applied first: 0.1 → true.
- float → int: round to the nearest integer, with ties rounded away from zero: 1.5 → 2, -1.5 → -2. Overflow, NaN, and infinities are rejected.
- Numbers → string: decimal representation without thousands separators, using a period as the decimal separator. Reverse conversion is not supported.
- object → object: Backend matches fields by name and variants by `action`, recursively. The Output must guarantee every required Input field. An Input with `extra: true` accepts additional keys. When the Input declares variants, every allowed string `action` from the Output must match an Input variant.
- array → array: the entire Output length range must fit within the Input range. Item schemas are checked recursively. For an array with `max_items: 0`, the length check is sufficient.
- any → a specific type: the link is allowed, but each message is evaluated using the value's actual type and this table. For example, a number from any can be passed to int, but an object cannot.
- any contains JSON values, including null, but not raw bytes. Passing null to a specific type requires `nullable: true`.
- Units and ranges: numeric conversion first converts units of the same physical quantity, then converts the type. Guaranteed compatibility requires the entire converted Output range to fit within the Input range.

## Schema capabilities

`POST /unit_ios/check_input_state/{uuid}` validates the `state` string using the same rules as `PATCH /unit_ios/set_state_input/{uuid}`. Use JSON text for `json`, text without a NUL character for `utf8`, and Base64 for `raw`. MQTT receives the decoded bytes for `raw` and the original UTF-8 bytes for the other codecs. The preview returns HTTP 204 without storing or publishing the value. Invalid values return HTTP 422.

1. `README.md` generation, similar to the existing endpoint
1. Partial typing for DataPipe, possibly with suggestions for some parameters (a separate endpoint)
    - `POST /unit_ios/check_data_pipe_config` checks YAML against the selected UnitIO schema when the request includes `uuid`. Without `uuid`, it checks the YAML fields and structure.
    - `Number`, numeric transformations, and aggregation require an `int` or `float` UnitIO. Slicing is available in `Text` mode. Numeric filter values and active thresholds must fit the schema's `min` and `max`.
    - `GET /unit_ios/get_data_pipe_config_options/{uuid}` returns the available policies, filter thresholds, aggregation functions, and transformations per mode, plus the numeric filter range and time window sizes.
    - The client has an IDE for editing YAML.
1. IO compatibility analysis (a separate endpoint)
    - Type compatibility is defined above.
    - Declared ranges must be compatible: the Output range must fit within the Input range; otherwise, the link is incompatible.
1. Validation when entering Input values (a separate endpoint)
1. Unit update hints (a separate endpoint)
    - `POST /units/check_manual_update/{uuid}` accepts the same body as the Unit update. Backend compares the schemas of the commit selected by the server and the proposed manual `target_commit`.
    - Warnings identify changed fields by path, including nested fields. Type changes include the previous and new types. The warnings are advisory, and the update remains available.
