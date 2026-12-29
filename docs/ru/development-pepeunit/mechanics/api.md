# REST API 1.7

Базовый путь REST — `/api/v1`. В таблицах ниже пути указаны относительно него.

- **Интерактивная справка** доступна на `/docs` выбранного инстанса. Можно открыть [Swagger dev-стенда](https://devunit.pepeunit.com/docs).
- **Схему OpenAPI** можно скачать через `GET /api/v1/openapi.json`.

В 1.7 удалены старые страницы `/redoc` и `/docs/oauth2-redirect`.

## Запросы

[Войдите на нужный инстанс](/development-pepeunit/mechanics/authentication) и передавайте выданный им JWT в заголовке `x-auth-token`. Для запросов в этой таблице нужен токен пользователя с ролью `User`, `Admin` или `Owner`. Без токена или с токеном `Unit` либо `Backend` сервер возвращает `403`.

| Метод | Ответ |
| --- | --- |
| `GET /instance` | Версия, состояние, флаги, настройки, счётчики и контакты инстанса. `icon_uuid` — идентификатор аватара, `image_bin` — PNG в Base64 |
| `GET /error-codes` | Соответствие кодов ошибок их именам |
| `GET /icons/{uuid}` | Изображение в формате `image/png` |
| `GET /icons` | Иконки по списку UUID. Поле `icons` содержит объект, где ключ — UUID, значение — PNG в Base64 |

### Несколько иконок за один запрос

В `GET /icons` повторите параметр `uuids` для каждой иконки. Допустимо от 1 до 50 значений с учётом повторов.

- Каждая найденная иконка возвращается один раз.
- Если совпадений нет, ответ будет `{"icons":{}}`.
- Пустой список, неверный UUID или превышение лимита дают `422`.

```http
GET /api/v1/icons?uuids=80ef0c14-615e-4e78-b1cf-20443ed282da&uuids=b09de984-512b-46c9-bda2-18e3478388d9 HTTP/1.1
x-auth-token: <JWT>
```

### Версия и формат ответа

В версии 1.7 `GET /api/v1` возвращает `404`. Версию сервера читайте в поле `version` ответа `GET /instance`. Полей `name`, `description` и `telegram_bot` в этом ответе больше нет.

- Для JSON используйте `Content-Type: application/json`.
- Списки, у которых есть параметры `offset` и `limit`, возвращают именованный массив и общее число записей в `count` или `total_count`.
- Верхняя граница `limit` определяется `pu_instance_max_pagination_size`.
- Используйте пути в том виде, в каком они указаны в Swagger.

## Ресурсы

- `/instance` относится к локальному серверу, а `/peers` — к его соседям.
- `/units` объединяет аппараты, их прошивки, окружение, хранилище состояния и карту MQTT-топиков.
- Для входов и выходов, связей, телеметрии и логов есть разделы `/unit-io`, `/io-links`, `/data-pipes` и `/unit-logs`.
- Для панелей используйте `/dashboards`, для репозиториев — `/repos`.

В версии 1.7 удалён раздел `Permissions` и маршрут `/permissions`. Сервер проверяет [права на операцию](/development-pepeunit/mechanics/permission) по роли, типу агента и принадлежности ресурса.

### Аппараты, манифесты и прошивки

| Методы | Назначение |
| --- | --- |
| `POST /manifests/validate`, `POST /manifests/readme` | После входа передайте `unit.yml` в multipart-поле `file`. Проверка возвращает массив замечаний, генератор README отдаёт Markdown |
| `GET /units`, `GET /units/overview` | Список видимых аппаратов с необязательным фильтром `status` или сводка по аппаратам текущего пользователя |
| `GET /units/{uuid}/topics` | Загрузите карту `io_topics.yml` с адресами и QoS |
| `GET /units/{uuid}/env`, `PATCH /units/{uuid}/env`, `GET /units/{uuid}/env/max-size` | [Окружение аппарата](/developer/files/struct-env-json). Создатель редактирует шаблон `.env`, аппарат получает проверенный файл. Старые клиенты могут использовать JSON |
| `POST /units/{uuid}/firmware/preview` | Предпросмотр смены версии по ветке и тегу |
| `POST /units/{uuid}/firmware/update` | Обновление прошивки до выбранной версии. С `latest=true` выбирает последний опубликованный тег |

### Входы, выходы и связи

| Методы | Назначение |
| --- | --- |
| `GET /unit-io/{uuid}/schema` | Объявление видимого топика (`yaml`) и его тип (`value_type_yaml`) из манифеста выбранной версии |
| `POST /unit-io/{uuid}/messages/validate`, `POST /unit-io/{uuid}/messages` | Проверка по контракту и публикация во вход без записи значения |
| `GET`, `POST /unit-io/{uuid}/signals`, `GET`, `PUT`, `DELETE /unit-io/{uuid}/signals/{signal_uuid}` | Личные команды пользователя для входа |
| `PATCH /unit-io/{uuid}/state` | Публикация и запись значения входа |
| `POST /io-links/validate`, `POST /io-links` | Проверка совместимости и создание связи. В обоих телах `output_uuid` и `input_uuid` |

### Панели, телеметрия и ресурсы

| Методы | Назначение |
| --- | --- |
| `POST /units/{uuid}/dashboard` | Создание редактируемой панели из выбранного манифеста своего аппарата при включённом DataPipe |
| `POST /dashboards/import` | Создание панели из импортированной конфигурации |
| `GET /data-pipes/{uuid}/options`, `GET /data-pipes/{uuid}/samples` | Режимы конвейера и сохранённые показания конкретного IO |
| `GET /unit-io/{uuid}/resources` | История нагрузки видимого агенту IO |
| `GET /instance/resources`, `GET /instance/traffic` | Замеры и месячный трафик для `Owner` |

## Поиск через федерацию

Выполняйте запросы на своём инстансе с JWT пользователя. В пути `{uuid}` укажите UUID соседа из `GET /peers`. Сервер отправит команду доверенному соседу по [gRPC](/development-pepeunit/mechanics/federation#grpc).

| Метод | Тело запроса |
| --- | --- |
| `POST /federation/{uuid}/search-users` | `offset`, `limit` и необязательные фильтры, например `search_string` или `hash_public_key` |
| `POST /federation/{uuid}/search-units` | `offset`, `limit` и необязательные фильтры, например `search_string` или `creator_uuid` |
| `POST /federation/{uuid}/list-unit-io` | Только `unit_uuid` выбранного аппарата |

Для двух методов поиска `offset` начинается с нуля, `limit` — от 1 до 50. Старые адреса этих трёх методов под `/peers/{uuid}/` работают для совместимости.

## Ошибки и долгие операции

| Ответ | Как обработать |
| --- | --- |
| Ошибка операции | Проверьте HTTP-статус, прочитайте `detail` и сопоставьте число `error_code` с именем через `GET /error-codes` на этом инстансе |
| Ошибка разбора параметров | Если `detail` содержит массив, найдите поле по `loc`, описание по `msg`, тип ошибки по `type` |
| Успех `204` | Тело пустое. Пропустите разбор JSON |

Результаты [фоновых операций](/development-pepeunit/mechanics/operations) доступны в `GET /notifications`. Новые события приходят через `GET /notifications/stream` с типом `text/event-stream`.

## Связи и подписи

- Для связи между двумя своими аппаратами на одном инстансе вызовите `POST /io-links/validate`, затем `POST /io-links`.
- Для разных владельцев на одном инстансе первым подписывает владелец выхода. Для внешней связи начать может владелец входа или выхода. Каждый обращается к своему инстансу с его пользовательским JWT.
- Обзор своих связей и предложений доступен через `GET /federation/links`.

### Подготовка контракта

Для `POST /federation/links/prepare` выберите одну из двух форм запроса. Локальный UUID относится к топику `UnitIO` вашего аппарата.

| Инициатор | Поля тела запроса | Что вернётся в строке `payload` |
| --- | --- | --- |
| Владелец выхода | `output_uuid` и объект `input` | `proposal_uuid`, `output`, `input`. Поле `initiator` отсутствует |
| Владелец входа, только для внешней связи | `input_uuid` и объект `output` | Те же три поля и `"initiator":"Input"` |

Пример запроса с локального входа к удалённому выходу. Подставьте настоящие UUID и отпечатки ключей.

```json
{
  "input_uuid": "97371761-a316-4dae-a0a5-e376152ef14f",
  "output": {
    "instance_key_hash": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "unit_uuid": "f27e4443-3102-4c87-8ccf-376d145e977b",
    "unit_io_uuid": "4b36af68-1a76-4f06-91f9-2b98728874d9",
    "owner_key_hash": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  }
}
```

Объекты `output` и `input` имеют одинаковый формат. Возьмите `instance_key_hash` из карточки доверенного инстанса. Запросите `POST /federation/{uuid}/list-unit-io` для выбранного `unit_uuid` и используйте `owner_key_hash` и UUID нужного топика из ответа. Публичный адрес соседа и сессия на нём для этого не требуются.

### Подпись и подтверждение

Сверьте инициатора, владельцев, инстансы и оба топика. Оба владельца подписывают исходные байты UTF-8 строки `payload` с помощью ML-DSA-87. Повторная сериализация JSON может изменить эти байты. Передавайте подпись в Base64.

| Шаг | Метод | Данные |
| --- | --- | --- |
| Предложение | `POST /federation/links` | Инициатор передаёт `payload` и `signature` |
| Принятие | `POST /federation/links/{uuid}/accept` | Второй владелец проверяет подпись инициатора и передаёт свою `signature` |
| Повторная доставка | `POST /federation/links/{uuid}/send` | Только для внешней связи. В `Pending` инициатор повторяет предложение, в `Active` принявшая сторона повторяет подтверждение |
| Удаление | `DELETE /federation/links/{uuid}` | Используйте UUID локальной записи. Удалённая подписанная связь больше не передаёт данные |

Используйте локальный `uuid` связи в пути запроса. Чтобы проверить подпись предложения из `GET /federation/links`, возьмите пару полей для стороны инициатора. Отпечаток открытого ключа должен совпадать с `owner_key_hash` этой стороны в `payload`.

- От выхода — `output_public_key` и `output_signature`.
- От входа — `input_public_key` и `input_signature`.

[Экран связей](/user/links) показывает обе стороны и статус. [Федерация](/development-pepeunit/mechanics/federation) объясняет, как серверы доставляют предложение.

## Окружение, панели и перенос данных

| Задача | Порядок запросов |
| --- | --- |
| Изменить настройки программы | `GET /units/{uuid}/env/schema` возвращает описание полей. Для `PATCH /units/{uuid}/env` можно отправить строки `KEY=value` в `text/plain`. Учитывайте [правила наложения](/development-pepeunit/mechanics/alg-env) |
| Переключить аппарат | `POST /units/{uuid}/env/override` принимает полный файл целевого инстанса в `text/plain`. До выдачи отмените замену через `DELETE` по тому же пути |
| Проверить DataPipe | `POST /data-pipes/validate` проверяет конфигурацию. Передавайте YAML в multipart-поле `data` при проверке и сохранении. `GET` и `PUT /data-pipes/{uuid}/config` читают и сохраняют её. Для истории используйте `/data-pipes/{uuid}/samples/csv` |
| Переименовать панель | Прочитайте `GET /dashboards/{uuid}`, измените `name` и отправьте полный документ с `revision` и `tiles` через `PUT` по тому же адресу. В списке есть только превью. При конфликте ревизии запросите свежую панель |
| Перенести данные пользователя | Сохраните тело `POST /account/export` как файл. Возьмите ключ из личного уведомления и отправьте `file` и `key` в `multipart/form-data` на `POST /account/import` с JWT получателя |

У каждого инстанса свой токен и свои UUID. После импорта запросите список аппаратов заново. Полный состав файла и действия с запущенными аппаратами описаны в [переносе аккаунта](/roadmap/federation#перенос-аккаунта).
