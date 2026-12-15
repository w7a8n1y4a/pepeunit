# DataPipe examples

These YAML configurations are also available in the client editor. Use them to [configure a pipeline](/user/datapipe/datapipe) and substitute values that your IO allows.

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
