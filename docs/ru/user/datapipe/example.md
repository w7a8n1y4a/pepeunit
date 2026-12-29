# Примеры DataPipe

Эти YAML-конфигурации доступны и в редакторе клиента. Используйте их для [настройки конвейера](/user/datapipe/datapipe) и подставьте допустимые значения для вашего IO.

Начните с одного примера.

1. В редакторе выберите `Скопировать пример`, вставьте его вместо текущего YAML, укажите параметры для своего топика и нажмите `Проверить`.
2. Только после проверки сохраните конфигурацию.
3. Чтобы сравнить результат с ожидаемым, отправляйте новые сообщения с устройства и смотрите `Данные` на карточке топика.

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

1. После принятого сообщения `open` отправьте `closed` через две секунды. Последним значением останется `open`.
2. Отправьте `closed` ещё раз через шесть секунд после первого сообщения. Теперь в данных будет `closed`.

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

Для последовательности `Alarm`, `Alarm`, `Info`, `Warning` сохранятся `Alarm` и `Warning`.

Второе сообщение совпадает с предыдущим, а `Info` отсутствует в разрешённом списке. Регистр букв важен.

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

1. Проверьте, что дата `end` ещё не наступила.
2. Пришлите `23.456`, затем через минуту `102`.

Первое число округлится до `23.46`, второе выйдет за верхнюю границу фильтра.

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

Если за одно окно пришли значения `20`, `85` и `24`, конвейер исключит `85` и вычислит среднее `22`.

Для средней по всем замерам, включая повторы, измените `last_unique_check` на `false`.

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

Значения `20`, `21`, `30`, `22`, `23`, `24` дадут первое уведомление на `24`.

Число `30` прерывает серию. После первого уведомления продолжающаяся серия позволит отправить следующее, когда пройдёт минута и придёт новое подходящее значение.

Если оповещение требуется **при превышении** температуры, замените в блоке `alerts` режим `Range` на `Min`, задайте `threshold_min: 30` и удалите `threshold_max`. Теперь учитываются значения от 30 включительно.

Убедитесь, что такие значения разрешены в манифесте и проходят `filters`.
