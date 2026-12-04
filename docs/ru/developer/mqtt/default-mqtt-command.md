# Стандартные MQTT-команды Pepeunit

Служебные входы входят в словарь `v1`. При старте устройство получает их адреса из [`io_topics.yml`](/developer/files/struct-io-topics-yml). Сервер отправляет JSON-объекты с полем `command` и QoS 1. Обработчик учитывает возможную повторную доставку.

Unit-автоматизация может вызвать команду через `POST /pepeunit/api/v1/units/send_command_to_input_base_topic/{uuid}?command=Update` с токеном создателя. В клиенте те же операции находятся в `Управление аппаратом` → `Команды`.

Команда | Имя входа | Действие устройства
-- | -- | --
`Update` | `update` | Получить и применить выбранную версию
`EnvUpdate` | `env_update` | Перечитать `.env`
`IOTopicsUpdate` | `io_topics_update` | Заменить карту адресов и подписки
`LogSync` | `log_sync` | Передать локальный журнал через выход `log`
`Reset` | `reset` | Перезапустить устройство или программу

## Update

```json
{"command":"Update","pu_commit_version":"0123456789abcdef0123456789abcdef01234567"}
```

Для компилируемого аппарата команда также содержит `compiled_firmware_link` из релиза выбранной платформы. Интерпретируемый аппарат скачивает [архив](/developer/files/struct-archive-update). После установки объявите действительный SHA в [состоянии](/developer/mqtt/state-mqtt-send). Статус команды зависит от подтверждения устройства. [Выбор версии и обновление](/development-pepeunit/mechanics/update-system).

## EnvUpdate

`{"command":"EnvUpdate"}` запрашивает актуальный [`.env`](/developer/files/struct-env-json). При применении окружения сохраните SHA установленной программы, пока она сама не обновилась. При следующем подключении используйте актуальные параметры MQTT.

## IOTopicsUpdate

`{"command":"IOTopicsUpdate"}` запрашивает [`io_topics.yml`](/developer/files/struct-io-topics-yml). Перечитайте карту, замените изменившиеся подписки и обновите адреса публикации. Используйте ту же карту при переподключении.

## LogSync

`{"command":"LogSync"}` запрашивает пакет локальных записей в выход `log`. При отправке команды сервер очищает старый журнал этого аппарата. [Формат записей](/developer/mqtt/state-mqtt-send#log).

## Reset

`{"command":"Reset"}` просит программу выполнить штатный перезапуск. Точное действие зависит от устройства и используемой [библиотеки](/developer/libraries/framework).
