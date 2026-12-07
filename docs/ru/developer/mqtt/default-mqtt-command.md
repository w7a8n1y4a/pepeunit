# Стандартные MQTT-команды Pepeunit

Служебные входы входят в словарь `v1`. При старте устройство получает их адреса из [`io_topics.yml`](/developer/files/struct-io-topics-yml). Сервер отправляет JSON-объекты с полем `command` и QoS 1. Обработчик учитывает возможную повторную доставку.

Для штатного обновления прошивки вызовите `POST /pepeunit/api/v1/units/{uuid}/firmware_update` с токеном создателя. Параметр `latest=true` выбирает последний опубликованный тег для ветки и файла релиза аппарата. Через `POST /pepeunit/api/v1/unit_ios/{uuid}/messages` публикуются остальные команды и пользовательские сообщения входа `update`. Передайте JSON команды как строку в поле `state`. В клиенте команды находятся в `Сигналах` соответствующего входа.

Команда | Имя входа | Действие устройства
-- | -- | --
`Update` | `update` | Получить и применить выбранную версию
`EnvUpdate` | `env_update` | Перечитать `.env`
`IOTopicsUpdate` | `io_topics_update` | Заменить карту адресов и подписки
`LogSync` | `log_sync` | Передать локальный журнал через выход `log`
`Reset` | `reset` | Перезапустить устройство или программу

## Update

```json
{
  "command": "Update",
  "pu_tag_version": "v1.6.1",
  "asset_url": "https://pepeunit.example/pepeunit/api/v1/units/firmware/asset/12345678-9abc-4def-8123-456789abcdef?repository_tag_uuid=978afbd1-7164-4860-81ab-51f84dd0611e&asset_name=linux-x86_64.zip",
  "asset_name": "linux-x86_64.zip"
}
```

Скачайте архив или бинарник по `asset_url` и установите его. `asset_name` содержит имя файла релиза. После установки отправьте имя тега в [MQTT-состоянии](/developer/mqtt/state-mqtt-send).

## EnvUpdate

`{"command":"EnvUpdate"}` запрашивает актуальный [`.env`](/developer/files/struct-env-json). При применении окружения сохраните тег установленной программы, пока она сама не обновилась. При следующем подключении используйте актуальные параметры MQTT.

## IOTopicsUpdate

`{"command":"IOTopicsUpdate"}` запрашивает [`io_topics.yml`](/developer/files/struct-io-topics-yml). Перечитайте карту, замените изменившиеся подписки и обновите адреса публикации. Используйте ту же карту при переподключении.

## LogSync

`{"command":"LogSync"}` запрашивает накопленные записи через выход `log`. Сервер добавляет их к журналу по политике DataPipe этого выхода. [Формат записей](/developer/mqtt/state-mqtt-send#log).

## Reset

`{"command":"Reset"}` просит программу выполнить штатный перезапуск. Точное действие зависит от устройства и используемой [библиотеки](/developer/libraries/framework).
