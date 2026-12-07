# REST API 1.6

Откройте `/pepeunit/docs` на нужном инстансе. Набор методов и схемы примеров соответствуют версии этого сервера. Для штатного клиента базовый путь API `/pepeunit/api/v1`. Методы ниже приведены относительно этого пути. [OpenAPI dev-стенда 1.6.0](https://devunit.pepeunit.com/pepeunit/docs)

## Запросы

`GET /instances/current` без входа отдаёт портрет инстанса с версией, флагами и лимитами. Корневой `GET /pepeunit` отдаёт версию сервера. Приложения передают токен агента в заголовке `x-auth-token`. [Регистрация и токены](/development-pepeunit/mechanics/authentication).

Для JSON используйте `Content-Type: application/json`. Списки, у которых есть параметры `offset` и `limit`, возвращают именованный массив и общее число записей в `count` или `total_count`. Верхняя граница `limit` определяется `pu_instance_max_pagination_size`. Некоторые пути, например `/units/log_list/`, содержат завершающую косую черту.

## Основные изменения в 1.6

| Методы | Назначение |
| --- | --- |
| `POST /unit_manifests/validate`, `POST /unit_manifests/readme` | Передайте `unit.yml` в multipart-поле `file`. Проверка возвращает массив замечаний, генератор README отдаёт Markdown и требует токен пользователя |
| `GET /units/io_topics/{uuid}` | Загрузите карту `io_topics.yml` с адресами и QoS |
| `GET /units/env/{uuid}`, `PATCH /units/env/{uuid}`, `GET /units/env/{uuid}/max_size` | Работа с типизированным окружением. Создатель читает JSON и сохраняет значения, Unit получает текст `.env` |
| `POST /units/check_manual_update/{uuid}` | Предпросмотр смены версии по ветке и тегу |
| `POST /unit_ios/check_input_state/{uuid}`, `POST /unit_ios/{uuid}/messages` | Проверка по контракту и публикация во вход без записи значения |
| `GET`, `POST /unit_ios/{uuid}/signals`, `GET`, `PUT`, `DELETE /unit_ios/{uuid}/signals/{signal_uuid}` | Личные команды пользователя для входа |
| `PATCH /unit_ios/set_state_input/{uuid}` | Публикация и запись значения входа |
| `POST /units/{uuid}/firmware_update` | Обновление прошивки до выбранной версии. С `latest=true` выбирает последний опубликованный тег |
| `POST /unit_ios/check_link_compatibility`, `POST /unit_ios/create_link` | Проверка совместимости и создание связи. В обоих телах `output_uuid` и `input_uuid` |
| `GET /unit_ios/get_data_pipe_config_options/{uuid}` | Режимы и ограничения конвейера для конкретного IO |
| `GET /unit_ios/{uuid}/resources` | История нагрузки видимого агенту IO |
| `GET /instances/resources`, `GET /instances/resources/network_traffic` | Замеры и месячный трафик для `Owner` |

## Ошибки и долгие операции

При ошибке предметной области сервер возвращает HTTP-статус, описательное поле `detail` и числовой `error_code`. Сопоставьте код с именем через `GET /error_codes` этого инстанса. Ошибки разбора параметров могут возвращать массив `detail` с полями `loc`, `msg` и `type`. Успешный `204` имеет пустое тело.

Результаты [фоновых операций](/development-pepeunit/mechanics/operations) доступны в `GET /notifications`. Новые события приходят через `GET /notifications/stream` с типом `text/event-stream`.
