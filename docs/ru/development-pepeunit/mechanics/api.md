# REST API 1.6

Откройте `/docs` на инстансе для просмотра Swagger или запросите `GET /api/v1/openapi.json` для получения схемы. Базовый путь REST API — `/api/v1`. В таблице ниже пути указаны относительно него. [Swagger dev-стенда](https://devunit.pepeunit.com/docs)

## Запросы

`GET /instance` без входа отдаёт портрет локального инстанса с версией, флагами и лимитами. В адресах пиров используется путь `/api/v1/instance`. `GET /api/v1` отдаёт версию сервера. Приложения передают токен агента в заголовке `x-auth-token`. [Регистрация и токены](/development-pepeunit/mechanics/authentication).

Для JSON используйте `Content-Type: application/json`. Списки, у которых есть параметры `offset` и `limit`, возвращают именованный массив и общее число записей в `count` или `total_count`. Верхняя граница `limit` определяется `pu_instance_max_pagination_size`. Используйте пути в том виде, в каком они указаны в Swagger.

## Ресурсы

`/instance` относится к локальному серверу, а `/peers` — к его соседям. `/units` объединяет аппараты, их прошивки, окружение, хранилище состояния и карту MQTT-топиков. Для входов и выходов, связей, телеметрии и логов есть разделы `/unit-io`, `/io-links`, `/data-pipes` и `/unit-logs`. Операции с панелями, репозиториями и доступами доступны через `/dashboards`, `/repos` и `/permissions`.

| Методы | Назначение |
| --- | --- |
| `POST /manifests/validate`, `POST /manifests/readme` | Передайте `unit.yml` в multipart-поле `file`. Проверка возвращает массив замечаний, генератор README отдаёт Markdown и требует токен пользователя |
| `GET /units`, `GET /units/overview` | Список видимых аппаратов с необязательным фильтром `status` или сводка по аппаратам текущего пользователя |
| `POST /units/{uuid}/dashboard` | Создание редактируемой панели из выбранного манифеста своего аппарата при включённом DataPipe |
| `POST /dashboards/import` | Создание панели из импортированной конфигурации |
| `GET /units/{uuid}/topics` | Загрузите карту `io_topics.yml` с адресами и QoS |
| `GET /units/{uuid}/env`, `PATCH /units/{uuid}/env`, `GET /units/{uuid}/env/max-size` | [Окружение аппарата](/developer/files/struct-env-json). Создатель редактирует шаблон `.env`, аппарат получает проверенный файл. Старые клиенты могут использовать JSON |
| `POST /units/{uuid}/firmware/preview` | Предпросмотр смены версии по ветке и тегу |
| `GET /unit-io/{uuid}/schema` | Объявление видимого топика (`yaml`) и его тип (`value_type_yaml`) из манифеста выбранной версии |
| `POST /unit-io/{uuid}/messages/validate`, `POST /unit-io/{uuid}/messages` | Проверка по контракту и публикация во вход без записи значения |
| `GET`, `POST /unit-io/{uuid}/signals`, `GET`, `PUT`, `DELETE /unit-io/{uuid}/signals/{signal_uuid}` | Личные команды пользователя для входа |
| `PATCH /unit-io/{uuid}/state` | Публикация и запись значения входа |
| `POST /units/{uuid}/firmware/update` | Обновление прошивки до выбранной версии. С `latest=true` выбирает последний опубликованный тег |
| `POST /io-links/validate`, `POST /io-links` | Проверка совместимости и создание связи. В обоих телах `output_uuid` и `input_uuid` |
| `GET /data-pipes/{uuid}/options`, `GET /data-pipes/{uuid}/samples` | Режимы конвейера и сохранённые показания конкретного IO |
| `GET /unit-io/{uuid}/resources` | История нагрузки видимого агенту IO |
| `GET /instance/resources`, `GET /instance/traffic` | Замеры и месячный трафик для `Owner` |

## Ошибки и долгие операции

При ошибке предметной области сервер возвращает HTTP-статус, описательное поле `detail` и числовой `error_code`. Сопоставьте код с именем через `GET /error-codes` этого инстанса. Ошибки разбора параметров могут возвращать массив `detail` с полями `loc`, `msg` и `type`. Успешный `204` имеет пустое тело.

Результаты [фоновых операций](/development-pepeunit/mechanics/operations) доступны в `GET /notifications`. Новые события приходят через `GET /notifications/stream` с типом `text/event-stream`.
