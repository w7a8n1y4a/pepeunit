# Библиотеки для Unit

Для протокола Pepeunit 1.6 подходят SDK [Python](/developer/libraries/python) и [Rust](/developer/libraries/rust). Номер версии пакета ведётся отдельно от версии сервера. В инструкциях установки закреплены ревизии, которые читают новый формат.

## Подключение устройства

1. Скопируйте [`.env`](/developer/files/struct-env-json) из архива Unit на устройство.
2. При подключении SDK запрашивает [`io_topics.yml`](/developer/files/struct-io-topics-yml) по REST, открывает MQTT и подписывается на входы. Приложение обращается к входам и выходам по именам из `unit.yml`.
3. Зарегистрируйте обработчики входящих сообщений и, при необходимости, периодический обработчик для отправки данных. Библиотека применяет QoS из карты и восстанавливает подписки после переподключения.
4. Для установки скомпилированной прошивки задайте обработчик `Update`, подходящий вашей платформе. SDK поддерживают распаковку архива с программой и обработку [системных команд](/developer/mqtt/default-mqtt-command).

SDK также предоставляют [хранилище Unit](/developer/state-storage-unit), чтение связей по REST, публикацию [состояния и логов](/developer/mqtt/state-mqtt-send) и утилиты AES-GCM для прикладных данных.

## Локальные логи

`log.ndjson` состоит из JSON-объектов, по одному в каждой строке. Аргумент при создании клиента задаёт путь. `PU_MAX_LOG_LENGTH` задаёт лимит локальных записей в поддерживаемых SDK. По команде [`log_sync`](/developer/mqtt/default-mqtt-command#log-sync) устройство отправляет сохранённые записи на сервер.

```json
{"create_datetime":"2026-12-04T10:00:00Z","level":"Info","text":"MQTT connected"}
```

## Прежние SDK

Проверенные ревизии [Go](/developer/libraries/golang), [MicroPython](/developer/libraries/micropython) и [ESP-IDF](/developer/libraries/esp-idf) используют контракт 1.5. Для переноса на 1.6 см. [порядок миграции](/developer/migration-1-6).
