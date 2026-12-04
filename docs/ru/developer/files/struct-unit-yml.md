# unit.yml

Положите `unit.yml` в корень Git-репозитория. Это контракт окружения и MQTT-топиков аппарата. Pepeunit 1.6 поддерживает `contract_version: v1` и проверяет манифест выбранного коммита при создании аппарата и смене версии. Предельный размер файла — 1 МиБ.

## Минимальный пример

```yaml
contract_version: v1
search:
  type: sensor
  execution_type: interpreted
  name: temperature-probe
  platforms: [linux]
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
`contract_version` | Версию словаря платформы. Для 1.6 используйте `v1`
`search` | Обязательные поля `type`, `execution_type`, `name`, `platforms`, `description`. Они участвуют в поиске репозиториев и генерации README
`docs` | Необязательные `installation`, `algorithm`, `video`, `schema`, `images`, `models`. См. [генерацию README](/developer/files/struct-readme)
`env` | Объявления пользовательских переменных окружения
`input`, `output` | Имена и объявления MQTT-входов и выходов

Для `search.type` доступны `sensor`, `actor`, `controller`, `observer`, `gateway`. `execution_type` принимает `interpreted` или `compiled`. Словарь `v1` допускает `esp8266`, `esp32`, `esp32s3`, `esp32c6`, `esp32c3`, `linux`, `windows`, `macos` в `platforms`. Поле `name` должно быть непустым. Пишите описание, установку и алгоритм на английском, чтобы их было проще использовать в поиске и README.

Держите имена IO уникальными в обоих направлениях. Допустимы латинские буквы, цифры, `_`, `-`, `.`. У имён переменных окружения первый символ — латинская буква или подчёркивание, следующие могут быть и цифрами. Словарь дополняет манифест служебными переменными и [топиками](/developer/mqtt/default-mqtt-command). Опускайте служебные объявления или ссылайтесь на них пустым объектом в исходном разделе, например `state: {}` в `output`.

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

## Транспорт и маршрутизация

На верхнем уровне объявления IO можно указать `codec` и `qos`. По умолчанию словарь выбирает `json`, для обычной строки — `utf8`, для байтов — `raw`. QoS поддерживает `0` и `1`. При QoS 1 обработчик должен учитывать повторную доставку.

На числах `unit` задаёт единицу в синтаксисе UCUM 2.2. Сервер проверяет диапазоны и возможность пересчёта при связывании. `routing: broadcast` пересылает значение связанным входам. Для `routing: selected-link` объявите выход как JSON-объект с `input_uuid` (строка UUID) и `data` нужного типа. Сообщение пойдёт только к этому связанному входу. [Форматы и совместимость](/developer/mqtt/struct-topic-messages).

[Пример манифеста с вариантами и адресной отправкой](/roadmap/type-for-schemas).

## Проверка и публикация

Откройте `Библиотека` → `Инструменты` → `Проверить манифест` или отправьте YAML как поле `file` формы multipart в `POST /pepeunit/api/v1/unit_manifests/validate`. Пустой массив означает успешную проверку. У каждой ошибки есть `path`, `message` и `error_code`.

Сохраните проверенный файл в Git и синхронизируйте репозиторий на инстансе. Значения для устройства выдаются отдельно в [`.env`](/developer/files/struct-env-json), адреса MQTT — в [`io_topics.yml`](/developer/files/struct-io-topics-yml). [OpenAPI dev-стенда 1.6.0](https://devunit.pepeunit.com/pepeunit/docs).
