# Типизация IO в версии 1.6

Типизация реализована в 1.6. Настройки устройства, типы сообщений и единицы измерения берутся из [`unit.yml`](/developer/files/struct-unit-yml). Клиент и устройства получают значения и адреса через [`.env`](/developer/files/struct-env-json) и [`io_topics.yml`](/developer/files/struct-io-topics-yml). Форматы 1.5 перечислены в [миграции](/developer/migration-1-6).

## Пример манифеста

Пример показывает команду с вариантами, массив показаний, текст, байты и адресную отправку. Его можно загрузить целиком в [проверку манифеста](/developer/files/struct-unit-yml#проверка-и-публикация).

```yaml
contract_version: v1
search:
  type: controller
  execution_type: interpreted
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

## Объекты и адресная отправка

`variants` объявляет объект с обязательным полем `action`. Для `relay` допустимы `{"action":"set","enabled":true}` и `{"action":"pulse","duration":500}`. Обязательные поля берутся из выбранного варианта. `nullable: true` позволяет передать `null`, `optional: true` позволяет пропустить поле.

Чтобы отправить команду через `send_command`, возьмите UUID своего выхода из `io_topics.yml`, запросите `GET /pepeunit/api/v1/unit_ios?output_uuid=...` и подставьте UUID связанного входа. Пример для `relay`.

```json
{"input_uuid":"2d98b4ba-c935-4379-8e1a-520e76018c17","data":{"action":"pulse","duration":500}}
```

## Словарь платформы

Контракт `v1` задаёт имена, типы, диапазоны чисел, допустимые платформы, служебные входы и выходы, значения по умолчанию и версию UCUM. Словарь размещён в исходниках сервера. [Словарь v1](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/4d24abb3/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml)

## Преобразование типов и совместимость

Строки обозначают тип выхода, столбцы тип входа. ✓ допускает проверку связи при выполнении ограничений полей, ? означает проверку конкретного значения при пересылке, — обозначает несовместимую пару.

| Output → Input | bool | int | float | string | object | array | any | bytes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `bool` | ✓ | ✓ | ✓ | — | — | — | ✓ | — |
| `int` | ✓ | ✓ | ✓ | ✓ | — | — | ✓ | — |
| `float` | ✓ | ✓ | ✓ | ✓ | — | — | ✓ | — |
| `string` | — | — | — | ✓ | — | — | ✓ | — |
| `object` | — | — | — | — | ✓ | — | ✓ | — |
| `array` | — | — | — | — | — | ✓ | ✓ | — |
| `any` | ? | ? | ? | ? | ? | ? | ✓ | — |
| `bytes` | — | — | — | — | — | — | — | ✓ |

Для гарантированной совместимости диапазон, варианты, поля, значения перечислений и длины выхода должны помещаться в ограничения входа. Числа могут преобразовываться в десятичный текст. Для числовых единиц сервер сначала применяет пересчёт UCUM и затем преобразует тип. Массивы и объекты проверяются рекурсивно. [Форматы сообщений](/developer/mqtt/struct-topic-messages).

## Возможности схем

По контракту сервер проверяет ввод, [совместимость связей](/developer/mqtt/struct-topic-messages#совместимость-связей), [параметры DataPipe](/user/datapipe/datapipe) и [смену версии](/development-pepeunit/mechanics/update-system#проверка-ручного-обновления). Генератор [README](/developer/files/struct-readme) берёт данные из того же файла.
