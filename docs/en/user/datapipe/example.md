# DataPipe examples

These YAML configurations are also available in the client editor. Use them to [configure a pipeline](/user/datapipe/datapipe) and substitute values that your IO allows.

Start with one example.

1. Choose `Copy example` in the editor, paste it in place of the current YAML, adapt the fields to your topic and select `Check`.
2. Save after validation.
3. To compare the result with your expectations, send new messages from the device and open `Data` on the topic card.

## LastValue

Keeps the latest sample and accepts an update at most once every five seconds.

```yaml
active_period:
  type: Permanent
filters:
  type_input_value: Text
  max_rate: 5
  last_unique_check: false
  max_size: 0
  max_chars: 500
processing_policy:
  policy_type: LastValue
```

1. After an accepted `open` message, send `closed` two seconds later. The stored value remains `open`.
2. Send `closed` again six seconds after the first message. The stored value should now be `closed`.

## NRecords

Keeps the latest 512 records carrying one of the three allowed text values.

```yaml
active_period:
  type: FromDate
  start: '2023-11-15T00:00:00+00:00'
filters:
  type_input_value: Text
  type_value_filtering: WhiteList
  filtering_values:
  - Alarm
  - Error
  - Warning
  max_rate: 0
  last_unique_check: true
  max_size: 100
processing_policy:
  policy_type: NRecords
  n_records_count: 512
```

For `Alarm`, `Alarm`, `Info`, `Warning`, the stored sequence is `Alarm`, `Warning`.

The second message repeats the last value and `Info` is missing from the allowed list. Letter case matters.

## TimeWindow

Stores samples from the past day. Use a numeric IO with a range that includes 0–100.

```yaml
active_period:
  type: ToDate
  end: '2030-11-15T00:00:00+00:00'
filters:
  type_input_value: Number
  type_value_threshold: Range
  threshold_min: 0
  threshold_max: 100
  max_rate: 60
  last_unique_check: false
  max_size: 50
transformations:
  round_decimal_point: 2
processing_policy:
  policy_type: TimeWindow
  time_window_size: 86400
```

1. Check that `end` is still in the future.
2. Send `23.456` and then `102` one minute later.

The first number rounds to `23.46` and the second exceeds the upper filter bound.

## Aggregation

Computes the average every 15 minutes. Use a numeric IO whose range includes the thresholds and excluded values.

```yaml
active_period:
  type: DateRange
  start: '2023-11-15T00:00:00+00:00'
  end: '2200-11-15T00:00:00+00:00'
filters:
  type_input_value: Number
  type_value_filtering: BlackList
  filtering_values:
  - -127.00
  - 85.00
  type_value_threshold: Range
  threshold_min: -50
  threshold_max: 120
  max_rate: 0
  last_unique_check: true
  max_size: 100
transformations:
  round_decimal_point: 2
processing_policy:
  policy_type: Aggregation
  time_window_size: 900
  aggregation_functions: Avg
```

If a window receives `20`, `85` and `24`, the pipeline excludes `85` and calculates an average of `22`.

To average all readings including repeats, set `last_unique_check` to `false`.

## Alerts

Creates an alert after three consecutive accepted values in the inclusive range from 18 to 26. Alerts arrive at most once per minute.

```yaml
active_period:
  type: Permanent
filters:
  type_input_value: Number
  max_rate: 0
  last_unique_check: false
  max_size: 50
processing_policy:
  policy_type: LastValue
alerts:
  is_enabled: true
  type_value_threshold: Range
  threshold_min: 18
  threshold_max: 26
  consecutive_count: 3
  max_frequency: 60
```

For `20`, `21`, `30`, `22`, `23`, `24` the first alert fires at `24`.

The value `30` breaks the streak. If the streak continues after the first alert, a new matching value can trigger the next alert once a minute has elapsed.

For a **high-temperature** alert, change `Range` to `Min` in `alerts`, set `threshold_min: 30` and remove `threshold_max`. This matches values of 30 and above.

Confirm that the manifest allows these values and that `filters` lets them through.
