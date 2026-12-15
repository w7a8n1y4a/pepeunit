# Примеры DataPipe

Эти YAML-конфигурации доступны и в редакторе клиента. Используйте их для [настройки конвейера](/user/datapipe/datapipe) и подставьте допустимые значения для вашего IO.

## LastValue

Сохраняет последнее значение, пропуская не чаще одного обновления в 5 секунд.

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

Хранит последние 512 записей с одним из трёх указанных текстовых значений.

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

Сохраняет показания за последние сутки. Требуется числовой IO с диапазоном, включающим 0–100.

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

Считает среднее за 15 минут. Нужен числовой IO, диапазон которого включает указанные пороги и значения исключений.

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

Формирует уведомление после трёх принятых значений подряд в диапазоне от 18 до 26 включительно. Уведомления приходят не чаще раза в минуту.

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
