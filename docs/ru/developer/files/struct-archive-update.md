# Файлы аппарата и программы

Откройте **Управление → Файлы аппарата**. По выбранному тегу сервер готовит окружение и MQTT-топики. Файл прошивки берётся из релиза выбранного тега.

| Путь относительно `/pepeunit/api/v1` | Результат |
| --- | --- |
| `GET /units/env/{uuid}` с `Accept: text/plain` | Готовый `.env` |
| `GET /units/io_topics/{uuid}` | Карта топиков `io_topics.yml` |
| `GET /units/firmware/asset/{uuid}` с `repository_tag_uuid` и `asset_name` | Файл выбранного релиза или перенаправление на скачивание у хостинга |

Устройство скачивает файл по полному `asset_url` из команды [Update](/developer/mqtt/default-mqtt-command#update). При запросе к инстансу используйте `Authorization: Bearer TOKEN`. Установите бинарник или извлеките архив разработчика. Python-клиент поддерживает ZIP, TAR, TGZ и TAR.GZ.
