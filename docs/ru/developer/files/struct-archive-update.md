# Файлы установки

Откройте вкладку **Установка** на странице аппарата. Сверху доступны файл релиза, `.env` и карта MQTT-топиков. Инструкция под ними берётся из `docs.installation` в `unit.yml` выбранного тега.

| Путь относительно `/api/v1` | Результат |
| --- | --- |
| `GET /units/{uuid}/env` с `Accept: text/plain` | Готовый `.env` |
| `GET /units/{uuid}/topics` | Карта топиков `io_topics.yml` |
| `GET /units/{uuid}/firmware/asset` с `repository_tag_uuid` и `asset_name` | Файл выбранного релиза или перенаправление на скачивание у хостинга |
| `GET /units/{uuid}/firmware/documentation` | Инструкция, алгоритм работы и ссылка на схему из выбранного тега |

Устройство скачивает файл по полному `asset_url` из команды [Update](/developer/mqtt/default-mqtt-command#update). При запросе к инстансу используйте `Authorization: Bearer TOKEN`. Установите бинарник или извлеките архив разработчика. Python-клиент поддерживает ZIP, TAR, TGZ и TAR.GZ.
