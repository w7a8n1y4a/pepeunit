# AGENTS.md — Создание Unit

Создайте Unit для Pepeunit 1.6.0 с контрактом V1.

## Справочные файлы

| Что найти | Где открыть в GitLab |
| --- | --- |
| Готовый манифест Unit с контрактом версии V1 | [`unit.yml` из `universal_test_unit`](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/unit.yml) · [Raw YAML](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/raw/master/unit.yml) |
| Поля манифеста, ограничения и примеры объявлений | [Справочник `unit.yml`](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/ru/developer/files/struct-unit-yml.md) |
| Служебные переменные, топики и значения по умолчанию | [`dictionary.yml` контракта версии V1](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml) · [Raw YAML](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/raw/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml) |
| Запрос и ответ `POST /api/v1/manifests/validate` | [Схема OpenAPI сервера](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/raw/master/src/interface_adapters/inbound/http/openapi-v1.json) |
| Файлы в репозитории и на устройстве | [Структура Git-репозитория](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/ru/developer/files/struct-git-repo.md) · [Формат `.env`](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/ru/developer/files/struct-env-json.md) · [Формат `io_topics.yml`](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/ru/developer/files/struct-io-topics-yml.md) |
| Команды сборки ESP32 и ESP8266 | [`AGENTS.md` репозитория `esp_idf_builder`](https://git.pepemoss.com/pepe/pepeunit/env/esp_idf_builder/-/blob/master/AGENTS.md) |
| Требования к файлу релиза и пример его публикации | [Файлы релиза](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/ru/developer/release-assets.md) · [`.gitlab-ci.yml` из `universal_test_unit`](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/.gitlab-ci.yml) |
| Требования к реализации клиентской библиотеки | [Исходник `AGENTS.md` для SDK](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/raw/master/docs/ru/developer/libraries/AGENTS.md) |

## Выбор SDK

| SDK | Репозиторий в GitLab | Документация |
| --- | --- | --- |
| Python SDK | [`pepeunit_python_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client/-/blob/master/README.md) |
| Rust SDK | [`pepeunit_rust_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client/-/blob/master/README.md) |
| ESP-IDF SDK | [`pepeunit_esp_idf_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client/-/blob/master/README.md) |
| Go SDK | [`pepeunit_go_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client/-/blob/master/README.md) |

- Выполните сценарии [проверки на инстансе](#проверка-на-инстансе) на целевом устройстве. Проверьте восстановление подписок и применение карты топиков и `.env` на ходу. Закрепите проверенную ревизию SDK.
- Для работы над SDK или транспортом используйте `AGENTS.md` для SDK из справочной таблицы.

## Манифест и файлы

- Возьмите `unit.yml` из `universal_test_unit` в [справочной таблице](#справочные-файлы) за основу корневого манифеста (до 1 МиБ).
  - Укажите `contract_version: v1`, `search.type`, `search.name`, `search.platforms` и `search.description`.
  - Используйте точные идентификаторы целей вроде `esp8266`, `esp32c6` и `linux-arm64`.
- В `env` задайте пользовательские настройки, типы, значения по умолчанию и ограничения.
  - Пропустите служебные переменные из `dictionary.yml`.
  - Для значений, допускающих `null`, укажите `nullable: true` и поясните, когда нужно значение.
  - Помечайте секреты через `secret: true`. Показывайте заполнители вроде `<PASSWORD>`. Храните реальные значения в окружении аппарата.
- В `input` и `output` задайте уникальные имена, типы, ограничения размера, кодеки, QoS (`0` или `1`) и единицы UCUM для физических величин.
  - Пропустите топики из словаря или укажите их через `{}`.
  - Добавляйте необязательное поле `examples` для полезных команд и характерных значений. Используйте плоский словарь из коротких уникальных подписей на английском и полных значений, например `"Get network state": {type: get_state}`. Сверяйте каждое значение со схемой, включая обязательные поля, ограничения и кодек I/O.
  - Для входов выбирайте команды, которые пользователь может отправить с указанными значениями. Команды, которым нужны адрес конкретного устройства, отметка времени или особые условия, описывайте в `docs.algorithm`. Для примеров окружения используйте заполнители, а реальные секреты храните в окружении аппарата.
- В `docs.installation` опишите первую установку в Pepeunit.
  1. Выбрать тег и файл для платформы.
  2. Заполнить настройки первого запуска.
  3. Скачать файл и `.env` на вкладке **Установка**.
  4. Установить программу и проверить запуск.
  - При необходимости приложите отдельный образ к тому же релизу. Назовите файлы для установки и обновления.
  - Оставьте сборку, CI и устройство прошивки в документации разработчика.
- В `docs.algorithm` опишите работу Unit. Исключите `.env` и кэш топиков из Git.
- Для физического Unit укажите публичную ссылку на схему подключения основной платы в `docs.schema.link`. Для других плат используйте `docs.images`. Покажите контроллер и модули так, как они выглядят при сборке, и доведите линии до конкретных площадок. Подпишите GPIO, питание и землю. Укажите, какие подключения требуют изменения настроек окружения.
- До публикации тега используйте локальный `unit.yml`.
  - Откройте манифест тега по `https://git.pepemoss.com/<путь-репозитория>/-/blob/<тег>/unit.yml`.
  - Скачайте через **Open raw** или замените `/blob/` на `/raw/`.
- Проверьте манифест в **Инструменты → Проверка манифеста** (`/library/tools`).
  - Через API отправьте поле `file` в форме `multipart/form-data` в `POST /api/v1/manifests/validate`. Ожидайте `200` с `[]`.
- Сгенерируйте `README.md` из проверенного манифеста и сохраните в корне репозитория.
  - Войдите на инстанс и откройте **Инструменты → Генератор README**.
  - Через API отправьте multipart-поле `file` в `POST /api/v1/manifests/readme` с токеном пользователя.
  - После каждого изменения `unit.yml` повторите проверку и генерацию. [Справочник по генерации README](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/ru/developer/files/struct-readme.md).

## Запуск и восстановление связи

- Поместите `.env` в рабочую папку или энергонезависимое хранилище и прочитайте при запуске.
- Получите `io_topics.yml` через SDK. Регистрируйте обработчики и публикуйте по именам из манифеста. Учитывайте повторы QoS 1.
- Сохраняйте настройки и состояние между запусками.
- Восстанавливайте связь и обрабатывайте ошибки SDK.
- Применяйте `EnvUpdate` на ходу.
- При `IOTopicsUpdate` обращайтесь по именам, чтобы SDK мог сменить адреса.
- По `Reset` выполняйте управляемый перезапуск. Отправляйте `state` и `log`.
- Используйте Wi-Fi, Ethernet, другой IP-интерфейс или шлюз для REST и MQTT.
- Проверяйте TLS на реальном контроллере с малым объёмом ОЗУ. Настраивайте TLS для MQTT отдельно от HTTPS.
  - Для HTTPS достаточно одного доверенного корневого сертификата, если он покрывает нужные хосты. Сверяйте имя хоста, время и цепочку доверия при перенаправлениях.
  - Для устройств без HTTPS предусмотрите шлюз с TLS или явно настройте HTTP в изолированной сети.

## Структура кода

- В `main` или `app_main` держите порядок инициализации, запуска и остановки Unit.
- Выделяйте работу с оборудованием, обработку данных и управление состоянием в модули с ясными границами. Используйте SDK для транспорта.

## Использование памяти

- Размеры буферов и пределы очередей выбирайте по устройству с наименьшим доступным ОЗУ.
- Учитывайте общий пик потребления Unit и SDK. Проверяйте работу под нагрузкой на этом устройстве.

## Журналирование

- Пишите простым текстом `1234 ms INFO wifi: message`. Монотонные миллисекунды с запуска, полный уровень прописными буквами, короткое имя компонента, сообщение.
- Порог для консоли и MQTT — `PU_MIN_LOG_LEVEL`, по умолчанию `Info`.

| Уровень | Что записывать |
| --- | --- |
| `Debug` | Имя входа из манифеста и размер каждого сообщения. Пакеты, публикации и подписки |
| `Info` | Запуск, готовность сети и результаты команд V1. Только существенные события |
| `Warning` | Восстановление после сбоя или работа с ограничениями |
| `Error` | Сбои операций, потеря связи с брокером или Wi-Fi |
| `Critical` | Сбой или операция, останавливающие или перезапускающие Unit |

- Пишите только безопасные метаданные. Исключите секреты, учётные данные и содержимое сообщений.
- Ограничьте очередь команд. Предел журнала задаёт `PU_MAX_LOG_LENGTH`.
- Отправляйте накопленные записи после восстановления подписок и по `LogSync` (`log_sync`).
- В `log` отправляйте непустой JSON-массив с QoS из карты.
- Передавайте `level` с заглавной буквы и `text` с именем компонента в начале. Предел `text` — 4096 байт.
- При синхронизированных часах можно добавлять `create_datetime` в RFC 3339.

- Для разработки транспорта используйте [инструкцию для SDK](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/ru/developer/libraries/AGENTS.md#журналирование).

## Сборка и обновление

1. Соберите и проверьте на целевой платформе. Для ESP32 и ESP8266 используйте инструкцию для своего чипа из `esp_idf_builder` в [справочной таблице](#справочные-файлы).
2. Создайте тег с проверенным `unit.yml`. Приложите файл для платформы со стабильным именем между релизами.
   - Для Python упакуйте код, нужные файлы и описание зависимостей в ZIP, TAR, TGZ или TAR.GZ.
   - Для контроллера подготовьте бинарник для OTA или загрузчика.
   - Используйте пример публикации `.gitlab-ci.yml` из таблицы.
3. По `Update` скачайте файл по `asset_url` и проверьте целостность средствами платформы.
   - Подготовьте установку отдельно от рабочей версии. Сохраните настройки и данные.
   - Для архива Python проверьте пути, распакуйте, активируйте и перезапустите через SDK или супервизор.
   - Для OTA запишите прошивку в подготовленный раздел и обеспечьте откат при сбое запуска.
4. После активации загрузите актуальное окружение и карту, восстановите подписки и опубликуйте запущенный `pu_tag_version` в `state` для подтверждения обновления.

## Проверка на инстансе

1. Синхронизируйте репозиторий и создайте Unit на тестовом инстансе Pepeunit 1.6.0. Заполните окружение, запустите на устройстве, проверьте вход, выход, связанный аппарат, `state` и `log`.
2. Отдельно оборвите Wi-Fi, отключите интернет при рабочем Wi-Fi и перезапустите брокер. После каждого восстановления и перезапуска Unit отправьте команду на вход и проверьте выход.
3. Измените карту и отправьте `IOTopicsUpdate`. Проверьте новые адреса входов и выходов и отсутствие доставки на удалённые входы. Повторите после переподключения.
4. Измените прикладную настройку и отправьте `EnvUpdate`. Проверьте эффект на ходу, например новый интервал измерения, и сохранение после перезапуска.
5. Опубликуйте второй релиз с тем же именем файла. Запустите обновление с инстанса, оборвите скачивание и повторите попытку. Сверьте установленный тег в `state` и на экране аппарата.
