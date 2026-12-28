# REST API 1.7

Откройте `/docs` на инстансе для просмотра Swagger или запросите `GET /api/v1/openapi.json` для получения схемы. Базовый путь REST API — `/api/v1`. Пути в таблицах указаны относительно него. [Swagger dev-стенда](https://devunit.pepeunit.com/docs)

## Запросы

[Войдите на нужный инстанс](/development-pepeunit/mechanics/authentication) и передавайте выданный им JWT в заголовке `x-auth-token`. Для трёх запросов ниже нужен токен пользователя с ролью `User`, `Admin` или `Owner`. Без токена или с токеном `Unit` либо `Backend` сервер возвращает `403`.

| Метод | Ответ |
| --- | --- |
| `GET /instance` | Версия, состояние, флаги, настройки, счётчики и контакты инстанса. `icon_uuid` — идентификатор аватара, `image_bin` — PNG в Base64 |
| `GET /error-codes` | Соответствие кодов ошибок их именам |
| `GET /icons/{uuid}` | Изображение в формате `image/png` |

В версии 1.7 `GET /api/v1` возвращает `404`. Версию сервера читайте в поле `version` ответа `GET /instance`. Полей `name`, `description` и `telegram_bot` в этом ответе больше нет.

Для JSON используйте `Content-Type: application/json`. Списки, у которых есть параметры `offset` и `limit`, возвращают именованный массив и общее число записей в `count` или `total_count`. Верхняя граница `limit` определяется `pu_instance_max_pagination_size`. Используйте пути в том виде, в каком они указаны в Swagger.

## Ресурсы

`/instance` относится к локальному серверу, а `/peers` — к его соседям. `/units` объединяет аппараты, их прошивки, окружение, хранилище состояния и карту MQTT-топиков. Для входов и выходов, связей, телеметрии и логов есть разделы `/unit-io`, `/io-links`, `/data-pipes` и `/unit-logs`. Операции с панелями, репозиториями и доступами доступны через `/dashboards`, `/repos` и `/permissions`.

| Методы | Назначение |
| --- | --- |
| `POST /manifests/validate`, `POST /manifests/readme` | После входа передайте `unit.yml` в multipart-поле `file`. Проверка возвращает массив замечаний, генератор README отдаёт Markdown |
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
