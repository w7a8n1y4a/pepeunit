# unit.yml

Положите `unit.yml` в корень Git-репозитория. Это контракт окружения и MQTT-топиков аппарата. Pepeunit 1.6.0 поддерживает контракт версии V1 и проверяет манифест выбранного тега при создании аппарата и смене версии. Предельный размер файла — 1 МиБ.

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

## Разделы

Раздел | Что задаёт
-- | --
`contract_version` | Версию формата манифеста и его словаря. Для Pepeunit 1.6.0 используйте `v1`
`search` | Обязательные поля `type`, `name`, `platforms`, `description`. Они участвуют в поиске репозиториев и генерации README
`docs` | Необязательные `installation`, `algorithm`, `video`, `schema`, `images`, `models`. См. [генерацию README](/developer/files/struct-readme)
`env` | Объявления пользовательских переменных окружения
`input`, `output` | Имена и объявления MQTT-входов и выходов

Для `search.type` доступны `sensor`, `actor`, `controller`, `observer`, `gateway`. Поле `name` должно быть непустым. Пишите описание, установку и алгоритм на английском, чтобы их было проще использовать в поиске и README.

Держите имена IO уникальными в обоих направлениях. Допустимы латинские буквы, цифры, `_`, `-`, `.`. У имён переменных окружения первый символ — латинская буква или подчёркивание, следующие могут быть и цифрами. Словарь дополняет манифест служебными переменными и [топиками](/developer/mqtt/default-mqtt-command). Опускайте служебные объявления или ссылайтесь на них пустым объектом в исходном разделе, например `state: {}` в `output`.

## Платформы

В `search.platforms` перечислите цели сборки в виде плоского списка строк. Для микроконтроллера указывайте серию, например `esp32s3` или `stm32f4`. Для нативной сборки указывайте ОС и архитектуру, например `linux-amd64` или `windows-arm64`. Общие значения `linux`, `windows` и `macos` тоже допустимы.

Каждый идентификатор состоит из строчных латинских букв и цифр. Группы символов можно разделять одиночными дефисами. Можно указать свою платформу по тому же правилу, например `my-platform-v2`. В `platform_examples` примеры собраны по семействам. [Словарь v1](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml)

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

`optional: true` допускает отсутствие поля, `nullable: true` допускает значение `null`. Ограничения окружения действуют рекурсивно внутри элементов, полей и вариантов. `example` показывает допустимое значение, `default` задаёт начальное. Используйте `secret: true` для секретного поля и оставляйте реальные ключи и пароли в окружении аппарата.

Шаблон редактора включает все ключи из `env`, в том числе поля без `default`. Если настройка может оставаться `null` на части платформ, объявите её как `nullable: true` и опишите, когда её требуется заполнить. [Генерация окружения](/development-pepeunit/mechanics/alg-env)

## Именованные примеры

В необязательном словаре `examples` указывайте полные значения и короткие подписи на английском. Сервер проверяет каждое значение по объявлению поля. Для входа клиент может подставить выбранное значение в редактор сообщения или создать из него кнопку управления на дашборде. Записывайте JSON обычными значениями YAML, сообщения UTF-8 строками, а двоичные данные строками в стандартном Base64. Для одного иллюстративного значения доступно поле `example`.

## Транспорт и маршрутизация

На верхнем уровне объявления IO можно указать `codec` и `qos`. По умолчанию словарь выбирает `json`, для обычной строки — `utf8`, для байтов — `raw`. QoS поддерживает `0` и `1`. При QoS 1 обработчик должен учитывать повторную доставку.

На числах `unit` задаёт единицу в синтаксисе UCUM 2.2. Сервер проверяет диапазоны и возможность пересчёта при связывании. `routing: broadcast` пересылает значение связанным входам. Для `routing: selected-link` объявите выход как JSON-объект с `input_uuid` (строка UUID) и `data` нужного типа. Сообщение пойдёт только к этому связанному входу. [Совместимость типов](/developer/mqtt/struct-topic-messages#совместимость-связей).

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

Вход `relay` принимает `{"action":"set","enabled":true}` и `{"action":"pulse","duration":500}`. Поле `action` определяет, какие поля обязательны.

Чтобы отправить команду, возьмите UUID выхода `send_command` из `io_topics.yml`, запросите связанные входы через `GET /api/v1/unit-io?output_uuid=...` и подставьте UUID входа `relay` в `input_uuid`.

```json
{"input_uuid":"2d98b4ba-c935-4379-8e1a-520e76018c17","data":{"action":"pulse","duration":500}}
```

## Проверка и публикация

Откройте `Инструменты` и выберите или перетащите файл в блок `Проверка манифеста`. Также можно отправить YAML как поле `file` формы multipart в `POST /api/v1/manifests/validate`. Пустой массив означает успешную проверку. У каждой ошибки есть `path`, `message` и `error_code`.

Опубликуйте тег с проверенным манифестом и синхронизируйте репозиторий на инстансе. Значения для устройства выдаются отдельно в [`.env`](/developer/files/struct-env-json), адреса MQTT — в [`io_topics.yml`](/developer/files/struct-io-topics-yml). [Swagger dev-стенда](https://devunit.pepeunit.com/docs).
