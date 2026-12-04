# Переход со schema_example.json

Перенесите имена пользовательских топиков в разделы `input` и `output` [`unit.yml`](/developer/files/struct-unit-yml). Для каждого укажите тип и ограничения. Служебные топики сервер берёт из словаря `v1`.

Настройте программу на адреса из [`io_topics.yml`](/developer/files/struct-io-topics-yml). Для обработки DataPipe на 1.6 достаточно настроить конвейер на нужном UnitIO. [Перенос аппарата с 1.5](/developer/migration-1-6).
