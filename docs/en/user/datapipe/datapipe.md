# DataPipe

DataPipe processes input and output `UnitIO` messages on the server. It filters messages, transforms and stores samples, and generates alerts. [IO payload types and constraints](/developer/mqtt/struct-topic-messages) are checked before the pipeline. DataPipe stores a processed copy. Links deliver messages according to the [MQTT and type rules](/user/unit/io).

## Enabling

1. Check that the instance has `pu_ff_datapipe_enable` enabled. Open a Unit you created, then `Inputs and outputs` → the relevant `UnitIO` → `DataPipe`.
2. Turn on `DataPipe`. Open the `Editor` and configure the YAML.
3. Save the configuration. Open `Data` and check for samples after publishing a message. [Dashboards](/user/dashboards) use stored samples.

## Defaults

- The standard `state` and `log` outputs start with `Permanent` and a `TimeWindow` of 86,400 seconds.
- The standard `update`, `env_update`, `io_topics_update`, `log_sync`, and `reset` inputs start with `Permanent` and `LastValue`.
- **Default last value** enables `Permanent` and `LastValue` for new custom IOs. Turning it on also fills empty configurations on existing IOs. Users retain control of saved configurations and their toggles.
- The default `LastValue` accepts a message at most once every five seconds. It uses `Number` for `int` and `float` and `Text` for other types. For custom UTF-8 and raw binary IO, it derives `max_chars` from a declared `max_bytes`, accounting for Base64 encoding of binary values. Custom JSON IO follows the manifest and instance MQTT limits.

## Unit logs

The `log` output keeps all received batches while DataPipe collection is enabled, with rate and size filters and duplicate checking turned off by default. Edit the configuration in `Inputs and outputs` → `log` → `DataPipe`.

Filters and retention policies apply to whole MQTT batches. `NRecords` counts batches, and `LastValue` keeps the latest batch. If you add transformations, keep the resulting JSON array valid so that [`Logs`](/user/unit/manage#control-unit) can display its entries.

## Editor

Start typing a YAML key or value. Suggestions depend on the selected I/O and the fields you have filled in. For example, after `policy_type: NRecords`, the editor suggests the required `n_records_count` field on the next line in that section.

Press `Ctrl+Space` or select **Suggestions** to open the list at the cursor. Use ↑ and ↓ to choose an entry and press `Tab` or `Enter` to insert it. On a phone, tap an entry. Press `Esc` to close the list.

The editor marks errors and missing fields as you type. Select a message below the text to jump to the line. When there are no local errors, the editor sends the YAML to your instance for validation after a pause in typing. **Check** runs validation manually. Only **Save** applies the configuration.

Use the **YAML file** menu to upload or download a file. **Copy example** places the selected [template](/user/datapipe/example) on the clipboard so you can paste it into your draft. **Download data** on the DataPipe screen exports [CSV](/user/datapipe/import).

For automation, use `GET /data-pipes/{uuid}/options`. Send the YAML file in the multipart `data` field to `POST /data-pipes/validate` or `PUT /data-pipes/{uuid}/config`. For validation against a specific IO, pass its UUID in the `uuid` query parameter. Saving and downloading the configuration use the IO UUID in the path. Download with `GET /data-pipes/{uuid}/config`. Paths are relative to `/api/v1`.

## Parameter reference

The `active_period`, `filters`, and `processing_policy` stages are required. Add `transformations` and `alerts` as needed. Messages are processed in this order. The server evaluates alert conditions after transformations for each accepted message, including with aggregation.

## active_period

| Field | Meaning |
| --- | --- |
| `type` | `Permanent` always accepts messages, `FromDate` starts after `start`, `ToDate` stops at `end`, and `DateRange` accepts messages between `start` and `end` |
| `start` | Required for `FromDate` and `DateRange`. Example value `2026-01-01T00:00:00Z` |
| `end` | Required for `ToDate` and `DateRange`. It must be later than `start` for a date range |

MQTT processing excludes the endpoints. Use dates with a time zone.

## filters

| Field | Meaning |
| --- | --- |
| `type_input_value` | Required. `Text` works with every IO type, including structured values as JSON and raw bytes as Base64. `Number` works with `int` and `float`. Numeric operations use double-precision floating point |
| `type_value_filtering`, `filtering_values` | `WhiteList` accepts listed values, and `BlackList` accepts the rest. If a mode is set, list numbers for `Number` or strings for `Text` |
| `type_value_threshold`, `threshold_min`, `threshold_max` | The `Min`, `Max`, and `Range` modes set inclusive integer bounds for `Number`. Set the lower bound for `Min`, the upper bound for `Max`, or both for `Range` |
| `max_rate` | Minimum seconds between accepted messages. `0` or an omitted field removes this limit |
| `last_unique_check` | When `true`, compares the incoming value with the last value after transformation. Defaults to `false` |
| `max_size` | Length limit in bytes before transformations. `0` or an omitted field removes the pipeline limit. Binary messages are measured in Base64 |
| `max_chars` | Length limit in Unicode characters before transformations. Binary messages are measured in Base64 |

Numeric list entries and bounds must fit the manifest range for the `UnitIO`. The `max_size` cannot exceed the MQTT payload limit in [instance settings](/deployment/instance-settings#mqtt).

## transformations

| Mode | Field | Meaning |
| --- | --- | --- |
| `Number` | `multiplication_ratio` | Multiplier. The product is formatted to six decimal places before any subsequent rounding |
| `Number` | `round_decimal_point` | Nonnegative number of decimal places. `0` produces a whole-number representation |
| `Text` | `slice_start`, `slice_end` | The starting position is inclusive and the end is exclusive. Byte indexes start at zero and negative indexes count from the end. Omit these fields to keep the full text |

When slicing UTF-8 text, choose character boundaries so the result remains valid text.

## processing_policy

| `policy_type` | Stored data | Additional fields |
| --- | --- | --- |
| `LastValue` | The latest sample and its time in PostgreSQL | |
| `NRecords` | The most recent records in ClickHouse | `n_records_count` from 1 to 1024 |
| `TimeWindow` | Unexpired records in ClickHouse | `time_window_size` in seconds |
| `Aggregation` | One aggregate per nonempty window in ClickHouse | `Number` mode, `time_window_size`, and one `aggregation_functions` value from `Avg`, `Min`, `Max`, `Sum` |

Choose a `time_window_size` from the pipeline options. The 1.6.0 instance reports `60, 300, 600, 900, 1200, 1800, 3600, 7200, 10800, 14400, 21600, 28800, 43200, 86400` seconds.

## alerts

The server creates alerts for the Unit's creator when `pu_ff_notification_enable` and `alerts.is_enabled: true` are set. Use the same list and threshold fields as in the filters. `WhiteList` matches a listed value and `BlackList` matches an unlisted value. `Min` and `Max` include their bounds, and `Range` matches within both bounds. When both rules are set, a value must match both. Without rules, every accepted value matches.

Set `consecutive_count` for the required streak of matches and `max_frequency` for the minimum interval between alerts in seconds. Set both explicitly. The server enforces a minimum interval of 10 seconds. A value that reaches the alert stage and fails the condition resets the streak. Delivery depends on [notification settings](/user/alerts#settings).
