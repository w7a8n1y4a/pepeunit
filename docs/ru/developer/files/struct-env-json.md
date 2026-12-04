# Окружение аппарата

В клиенте создатель редактирует окружение как объект JSON. Устройство читает те же значения из `.env`, который скачивается в архиве или через API. Поля и их допустимые значения объявлены в [`unit.yml`](/developer/files/struct-unit-yml).

## Служебные переменные Pepeunit

Переменные | Назначение
-- | --
`PU_DOMAIN`, `PU_HTTP_TYPE`, `PU_APP_PREFIX`, `PU_API_ACTUAL_PREFIX` | Из них собирается базовый URL API. Пример `https://unit.example.com/pepeunit/api/v1`
`PU_MQTT_HOST`, `PU_MQTT_PORT`, `PU_MQTT_KEEPALIVE`, `PU_MQTT_PING_INTERVAL` | Адрес брокера и настройки MQTT-клиента
`PU_AUTH_TOKEN` | Токен аппарата для HTTP и MQTT
`PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | Ключи аппарата в Base64
`PU_COMMIT_VERSION` | Коммит программы, который устройство сообщает в состоянии
`PU_STATE_SEND_INTERVAL` | Интервал отправки состояния в секундах
`PU_MIN_LOG_LEVEL`, `PU_MAX_LOG_LENGTH` | Настройки локального журнала устройства

## Получение и изменение

Все пути ниже указаны относительно `/pepeunit/api/v1`.

- `GET /units/env/{uuid}` возвращает JSON создателю и текст `.env` самому аппарату.
- `PATCH /units/env/{uuid}` принимает поле `env_json_string` со строкой JSON-объекта. Сервер проверяет и сохраняет окружение.
- `DELETE /units/env/{uuid}` сбрасывает сохранённые значения.
- `GET /units/env/{uuid}/max_size` выдаёт `max_chars`, расчётный максимум длины сериализованного `.env` в кодовых точках Unicode.

Файл `.env` использует UTF-8. Каждая строка имеет вид `NAME=value` и заканчивается LF. Числа, логические значения и `null` записываются как литералы. Строки с пробелами, специальными символами или совпадающие с JSON-литералом используют двойные кавычки и JSON-экранирование. Массивы и объекты записываются как компактный JSON внутри одинарных кавычек dotenv. Используйте парсер [библиотеки аппарата](/developer/libraries/framework), чтобы сохранить исходные типы. [Порядок сборки и проверки](/development-pepeunit/mechanics/alg-env).
