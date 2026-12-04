# Переход аппаратов с 1.5 на 1.6

Подготовьте совместимую версию репозитория и клиента устройства до переноса аппарата. Для самого инстанса используйте [инструкцию по обновлению](/deployment/docker/backup-update).

## Манифест и программа

Файл или действие в 1.5 | Что использовать в 1.6
-- | --
`schema_example.json` | `input` и `output` в [`unit.yml`](/developer/files/struct-unit-yml) с типами и ограничениями
`env_example.json` | Типизированные поля `env` в том же манифесте
`pepeunit.toml` | Метаданные `search`, материалы `docs` и описания полей. Генератор принимает `unit.yml`
`env.json` на устройстве | [`.env`](/developer/files/struct-env-json) из архива или `GET /units/env/{uuid}` с токеном аппарата
`schema.json` | [`io_topics.yml`](/developer/files/struct-io-topics-yml) из `GET /units/io_topics/{uuid}`
`SchemaUpdate` | [`IOTopicsUpdate`](/developer/mqtt/default-mqtt-command#iotopicsupdate)
`GET /units/get_target_version/{uuid}` | `GET /units/get_selected_version/{uuid}`
Группы аппаратов | [Поиск и локальные подборки по UUID](/user/unit/groups)

## Проверка переноса

1. Проверьте манифест и зарегистрируйте новый коммит на инстансе 1.6.
2. Обновите программу или подключите [SDK](/developer/libraries/framework), который понимает `.env`, новую карту и JSON-команды.
3. Проверьте приём команд, публикацию состояния, связи и политики DataPipe на тестовом аппарате. Добейтесь совпадения типов на выходах и входах.
4. После проверки перенесите нужные настройки окружения и связи. Проверьте совместимость схем в окне предпросмотра, если меняете вручную выбранную версию.
