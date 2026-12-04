# MicroPython

Проверенная версия SDK для микроконтроллеров использует `env.json` и `schema.json`. При переносе загрузите и разберите новые форматы в пределах доступной памяти устройства, затем настройте повторную подписку после подключения к брокеру. [Репозиторий SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_micropython_client)

## Контракт 1.6

1. Считайте [`.env`](/developer/files/struct-env-json) из архива нового Unit.
2. Загрузите [`io_topics.yml`](/developer/files/struct-io-topics-yml) и примените адреса и QoS из него.
3. Поддержите [системные JSON-команды](/developer/mqtt/default-mqtt-command) и используйте [форматы сообщений](/developer/mqtt/struct-topic-messages) из манифеста.

Последовательность изменений описана в [руководстве по миграции](/developer/migration-1-6).
