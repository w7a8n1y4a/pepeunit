# unit.yml

Положите `unit.yml` в корень Git-репозитория. Файл описывает окружение и MQTT-топики аппарата. Pepeunit 1.8.1 проверяет манифест выбранного тега при создании аппарата и смене версии.

- Максимальный размер файла — **1 МиБ**.
- Используйте один документ YAML с ключами из справочника.
- Заключайте в кавычки строки, похожие на числа, даты или логические значения.

:::info Совместимость с 1.6
Сервер 1.8 сохранил формат V1. Версию контракта выбирают независимо от версии сервера и тега программы. Даже для прошивки `v2.0.0` укажите `contract_version: v1`.

При чтении старых тегов сервер игнорирует `search.execution_type` со значением `compiled` или `interpreted`. Удалите это поле перед загрузкой манифеста в валидатор.
:::

## Минимальный пример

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

В коде программы задайте период измерений по `SAMPLE_INTERVAL`. После установки проверьте управление через вход `set_sampling`.

1. Отправьте `true`. Выход `temperature` должен периодически передавать число, например `21.5`.
2. Отправьте `false`. Публикация должна прекратиться.

## Разделы

Раздел | Что задаёт
-- | --
`contract_version` | Версию формата манифеста и его словаря. Для Pepeunit 1.8.1 используйте `v1`
`search` | Обязательные поля `type`, `name`, `platforms`, `description`. Они участвуют в поиске репозиториев и генерации README
`docs` | Необязательные `installation`, `algorithm`, `video`, `schema`, `images`, `models`. См. [генерацию README](/developer/files/struct-readme)
`env` | Объявления пользовательских переменных окружения
`input`, `output` | Имена и объявления MQTT-входов и выходов

**Поля поиска**

- Для `search.type` выберите `sensor`, `actor`, `controller`, `observer` или `gateway`.
- Укажите непустое имя в `search.name`.
- Пишите описание, установку и алгоритм на английском, чтобы их было проще использовать в поиске и README.

**Имена и служебные объявления**

- Имена IO должны быть уникальными в обоих направлениях. Допустимы латинские буквы, цифры, `_`, `-`, `.`.
- Имя переменной окружения начинается с латинской буквы или подчёркивания. В следующих позициях допустимы и цифры.
- Служебные переменные окружения добавляет словарь. Опустите их в `env`.
- Служебные [топики](/developer/mqtt/default-mqtt-command) можно опустить либо указать пустым объектом в исходном разделе, например `state: {}` в `output`. Направление, тип и QoS фиксированы.

## Платформы

В `search.platforms` перечислите цели сборки в виде плоского списка строк.

| Цель | Примеры |
| --- | --- |
| Серия микроконтроллера | `esp32s3`, `stm32f4` |
| ОС и архитектура нативной сборки | `linux-amd64`, `windows-arm64` |
| ОС без привязки к архитектуре | `linux`, `windows`, `macos` |
| Своя платформа | `my-platform-v2` |

Используйте строчные латинские буквы и цифры. Группы символов можно разделять одиночными дефисами. В `platform_examples` примеры собраны по семействам. [Словарь v1](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml).

## Типы полей

Тип | Параметры
-- | --
`bool` | Логическое значение. В окружении нужен `enum` из логических значений
`int` | Знаковое 64-битное целое. В окружении обязательны `min` и `max` или `enum`
`float` | Конечное число двойной точности. В окружении обязательны `min` и `max` или `enum`
`string` | Текст. Для окружения нужен `max_length` в кодовых точках. Для IO можно задать `max_bytes`, `enum` и `format: uuid`
`object` | `fields` объявляет поля. `variants` задаёт набор полей по строковому `action`. В окружении нужно явное `extra: false`
`array` | `items` задаёт схему элемента, `min_items` и `max_items` ограничивают длину. В окружении `max_items` обязателен
`any` | Произвольное JSON-значение для IO
`bytes` | Двоичные данные для IO. Используйте `codec: raw` и `max_bytes`

**Общие параметры**

- `optional: true` разрешает пропустить поле.
- `nullable: true` разрешает передать значение `null`.
- `example` показывает допустимое значение. `default` задаёт начальное значение.
- `secret: true` помечает секретное поле. Храните реальные ключи и пароли в окружении аппарата.

Шаблон редактора включает все ключи из `env`, в том числе поля без `default`. Если настройка может оставаться `null` на части платформ, объявите её как `nullable: true` и опишите, когда её требуется заполнить. [Генерация окружения](/development-pepeunit/mechanics/alg-env)

**Ограничения во вложенных полях**

Ограничения окружения действуют рекурсивно внутри элементов, полей и вариантов. В примере ниже к `env` добавлены два поля.

