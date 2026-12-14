# AGENTS.md — Создание Unit

Создайте программу или прошивку Unit для Pepeunit 1.6.0 с контрактом версии V1. Соберите её для целевой платформы, опишите входы и выходы в `unit.yml` и подготовьте артефакт для установки и обновления через инстанс.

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

Проверьте выбранную ревизию SDK на целевой платформе по сценариям [проверки на инстансе](#проверка-на-инстансе). Подтвердите восстановление подписок и применение карты топиков и `.env` во время работы. Закрепите ревизию после проверки. Если нужно дополнить SDK или реализовать транспорт в проекте Unit, используйте `AGENTS.md` для SDK из справочной таблицы.

## Манифест и файлы

Возьмите за основу `unit.yml` из `universal_test_unit` в [справочной таблице](#справочные-файлы). Положите свой манифест в корень репозитория Unit. Укажите `contract_version: v1` и обязательные `search.type`, `search.name`, `search.platforms`, `search.description`. Используйте идентификаторы конкретных целей сборки, например `esp8266`, `esp32c6`, `linux-arm64`. Размер манифеста ограничен 1 МиБ.

- В `env` опишите все пользовательские настройки, типы, значения по умолчанию и ограничения. Если настройку можно оставить `null`, объявите `nullable: true` и укажите, когда она нужна. Отметьте секреты через `secret: true`, используйте заполнители вроде `<PASSWORD>` в примерах и храните реальные значения в окружении аппарата.
- В `input` и `output` задайте уникальные имена, типы, ограничения размера, кодеки и нужный QoS (`0` или `1`). Для физических величин задайте единицы UCUM. Служебные поля и топики сервер добавляет из `dictionary.yml` контракта версии V1. Их можно опустить или сослаться на них через `{}`.
- В `docs.installation` опишите первую установку через Pepeunit в нескольких шагах. Укажите, как выбрать тег и файл для своей платформы, заполнить настройки первого запуска, скачать файл и `.env` через **Файлы аппарата**, установить программу и проверить её запуск. Если для первой прошивки нужен отдельный образ, приложите его к тому же релизу и укажите имена файлов для первой установки и обновлений. Сборку, CI и внутреннее устройство прошивки описывайте в документации для разработчиков.
- В `docs.algorithm` опишите работу аппарата. Исключите `.env` и локальный кэш топиков из Git.

Для ссылки на опубликованный манифест откройте репозиторий Unit в GitLab, выберите Git-тег проверяемой версии и откройте корневой `unit.yml`. Адрес просмотра имеет вид `https://git.pepemoss.com/<путь-репозитория>/-/blob/<тег>/unit.yml`. Для скачивания YAML откройте тот же файл через **Open raw** или замените `/blob/` на `/raw/` в адресе. До публикации тега используйте локальный `unit.yml`.

Загрузите файл в карточку **Проверка манифеста** на странице **Инструменты** (`/library/tools`) инстанса Pepeunit 1.6.0. Для проверки через API отправьте сам файл в поле `file` формы `multipart/form-data` запроса `POST /api/v1/manifests/validate`. Если ошибок нет, сервер возвращает `200` с пустым массивом `[]`.

Всегда генерируйте `README.md` из проверенного `unit.yml`. Войдите на инстанс, откройте **Инструменты → Генератор README** и сохраните полученный файл в корне репозитория. Через API отправьте проверенный файл в multipart-поле `file` запроса `POST /api/v1/manifests/readme` с токеном пользователя. После каждого изменения `unit.yml` повторите проверку и генерацию. [Справочник по генерации README](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/ru/developer/files/struct-readme.md).

## Запуск и восстановление связи

При первом запуске загрузите `.env` аппарата в рабочую папку или в энергонезависимое хранилище. Через библиотеку получите `io_topics.yml`. Зарегистрируйте обработчики по именам входов и публикуйте по именам выходов из манифеста. Сохраняйте между запусками настройки и прикладное состояние, необходимое для восстановления работы. Обработчики QoS 1 должны выдерживать повторную доставку.

Подключите восстановление сети и обработку ошибок SDK. При `EnvUpdate` применяйте переданные SDK прикладные настройки в работающей программе, например новый интервал измерения. При `IOTopicsUpdate` продолжайте обращаться к входам и выходам по именам из манифеста, чтобы SDK мог обновлять их адреса во время работы. Поддержите управляемый перезапуск по `Reset` и отчёты `state` и `log`.

Wi-Fi можно заменить Ethernet, другим IP-интерфейсом или внешним шлюзом, который выполнит REST и MQTT от имени аппарата. Для контроллера с малым объёмом ОЗУ оцените TLS на реальном железе. Для HTTPS можно ограничиться одним доверенным корневым сертификатом, если он покрывает нужные адреса. Проверяйте имя хоста, время и цепочку доверия, в том числе при скачивании после перенаправления. Если HTTPS недоступен на устройстве, предусмотрите шлюз с TLS или явное размещение устройства в изолированной сети с настроенным HTTP. TLS для MQTT настраивайте отдельно.

## Сборка и обновление

Соберите и проверьте программу на целевой платформе. Для ESP32 и ESP8266 откройте `AGENTS.md` репозитория `esp_idf_builder` из [справочной таблицы](#справочные-файлы) и используйте раздел для вашего чипа.

1. Создайте Git-тег с проверенным `unit.yml`. Приложите к релизу файл для целевой платформы. Для Python включите программу, нужные файлы и описание зависимостей в ZIP, TAR, TGZ или TAR.GZ. Для контроллера подготовьте бинарник для поддерживаемого механизма OTA или загрузчика. Сохраняйте имя файла платформы между релизами. Пример публикации есть в `.gitlab-ci.yml` из таблицы.
2. По `Update` скачайте файл по `asset_url`, проверьте его целостность средствами платформы и подготовьте установку отдельно от рабочей версии. Сохраните настройки и данные аппарата. Для архива Python проверьте пути перед распаковкой, затем активируйте файлы и перезапустите процесс через SDK или супервизор. Для OTA записывайте прошивку в подготовленный раздел и предусмотрите возврат к рабочей версии при сбое запуска.
3. После успешной активации загрузите актуальное окружение и карту, восстановите подписки и опубликуйте фактически запущенный `pu_tag_version` в `state`. Сервер подтвердит доставленное обновление по этому отчёту.

## Проверка на инстансе

Синхронизируйте репозиторий и создайте Unit на тестовом инстансе Pepeunit 1.6.0. Заполните окружение и запустите программу на целевом устройстве. Проверьте вход, выход и связанный аппарат, состояние и логи.

1. Оборвите Wi-Fi, затем отдельно отключите доступ к интернету при рабочем Wi-Fi и перезапустите брокер. После каждого восстановления отправьте команду на вход и получите данные с выхода. Повторите проверку после перезапуска Unit.
2. Отправьте `IOTopicsUpdate` после смены карты на инстансе. Убедитесь, что команда приходит по новому адресу, публикация уходит в новый выход, а удалённый вход перестал принимать команды. Проверьте эти адреса после переподключения.
3. Измените прикладной параметр в окружении и отправьте `EnvUpdate`. Проверьте, что устройство действительно изменило поведение во время работы, например стало измерять с новым интервалом. Проверьте сохранение применённых настроек после перезагрузки.
4. Опубликуйте второй релиз с тем же именем файла и проверьте установку с инстанса, включая обрыв скачивания и повторную попытку. Сверьте установленный тег в `state` и на экране аппарата.
