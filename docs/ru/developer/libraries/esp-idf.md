# ESP-IDF

Проверенная версия компонента C ожидает `env.json` и `schema.json` в NVS. При переносе обновите чтение настроек и карты топиков в компоненте, который сохраняет конфигурацию устройства, а также обработчик обновлений прошивки. [Репозиторий SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client)

## Контракт 1.6

1. Считайте [`.env`](/developer/files/struct-env-json) из архива нового Unit.
2. Загрузите [`io_topics.yml`](/developer/files/struct-io-topics-yml) и примените адреса и QoS из него.
3. Поддержите [системные JSON-команды](/developer/mqtt/default-mqtt-command) и используйте [форматы сообщений](/developer/mqtt/struct-topic-messages) из манифеста.

Последовательность изменений описана в [руководстве по миграции](/developer/migration-1-6).