- Для `ENABLED` перечислите логические значения без кавычек.
- В `PROFILE` закройте список полей через `extra: false`.
- Для `limits` ограничьте длину массива и числовой диапазон каждого элемента.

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

- Значения `enum` должны быть уникальными и соответствовать типу поля.
- В `env` длина строки считается в кодовых точках Unicode. Для IO задавайте лимит байтов. Например, `max_bytes: 4` пропустит `аб` в UTF-8, но отклонит `абв`.
- Типы `any` и `bytes` доступны только в IO. Сырые байты допускаются только на верхнем уровне.

## Именованные примеры

В необязательном словаре `examples` свяжите короткую английскую подпись с полным значением. Сервер проверит каждое значение по объявлению поля.

- **Подпись** должна содержать от 1 до 120 символов без управляющих символов. Подпись из одних пробелов не принимается.
- **Значение** зависит от кодека. Для JSON используйте значения YAML, для UTF-8 — строки, для двоичных данных — строки в стандартном Base64.
- **Применение** зависит от направления. Для входа клиент может подставить значение в редактор сообщения или создать кнопку управления на дашборде.

Для одного иллюстративного значения используйте `example`.

## Транспорт и маршрутизация

Задавайте `codec` и `qos` на уровне всего топика. Внутри `fields`, `variants` и `items` они недопустимы.

| Параметр | Как выбрать |
| --- | --- |
| `codec` | По умолчанию `json`, для обычной строки — `utf8`, для байтов — `raw` |
| `nullable` | Для строки с `nullable: true` используйте JSON, чтобы различать `"null"` и `null`. Кодеки `raw` и `utf8` требуют `nullable: false` |
| `qos` | Поддерживаются `0` и `1`. При QoS 1 учитывайте повторную доставку |
| `unit` | Единица числового поля в синтаксисе UCUM 2.2. Сервер проверяет диапазоны и возможность пересчёта при связывании |

**Маршрутизация** задаётся только для выхода.

- `routing: broadcast` пересылает значение связанным входам.
- `routing: selected-link` передаёт данные одному связанному входу. Объявите выход как JSON-объект с полями `input_uuid` (строка UUID) и `data` нужного типа.

[Совместимость типов](/developer/mqtt/struct-topic-messages#совместимость-связей).

### Пример манифеста с вариантами и адресной отправкой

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

Поле `action` определяет обязательные поля входа `relay`. Сервер добавляет его по имени варианта. Не объявляйте `action` внутри варианта и не включайте `extra: true`.

| Вариант | Сообщение |
| --- | --- |
| Включить реле | `{"action":"set","enabled":true}` |
| Импульс на 500 мс | `{"action":"pulse","duration":500}` |

1. Возьмите UUID выхода `send_command` из `io_topics.yml`.
2. Запросите связанные локальные входы через `GET /api/v1/unit-io?output_uuid=...`.
3. Подставьте UUID входа `relay` в `input_uuid` и отправьте команду.

```json
{"input_uuid":"2d98b4ba-c935-4379-8e1a-520e76018c17","data":{"action":"pulse","duration":500}}
```

## Проверка и публикация

Войдите на инстанс и выберите способ проверки.

- **В клиенте** откройте **Инструменты → Проверка манифеста**. Выберите или перетащите файл.
- **Через API** отправьте YAML как поле `file` формы multipart в `POST /api/v1/manifests/validate`. Передайте JWT пользователя в `x-auth-token`. [Swagger dev-стенда](https://devunit.pepeunit.com/docs).

Пустой массив означает успех. У каждой ошибки есть `path`, `message` и `error_code`.

1. Опубликуйте тег с проверенным манифестом.
2. Синхронизируйте репозиторий на инстансе.
3. Получите значения для устройства в [`.env`](/developer/files/struct-env-json) и адреса MQTT в [`io_topics.yml`](/developer/files/struct-io-topics-yml).

**Смена контракта работающего аппарата**

1. Перед ручной сменой версии отправьте в `POST /api/v1/units/{uuid}/firmware/preview` предполагаемые изменения, включая `is_auto_update_unit: false` и `repository_tag_uuid`. Предпросмотр не устанавливает программу.
2. Сравните `selected_tag_name` и `target_tag_name`. В `warnings` ищите путь к полю и вид изменения, например `type_changed` или `removed`.
3. Для нового обязательного параметра предусмотрите значение по умолчанию или шаг настройки. При переименовании топика проверьте старые связи и обработчики.
4. Опробуйте обновление на одном аппарате. Проверьте [формат сообщений](/developer/mqtt/struct-topic-messages) и [установку из релиза](/developer/release-assets).
